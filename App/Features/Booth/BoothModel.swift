import Foundation
import Observation
import OSLog
import StarhopCore
import StarhopStore

/// Booth's night, for the whole app (docs/design/booth.md): one night at a time, shared by every window and
/// by the Mac's Booth window, and written down on every change so a crash or a swipe away resumes it
/// exactly (Resume). The night itself is `BoothNight` (StarhopCore); this model reads the library around it
/// (`plan`), finds Request's routes off the main actor, keeps Back's "Back to" for five seconds, and saves what
/// End offers.
@Observable @MainActor
final class BoothModel {
    /// The open night, or nil once ended (or before the first).
    private(set) var night: BoothNight? {
        didSet { if night != oldValue { keeper.saveOpen(night) } }
    }

    /// What Back's own words name for five seconds after Mixed In ("Back to brand new chanel$"). Once a
    /// pill; since the 2026-11-28 redesign it's Back's label, with no shape of its own.
    private(set) var backPill: BackPill?

    struct BackPill: Equatable {
        let id = UUID()
        /// The song Back returns to.
        let songID: String
    }

    /// Which way the night last moved: Mixed In goes forward, Back goes back, and a pick moves Up Next alone. The
    /// screen's motion runs the matching way. Anything else that changes Up Next (a request's route, a song gone
    /// from the library, a new night) puts it back to `.forward`, the motion Up Next has always had for those, so a
    /// pick's or Back's doesn't stick to them (the 1.1 code review).
    private(set) var lastMove: Move = .forward

    enum Move {
        case forward
        case back
        /// An option picked as Up Next; Now stays.
        case pick
    }

    /// A route is being found for the request.
    private(set) var isFindingRoute = false

    /// Booth is on screen somewhere: the screen stays awake and nothing plays (`BoothScreen`).
    var isShowing = false

    /// The nights ended in the last seven days, newest first (Recent Nights). The open night isn't one of
    /// them: Resume takes a night out of the history as it opens it.
    private(set) var recentNights: [BoothStore.Ended] = []

    /// A start waiting for the DJ's answer, because it would put away a night that's open (`begin`).
    /// `BoothHost` asks.
    private(set) var pendingStart: PendingStart?

    /// A way to start a night: on a song, or on a set (at a slot of it, if one was asked for).
    enum Start {
        case song(String)
        case set(Setlist, slotID: String?)
    }

