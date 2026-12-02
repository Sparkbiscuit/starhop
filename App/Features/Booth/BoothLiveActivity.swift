#if os(iOS)
import ActivityKit
import Foundation
import Observation
import os
import StarhopCore

/// Booth's Live Activity, from the app's side (docs/design/booth-live-activity.md): the night's Now and Up
/// Next on the Lock Screen, in the Dynamic Island and in StandBy.
///
/// - **Starts** when the night has a Now: Booth opened on a set or a song, or the empty state's first pick.
///   Booth opened empty starts nothing.
/// - **Updates** when what it shows changes (Mixed In, Back, a pick, a request's route), silently, and never
///   once a second: the position runs by itself from Mixed In's time.
/// - **Ends** at once when the night ends (End Night, or a new night replacing it, which starts its own).
/// - **Relaunch:** an activity for the open night is picked up again; any other is ended. If the system
///   ended the night's activity (ActivityKit's 8-hour cap), the next update starts a new one. If the person
///   swiped it away, it stays away for that night.
///
/// One for the app, whatever the windows: it watches `BoothModel` and works out the activity's content
/// itself, so Booth's screen needn't be showing. iPhone only in practice: on iPad ActivityKit reports Live
/// Activities off, and nothing starts.
@MainActor
final class BoothLiveActivity {
    private let booth: BoothModel
    private var watching: Task<Void, Never>?
    /// The activity showing the night, by ID: `Activity` isn't Sendable, so it's looked up where it's used.
    private var current: (id: String, nightID: String)?
    /// The content last sent, so an update goes out only when it changes.
    private var sent: BoothActivityState?
    private var didReconcile = false
    /// Activities the app ended itself, whose dismissal isn't the person's.
    private var ending: Set<String> = []

