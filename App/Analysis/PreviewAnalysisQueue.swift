import Foundation
import GRDB
import Observation
import os
import StarhopAnalysis
import StarhopCore
import StarhopStore

/// Fills in BPM, key and energy from each song's 30-second Apple preview, in the background: the last
/// source on the ladder (`previewEstimate`, tier 4, docs/spec/bpm-key.md).
///
/// - **Which songs.** It watches the database for live songs with a preview whose BPM, key or energy is
///   missing, or is an estimate from before that measure's current analyzer version
///   (`SongRepository.wantingPreviewAnalysis`, `Analyzer.versions`), so a launch, any import, a song added
///   by hand and sync all start it with no call from the screen that did it. Version 2 changed only
///   energy, so a web bundle's songs get a new energy and keep the web's BPM and key.
/// - **How.** One or two at a time, at utility priority, starting a few seconds after the library opens so
///   it never competes with the first screen. Each preview is fetched into memory over an ephemeral
///   session with no cache, decoded in memory (`PreviewDecoder`), analyzed (`Analyzer`) and dropped:
///   no audio ever touches the disk (docs/spec/legal.md).
/// - **What it writes.** `SongRepository.applyEstimates`, which keeps the ladder: it never replaces a value
///   from djay, tags, the web or the user, never touches an override, and replaces only estimates that
///   are out of date.
/// - **The switch.** Nothing runs while the synced setting `allowsPreviewEstimates` is off.
/// - **The device.** Nothing new starts in Low Power Mode, or while the device runs hot (`thermalState`
///   serious or worse), as the whole-file reading holds off (`FullTrackConditions` tells both). A preview is a
///   fetch and about a second of decoding, so the ones in flight finish; the Library and the sky say why the
///   count stopped.
/// - **Failures.** A song whose preview won't load or decode is tried once per launch (and again if its
///   preview URL changes). A preview URL Apple has rotated is looked up again by catalog ID, in memory.
///   With no connection, the song waits and the queue tries again a minute later.
///
/// One per app, shared by every window. `start()` is idempotent; `stop()` cancels everything in flight.
/// In Debug builds `-StarhopReanalyze YES` analyzes every song with a preview once, whatever it has, and
/// lets a current estimate that now reads differently be replaced (the ladder still holds).
@Observable @MainActor
final class PreviewAnalysisQueue {
    /// Songs waiting their turn, in order.
    private(set) var waiting: [String] = []
    /// Songs being fetched and analyzed now.
    private(set) var inFlight: Set<String> = []
    /// Songs analyzed and written since launch.
    private(set) var analyzedCount = 0
    /// Whether it has looked at the library yet (a few seconds after launch): until then no song is known to
    /// be waiting, so none can be called stuck without a key (`KeyFinding`).
    private(set) var hasLooked = false
    /// Songs finished since the queue last had nothing to do, whatever came of them: the progress so far,
    /// for the Library's "reading BPM and key, 37 of 240".
    private(set) var runDone = 0

    /// Songs finished this run that had no key or BPM before: the progress people see. Re-reads of songs
    /// that already have both (a newer energy, say) run silently (usability-1 gate, should-fix 1).
    private(set) var missingDone = 0
    /// The last song came back offline: the count isn't moving because there's no connection.
    private(set) var isWaitingForConnection = false

    /// Why nothing new starts.
    enum Pause: Sendable, Hashable {
        case lowPower
        case hot
    }

    /// Set while Low Power Mode is on, or the device is hot: no song starts, those in flight finish.
    private(set) var pause: Pause?

    /// Songs waiting or in flight that have no key or no BPM yet.
    var missingRemaining: Int {
        (waiting + Array(inFlight)).count { Self.isMissing(songsByID[$0]) }
    }

    /// No effective key or no effective BPM: what the Library's "reading BPM and key" is about.
    static func isMissing(_ song: Song?) -> Bool {
        guard let song else { return false }
        return song.effectiveKey == nil || song.effectiveBPM == nil
    }

    /// Songs still to analyze in this run.
    var remaining: Int {
        waiting.count + inFlight.count
    }

    var isBusy: Bool {
        !waiting.isEmpty || !inFlight.isEmpty
    }

    /// True while `id` is waiting or being analyzed, for a quiet "estimating" state on a song.
    func isPending(_ id: String) -> Bool {
        inFlight.contains(id) || waiting.contains(id)
    }