    struct PendingStart {
        let start: Start
        /// The window that asked (`AppModel`'s identity), so only its host shows the question.
        let window: ObjectIdentifier
    }

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "booth")

    @ObservationIgnored let library: LibraryModel
    @ObservationIgnored private var routeTask: Task<Void, Never>?
    @ObservationIgnored private var pillTask: Task<Void, Never>?
    /// Where the nights are kept: the app's defaults, or only in memory for the sample sky's own Booth, so a
    /// sample night never touches the person's open night or Recent Nights.
    @ObservationIgnored private let keeper: BoothKeeper

    init(library: LibraryModel) {
        self.library = library
        keeper = BoothKeeper(defaults: library.isSample ? nil : .standard)
        #if DEBUG
        // A reset launch starts with no night open and none ended, as it does with no library.
        if DebugFlags.bool("StarhopReset"), !library.isSample { BoothStore.clear() }
        #endif
        night = keeper.loadOpen()
        keeper.pruneHistory(now: Date())
        recentNights = keeper.recent()
    }

    // MARK: - Reading

    /// The night's set as it stands in the library.
    var setlist: Setlist? {
        night?.setID.flatMap { library.setlist($0) }
    }

    /// What Booth offers after Now, from the library as it stands.
    var plan: BoothPlan {
        BoothPlan(night: night ?? BoothNight(), setlist: setlist, songs: library.songs, graph: library.graph)
    }

    /// The options as they stood before Up Next was picked, for the tabletop's flat half: there the standing
    /// half carries Up Next, and the pick keeps its place in its group, marked, so picking changes a mark and
    /// not the list (docs/design/booth.md, Booth round 2's gate, 1). With no Up Next it's `plan`.
    var planBeforePick: BoothPlan {
        guard let night, night.upNext != nil else { return plan }
        let open = BoothNight(id: night.id, setID: night.setID, played: night.played, request: night.request)
        return BoothPlan(night: open, setlist: setlist, songs: library.songs, graph: library.graph)
    }

    /// Could Work: Mix check's suggestions after Now, in the order it ships with, at most
    /// `BoothPlan.couldWorkLimit`, never Unlikely (docs/design/booth.md, Predicted under proven). From the
    /// plan's pool, so nothing in Proven, In the Set, Up Next or played tonight. Worked out once per Now,
    /// options and library, not on every redraw.
    func couldWork(_ plan: BoothPlan) -> [BoothPrediction] {
        guard let nowID = plan.nowID, let now = library.song(nowID) else { return [] }
        let key = "\(nowID)|\(library.revision)|\(plan.excludedFromPredictions.sorted().joined(separator: ","))|\(plan.nowIndex ?? -1)"
        if let cached = couldWorkCache, cached.key == key { return cached.value }
        let value = BoothMixCheck.couldWork(
            after: now, candidates: plan.predictionCandidates(from: library.songs), context: mixContext(plan)
        )
        couldWorkCache = (key, value)
        return value
    }

    /// The band and line for an Up Next that isn't a saved transition: a predicted pick, a route's untried
    /// hop, or a request with no route.
    func untriedCheck(from nowID: String, to nextID: String, plan: BoothPlan) -> BoothPrediction? {
        guard let now = library.song(nowID), let next = library.song(nextID) else { return nil }
        return BoothMixCheck.check(from: now, to: next, context: mixContext(plan))
    }

    private func mixContext(_ plan: BoothPlan) -> MixCheck.Context {
        BoothMixCheck.context(graph: library.graph, setlist: setlist, nowIndex: plan.nowIndex)
    }

    @ObservationIgnored private var couldWorkCache: (key: String, value: [BoothPrediction])?

    /// The key Now is played in, when the transition it came in by shifts it.
    var nowPlayedKey: MusicalKey? {
        night?.nowPlayedKey(in: library.graph)
    }

    /// Where Now is at `date` (Now's in cue plus the time since Mixed In), or nil for the first song.
    func position(at date: Date) -> TimeInterval? {
        night?.position(at: date, in: library.graph)
    }

    // MARK: - Starting

    /// Start Booth Here from a song: a new night on it, or the open night when that song is already Now.
    func start(song songID: String) {
        guard night?.nowID != songID else { return }
        replaceNight(with: .song(songID, at: Date()))
    }

    /// Booth from a set page (its first song) or a set row (that slot): the open night when it's playing
    /// this set and the slot asked for (if any) is already Now; otherwise a new night.
    func start(set setlist: Setlist, at slotID: String? = nil) {
        if let night, night.setID == setlist.id, slotID == nil || night.now?.slotID == slotID { return }
        replaceNight(with: .set(setlist, at: slotID, date: Date()))
    }

    /// The quick action and the Mac's View > Booth with nothing selected: the open night, or an empty one
    /// that asks what's playing.
    func resumeOrEmpty() {
        if night == nil { night = BoothNight() }
    }

    /// A new night replaces an open one; the open one goes to Booth's history (seven days, Recent Nights), as
    /// End Night without saving does, unless nothing was mixed in (`BoothNight.hasMixedIn`), when it simply
    /// goes. The entry points ask first (`begin`).
    private func replaceNight(with new: BoothNight) {
        if let night, night.hasMixedIn { archive(night, at: Date()) }
        cancelRoute()
        backPill = nil
        lastMove = .forward
        night = new
    }

    /// A night ending, by End Night, a new night replacing it or another one resuming: it goes to Recent
    /// Nights, and every saved transition it went through (one played song into the next) becomes Played, if
    /// it wasn't already. Done here, once, rather than at each Mixed In, so a Back can't leave a wrong status.
    private func archive(_ night: BoothNight, at date: Date) {
        // Its songs as the library has them now: a re-key since (the Apple Music backfill, here or on another
        // device) moved their transitions to new IDs, and the history shouldn't keep the old ones.
        let kept = followed(night)
        guard kept.hasMixedIn else { return }
        keeper.archive(kept, endedAt: date)
        let ids = kept.transitionIDsGoneThrough(in: library.graph)
        if !ids.isEmpty, let editor = library.database?.editor {
            do {
                try editor.markPlayed(transitionIDs: ids)
            } catch {
                Self.log.error("Couldn't mark a night's transitions Played: \(String(describing: error), privacy: .public)")
            }
        }
        recentNights = keeper.recent()
    }

    /// Whether `start` is the night that's open: that song already Now, or that set with that slot (or any
    /// slot, when none was asked for) already Now.
    private func isOpen(_ start: Start) -> Bool {
        switch start {
        case let .song(songID):
            night?.nowID == songID
        case let .set(setlist, slotID):
            night?.setID == setlist.id && (slotID == nil || night?.now?.slotID == slotID)
        }
    }

    /// Starts a night from an entry point (a set page's Booth, Start Booth Here). When that would put away an
    /// open night that has something mixed in, nothing changes yet: the start waits for the DJ's answer
    /// (`pendingStart`, asked by `BoothHost`) rather than archiving the night without saying so. A night that
    /// was only opened, with one song and nothing after it, is replaced without a question.
    /// - Returns: true when Booth is ready to open, false while it waits for the answer.
    @discardableResult
    func begin(_ start: Start, from window: AnyObject) -> Bool {
        if let night, night.hasMixedIn, !isOpen(start) {
            pendingStart = PendingStart(start: start, window: ObjectIdentifier(window))
            return false
        }
        run(start)
        return true
    }

    /// "Start New Night": the open night goes to Recent Nights and the start goes ahead.
    /// - Returns: false when nothing was waiting.
    @discardableResult
    func confirmPendingStart() -> Bool {
        guard let pending = pendingStart else { return false }
        pendingStart = nil
        run(pending.start)
        return true
    }

    /// The question answered with no new night: the open night stays as it is.
    func cancelPendingStart() {
        pendingStart = nil
    }

    private func run(_ start: Start) {
        switch start {
        case let .song(songID): self.start(song: songID)
        case let .set(setlist, slotID): self.start(set: setlist, at: slotID)
        }
    }

    /// The night with each song it holds followed to where the library has it now (`BoothNight.followSongs`):
    /// a song the Apple Music backfill re-keyed to its `am:` ID, on this device or another, is the same song
    /// under a new ID and stays in the night in its place; a song that's gone leaves it. Not before the
    /// library has opened, or when it's empty: a night mustn't empty itself while the songs are still loading.
    private func followed(_ night: BoothNight) -> BoothNight {
        guard library.phase == .ready, !library.isEmpty else { return night }
        var followed = night
        followed.followSongs(library.liveSongID(for:))
        return followed
    }

    /// Brings the open night's songs to where the library has them (`followed`), so Now, Up Next and the
    /// request are always songs that can be shown and found. Run when the library changes while Booth is up.
    func reconcile() {
        guard let current = night else { return }
        let next = followed(current)
        guard next != current else { return }
        cancelRoute()
        dismissBackPill()
        if next.upNext != current.upNext { lastMove = .forward }
        night = next
    }

    // MARK: - The night

    /// The first song, from the empty state's search.
    func begin(with songID: String) {
        night?.begin(with: songID, in: setlist, at: Date())
    }

    /// An option tapped: it's Up Next.
    func choose(_ songID: String, slotID: String? = nil, source: BoothNight.Source) {
        guard night?.choose(songID, slotID: slotID, source: source) == true else { return }
        // Only once Up Next has changed: a pick that changes nothing leaves the last move as it was.
        lastMove = .pick
        Haptics.selection()
    }

    /// Mixed In: Up Next is Now. Back's pill shows for five seconds; a request off its route is routed again.
    /// `fromActivity`: pressed in the Live Activity's island, where the system gives its own haptic and the
    /// island's Back is always there, so there's no haptic and no pill.
    func mixIn(fromActivity: Bool = false) {
        lastMove = .forward
        guard let previous = night?.nowID, night?.mixIn(at: Date(), in: setlist) != nil else { return }
        if !fromActivity {
            BoothHaptics.success()
            showBackPill(previous)
        }
        if let request = night?.request, request.path == nil { findRoute(to: request.songID, keepingUpNext: true) }
    }

    /// Mixed In or Back pressed on the Live Activity (the expanded island), for the night `nightID`: the
    /// same change as Booth's own buttons, when it applies to the night as it stands (`BoothRemote`).
    /// Returns whether the night changed.
    @discardableResult
    func perform(_ action: BoothRemote.Action, nightID: String) -> Bool {
        guard BoothRemote.check(action, nightID: nightID, night: night) == .applies else { return false }
        switch action {
        case .mixIn: mixIn(fromActivity: true)
        case .back: back()
        }
        return true
    }

    /// Back: the last Mixed In taken back.
    func back() {
        lastMove = .back
        guard night?.back() != nil else { return }
        cancelRoute()
        dismissBackPill()
    }

    /// The night's list: back again and again until the song at `index` is Now.
    func back(to index: Int) {
        lastMove = .back
        guard night?.back(to: index) == true else { return }
        cancelRoute()
        dismissBackPill()
    }

    // MARK: - Request

    /// Request: route from Now to the song (or, with nothing on yet, the song is the night's first).
    func request(_ songID: String) {
        guard let night else { return }
        if night.played.isEmpty {
            begin(with: songID)
            return
        }
        guard self.night?.requestSong(songID) == true else { return }
        findRoute(to: songID, keepingUpNext: false)
    }

    /// ✕ on the route strip.
    func dropRequest() {
        cancelRoute()
        night?.dropRequest()
    }

    private func findRoute(to songID: String, keepingUpNext: Bool) {
        guard let nowID = night?.nowID else { return }
        cancelRoute()
        isFindingRoute = true
        let songs = library.songs, transitions = library.transitions, played = night?.playedIDs ?? []
        routeTask = Task { [weak self] in
            let route = await Self.route(from: nowID, to: songID, songs: songs, transitions: transitions, played: played)
            guard !Task.isCancelled, let self else { return }
            self.isFindingRoute = false
            let upNext = self.night?.upNext
            self.night?.setRoute(route?.songIDs, to: songID, keepingUpNext: keepingUpNext)
            if self.night?.upNext != upNext { self.lastMove = .forward }
        }
    }

    private func cancelRoute() {
        routeTask?.cancel()
        routeTask = nil
        isFindingRoute = false
    }

    /// RouteFinder over the whole library takes a moment in a debug build, so it runs off the main actor.
    @concurrent
    private nonisolated static func route(
        from nowID: String, to songID: String, songs: [Song], transitions: [Transition], played: Set<String>
    ) async -> Route? {
        BoothRoute.route(from: nowID, to: songID, songs: songs, transitions: transitions, played: played)
    }

    // MARK: - Back's pill

    private func showBackPill(_ songID: String) {
        let pill = BackPill(songID: songID)
        backPill = pill
        pillTask?.cancel()
        var seconds = 5.0
        #if DEBUG
        // `-StarhopBoothPillSeconds`: longer, so a shot launched straight into a night can catch the pill.
        seconds = DebugFlags.double("StarhopBoothPillSeconds") ?? seconds
        #endif
        pillTask = Task { [weak self, seconds] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.backPill == pill else { return }
            self.backPill = nil
        }
    }

    private func dismissBackPill() {
        pillTask?.cancel()
        backPill = nil
    }

    // MARK: - End

    /// The pairs played tonight that aren't saved transitions, for Save New Transitions.
    var untriedPairs: [(from: String, to: String)] {
        night.map { followed($0).untriedPairs(in: library.graph) } ?? []
    }

    /// Save as a Set: tonight's songs in the order played, named for the date ("Nov 17 night"). Returns the
    /// set's ID.
    @discardableResult
    func saveAsSet(using actions: LibraryActions, at date: Date = Date()) -> String? {
        guard let night else { return nil }
        return saveAsSet(night, using: actions, at: date)
    }

    /// Save as a Set for a night in Recent Nights, named for the day it ended. A song that has gone from the
    /// library since is left out.
    @discardableResult
    func saveAsSet(_ ended: BoothStore.Ended, using actions: LibraryActions) -> String? {
        saveAsSet(ended.night, using: actions, at: ended.endedAt)
    }

    private func saveAsSet(_ night: BoothNight, using actions: LibraryActions, at date: Date) -> String? {
        let songs = followed(night).played.map(\.songID)
        guard !songs.isEmpty, let setlist = actions.newSet(kind: .set, songIDs: songs) else { return nil }
        let day = date.formatted(.dateTime.month(.abbreviated).day())
        actions.renameSet(setlist.id, to: String(localized: .boothSetName(day)))
        return setlist.id
    }

    /// Resume, from Recent Nights: that night is the open one again, as it stood when it ended (Up Next and
    /// the request too), with its times moved so Now was mixed in just now. A night open with something mixed
    /// in goes to Recent Nights first, so nothing is lost.
    func resume(_ ended: BoothStore.Ended) {
        let now = Date()
        if let night, night.hasMixedIn { archive(night, at: now) }
        keeper.remove(nightID: ended.id)
        recentNights = keeper.recent()
        cancelRoute()
        backPill = nil
        lastMove = .forward
        // Followed first: what the night held when it ended may have been re-keyed since.
        night = followed(ended.night).resumed(at: now)
        reconcile()
        // A request that was still being routed when the night ended is routed again from Now.
        if let request = night?.request, request.path == nil { findRoute(to: request.songID, keepingUpNext: true) }
    }

    /// Save New Transitions: each pair picked goes in as a transition, played, in one undo step.
    func saveTransitions(_ pairs: [(from: String, to: String)], using actions: LibraryActions) {
        guard !pairs.isEmpty else { return }
        actions.undoManager?.beginUndoGrouping()
        for pair in pairs {
            if let transition = actions.addTransition(from: pair.from, to: pair.to) {
                actions.setStatus(.played, for: transition.id)
            }
        }
        actions.undoManager?.endUndoGrouping()
    }

    /// End Night: the night goes to Booth's history for seven days (so nothing is lost when it wasn't
    /// saved), unless nothing was mixed in, and Booth closes.
    func endNight() {
        if let night, night.hasMixedIn {
            archive(night, at: Date())
            // A night that went somewhere is a moment to ask for a rating after (ReviewPrompt): the songs
            // mixed in after the first are its transitions. Not a night on the sample sky: it wasn't theirs.
            if !library.isSample { ReviewPrompt.shared.nightEnded(transitionsPlayed: night.played.count - 1) }
        }
        cancelRoute()
        dismissBackPill()
        lastMove = .forward
        night = nil
    }

    #if DEBUG
    /// The debug harness: a night already some way in (`-StarhopBoothMixed`).
    func debugReplace(_ night: BoothNight) {
        replaceNight(with: night)
    }

    /// `-StarhopBoothHistory <n>`: past nights put straight into Booth's history, as End Night would have,
    /// so Recent Nights and the end sheet's list have something in them.
    func debugSeedHistory(_ nights: [BoothStore.Ended]) {
        for ended in nights.sorted(by: { $0.endedAt < $1.endedAt }) {
            keeper.archive(ended.night, endedAt: ended.endedAt)
        }
        recentNights = keeper.recent()
    }
    #endif
}

