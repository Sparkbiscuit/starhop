import Foundation
import GRDB
import Observation
import os
import StarhopCore

/// Reads music files from start to end and writes their BPM, key and energy to their songs
/// (docs/plans/analyzer.md, 3.2 to 3.4). The app's face is `App/Analysis/FullTrackAnalysisQueue.swift`,
/// which passes `FullTrackAnalyzer` as `read`; tests pass a stub.
///
/// - **Which files.** The ones an import hands over (`enqueue`), each with its security scope held
///   (`ScopedFile`) until its reading is done; and at launch (`checkFiles`), the files this device knows
///   (`localFile`) whose song could take a new reading: never read (the app quit first), or read before a
///   floor of `Analyzer.fullTrackVersions` rose. Each file is read once per version; a failure goes again
///   only when the version rises or the person asks (`readAgain`, `locate`).
/// - **Bookmarks.** Made when an import's files are queued, while their scopes are held, and kept with
///   the file's row. At launch every bookmark of a song still in the library is resolved: a stale one is
///   refreshed, a missing file is marked not found and waits with no alert, and one still in iCloud is asked
///   to download and waits with no error.
/// - **How.** One at a time on iPhone and iPad, two on the Mac (`concurrency(onMac:)`), at utility
///   priority. Everything that touches the database, a bookmark or the file runs off the main actor; the
///   main actor only keeps the lists. The analyzer decodes on its own GCD thread, never Swift's shared pool,
///   where AVFoundation's reader once hung every thread at once.
/// - **When.** It stops taking new files in Low Power Mode or when the device runs hot (the file in flight
///   finishes), and on iPhone and iPad when the app goes to the background: then the file in flight is
///   cancelled and goes first again on return (`setConditions`).
/// - **What it writes.** `SongRepository.applyEstimates(_:toFile:landedOn:versions:refresh:at:)`: matched by
///   the file's fingerprint whatever ID the song has taken, keeping the ladder (a whole file replaces a
///   preview estimate and a bare tag, never the user's DJ software or an override) and any edit made
///   meanwhile. Then what came of it, in the file's row (`LocalFileRepository.record`).
/// - **What it shows.** Each song's file state (`fileState(for:)`), from the rows and the queue itself. A
///   re-read of a song that has its BPM and key is quiet: the Library's line counts only the rest
///   (`visibleDone`, `visibleRemaining`).
/// - **Failures.** Typed (`Failure`), one per file, kept for the run. A file that didn't open in time
///   (`timedOut`) goes once more at the end of the queue.
@MainActor @Observable
public final class FullTrackQueue {
    /// One file to read.
    public struct Job: Sendable {
        enum Source: Sendable {
            /// An import's or a picked file, its security scope held until the job is done.
            case held(ScopedFile)
            /// A bookmark resolved at launch; the scope starts when the file's turn comes.
            case resolved(URL)
        }

        let source: Source
        /// `SongID.fileFingerprint`, which finds the file's song whatever ID it has taken, and keys its row.
        public let fingerprint: String
        /// The song the file was put on, for when no song carries the fingerprint.
        public let songID: String?
        /// A re-read of a song that already has its BPM and key: the Library's line doesn't count it.
        public let isQuiet: Bool
        /// The person asked (Read Again, Locate File): the reading may replace a whole-file value of the same
        /// version.
        public let refresh: Bool
        /// An import's: its bookmark is made and kept when it's queued.
        let remembers: Bool

        /// An imported file, its scope held: its bookmark is made and kept when it's queued.
        public init(file: ScopedFile, fingerprint: String, songID: String?) {
            self.init(.held(file), fingerprint: fingerprint, songID: songID, isQuiet: false, refresh: false, remembers: true)
        }

        /// A file found by its bookmark: its scope starts when its turn comes.
        public init(url: URL, fingerprint: String, songID: String?, isQuiet: Bool = false, refresh: Bool = false) {
            self.init(.resolved(url), fingerprint: fingerprint, songID: songID, isQuiet: isQuiet, refresh: refresh, remembers: false)
        }

