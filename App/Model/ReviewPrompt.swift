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
///   at least ten. An import or the library opening adds many at once and doesn't count.
///
/// A moment doesn't ask at once. It waits a couple of seconds so the screen that made it can finish (Booth
/// closing, a sheet going away), then `ReviewPromptHost` asks if the moment still stands: this window is in
/// front, Booth isn't up, and nothing holds the prompt (`hold(_:)`). A moment nobody could ask after within
/// two minutes is dropped, not saved for later.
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
    }

    /// The moment waiting, and when it came.
    private(set) var pending: Moment?
    @ObservationIgnored private var pendingAt: Date?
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

    private func put(_ moment: Moment, at date: Date) {
        guard isEnabled else { return }
        // A night that qualified stays waiting: a save in the seconds after it (a Jot from the end sheet's
        // Save New Transitions) mustn't replace it with a moment the library's count may not meet.
        if case .nightEnded? = pending, moment == .transitionSaved { return }
        pending = moment
        pendingAt = date
        signal += 1
    }

    /// Takes the moment, if it still stands: not stale, nothing holds the prompt, and the policy agrees
    /// (`libraryTransitions` is the library's count now). When it does, the request is counted as made, and the
    /// caller makes it. A moment that has gone stale is dropped; one held back stays for a later try.
    func take(libraryTransitions: Int, at date: Date = Date()) -> Bool {
        guard let moment = pending, let pendingAt else { return false }
        guard date.timeIntervalSince(pendingAt) < Self.staleAfter else {
            clear()
            return false
        }
        let policyMoment: ReviewMoment = switch moment {
        case let .nightEnded(played): .boothNightEnded(transitionsPlayed: played)
        case .transitionSaved: .transitionSaved(total: libraryTransitions)
        }
        let blockers = Set(holds.filter { $0.value > 0 }.keys)
        guard blockers.isEmpty else { return false }
        let ask = policy.shouldAsk(
            at: policyMoment, record: record, appVersion: Self.appVersion, now: date, blockers: blockers
        )
        clear()
        guard ask else { return false }
        update(policy.asked(record, appVersion: Self.appVersion, at: date))
        return true
    }

    private func clear() {
        pending = nil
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
            .onChange(of: library.transitions.count) { old, new in
                if new == old + 1 { prompt.transitionSaved() }
            }
            .task(id: Wait(
                signal: prompt.signal, phase: scenePhase, boothUp: app.isBoothPresented, held: !prompt.holds.isEmpty
            )) {
                guard prompt.pending != nil, scenePhase == .active, !app.isBoothPresented else { return }
                try? await Task.sleep(for: ReviewPrompt.settle)
                guard !Task.isCancelled, scenePhase == .active, !app.isBoothPresented else { return }
                if prompt.take(libraryTransitions: library.transitions.count) {
                    requestReview()
                }
            }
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