/// One of Mix check's predictions for Could Work. Mix check fills these in once it lands: the band ("Should
/// work", "Needs a trick", "Hard") and its one line of reasons.
struct BoothPrediction: Identifiable, Hashable, Sendable {
    let songID: String
    /// The band's word, shown as a capsule.
    let band: String
    /// The band's colour: `bandGood`, `bandTrick` or `bandHard`.
    let bandColor: BandColor
    /// Mix check's line, verbatim ("126 to 128 BPM (+1.6%), 8A to 9A, energy up one").
    let reason: String

    var id: String { songID }

    enum BandColor: Hashable, Sendable {
        case good
        case trick
        case hard
    }
}

/// One Booth's nights: in the app's defaults (`BoothStore`), or with none, only in memory (the sample sky's
/// Booth, whose nights go with it).
@MainActor
final class BoothKeeper {
    private let defaults: UserDefaults?
    private var open: BoothNight?
    private var ended: [BoothStore.Ended] = []

    init(defaults: UserDefaults?) {
        self.defaults = defaults
    }

    func loadOpen() -> BoothNight? {
        defaults.map { BoothStore.loadOpen($0) } ?? open
    }

    func saveOpen(_ night: BoothNight?) {
        if let defaults { BoothStore.saveOpen(night, defaults) } else { open = night }
    }