        init(_ source: Source, fingerprint: String, songID: String?, isQuiet: Bool, refresh: Bool, remembers: Bool) {
            self.source = source
            self.fingerprint = fingerprint
            self.songID = songID
            self.isQuiet = isQuiet
            self.refresh = refresh
            self.remembers = remembers
        }

        /// The held file, for an import's job.
        public var file: ScopedFile? {
            if case let .held(file) = source { file } else { nil }
        }

        public var url: URL {
            switch source {
            case let .held(file): file.url
            case let .resolved(url): url
            }
        }
    }

    /// Why a file wasn't read: the analyzer's own reasons (`FullTrackError`) less cancelling, which isn't a
    /// failure, plus a file still in iCloud and a reading that couldn't be saved.
    public enum Failure: Sendable, Hashable {
        case notFound
        case inCloud
        case noAudio
        case protected
        case damaged
        case tooLong
        case silent
        case timedOut
        case notSaved
    }

    /// What reading one file gave.
    public enum Reading: Sendable, Hashable {
        /// BPM, key and energy, as `fullTrackAnalysis` values.
        case read(AnalyzerEstimates)
        case failed(Failure)
        /// The task was cancelled; the file goes again.
        case cancelled
    }

    /// Reads one file at the tempo range given, off the main actor.
    public typealias Read = @Sendable (URL, Range<Double>) async -> Reading

    /// What happened to one file.
    public enum Outcome: Sendable, Hashable {
        /// New values went into its song.
        case written
        /// The ladder kept every value (the user's DJ software, an override), or the reading agreed.
        case unchanged
        /// Its song is gone.
        case noSong
        case failed(Failure)
        case cancelled
    }

    /// What the device is doing, from the app: Low Power Mode, heat (`thermalState` serious or worse), and
    /// on iPhone and iPad the app in the background.
    public struct Conditions: Sendable, Hashable {
        public var isLowPower: Bool
        public var isHot: Bool
        public var isInBackground: Bool

        public init(isLowPower: Bool = false, isHot: Bool = false, isInBackground: Bool = false) {
            self.isLowPower = isLowPower
            self.isHot = isHot
            self.isInBackground = isInBackground
        }
    }

    /// Why no new file starts.
    public enum Pause: Sendable, Hashable {
        case background
        case hot
        case lowPower
    }

    /// One at a time on iPhone and iPad, where a file's decoding peaks near 100 MB; two on the Mac.
    public nonisolated static func concurrency(onMac: Bool) -> Int {
        onMac ? 2 : 1
    }

    /// How many more times a file that didn't open in time goes again.
    public nonisolated static let retriesAfterTimeout = 1

    // MARK: - State

    /// Files waiting their turn, in order.
    public private(set) var waiting: [Job] = []
    /// Files being read now, by fingerprint.
    public private(set) var inFlight: [String: Job] = [:]
    /// Files finished since the queue last had nothing to do, whatever came of them.
    public private(set) var runDone = 0
    /// Of those, the ones that weren't quiet re-reads: the Library's "reading files, 3 of 12".
    public private(set) var visibleDone = 0
    /// Files whose reading changed a song, since launch.
    public private(set) var writtenCount = 0
    /// Files that couldn't be read this run, by fingerprint.
    public private(set) var failures: [String: Failure] = [:]
    public private(set) var conditions = Conditions()
    /// The most files read at once since launch (tests).
    public private(set) var mostInFlight = 0
    /// This device's files as their rows have them, by fingerprint: loaded at launch, then kept as the
    /// queue writes them (it's the only writer).
    public private(set) var files: [String: LocalFile] = [:]
    /// When `checkFiles` last finished.
    public private(set) var lastChecked: Date?

    /// Files still to read in this run.
    public var remaining: Int {
        waiting.count + inFlight.count
    }

    /// Done and still to do.
    public var runTotal: Int {
        runDone + remaining
    }

    /// Files still to read that aren't quiet re-reads.
    public var visibleRemaining: Int {
        remaining - quietPending
    }

    /// The "of 12".
    public var visibleTotal: Int {
        visibleDone + visibleRemaining
    }

    public var isBusy: Bool {
        remaining > 0
    }

