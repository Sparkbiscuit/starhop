import Foundation
import Observation
import StarhopCore
import StoreKit
import SwiftUI

/// Asks for an App Store rating at a good moment (`ReviewPromptPolicy` in StarhopCore decides; this keeps its
/// record, hears the moments and asks the system). One for the whole app.
///
/// The moments, told by the code that knows them:
/// - `nightEnded(transitionsPlayed:)`, from Booth's End Night: the night played at least three transitions;
/// - `transitionSaved()`, from `ReviewPromptHost` seeing the library's transition count go up by one (a
///   Jot, the editor, a Booth save, a Listen: every way in, with no call from the screens): the library holds
///   at least three. An import or the library opening adds many at once and doesn't count.
/// - `pairJudged(from:to:in:)`, from `LibraryActions` whenever a rating, a status or a jot gives a pair a verdict
///   (the editor's star and status, the Mac's Rating and Status menus, Booth's Save New Transitions, Jot): when
///   the host asks, the pair finishes a set of at least eight songs, every pair in it with a verdict (1.1.1);
/// - `setSaved(songs:)`, from the set page's Save to Apple Music, once its Saved alert is closed: a set of at
///   least eight songs (1.1.1);
/// - `tryNextOpened(on:)`, from the Song page's Try Next coming into view: Try Next has now been opened on three
///   different songs, kept in the record so they count across launches (1.1.1).
///
/// A moment doesn't ask at once. It waits a couple of seconds so the screen that made it can finish (Booth
/// closing, a sheet going away), then `ReviewPromptHost` asks if any moment waiting still stands: this window is in
/// front, Booth isn't up, and nothing holds the prompt (`hold(_:)`). A moment nobody could ask after within
/// two minutes is dropped, not saved for later. None comes from the sample sky: it isn't the person's library.
///
/// **Holds.** The first-run flow and anything where money changes hands call `hold(.onboarding)` or
/// `hold(.purchase)` while they're on screen and `release` when they go, or use the `holdsReviewPrompt(_:)`
/// modifier on the screen itself.
///
/// Debug builds never ask unless launched with `-StarhopReviewPrompt on` (the record as it is) or `seeded` (a
/// record that has been around for three days), so a UI test never meets the system's rating sheet.
@MainActor @Observable
final class ReviewPrompt {
    static let shared = ReviewPrompt()

    /// A moment waiting to be asked after.
    enum Moment: Hashable {
        case nightEnded(transitionsPlayed: Int)
        case transitionSaved
        /// A pair got a verdict. Whether it finished a set is read when the host asks, once the write has landed.
        case pairJudged(from: String, to: String)
        /// A set of this many songs was saved to Apple Music.
        case setSaved(songs: Int)
        /// Try Next was opened, with the record holding enough songs.
        case tryNextOpened
    }

    /// The moments waiting, oldest first and once each, and when the last came. Any one of them that stands is
    /// enough: a rated jot is both a save and a verdict, and the library's count may meet one where the set
    /// doesn't meet the other.
    private(set) var pending: [Moment] = []
    @ObservationIgnored private var pendingAt: Date?
    /// The library a judged pair is in: the person's, which the host's own may not be while the sample sky is up.
    @ObservationIgnored private weak var judgedIn: LibraryModel?
    /// Counts every moment, so the host starts its wait again for a new one.
    private(set) var signal = 0
    /// What holds the prompt back, and how many things hold it.
    private(set) var holds: [ReviewBlocker: Int] = [:]

    @ObservationIgnored private(set) var record: ReviewPromptRecord
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let policy = ReviewPromptPolicy.standard
    /// The windows in front now, so a second one coming forward isn't a new session.
    @ObservationIgnored private var activeScenes: Set<UUID> = []
    @ObservationIgnored private var coldLaunch = true

    /// How long a moment waits before it's asked after, and how long it stays good.
    static let settle: Duration = .seconds(2.5)
    static let staleAfter: TimeInterval = 120