    func recent() -> [BoothStore.Ended] {
        defaults.map { BoothStore.recent($0) } ?? ended.filter { $0.night.hasMixedIn }.sorted { $0.endedAt > $1.endedAt }
    }

    func archive(_ night: BoothNight, endedAt: Date) {
        if let defaults {
            BoothStore.archive(night, endedAt: endedAt, defaults)
        } else {
            ended.removeAll { $0.night.id == night.id }
            ended.append(BoothStore.Ended(night: night, endedAt: endedAt))
        }
    }

    func remove(nightID: String) {
        if let defaults { BoothStore.remove(nightID: nightID, defaults) } else { ended.removeAll { $0.night.id == nightID } }
    }

    func pruneHistory(now: Date) {
        if let defaults { BoothStore.pruneHistory(now: now, defaults) }
    }
}

/// Where the open night and the ended ones are kept: small JSON in UserDefaults. The open night is read at
/// launch (Resume); ended nights stay seven days (docs/design/booth.md, Back and End).
enum BoothStore {
    static let openKey = "booth.night" + scratchSuffix
    static let historyKey = "booth.history" + scratchSuffix

    /// The Mac's Debug build shares its container, and so its defaults, with the TestFlight app: a run on
    /// the scratch library (`-StarhopScratch`) keeps its night apart too, so `-StarhopReset` never ends a
    /// night Nick has open.
    private static var scratchSuffix: String {
        #if DEBUG
        DebugFlags.isScratch ? ".scratch" : ""
        #else
        ""
        #endif
    }
    static let keepDays = 7.0