    /// Why nothing new starts, or nil.
    public var pause: Pause? {
        if conditions.isInBackground { return .background }
        if conditions.isHot { return .hot }
        if conditions.isLowPower { return .lowPower }
        return nil
    }

    /// True while a file of the song's is waiting or being read.
    public func isPending(_ song: Song) -> Bool {
        if let fingerprint = song.refs.fileFingerprint, pendingFingerprints.contains(fingerprint) { return true }
        if song.id.hasPrefix(SongID.Scheme.file.prefix), pendingFingerprints.contains(String(song.id.dropFirst(SongID.Scheme.file.prefix.count))) {
            return true
        }
        return pendingSongIDs[song.id] != nil
    }

    /// What happened to each file this run, by fingerprint.
    @ObservationIgnored public private(set) var outcomes: [String: Outcome] = [:]

    public let maxConcurrent: Int
    @ObservationIgnored private let versions: AnalyzerVersions
    @ObservationIgnored private let read: Read
    @ObservationIgnored private let bookmarks: FileBookmarks
    @ObservationIgnored private var database: StarhopDatabase?
    @ObservationIgnored private var workers: [String: Task<Void, Never>] = [:]
    /// The run each file in flight was started under, so an answer from before `stop()` is ignored.
    @ObservationIgnored private var tokens: [String: Int] = [:]
    @ObservationIgnored private var nextToken = 0
    @ObservationIgnored private var timeouts: [String: Int] = [:]
    /// Observed, so a Song page follows its file through the queue.
    private var pendingFingerprints: Set<String> = []
    private var pendingSongIDs: [String: Int] = [:]
    /// Quiet re-reads waiting or in flight.
    private var quietPending = 0
    /// The fingerprints of the files each song was last put on, from the rows.
    private var songFingerprints: [String: Set<String>] = [:]
    @ObservationIgnored private var idleWaiters: [CheckedContinuation<Void, Never>] = []
    /// Bookmarks being made, Read Again and Locate File resolving: work `waitUntilIdle` waits for too.
    @ObservationIgnored private var background: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private var nextBackground = 0

    private nonisolated static let log = Logger(subsystem: "com.christoforakis.starhop", category: "analysis")

    /// - Parameters:
    ///   - versions: the whole-file floors (`Analyzer.fullTrackVersions`).
    ///   - maxConcurrent: files read at once (`concurrency(onMac:)`).
    ///   - bookmarks: makes and resolves bookmarks; the system's, or a test's.
    ///   - read: reads one file; the app's is `FullTrackAnalyzer`.
    public init(versions: AnalyzerVersions, maxConcurrent: Int, bookmarks: FileBookmarks = .system, read: @escaping Read) {
        self.versions = versions
        self.maxConcurrent = max(1, maxConcurrent)
        self.bookmarks = bookmarks
        self.read = read
    }

    // MARK: - Driving it

    /// Adds files to read into `database`, after any already waiting, or before them with `first` (the person
    /// asked). A file already waiting or in flight isn't added twice; one with no fingerprint can't find its
    /// song and is let go. An import's files get their bookmarks made and kept now, off the main actor, so a
    /// file not read before the app quits is read on the next launch.
    public func enqueue(_ jobs: [Job], into database: StarhopDatabase, first: Bool = false) {
        // The sample sky has no files, and nothing is read into it.
        guard !database.isSampleSky else { return }
        self.database = database
        // A new run counts from nothing.
        if !isBusy {
            runDone = 0
            visibleDone = 0
            failures = [:]
            outcomes = [:]
        }
        var added: [Job] = []
        for job in jobs where !job.fingerprint.isEmpty && !pendingFingerprints.contains(job.fingerprint) {
            added.append(job)
            pendingFingerprints.insert(job.fingerprint)
            if let id = job.songID { pendingSongIDs[id, default: 0] += 1 }
            if job.isQuiet { quietPending += 1 }
        }
        if first {
            waiting.insert(contentsOf: added, at: 0)
        } else {
            waiting.append(contentsOf: added)
        }
        let remembering = added.filter(\.remembers)
        if !remembering.isEmpty {
            let bookmarks = bookmarks
            inBackground { queue in
                let rows = await Self.remember(remembering, database: database, bookmarks: bookmarks)
                queue.merge(rows, .imported)
            }
        }
        pump()
    }