    private static let recordKey = "reviewPromptRecord"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        record = Self.read(defaults) ?? ReviewPromptRecord()
        #if DEBUG
        if DebugFlags.string("StarhopReviewPrompt") == "seeded" {
            record = ReviewPromptRecord(firstOpen: Date().addingTimeInterval(-3 * 86_400), sessions: 3)
        }
        #endif
    }

    /// Whether the prompt runs at all in this build.
    var isEnabled: Bool {
        #if DEBUG
        ["on", "seeded"].contains(DebugFlags.string("StarhopReviewPrompt") ?? "")
        #else
        true
        #endif
    }

    /// The app's marketing version, which "once for each version" counts by.
    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    // MARK: - Sessions

    /// A window's phase changed. The app is "in front" while any window is active; it's "left" when the last one
    /// goes to the background (inactive, as in the app switcher or Control Center, is only a pause).
    func scene(_ id: UUID, changedTo phase: ScenePhase, at date: Date = Date()) {
        guard isEnabled else { return }
        switch phase {
        case .active:
            let wasEmpty = activeScenes.isEmpty
            activeScenes.insert(id)
            guard wasEmpty else { return }
            update(policy.becameActive(record, at: date, coldLaunch: coldLaunch))
            coldLaunch = false
        case .background:
            activeScenes.remove(id)
            if activeScenes.isEmpty { update(policy.left(record, at: date)) }
        case .inactive:
            activeScenes.remove(id)
        @unknown default:
            break
        }
    }

    // MARK: - Moments

    /// A Booth night ended having played `transitionsPlayed` transitions.
    func nightEnded(transitionsPlayed: Int, at date: Date = Date()) {
        guard policy.qualifies(.boothNightEnded(transitionsPlayed: transitionsPlayed)) else { return }
        put(.nightEnded(transitionsPlayed: transitionsPlayed), at: date)
    }

    /// A transition was saved. The library's count is read when the host asks, once the save has landed.
    func transitionSaved(at date: Date = Date()) {
        put(.transitionSaved, at: date)
    }

    /// A pair in `library` was given a verdict (`PairVerdicts`): rated, or marked Tested or Played. Whether that
    /// finished a set is read when the host asks, once the write has landed. Never the sample sky's library.
    func pairJudged(from: String, to: String, in library: LibraryModel, at date: Date = Date()) {
        guard !library.isSample else { return }
        judgedIn = library
        put(.pairJudged(from: from, to: to), at: date)
    }

    /// A set of `songs` songs was saved to Apple Music as a playlist.
    func setSaved(songs: Int, at date: Date = Date()) {
        guard policy.qualifies(.setFinished(songs: songs)) else { return }
        put(.setSaved(songs: songs), at: date)
    }

    /// Try Next came into view on `songID`'s page: the record keeps the song, and once it holds enough different
    /// ones, the opening is a moment.
    func tryNextOpened(on songID: String, at date: Date = Date()) {
        guard isEnabled else { return }
        update(policy.openedTryNext(record, on: songID))
        guard policy.qualifies(.tryNextOpened(songs: record.tryNextSongs.count)) else { return }
        put(.tryNextOpened, at: date)
    }

    private func put(_ moment: Moment, at date: Date) {
        guard isEnabled else { return }
        if !pending.contains(moment) { pending.append(moment) }
        pendingAt = date
        signal += 1
    }

    /// What the host knows when it asks: the library's transitions now, and the biggest set a judged pair has
    /// finished in a library (nil when it finished none).
    struct Context {
        var libraryTransitions: Int
        var finishedSetSongs: (_ from: String, _ to: String, _ library: LibraryModel) -> Int?
    }

    /// Takes the moments waiting, if one of them still stands: not stale, nothing holds the prompt, and the policy
    /// agrees. When it does, the request is counted as made, and the caller makes it. Moments gone stale are
    /// dropped; ones held back stay for a later try.
    func take(_ context: Context, at date: Date = Date()) -> Bool {
        guard !pending.isEmpty, let pendingAt else { return false }
        guard date.timeIntervalSince(pendingAt) < Self.staleAfter else {
            clear()
            return false
        }
        let blockers = Set(holds.filter { $0.value > 0 }.keys)
        guard blockers.isEmpty else { return false }
        let moments: [ReviewMoment] = pending.compactMap { moment in
            switch moment {
            case let .nightEnded(played): .boothNightEnded(transitionsPlayed: played)
            case .transitionSaved: .transitionSaved(total: context.libraryTransitions)
            case let .pairJudged(from, to): judgedIn.flatMap { context.finishedSetSongs(from, to, $0) }.map { .setFinished(songs: $0) }
            case let .setSaved(songs): .setFinished(songs: songs)
            case .tryNextOpened: .tryNextOpened(songs: record.tryNextSongs.count)
            }
        }
        let ask = moments.contains { moment in
            policy.shouldAsk(at: moment, record: record, appVersion: Self.appVersion, now: date, blockers: blockers)
        }
        clear()
        guard ask else { return false }
        update(policy.asked(record, appVersion: Self.appVersion, at: date))
        return true
    }

    private func clear() {
        pending = []
        pendingAt = nil
    }

    // MARK: - Holds

    /// Something is on screen that the prompt must not interrupt. Each `hold` needs a `release`.
    func hold(_ blocker: ReviewBlocker) {
        holds[blocker, default: 0] += 1
    }

    func release(_ blocker: ReviewBlocker) {
        guard let count = holds[blocker] else { return }
        holds[blocker] = count > 1 ? count - 1 : nil
    }

    // MARK: - The record

    private func update(_ next: ReviewPromptRecord) {
        guard next != record else { return }
        record = next
        guard let data = try? JSONEncoder().encode(next) else { return }
        defaults.set(data, forKey: Self.recordKey)
    }

    private static func read(_ defaults: UserDefaults) -> ReviewPromptRecord? {
        defaults.data(forKey: recordKey).flatMap { try? JSONDecoder().decode(ReviewPromptRecord.self, from: $0) }
    }
}