    struct Ended: Codable, Identifiable, Hashable {
        let night: BoothNight
        let endedAt: Date

        var id: String { night.id }
    }

    static func loadOpen(_ defaults: UserDefaults = .standard) -> BoothNight? {
        defaults.data(forKey: openKey).flatMap { try? JSONDecoder().decode(BoothNight.self, from: $0) }
    }

    static func saveOpen(_ night: BoothNight?, _ defaults: UserDefaults = .standard) {
        if let night, let data = try? JSONEncoder().encode(night) {
            defaults.set(data, forKey: openKey)
        } else {
            defaults.removeObject(forKey: openKey)
        }
    }

    static func history(_ defaults: UserDefaults = .standard) -> [Ended] {
        defaults.data(forKey: historyKey).flatMap { try? JSONDecoder().decode([Ended].self, from: $0) } ?? []
    }

    #if DEBUG
    /// Forgets the open night and every ended one (`-StarhopReset`, so a test starts from none).
    static func clear(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: openKey)
        defaults.removeObject(forKey: historyKey)
    }
    #endif

    /// The ended nights still kept, newest first: what Booth's Recent Nights lists. A night with nothing mixed
    /// in isn't listed, however it got into the history (the first build kept them).
    static func recent(_ defaults: UserDefaults = .standard) -> [Ended] {
        history(defaults).filter { $0.night.hasMixedIn }.sorted { $0.endedAt > $1.endedAt }
    }

    /// Takes a night out of the history (Resume opens it again).
    static func remove(nightID: String, _ defaults: UserDefaults = .standard) {
        let kept = history(defaults).filter { $0.night.id != nightID }
        if kept.isEmpty {
            defaults.removeObject(forKey: historyKey)
        } else if let data = try? JSONEncoder().encode(kept) {
            defaults.set(data, forKey: historyKey)
        }
    }

    static func archive(_ night: BoothNight, endedAt: Date, _ defaults: UserDefaults = .standard) {
        var ended = history(defaults).filter { $0.night.id != night.id }
        ended.append(Ended(night: night, endedAt: endedAt))
        write(ended, now: endedAt, defaults)
    }

    static func pruneHistory(now: Date, _ defaults: UserDefaults = .standard) {
        write(history(defaults), now: now, defaults)
    }

    private static func write(_ ended: [Ended], now: Date, _ defaults: UserDefaults) {
        let kept = ended.filter { now.timeIntervalSince($0.endedAt) < keepDays * 86_400 }
        if kept.isEmpty {
            defaults.removeObject(forKey: historyKey)
        } else if let data = try? JSONEncoder().encode(kept) {
            defaults.set(data, forKey: historyKey)
        }
    }
}