    /// The device's state. Going to the background cancels the files in flight (they go first again on
    /// return); Low Power Mode and heat only stop new files from starting.
    public func setConditions(_ new: Conditions) {
        let old = conditions
        guard new != old else { return }
        conditions = new
        if new.isInBackground, !old.isInBackground {
            for worker in workers.values { worker.cancel() }
        }
        pump()
    }

    /// Cancels every file in flight and drops every file waiting, letting their scopes go.
    public func stop() {
        for worker in workers.values { worker.cancel() }
        workers = [:]
        tokens = [:]
        inFlight = [:]
        waiting = []
        timeouts = [:]
        pendingFingerprints = []
        pendingSongIDs = [:]
        quietPending = 0
        resumeIdleWaiters()
    }

    /// Returns once nothing is waiting or in flight, and no bookmark is being made or resolved.
    public func waitUntilIdle() async {
        while true {
            if let task = background.values.first {
                await task.value
            } else if isBusy {
                await withCheckedContinuation { idleWaiters.append($0) }
            } else {
                return
            }
        }
    }

    // MARK: - At launch

    /// Loads this device's files, so each song's state shows at once. Rows the queue has written since
    /// launch are newer and stay.
    public func loadFiles(from database: StarhopDatabase) async {
        guard !database.isSampleSky else { return }
        self.database = database
        let rows = await Self.allFiles(database)
        merge(rows, .loaded)
    }

    /// Reads every row again, over what the queue has: for rows written behind its back (the debug
    /// harness's states).
    public func reloadFiles(from database: StarhopDatabase) async {
        guard !database.isSampleSky else { return }
        self.database = database
        let rows = await Self.allFiles(database)
        merge(rows, .replaced)
    }

    /// Resolves every bookmark of a song still in the library (a stale one refreshed, a missing file marked
    /// not found, one in iCloud asked to download), then queues the files whose song could take a new
    /// reading (`LocalFileRepository.launchWork`). Once at launch, after the library opens; again later
    /// only to look for files that were missing. Quiet: no alert, whatever it finds.
    public func checkFiles(in database: StarhopDatabase) async {
        guard !database.isSampleSky else { return }
        self.database = database
        let found = await Self.check(database: database, versions: versions, bookmarks: bookmarks, skipping: pendingFingerprints)
        merge(found.files, .sighting)
        enqueue(found.jobs, into: database)
        lastChecked = Date()
    }

    /// True when a file this device knows is missing or still in iCloud: worth `checkFiles` again later.
    public var hasMissingFiles: Bool {
        files.values.contains { $0.missing != nil && $0.bookmark != nil }
    }

    // MARK: - A song's file

    /// The fingerprints of the song's files: its own (`file:` ID, references) and those of files last put on it.
    public func fingerprints(of song: Song) -> Set<String> {
        var fingerprints = songFingerprints[song.id] ?? []
        if let fingerprint = song.refs.fileFingerprint, !fingerprint.isEmpty { fingerprints.insert(fingerprint) }
        let prefix = SongID.Scheme.file.prefix
        if song.id.hasPrefix(prefix) { fingerprints.insert(String(song.id.dropFirst(prefix.count))) }
        return fingerprints
    }

    /// The song's files this device knows.
    public func files(of song: Song) -> [LocalFile] {
        fingerprints(of: song).sorted().compactMap { files[$0] }
    }

    /// The song's file state (docs/design/analyzer-states.md), or nil when this device has no file of the
    /// song's (one that came by sync has none). A file waiting or being read shows that over what its row
    /// says; across several files, the design's order decides.
    public func fileState(for song: Song) -> LocalFileState? {
        var state: LocalFileState?
        for fingerprint in fingerprints(of: song) {
            let own: LocalFileState? = if inFlight[fingerprint] != nil {
                .reading
            } else if pendingFingerprints.contains(fingerprint) {
                .waiting
            } else {
                files[fingerprint]?.state
            }
            state = .first(state, own)
        }
        if pendingSongIDs[song.id] != nil {
            state = .first(state, inFlight.values.contains { $0.songID == song.id } ? .reading : .waiting)
        }
        return state
    }