    /// The night whose activity the person swiped away, which isn't started again.
    private static let dismissedKey = "booth.liveActivity.dismissedNight"

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "booth.liveActivity")

    init(booth: BoothModel) {
        self.booth = booth
    }

    /// What the activity shows, and for which night.
    struct Content: Sendable, Equatable {
        let nightID: String
        let state: BoothActivityState
    }

    /// The night as the activity sees it.
    enum Snapshot: Sendable, Equatable {
        /// No night, or one with nothing on yet: no activity.
        case none
        /// The night has a Now the library hasn't loaded yet (at launch): leave the activity as it is.
        case waiting(nightID: String)
        case showing(Content)

        var nightID: String? {
            switch self {
            case .none: nil
            case let .waiting(nightID): nightID
            case let .showing(content): content.nightID
            }
        }
    }

    /// Starts watching the night. Calling it again does nothing. The app starts it as it launches, window or
    /// not, so a launch in the background for a press on the island keeps the activity in step too.
    func start() {
        // Never the sample sky's Booth (App/Sample/SampleSky.swift): only the person's is ever given here.
        guard watching == nil, !booth.library.isSample else { return }
        let booth = booth
        watching = Task { @MainActor [weak self] in
            let snapshots = Observations { @MainActor in BoothLiveActivity.snapshot(of: booth) }
            for await snapshot in snapshots {
                guard let self else { return }
                await self.enqueue(snapshot)
            }
        }
    }

    /// Brings the activity up to the night now, and returns once it's sent: a press on the island updates
    /// the activity before its intent returns, since a background launch may be suspended right after.
    func sync() async {
        await enqueue(Self.snapshot(of: booth))
    }

    // MARK: - Starting, updating and ending

    /// The last apply queued: applies run one at a time, in order, whether from watching or `sync`.
    private var queue: Task<Void, Never>?

    private func enqueue(_ snapshot: Snapshot) async {
        let previous = queue
        let next = Task { @MainActor [weak self] in
            await previous?.value
            await self?.apply(snapshot)
        }
        queue = next
        await next.value
    }

    private func apply(_ snapshot: Snapshot) async {
        if !didReconcile {
            didReconcile = true
            await reconcile(keeping: snapshot.nightID)
        }
        switch snapshot {
        case .none:
            // The night ended: its activity goes, and a swipe-away is forgotten with it.
            if let current { await end(current.id) }
            UserDefaults.standard.removeObject(forKey: Self.dismissedKey)
        case .waiting:
            break
        case let .showing(content):
            if let current, current.nightID != content.nightID {
                await end(current.id)
            }
            if let current, Self.isShowing(current.id) {
                guard content.state != sent else { return }
                sent = content.state
                // Silent: no alert configuration, so it never lights the screen or buzzes in a dark booth.
                await Self.update(current.id, to: content.state)
            } else {
                request(content)
            }
        }
    }

    private func request(_ content: Content) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              UserDefaults.standard.string(forKey: Self.dismissedKey) != content.nightID
        else { return }
        do {
            let id = try Activity.request(
                attributes: BoothActivityAttributes(nightID: content.nightID),
                content: ActivityContent(state: content.state, staleDate: nil),
                pushType: nil
            ).id
            adopt(id: id, nightID: content.nightID, sent: content.state)
        } catch {
            Self.log.error("Booth's Live Activity didn't start: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// After a relaunch: the open night's activity is picked up again, and any other (a crash after End, an
    /// older night) is ended.
    private func reconcile(keeping nightID: String?) async {
        for running in Self.running() {
            if running.nightID == nightID, current == nil, running.isShowing {
                adopt(id: running.id, nightID: running.nightID, sent: running.state)
            } else {
                await end(running.id)
            }
        }
    }

    private func adopt(id: String, nightID: String, sent state: BoothActivityState) {
        current = (id, nightID)
        sent = state
        let gone: @MainActor @Sendable (Bool) -> Void = { [weak self] dismissedByPerson in
            guard let self else { return }
            // Straight from showing to gone, and not by the app: the person swiped it away, so it stays away
            // for the night. (The system's 8-hour cap ends it first; the next update starts a new one.)
            if dismissedByPerson, !self.ending.contains(id) {
                UserDefaults.standard.set(nightID, forKey: Self.dismissedKey)
            }
            if self.current?.id == id {
                self.current = nil
                self.sent = nil
            }
        }
        Task { await Self.watch(id, gone: gone) }
    }

    /// Ends an activity at once: it leaves the Lock Screen and the island straight away.
    private func end(_ id: String) async {
        ending.insert(id)
        if current?.id == id {
            current = nil
            sent = nil
        }
        await Self.end(id)
    }

    // MARK: - ActivityKit, by ID

    private struct Running: Sendable {
        let id: String
        let nightID: String
        let isShowing: Bool
        let state: BoothActivityState
    }

    private nonisolated static func running() -> [Running] {
        Activity<BoothActivityAttributes>.activities.map { activity in
            Running(
                id: activity.id, nightID: activity.attributes.nightID,
                isShowing: activity.activityState == .active || activity.activityState == .stale,
                state: activity.content.state
            )
        }
    }

    private nonisolated static func isShowing(_ id: String) -> Bool {
        running().contains { $0.id == id && $0.isShowing }
    }

    private nonisolated static func update(_ id: String, to state: BoothActivityState) async {
        guard let activity = Activity<BoothActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
        await activity.update(ActivityContent(state: state, staleDate: nil))
    }

    private nonisolated static func end(_ id: String) async {
        guard let activity = Activity<BoothActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
    }

    /// Calls `gone` when the activity ends or is dismissed, saying whether it went straight from showing to
    /// dismissed (a swipe away) rather than ending first.
    private nonisolated static func watch(
        _ id: String, gone: @escaping @MainActor @Sendable (_ dismissedByPerson: Bool) -> Void
    ) async {
        guard let activity = Activity<BoothActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
        var sawEnded = false
        for await state in activity.activityStateUpdates {
            switch state {
            case .ended:
                sawEnded = true
                await gone(false)
            case .dismissed:
                await gone(!sawEnded)
                return
            default:
                break
            }
        }
    }

    // MARK: - The content

    /// The night as it stands: what the activity shows, or that there's nothing to show. Reads only the
    /// night and what the activity draws, so `Observations` wakes for those changes alone.
    static func snapshot(of booth: BoothModel) -> Snapshot {
        guard let night = booth.night, night.nowID != nil else { return .none }
        let library = booth.library
        let plan = booth.plan
        guard let glance = BoothGlance(night: night, plan: plan, song: { library.song($0) }, graph: library.graph) else {
            return .waiting(nightID: night.id)
        }
        let now = glance.now
        var next: BoothActivityState.Next?
        if let upNext = glance.next {
            let untried = upNext.isUntried ? booth.untriedCheck(from: now.songID, to: upNext.songID, plan: plan) : nil
            next = BoothActivityState.Next(
                title: upNext.title, key: upNext.key.map(KeyName.code), isKeyShifted: upNext.isKeyShifted,
                bpm: upNext.bpm.map(BPMText.whole), isUntried: upNext.isUntried,
                how: how(upNext, untried: untried), spoken: spokenNext(upNext, untried: untried)
            )
        }
        let state = BoothActivityState(
            now: BoothActivityState.Now(
                title: now.title, key: now.key.map(KeyName.code), isKeyShifted: now.isKeyShifted,
                bpm: now.bpm.map(BPMText.whole), positionStart: now.positionStart, length: now.length,
                spoken: spokenNow(now)
            ),
            next: next,
            backTo: glance.backTo
        )
        return .showing(Content(nightID: glance.nightID, state: state))
    }

    /// Proven: "Out 3:12 → In 0:32 · Echo out", each part left out when missing, and nothing with neither.
    /// Untried: Mix check's band and its line, trick first.
    private static func how(_ next: BoothGlance.Next, untried: BoothPrediction?) -> BoothActivityState.How? {
        if next.isUntried {
            guard let untried else { return nil }
            let band: BoothActivityState.Band = switch untried.bandColor {
            case .good: .good
            case .trick: .trick
            case .hard: .hard
            }
            return .band(band, word: untried.band, reason: untried.reason)
        }
        var cues: [String] = []
        if let out = next.cueOut { cues.append(String(localized: .boothCueOut(CueTime.format(out)))) }
        if let into = next.cueIn { cues.append(String(localized: .boothCueIn(CueTime.format(into)))) }
        let technique = next.technique.map { String(localized: Technique.title($0)) }
        guard !cues.isEmpty || technique != nil else { return nil }
        return .proven(cues: cues.isEmpty ? nil : cues.joined(separator: " \u{2192} "), technique: technique)
    }

    /// "Now, brand new chanel$, 2B, F sharp major, 126 BPM", or "played in 2B" when the hop shifted it.
    private static func spokenNow(_ now: BoothGlance.Now) -> String {
        var parts = [now.title]
        if now.isKeyShifted, let key = now.key {
            parts.append(String(localized: .mapSpokenPlayedIn(KeyName.accessibilityLabel(key))))
        } else {
            parts.append(KeyName.accessibilityLabel(now.key))
        }
        if let bpm = now.bpm { parts.append(BPMText.accessibilityLabel(bpm)) }
        return String(localized: .boothActivitySpokenNow(parts.joined(separator: ", ")))
    }

    /// "Up next, Wasted, played in 2B, out at 3 minutes 12 seconds, in at 32 seconds, Echo out", as Booth's
    /// Up Next card says it, without the note and flames the activity doesn't show.
    private static func spokenNext(_ next: BoothGlance.Next, untried: BoothPrediction?) -> String {
        var parts = [String(localized: .boothSpokenUpNext(next.title))]
        if next.isKeyShifted, let key = next.key {
            parts.append(String(localized: .mapSpokenPlayedIn(KeyName.code(key))))
        } else {
            parts.append(KeyName.accessibilityLabel(next.key))
        }
        if let bpm = next.bpm { parts.append(BPMText.accessibilityLabel(bpm)) }
        if next.isUntried {
            parts.append(String(localized: .boothUntried))
            if let untried { parts += [untried.band, untried.reason] }
        } else {
            if let out = next.cueOut { parts.append(String(localized: .boothSpokenOutAt(BoothText.spokenTime(out)))) }
            if let into = next.cueIn { parts.append(String(localized: .boothSpokenInAt(BoothText.spokenTime(into)))) }
            if let technique = next.technique { parts.append(String(localized: Technique.title(technique))) }
        }
        return parts.joined(separator: ", ")
    }
}

/// Mixed In and Back pressed in the Live Activity's expanded island (`BoothMixInIntent`, `BoothBackIntent`).
/// A `LiveActivityIntent` runs in the app's process: in the app if it's running, in front or not, or in the
/// app launched in the background, with no window, if it isn't. Either way `StarhopApp`'s init has made the
/// library, Booth's model (which reads the persisted night) and the activity's controller, and hands them
/// here. A press opens the library if it isn't yet, makes Booth's own change, and updates the activity
/// before returning.
@MainActor
enum BoothActivityPresses {
    static var booth: BoothModel?
    static var liveActivity: BoothLiveActivity?

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "booth.liveActivity")

    static func perform(_ action: BoothRemote.Action, nightID: String) async {
        guard let booth, let liveActivity else {
            log.error("A press on Booth's Live Activity arrived before the app was set up")
            return
        }
        await waitForLibrary(booth)
        if !booth.perform(action, nightID: nightID) {
            log.info("A press on Booth's Live Activity did nothing: \(String(describing: BoothRemote.check(action, nightID: nightID, night: booth.night)), privacy: .public)")
        }
        await liveActivity.sync()
    }

    /// A launch in the background opens the library here: Mixed In reads the night's set for its slot, and
    /// the activity's update reads the songs. Up to ten seconds, then the press goes ahead regardless.
    private static func waitForLibrary(_ booth: BoothModel) async {
        let library = booth.library
        await library.open()
        for _ in 0..<200 where library.phase == .loading {
            try? await Task.sleep(for: .milliseconds(50))
        }
        // Sets arrive in an observation of their own, a moment after the songs.
        if let setID = booth.night?.setID {
            for _ in 0..<40 where library.setlist(setID) == nil {
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }
}
#endif