/// Asks the system for the rating when `ReviewPrompt` has a moment that stands. On the content of every window
/// (from `BoothHost`, which wraps each one).
struct ReviewPromptHost: ViewModifier {
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @State private var scene = UUID()

    /// What a wait is for: a new moment, this window coming forward, or Booth closing.
    private struct Wait: Hashable {
        var signal: Int
        var phase: ScenePhase
        var boothUp: Bool
        var held: Bool
    }

    func body(content: Content) -> some View {
        let prompt = ReviewPrompt.shared
        content
            .onChange(of: scenePhase, initial: true) { _, phase in
                prompt.scene(scene, changedTo: phase)
            }
            // One more transition than a moment ago is a save; many at once is an import or the library opening.
            // Under the sample sky this host reads the sample's library (RootView applies BoothHost above the
            // sample's line), and a save there isn't the person's: no moment from it.
            .onChange(of: library.transitions.count) { old, new in
                if new == old + 1, !library.isSample { prompt.transitionSaved() }
            }
            .task(id: Wait(
                signal: prompt.signal, phase: scenePhase, boothUp: app.isBoothPresented, held: !prompt.holds.isEmpty
            )) {
                // Never while the sample sky shows: the person has nothing of their own yet.
                guard !prompt.pending.isEmpty, scenePhase == .active, !app.isBoothPresented, !library.isSample
                else { return }
                try? await Task.sleep(for: ReviewPrompt.settle)
                guard !Task.isCancelled, scenePhase == .active, !app.isBoothPresented, !library.isSample else { return }
                let context = ReviewPrompt.Context(libraryTransitions: library.transitions.count) { from, to, judgedIn in
                    Self.finishedSetSongs(from: from, to: to, in: judgedIn)
                }
                if prompt.take(context) {
                    requestReview()
                }
            }
    }

    /// The biggest set in `library` that has `from` then `to` side by side with a verdict on every pair, read as the
    /// set's page reads it: the songs still in the library, and each pair's transition, else its mashup.
    static func finishedSetSongs(from: String, to: String, in library: LibraryModel) -> Int? {
        PairVerdicts.finishedSetSongs(
            holding: from, to, in: library.setlists, isLive: { library.song($0) != nil },
            saved: { from, to in
                let edges = library.graph.outEdges(from).filter { $0.to == to }
                return (edges.first { $0.transition.kind == .transition } ?? edges.first)?.transition
            }
        )
    }
}

extension View {
    /// The rating prompt stays away while this is on screen: the first-run flow and anything with a purchase.
    func holdsReviewPrompt(_ blocker: ReviewBlocker) -> some View {
        modifier(ReviewPromptHold(blocker: blocker))
    }
}

private struct ReviewPromptHold: ViewModifier {
    let blocker: ReviewBlocker

    func body(content: Content) -> some View {
        content
            .onAppear { ReviewPrompt.shared.hold(blocker) }
            .onDisappear { ReviewPrompt.shared.release(blocker) }
    }
}