    /// The song's state is a failure the Library's notice hasn't shown yet.
    public func isUnnoticedFailure(_ song: Song) -> Bool {
        guard fileState(for: song)?.isFailure == true else { return false }
        return fingerprints(of: song).contains { files[$0]?.isUnnoticedFailure == true }
    }

    /// The folder the song's missing file was last in, for Locate File's picker; nil when no bookmark says.
    public func lastFolder(of song: Song) -> URL? {
        let rows = files(of: song)
        let row = rows.first { $0.missing == .notFound && $0.bookmark != nil } ?? rows.first { $0.bookmark != nil }
        return row?.bookmark.flatMap(FileBookmarks.storedURL)?.deletingLastPathComponent()
    }

    /// Read Again can act: the song's file is damaged, and there's a bookmark to find it by.
    public func canReadAgain(_ song: Song) -> Bool {
        fileState(for: song) == .damaged && files(of: song).contains { $0.state == .damaged && $0.bookmark != nil }
    }

    /// Read Again (state 7): the song's damaged files go first in the queue, read with `refresh`. A file that
    /// can't be found now takes that state instead. Tried once per call.
    public func readAgain(_ song: Song, in database: StarhopDatabase) {
        let rows = files(of: song).filter { $0.state == .damaged && $0.bookmark != nil && !pendingFingerprints.contains($0.fingerprint) }
        guard !rows.isEmpty, !database.isSampleSky else { return }
        self.database = database
        let isQuiet = song.effectiveBPM != nil && song.effectiveKey != nil
        let items = rows.map { LocalFileRepository.LaunchItem(file: $0, wantsRead: true, isQuiet: isQuiet) }
        let bookmarks = bookmarks
        inBackground { queue in
            let found = await Self.resolve(items, refresh: true, database: database, bookmarks: bookmarks)
            queue.merge(found.files, .sighting)
            queue.enqueue(found.jobs, into: database, first: true)
        }
    }

    /// Locate File… (state 10): the person picked `url` for the song's file. The file's row points there now
    /// (its bookmark made while the picker's scope is held) and it's read first, with `refresh`, so its
    /// values replace the old file's at the same tier. A file that fingerprints differently is accepted: the
    /// person is the judge.
    public func locate(_ song: Song, at url: URL, in database: StarhopDatabase) {
        let rows = files(of: song)
        let row = rows.first { $0.missing == .notFound } ?? rows.first
        let prefix = SongID.Scheme.file.prefix
        guard let fingerprint = row?.fingerprint ?? song.refs.fileFingerprint
            ?? (song.id.hasPrefix(prefix) ? String(song.id.dropFirst(prefix.count)) : nil),
            !pendingFingerprints.contains(fingerprint), !database.isSampleSky else { return }
        self.database = database
        let file = ScopedFile(url)
        let job = Job(.held(file), fingerprint: fingerprint, songID: song.id,
                      isQuiet: song.effectiveBPM != nil && song.effectiveKey != nil, refresh: true, remembers: false)
        let bookmarks = bookmarks, songID = song.id
        inBackground { queue in
            let written = await Self.relocate(job, songID: songID, database: database, bookmarks: bookmarks)
            queue.merge(written.map { [$0] } ?? [], .relocated)
            queue.enqueue([job], into: database, first: true)
        }
    }

    /// The Library's notice was opened or dismissed: these songs' failures have been seen.
    public func markNoticed(_ songs: [Song], in database: StarhopDatabase) {
        let fingerprints = songs.flatMap { fingerprints(of: $0) }.filter { files[$0]?.isUnnoticedFailure == true }
        guard !fingerprints.isEmpty else { return }
        // Seen now, on screen; the row follows.
        var all = files
        for fingerprint in fingerprints { all[fingerprint]?.noticed = true }
        files = all
        inBackground { queue in
            let rows = await Self.markNoticed(fingerprints, database: database)
            queue.merge(rows, .noticed)
        }
    }

