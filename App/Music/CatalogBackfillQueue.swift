import Foundation
import GRDB
import Network
import Observation
import os
import StarhopCore
import StarhopStore

/// Finds what Apple Music knows about songs that came in without it, in the background
/// (`CatalogBackfill`): a preview (so the analysis can read BPM, key and energy), artwork, the Apple Music
/// link, ISRC, genres and release date. Built for the Mac's playlist import, which gave 240 songs none of
/// these (2026-11-18), and for every library that already has such songs: no re-import needed.
///
/// - **Which songs.** It watches the database for live songs `CatalogBackfill.plan(for:)` has a lookup
///   for (`SongRepository.wantingCatalogDetails`), so a launch, an import and sync all start it.
/// - **How.** A few seconds after the library opens, and a moment after an import settles, in chunks of
///   40: songs with a catalog ID in one batched lookup, the rest by title and artist through the import's
///   matcher, two at a time. Apple Music's requests go through `AppleMusic`, whose iTunes fallback keeps to
///   the public API's rate.
/// - **What it writes.** `SongRepository.applyCatalogMatch`: gaps only, never what the user set. A
///   placeholder found in the catalog moves to its `am:` ID, its transitions and set slots with it.
///   Then `PreviewAnalysisQueue` sees the new preview by itself.
/// - **Not found.** A CSV or music-file song the import never asked about (`CatalogBackfill.isUnmatchedImport`)
///   is looked up with one request, no look through the artist's songs, and when the catalog has no sure
///   match it's marked asked (`SongRepository.markCatalogNotFound`: `.check`, like an import's own unmatched
///   rows), so no later launch asks again. Any other song's "not found" is remembered until the app quits.
/// - **Failures.** Each song is asked once per launch, found or not. A song whose ask *failed* (no
///   connection, a busy service) is asked again when the app comes to the front, when the network path comes
///   back, and a minute after the run, up to five times in a row, so a lookup that fails for good never loops
///   (`BackfillAttempts`). What's left after that is asked again next launch: the work is in the database, so
///   it picks up where it stopped.
///
/// One per app, shared by every window, like the analysis queue. In Debug builds `-StarhopFakeBackfill <n>`
/// pretends the first n songs need finding and answers each slowly with nothing, so the Library's progress
/// line can be seen and tested without Apple Music.
@Observable @MainActor
final class CatalogBackfillQueue {
    /// Songs waiting their turn, in order.
    private(set) var waiting: [String] = []
    /// Songs being looked up now.
    private(set) var inFlight: Set<String> = []
    /// Songs finished since the queue last had nothing to do, found or not: the progress so far.
    private(set) var runDone = 0
    /// Songs found and written since launch.
    private(set) var foundCount = 0
    /// Whether it has looked at the library yet (a few seconds after launch): until then a song with no
    /// preview isn't known to be beyond finding, so the sky doesn't call it keyless for good (`KeyFinding`).
    private(set) var hasLooked = false
    /// Songs that moved to their `am:` ID since launch, old ID to new, so a page open on the old one can
    /// follow it.
    private(set) var moved: [String: String] = [:]

    /// The last run asked Apple Music about songs and every ask failed: most likely no connection. The sky
    /// says "Waiting for a connection" then, not that the songs have no key (usability-1 desk read).
    private(set) var lastRunAllFailed = false
    private var runFailed = 0
    private var runAnswered = 0

    /// This run has asked about at least two songs and every ask failed: most likely no connection, so the
    /// progress says "waiting for a connection" rather than sitting at one count (usability-2, 9). One answer,
    /// found or not, and it's back to finding.
    var looksOffline: Bool {
        runFailed >= 2 && runAnswered == 0
    }

    var isBusy: Bool {
        !waiting.isEmpty || !inFlight.isEmpty
    }

    /// Songs still to look up in this run.
    var remaining: Int {
        waiting.count + inFlight.count
    }

    /// True while `id` is waiting or being looked up.
    func isPending(_ id: String) -> Bool {
        inFlight.contains(id) || waiting.contains(id)
    }

    /// How long after the library opens the first lookup starts (after the analysis queue's 3).
    static let launchDelay: Duration = .seconds(4)
    /// How long a new run waits after the songs change, so an import's writes settle first.
    static let settleDelay: Duration = .seconds(2)
    static let chunkSize = 40

    @ObservationIgnored private let library: LibraryModel
    @ObservationIgnored private let source: any CatalogBackfillSource
    @ObservationIgnored private let fakeCount: Int?
    @ObservationIgnored private var watcher: Task<Void, Never>?
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var songsByID: [String: Song] = [:]
    /// Every song asked this launch, so nothing is asked twice, and the ones whose ask failed, which are
    /// asked again when the app comes to the front, the network path changes, or a minute passes
    /// (`BackfillAttempts`).
    @ObservationIgnored private var attempts = BackfillAttempts()
    /// What the library last said needed finding, to ask again from when a retry frees songs.
    @ObservationIgnored private var lastWanted: [Song] = []
    @ObservationIgnored private var activeDatabase: StarhopDatabase?
    @ObservationIgnored private var retryTimer: Task<Void, Never>?
    @ObservationIgnored private var pathMonitor: NWPathMonitor?
    @ObservationIgnored private var lastPathStatus: NWPath.Status?