    static let maxConcurrent = 2
    /// How long after the library opens the first song starts.
    static let launchDelay: Duration = .seconds(3)
    /// How long to wait before trying again after the connection dropped.
    static let offlineRetryDelay: Duration = .seconds(60)

    @ObservationIgnored private let library: LibraryModel
    @ObservationIgnored private let reanalyzesAll: Bool
    @ObservationIgnored private let session: URLSession
    @ObservationIgnored private var watcher: Task<Void, Never>?
    @ObservationIgnored private var workers: [String: Task<Void, Never>] = [:]
    /// "id|preview URL" for every song tried this launch, so a failure isn't retried in a loop.
    @ObservationIgnored private var tried: Set<String> = []
    /// Songs `-StarhopReanalyze` still has to redo, whether or not they want it, oldest first.
    @ObservationIgnored private var forced: [String] = []
    @ObservationIgnored private var allowed = true
    @ObservationIgnored private var tempoRange = SyncedSettings.defaultTempoFoldRange
    /// The tempo range the stored analyzer tempos were last moved into: nil until the first look.
    @ObservationIgnored private var refoldedRange: Range<Double>?
    @ObservationIgnored private var songsByID: [String: Song] = [:]
    @ObservationIgnored private var lastWanted: Wanted?
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var activeDatabase: StarhopDatabase?

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "analysis")

    init(library: LibraryModel, reanalyzesAll: Bool? = nil) {
        self.library = library
        #if DEBUG
        self.reanalyzesAll = reanalyzesAll ?? DebugFlags.bool("StarhopReanalyze")
        #else
        self.reanalyzesAll = reanalyzesAll ?? false
        #endif
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 30
        configuration.httpMaximumConnectionsPerHost = Self.maxConcurrent
        session = URLSession(configuration: configuration)
    }

    /// Starts watching once the library is open, after `launchDelay`. Later calls do nothing.
    func start() {
        // Never the sample sky's library (App/Sample/SampleSky.swift): only the person's is ever given here.
        guard watcher == nil, !library.isSample else { return }
        watcher = Task(priority: .utility) { [weak self] in
            await self?.watch()
        }
    }

    /// Cancels the watch and every analysis in flight. `start()` begins again.
    func stop() {
        watcher?.cancel()
        watcher = nil
        retry?.cancel()
        retry = nil
        for worker in workers.values { worker.cancel() }
        workers = [:]
        inFlight = []
        waiting = []
    }

    /// What the device is doing: Low Power Mode wins over heat as the reason given. Songs start again as soon
    /// as both have passed.
    func setConditions(isLowPower: Bool, isHot: Bool) {
        var isLowPower = isLowPower, isHot = isHot
        #if DEBUG
        // `-StarhopPreviewPaused lowPower|hot`: hold as Low Power Mode or heat would, so the paused lines
        // can be shot (as `-StarhopFilesPaused` does for the whole-file queue).
        switch DebugFlags.string("StarhopPreviewPaused")?.lowercased() {
        case "lowpower": isLowPower = true
        case "hot": isHot = true
        default: break
        }
        #endif
        let next: Pause? = isLowPower ? .lowPower : isHot ? .hot : nil
        guard next != pause else { return }
        pause = next
        if next == nil, let database = activeDatabase { pump(database) }
    }

    // MARK: - Watching

    private struct Wanted: Equatable, Sendable {
        var songs: [Song]
        var allowed: Bool
        var tempoRange: Range<Double>
    }

    private func watch() async {
        await library.open()
        guard let database = library.database else { return }
        try? await Task.sleep(for: Self.launchDelay)
        guard !Task.isCancelled else { return }

        // Version 4 stores no preview tempo under the confidence floor. Older weak ones go in place, from the
        // confidence each kept, rather than by fetching every preview again.
        if let cleared = try? await Self.clearWeakPreviewTempos(database), !cleared.isEmpty {
            Self.log.info("Cleared \(cleared.count) preview tempos under the confidence floor")
        }
        if reanalyzesAll {
            let everything = (try? await Self.songsWithPreviews(database)) ?? []
            forced = everything
            Self.log.info("Re-analyzing \(everything.count) songs with a preview")
        }
        let versions = Analyzer.versions
        let values = ValueObservation
            .tracking { db in
                let settings = try SettingsRepository.settings(db)
                return Wanted(
                    songs: try SongRepository.wantingPreviewAnalysis(db, versions: versions),
                    allowed: settings.allowsPreviewEstimates,
                    tempoRange: settings.tempoFoldRange
                )
            }
            .removeDuplicates()
            // Only the newest: the analyzer's own writes fire this at every song, and each snapshot holds every
            // song still wanting a reading; an unbounded buffer queued one per write for this to apply in turn.
            .values(in: database.reader, bufferingPolicy: .bufferingNewest(1))
        do {
            for try await wanted in values {
                update(wanted, database: database)
            }
        } catch {
            Self.log.error("Stopped watching the library: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func update(_ wanted: Wanted, database: StarhopDatabase) {
        lastWanted = wanted
        activeDatabase = database
        if !hasLooked { hasLooked = true }
        allowed = wanted.allowed
        tempoRange = wanted.tempoRange
        // At the first look, and whenever the range changes: the analyzer's stored tempos that it couldn't have
        // read under the range move into it (a range that came by sync, a launch after a quit). Settings' own
        // change already did that in its transaction, and on a range that hasn't changed (the default, at
        // launch) nothing the analyzer reads moves, its doubled 156 to 190 included. The pass reads the range
        // inside its own write, so passes started for two quick changes can't land out of order. Even with
        // previews off, since whole-file tempos move too.
        if wanted.tempoRange != refoldedRange {
            refoldedRange = wanted.tempoRange
            Task(priority: .utility) {
                if let moved = try? await Self.refoldAnalyzerTempos(database), !moved.isEmpty {
                    Self.log.info("Moved \(moved.count) analyzer tempos into the tempo range")
                }
            }
        }
        guard allowed else {
            for worker in workers.values { worker.cancel() }
            workers = [:]
            inFlight = []
            waiting = []
            return
        }
        for song in wanted.songs { songsByID[song.id] = song }
        var queue = forced.filter { !inFlight.contains($0) }
        let forcedIDs = Set(forced)
        for song in wanted.songs where !inFlight.contains(song.id) && !forcedIDs.contains(song.id) {
            if !tried.contains(Self.attemptKey(song)) { queue.append(song.id) }
        }
        // A new run counts from nothing.
        if !isBusy, !queue.isEmpty { runDone = 0; missingDone = 0 }
        waiting = queue
        pump(database)
    }

    private func pump(_ database: StarhopDatabase) {
        while allowed, pause == nil, inFlight.count < Self.maxConcurrent, !waiting.isEmpty {
            let id = waiting.removeFirst()
            let force = forced.contains(id)
            forced.removeAll { $0 == id }
            if let song = songsByID[id] { tried.insert(Self.attemptKey(song)) }
            inFlight.insert(id)
            let session = session, range = tempoRange
            workers[id] = Task(priority: .utility) { [weak self] in
                let outcome = await Self.process(id, force: force, database: database, session: session, tempoRange: range)
                self?.finish(id, outcome, database: database)
            }
        }
    }

    private func finish(_ id: String, _ outcome: Outcome, database: StarhopDatabase) {
        workers[id] = nil
        inFlight.remove(id)
        if outcome != .offline, outcome != .cancelled {
            runDone += 1
            if Self.isMissing(songsByID[id]) { missingDone += 1 }
        }
        isWaitingForConnection = outcome == .offline
        switch outcome {
        case .written:
            analyzedCount += 1
        case let .failed(reason):
            Self.log.notice("No estimate for \(id, privacy: .public): \(reason, privacy: .public)")
        case .offline, .cancelled:
            // Not the song's fault: it can go again.
            tried = tried.filter { !$0.hasPrefix(id + "|") }
            if outcome == .offline { retryLater(database) }
            return
        case .unchanged, .skipped:
            break
        }
        pump(database)
    }

    /// With no connection, everything waits a minute, then the queue is rebuilt from the last watch.
    private func retryLater(_ database: StarhopDatabase) {
        guard retry == nil else { return }
        retry = Task(priority: .utility) { [weak self] in
            try? await Task.sleep(for: Self.offlineRetryDelay)
            guard !Task.isCancelled, let self else { return }
            self.retry = nil
            if let wanted = self.lastWanted { self.update(wanted, database: database) }
        }
    }

    private static func attemptKey(_ song: Song) -> String {
        "\(song.id)|\(song.previewURL ?? "")"
    }

    @concurrent
    private nonisolated static func clearWeakPreviewTempos(_ database: StarhopDatabase) async throws -> [String] {
        try database.songs.clearWeakPreviewTempos(below: Analyzer.minPreviewTempoConfidence)
    }

    @concurrent
    private nonisolated static func refoldAnalyzerTempos(_ database: StarhopDatabase) async throws -> [String] {
        try database.songs.refoldAnalyzerTempos()
    }

    @concurrent
    private nonisolated static func songsWithPreviews(_ database: StarhopDatabase) async throws -> [String] {
        try await database.reader.read { db in
            try SongRepository.songs(db, order: .recentlyAdded).reversed().filter { ($0.previewURL ?? "").isEmpty == false }.map(\.id)
        }
    }

    // MARK: - One song

    enum Outcome: Sendable, Equatable {
        /// New values went into the song.
        case written
        /// The analyzer agreed with what the song had, or the ladder kept every value.
        case unchanged
        /// Nothing to do any more: the song went, lost its preview, or got its values meanwhile.
        case skipped
        case cancelled
        /// No connection; the song goes again later.
        case offline
        case failed(String)
    }

    /// Fetches, decodes and analyzes the song's preview in memory, then writes what the ladder allows.
    @concurrent
    nonisolated static func process(
        _ id: String, force: Bool, database: StarhopDatabase, session: URLSession, tempoRange: Range<Double>
    ) async -> Outcome {
        do {
            guard let song = try database.songs.song(id: id),
                  force || song.wantsPreviewAnalysis(Analyzer.versions),
                  let text = song.previewURL, let url = URL(string: text), ["https", "http"].contains(url.scheme?.lowercased())
            else { return .skipped }

            let data = try await fetchPreview(url, song: song, session: session)
            try Task.checkCancellation()
            let audio = try PreviewDecoder.decode(data)
            try Task.checkCancellation()
            let result = Analyzer.analyze(channels: audio.channels, sampleRate: audio.sampleRate, tempoRange: tempoRange)
            let estimates = result.estimates(at: EpochMilliseconds.normalized(Date()))
            guard !estimates.isEmpty else { return .failed("the preview is silent") }
            try Task.checkCancellation()
            guard let after = try database.songs.applyEstimates(estimates, toSong: id, versions: Analyzer.versions, refresh: force)
            else { return .skipped }
            let changed = after.bpm != song.bpm || after.key != song.key || after.energy != song.energy
            return changed ? .written : .unchanged
        } catch is CancellationError {
            return .cancelled
        } catch let error as URLError where error.code == .cancelled {
            return .cancelled
        } catch let error as URLError where offlineCodes.contains(error.code) {
            return .offline
        } catch {
            return .failed(String(describing: error))
        }
    }

    nonisolated static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost,
        .dataNotAllowed, .internationalRoamingOff,
    ]

    struct FetchError: Error, CustomStringConvertible {
        var description: String
    }

    /// The preview's bytes, in memory. When Apple has rotated the URL (anything but 200), the song's
    /// current preview is looked up by catalog ID through the iTunes lookup API and fetched once more.
    nonisolated static func fetchPreview(_ url: URL, song: Song, session: URLSession) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 200, !data.isEmpty { return data }
        guard let catalogID = song.appleMusicId, !catalogID.isEmpty,
              let fresh = await lookUpPreviewURL(catalogID: catalogID, storefront: storefront(of: song), session: session),
              fresh != url
        else { throw FetchError(description: "the preview answered HTTP \(status)") }
        let (retry, retryResponse) = try await session.data(from: fresh)
        let retryStatus = (retryResponse as? HTTPURLResponse)?.statusCode ?? 0
        guard retryStatus == 200, !retry.isEmpty else {
            throw FetchError(description: "the preview answered HTTP \(status), and the looked-up one \(retryStatus)")
        }
        return retry
    }

    /// The two-letter storefront in the song's Apple Music link, else the US one.
    nonisolated static func storefront(of song: Song) -> String {
        guard let link = song.url, let match = link.firstMatch(of: /music\.apple\.com\/([a-z]{2})\//) else { return "us" }
        return String(match.1)
    }

    nonisolated static func lookUpPreviewURL(catalogID: String, storefront: String, session: URLSession) async -> URL? {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")
        components?.queryItems = [
            URLQueryItem(name: "id", value: catalogID),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "country", value: storefront),
        ]
        guard let url = components?.url else { return nil }
        struct Lookup: Decodable {
            struct Result: Decodable {
                let trackId: Int?
                let previewUrl: String?
            }
            let results: [Result]
        }
        guard let (data, _) = try? await session.data(from: url),
              let lookup = try? JSONDecoder().decode(Lookup.self, from: data) else { return nil }
        let match = lookup.results.first { $0.trackId.map(String.init) == catalogID } ?? lookup.results.first
        return match?.previewUrl.flatMap(URL.init(string:))
    }
}