    // MARK: - Running

    private func pump() {
        if pause == nil, let database {
            while inFlight.count < maxConcurrent, !waiting.isEmpty {
                start(waiting.removeFirst(), in: database)
            }
        }
        if !isBusy { resumeIdleWaiters() }
    }

    private func start(_ job: Job, in database: StarhopDatabase) {
        let fingerprint = job.fingerprint
        nextToken += 1
        let token = nextToken
        tokens[fingerprint] = token
        inFlight[fingerprint] = job
        mostInFlight = max(mostInFlight, inFlight.count)
        let read = read, versions = versions
        workers[fingerprint] = Task(priority: .utility) { [weak self] in
            let processed = await Self.process(job, database: database, versions: versions, read: read)
            self?.finish(job, token: token, processed)
        }
    }

    private func finish(_ job: Job, token: Int, _ processed: Processed) {
        let fingerprint = job.fingerprint
        // Stopped meanwhile: that run is over. The row was written all the same.
        if let file = processed.file { merge([file], .reading) }
        guard tokens[fingerprint] == token else { return }
        tokens[fingerprint] = nil
        workers[fingerprint] = nil
        inFlight[fingerprint] = nil
        switch processed.outcome {
        case .cancelled:
            // Only the queue cancels a reading (the app went to the background; `stop()`'s answers never get
            // here), and the app may be back in front before the answer comes: first in line either way.
            waiting.insert(job, at: 0)
        case .failed(.timedOut) where timeouts[fingerprint, default: 0] < Self.retriesAfterTimeout:
            // Once more, after the rest.
            timeouts[fingerprint, default: 0] += 1
            waiting.append(job)
        default:
            done(job, processed.outcome)
        }
        pump()
    }

    private func done(_ job: Job, _ outcome: Outcome) {
        let fingerprint = job.fingerprint
        timeouts[fingerprint] = nil
        pendingFingerprints.remove(fingerprint)
        if let id = job.songID, let count = pendingSongIDs[id] {
            pendingSongIDs[id] = count > 1 ? count - 1 : nil
        }
        runDone += 1
        if job.isQuiet {
            quietPending -= 1
        } else {
            visibleDone += 1
        }
        outcomes[fingerprint] = outcome
        switch outcome {
        case .written:
            writtenCount += 1
        case let .failed(failure):
            failures[fingerprint] = failure
            Self.log.notice("No whole-file reading for \(fingerprint, privacy: .public): \(String(describing: failure), privacy: .public)")
        case .unchanged, .noSong, .cancelled:
            break
        }
    }

    private func resumeIdleWaiters() {
        let waiters = idleWaiters
        idleWaiters = []
        for waiter in waiters { waiter.resume() }
    }

    /// Runs `work` on the main actor, its awaits off it, tracked so `waitUntilIdle` waits for it.
    private func inBackground(_ work: @escaping @MainActor (FullTrackQueue) async -> Void) {
        nextBackground += 1
        let id = nextBackground
        background[id] = Task(priority: .utility) { [weak self] in
            guard let self else { return }
            await work(self)
            background[id] = nil
            if !isBusy, background.isEmpty { resumeIdleWaiters() }
        }
    }

    // MARK: - The rows, as the queue keeps them

    /// Which write a row comes from: each changes only its own columns, so a row merged late never undoes
    /// another's newer columns.
    private enum Written {
        case loaded, replaced, imported, reading, sighting, relocated, noticed
    }

    private func merge(_ rows: [LocalFile], _ written: Written) {
        guard !rows.isEmpty else { return }
        // One row (a file read) changes the observed dictionaries in place; a batch builds new ones and sets
        // them once, so views hear one change either way, and a 2,000-file run never copies 2,000 rows a file.
        if rows.count == 1 {
            Self.merge(rows, written, into: &files, bySong: &songFingerprints)
        } else {
            var all = files
            var bySong = songFingerprints
            Self.merge(rows, written, into: &all, bySong: &bySong)
            files = all
            songFingerprints = bySong
        }
    }