    /// How long after a run that couldn't ask about some songs the next try waits, as the analysis queue's
    /// offline retry does.
    static let retryDelay: Duration = .seconds(60)

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "backfill")

    init(library: LibraryModel, music: AppleMusic) {
        self.library = library
        #if DEBUG
        if let count = DebugFlags.string("StarhopFakeBackfill").flatMap(Int.init), count > 0 {
            fakeCount = count
            source = SlowEmptyCatalog()
            return
        }
        #endif
        fakeCount = nil
        source = AppleMusic.BackfillSource(music: music)
    }

    /// Starts watching once the library is open, after `launchDelay`. Later calls do nothing.
    func start() {
        // Never the sample sky's library (App/Sample/SampleSky.swift): only the person's is ever given here.
        guard watcher == nil, !library.isSample else { return }
        watcher = Task(priority: .utility) { [weak self] in
            await self?.watch()
        }
    }

    /// Cancels the watch and every lookup in flight. `start()` begins again.
    func stop() {
        watcher?.cancel()
        watcher = nil
        worker?.cancel()
        worker = nil
        retryTimer?.cancel()
        retryTimer = nil
        stopWatchingNetwork()
        inFlight = []
        waiting = []
    }

    // MARK: - Trying again

    /// The app came to the front: songs whose lookup failed (no connection, a busy service) get another go,
    /// and the one-minute timer's rounds start over.
    func appBecameActive() {
        conditionsChanged()
    }

    private func conditionsChanged() {
        guard attempts.conditionsChanged() else { return }
        askAgain()
    }

    private func askAgain() {
        guard let database = activeDatabase else { return }
        update(lastWanted, database: database)
    }

    /// After a run that couldn't ask about some songs: a timer of a minute (a few rounds at most, so a lookup
    /// that fails for good never loops), and, until they're answered, a look at the network path, since a
    /// connection coming back is the likeliest reason a retry will work.
    private func armRetries() {
        guard watcher != nil, !attempts.unanswered.isEmpty else {
            stopWatchingNetwork()
            return
        }
        watchNetwork()
        guard attempts.wantsTimer, retryTimer == nil else { return }
        retryTimer = Task(priority: .utility) { [weak self] in
            try? await Task.sleep(for: Self.retryDelay)
            guard !Task.isCancelled, let self else { return }
            self.retryTimer = nil
            if self.attempts.timerFired() { self.askAgain() }
        }
    }

    private func watchNetwork() {
        guard pathMonitor == nil else { return }
        let monitor = NWPathMonitor()
        lastPathStatus = nil
        monitor.pathUpdateHandler = { [weak self] path in
            let status = path.status
            Task { @MainActor in self?.networkPathChanged(to: status) }
        }
        monitor.start(queue: DispatchQueue(label: "com.christoforakis.starhop.backfill.path", qos: .utility))
        pathMonitor = monitor
    }

    private func stopWatchingNetwork() {
        pathMonitor?.cancel()
        pathMonitor = nil
        lastPathStatus = nil
    }

    /// The monitor's first report is the state it found, not a change: a path coming back is what counts.
    private func networkPathChanged(to status: NWPath.Status) {
        defer { lastPathStatus = status }
        guard pathMonitor != nil, let before = lastPathStatus, status == .satisfied, before != .satisfied else { return }
        conditionsChanged()
    }

    // MARK: - Watching

    private func watch() async {
        await library.open()
        guard let database = library.database else { return }
        try? await Task.sleep(for: Self.launchDelay)
        guard !Task.isCancelled else { return }

        if let fakeCount {
            update(Self.pretendingBare(library.songs.sorted { $0.addedAt < $1.addedAt }.prefix(fakeCount)), database: database)
            return
        }
        let values = ValueObservation
            .tracking { db in try SongRepository.wantingCatalogDetails(db) }
            .removeDuplicates()
            .values(in: database.reader, bufferingPolicy: .bufferingNewest(1))
        do {
            for try await songs in values {
                update(songs, database: database)
            }
        } catch {
            Self.log.error("Stopped watching the library: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func update(_ songs: [Song], database: StarhopDatabase) {
        if !hasLooked { hasLooked = true }
        lastWanted = songs
        activeDatabase = database
        for song in songs { songsByID[song.id] = song }
        // A song that no longer wants anything (filled in, or deleted) isn't waited for.
        attempts.keepUnanswered(among: Set(songs.map(\.id)))
        let queue = songs.map(\.id).filter { !attempts.wasAsked($0) && !inFlight.contains($0) }
        // A new run counts from nothing.
        if !isBusy, !queue.isEmpty {
            runDone = 0
            runFailed = 0
            runAnswered = 0
            let count = queue.count
            Self.log.info("Looking up \(count) songs in Apple Music")
        }
        waiting = queue
        pump(database)
    }

    private func pump(_ database: StarhopDatabase) {
        guard worker == nil, !waiting.isEmpty else { return }
        let isNewRun = inFlight.isEmpty && runDone == 0
        let chunk = Array(waiting.prefix(Self.chunkSize))
        waiting.removeFirst(chunk.count)
        inFlight.formUnion(chunk)
        attempts.asking(chunk)
        let songs = chunk.compactMap { songsByID[$0] }
        let source = source
        // The queue lives as long as the app, so the chunk holds it strongly until it's done.
        worker = Task(priority: .utility) {
            if isNewRun { try? await Task.sleep(for: Self.settleDelay) }
            await CatalogBackfill.lookUp(songs, in: source, concurrency: 2) { id, result in
                await self.record(id, result, database: database)
            }
            self.chunkFinished(chunk, database: database)
        }
    }

    private func record(_ id: String, _ result: CatalogBackfill.Result, database: StarhopDatabase) async {
        switch result {
        case let .found(candidate):
            runAnswered += 1
            do {
                let outcome = try await Self.write(candidate, to: id, database: database, fake: fakeCount != nil)
                if outcome != nil, outcome != .unchanged { foundCount += 1 }
                if case let .rekeyed(newID) = outcome { moved[id] = newID }
            } catch {
                Self.log.error("Couldn't write what Apple Music had for a song: \(error.localizedDescription, privacy: .public)")
            }
        case .notFound:
            runAnswered += 1
            attempts.answered(id)
            // A CSV or file song the import never asked about is marked asked, so the next launch leaves it be.
            // (Any other song's "not found" is only remembered until the app quits, as it always was.)
            do {
                try await Self.markNotFound(id, database: database, fake: fakeCount != nil)
            } catch {
                Self.log.error("Couldn't mark a song Apple Music has no match for: \(error.localizedDescription, privacy: .public)")
            }
            Self.log.debug("No sure match in Apple Music for \(id, privacy: .private)")
        case .failed:
            runFailed += 1
            attempts.couldNotAsk(id)
            Self.log.notice("Apple Music couldn't be asked about \(id, privacy: .private); it's tried again when the app is in front, the network changes, or in a minute")
        }
        if case .found = result { attempts.answered(id) }
        if inFlight.remove(id) != nil { runDone += 1 }
    }

    /// The chunk is done: anything it didn't report (no plan any more, or cancelled) counts too.
    private func chunkFinished(_ chunk: [String], database: StarhopDatabase) {
        worker = nil
        for id in chunk where inFlight.remove(id) != nil { runDone += 1 }
        if !isBusy {
            lastRunAllFailed = runFailed > 0 && runAnswered == 0
            let found = foundCount
            Self.log.info("Apple Music lookups done: \(found) found since launch")
            attempts.runEnded()
            armRetries()
        }
        pump(database)
    }

    @concurrent
    private nonisolated static func write(
        _ candidate: CatalogCandidate, to id: String, database: StarhopDatabase, fake: Bool
    ) async throws -> CatalogMatchOutcome? {
        guard !fake else { return nil }
        return try database.songs.applyCatalogMatch(candidate, toSong: id)
    }

    @concurrent
    private nonisolated static func markNotFound(_ id: String, database: StarhopDatabase, fake: Bool) async throws {
        guard !fake else { return }
        try database.songs.markCatalogNotFound(id)
    }

    /// For `-StarhopFakeBackfill`: the songs as if the playlist import had just left them bare, so each is
    /// looked up by name. Never written.
    private static func pretendingBare(_ songs: some Sequence<Song>) -> [Song] {
        songs.map { song in
            var bare = song
            bare.appleMusicId = nil
            bare.previewURL = nil
            bare.origin = SongOrigin(kind: .applePlaylist)
            return bare
        }
    }
}

#if DEBUG
/// `-StarhopFakeBackfill`: a catalog that takes two seconds over each song and never finds it.
private struct SlowEmptyCatalog: CatalogBackfillSource {
    func lookUp(ids: [String]) async -> CatalogLookup {
        try? await Task.sleep(for: .seconds(2))
        return CatalogLookup()
    }

    func resolve(_ reference: ParsedNotes.Reference, isrc: String?, artistFallback: Bool) async -> CatalogResolution {
        try? await Task.sleep(for: .seconds(2))
        return CatalogResolution(reference: reference)
    }
}
#endif