    private static func merge(
        _ rows: [LocalFile], _ written: Written, into all: inout [String: LocalFile], bySong: inout [String: Set<String>]
    ) {
        for row in rows {
            guard var current = all[row.fingerprint] else {
                all[row.fingerprint] = row
                if let id = row.songID { bySong[id, default: []].insert(row.fingerprint) }
                continue
            }
            let oldSongID = current.songID
            switch written {
            case .loaded:
                // The queue's own is newer.
                continue
            case .replaced:
                current = row
            case .imported, .relocated:
                current.songID = row.songID
                current.bookmark = row.bookmark
                current.displayName = row.displayName
                current.lastSeenAt = row.lastSeenAt
                current.missing = row.missing
                current.noticed = row.noticed
            case .reading:
                current.outcome = row.outcome
                current.triedVersion = row.triedVersion
                current.missing = row.missing
                current.lastSeenAt = row.lastSeenAt
                current.noticed = row.noticed
            case .sighting:
                current.missing = row.missing
                current.lastSeenAt = row.lastSeenAt
                current.bookmark = row.bookmark
                current.noticed = row.noticed
            case .noticed:
                current.noticed = row.noticed
            }
            all[row.fingerprint] = current
            if oldSongID != current.songID {
                if let old = oldSongID { bySong[old]?.remove(row.fingerprint) }
                if let new = current.songID { bySong[new, default: []].insert(row.fingerprint) }
            }
        }
    }

    // MARK: - Off the main actor

    struct Processed: Sendable {
        var outcome: Outcome
        /// The file's row as the outcome left it, when one was written.
        var file: LocalFile?
    }

    /// Reads the file, writes what the ladder allows, and records what came of it, off the main actor.
    @concurrent
    nonisolated static func process(_ job: Job, database: StarhopDatabase, versions: AnalyzerVersions, read: Read) async -> Processed {
        let tempoRange = (try? await database.reader.read { db in try SettingsRepository.settings(db).tempoFoldRange })
            ?? SyncedSettings.defaultTempoFoldRange
        // A launch's file starts its scope only now, for as long as it's read.
        let file = job.file ?? ScopedFile(job.url)
        let reading = await read(file.url, tempoRange)
        withExtendedLifetime(file) {}

        let rows = database.localFiles
        let fingerprint = job.fingerprint
        func record(_ outcome: LocalFile.Outcome) -> LocalFile? {
            try? rows.record(outcome, version: versions.current, fingerprint: fingerprint, displayName: job.url.lastPathComponent)
        }
        func missing(_ missing: LocalFile.Missing) -> LocalFile? {
            (try? rows.apply([.missing(fingerprint, missing)]))?.first
        }
        switch reading {
        case .cancelled:
            return Processed(outcome: .cancelled)
        case let .failed(failure):
            let file: LocalFile? = switch failure {
            case .notFound: missing(.notFound)
            case .inCloud: missing(.inCloud)
            case .notSaved: nil
            case .noAudio: record(.noAudio)
            case .protected: record(.protected)
            case .damaged: record(.damaged)
            case .tooLong: record(.tooLong)
            case .silent: record(.silent)
            case .timedOut: record(.timedOut)
            }
            return Processed(outcome: .failed(failure), file: file)
        case let .read(estimates):
            guard !estimates.isEmpty else { return Processed(outcome: .failed(.silent), file: record(.silent)) }
            // The values and the file's row in one transaction: both land, or neither does and the next
            // launch reads the file again.
            let now = Date()
            let written: (SongRepository.FileReadingWrite, LocalFile)
            do {
                written = try await database.writer.write { db in
                    let write = try SongRepository.applyEstimates(
                        db, estimates, toFile: fingerprint, landedOn: job.songID, versions: versions, refresh: job.refresh, at: now
                    )
                    let file = try LocalFileRepository.record(
                        db, estimates.bpm == nil ? .noTempo : .read, version: versions.current, fingerprint: fingerprint,
                        displayName: job.url.lastPathComponent, at: now
                    )
                    return (write, file)
                }
            } catch {
                return Processed(outcome: .failed(.notSaved))
            }
            let (write, file) = written
            if write.songs.isEmpty { return Processed(outcome: .noSong, file: file) }
            return Processed(outcome: write.changed.isEmpty ? .unchanged : .written, file: file)
        }
    }

    /// Makes each imported file's bookmark while its scope is held, and keeps it with the file's row.
    @concurrent
    nonisolated static func remember(_ jobs: [Job], database: StarhopDatabase, bookmarks: FileBookmarks) async -> [LocalFile] {
        let imported = jobs.map { job in
            LocalFileRepository.Imported(
                fingerprint: job.fingerprint, songID: job.songID, bookmark: bookmarks.make(job.url),
                displayName: job.url.lastPathComponent
            )
        }
        do {
            return try database.localFiles.remember(imported)
        } catch {
            log.error("Couldn't keep \(imported.count) files' bookmarks: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// Locate File's bookmark and row, while the picked file's scope is held.
    @concurrent
    nonisolated static func relocate(_ job: Job, songID: String, database: StarhopDatabase, bookmarks: FileBookmarks) async -> LocalFile? {
        try? database.localFiles.relocate(
            fingerprint: job.fingerprint, songID: songID, bookmark: bookmarks.make(job.url), displayName: job.url.lastPathComponent
        )
    }

    @concurrent
    nonisolated static func markNoticed(_ fingerprints: [String], database: StarhopDatabase) async -> [LocalFile] {
        (try? database.localFiles.markNoticed(fingerprints)) ?? []
    }

    @concurrent
    nonisolated static func allFiles(_ database: StarhopDatabase) async -> [LocalFile] {
        (try? database.localFiles.all()) ?? []
    }

    struct Found: Sendable {
        var jobs: [Job] = []
        var files: [LocalFile] = []
    }

    /// The launch's look at every file: resolved, recorded, and the ones to read as jobs.
    @concurrent
    nonisolated static func check(
        database: StarhopDatabase, versions: AnalyzerVersions, bookmarks: FileBookmarks, skipping pending: Set<String>
    ) async -> Found {
        let items: [LocalFileRepository.LaunchItem]
        do {
            items = try database.localFiles.launchWork(versions: versions)
        } catch {
            log.error("Couldn't look at this device's files: \(error.localizedDescription, privacy: .public)")
            return Found()
        }
        return resolveNow(items.filter { !pending.contains($0.file.fingerprint) }, refresh: false, database: database, bookmarks: bookmarks)
    }

    @concurrent
    nonisolated static func resolve(
        _ items: [LocalFileRepository.LaunchItem], refresh: Bool, database: StarhopDatabase, bookmarks: FileBookmarks
    ) async -> Found {
        resolveNow(items, refresh: refresh, database: database, bookmarks: bookmarks)
    }

    /// Resolves each item's bookmark and writes what it found in one transaction. A found file that wants
    /// reading becomes a job; its scope isn't started until its turn.
    nonisolated static func resolveNow(
        _ items: [LocalFileRepository.LaunchItem], refresh: Bool, database: StarhopDatabase, bookmarks: FileBookmarks
    ) -> Found {
        var sightings: [LocalFileRepository.Sighting] = []
        var jobs: [Job] = []
        for item in items {
            guard let bookmark = item.file.bookmark else { continue }
            let fingerprint = item.file.fingerprint
            switch bookmarks.resolve(bookmark) {
            case let .found(url, refreshed):
                sightings.append(.found(fingerprint, refreshed: refreshed))
                if item.wantsRead {
                    jobs.append(Job(url: url, fingerprint: fingerprint, songID: item.file.songID, isQuiet: item.isQuiet, refresh: refresh))
                }
            case .notFound:
                sightings.append(.missing(fingerprint, .notFound))
            case .inCloud:
                sightings.append(.missing(fingerprint, .inCloud))
            }
        }
        do {
            return Found(jobs: jobs, files: try database.localFiles.apply(sightings))
        } catch {
            log.error("Couldn't record where \(sightings.count) files are: \(error.localizedDescription, privacy: .public)")
            return Found(jobs: jobs)
        }
    }
}
