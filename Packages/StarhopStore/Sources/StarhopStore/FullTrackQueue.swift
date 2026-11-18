import Foundation
import GRDB
import Observation
import os
import StarhopCore

/// Reads imported music files from start to end and writes their BPM, key and energy to the songs they
/// landed on (docs/plans/analyzer.md, 3.2 and 3.3). The app's face is `App/Analysis/FullTrackAnalysisQueue.swift`,
/// which passes `FullTrackAnalyzer` as `read`; tests pass a stub.
///
/// - **Which files.** The ones an import hands over (`enqueue`), each with its security scope held
///   (`ScopedFile`) until its reading is done. Nothing is kept on disk yet (no bookmark): a file not read
///   before the app quits stays unread until it's imported again (step 5 adds bookmarks).
/// - **How.** One at a time on iPhone and iPad, two on the Mac (`concurrency(onMac:)`), at utility
///   priority. `read` runs off the main actor; the analyzer decodes on its own GCD thread, never Swift's
///   shared pool, where AVFoundation's reader once hung every thread at once.
/// - **When.** It stops taking new files in Low Power Mode or when the device runs hot (the file in flight
///   finishes), and on iPhone and iPad when the app goes to the background: then the file in flight is
///   cancelled and goes first again on return (`setConditions`).
/// - **What it writes.** `SongRepository.applyEstimates(_:toFile:landedOn:versions:at:)`: matched by the
///   file's fingerprint whatever ID the song has taken, keeping the ladder (a whole file replaces a preview
///   estimate and a bare tag, never the user's DJ software or an override) and any edit made meanwhile.
/// - **Failures.** Typed (`Failure`), one per file, kept for the run. A file that didn't open in time
///   (`timedOut`, usually iCloud still downloading it) goes once more at the end of the queue.
@MainActor @Observable
public final class FullTrackQueue {
    /// One file to read.
    public struct Job: Sendable {
        /// The file, its security scope held until the job is done.
        public let file: ScopedFile
        /// `SongID.fileFingerprint`, which finds the file's song whatever ID it has taken.
        public let fingerprint: String
        /// Where the import said the file landed, for when no song carries the fingerprint.
        public let songID: String?

        public init(file: ScopedFile, fingerprint: String, songID: String?) {
            self.file = file
            self.fingerprint = fingerprint
            self.songID = songID
        }
    }

    /// Why a file wasn't read: the analyzer's own reasons (`FullTrackError`) less cancelling, which isn't a
    /// failure, plus a reading that couldn't be saved. Each becomes its own state in step 9.
    public enum Failure: Sendable, Hashable {
        case notFound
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
    /// Files finished since the queue last had nothing to do, whatever came of them: the Library's
    /// "reading files, 3 of 12".
    public private(set) var runDone = 0
    /// Files whose reading changed a song, since launch.
    public private(set) var writtenCount = 0
    /// Files that couldn't be read this run, by fingerprint.
    public private(set) var failures: [String: Failure] = [:]
    public private(set) var conditions = Conditions()
    /// The most files read at once since launch (tests).
    public private(set) var mostInFlight = 0

    /// Files still to read in this run.
    public var remaining: Int {
        waiting.count + inFlight.count
    }

    /// Done and still to do: the "of 12".
    public var runTotal: Int {
        runDone + remaining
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
    @ObservationIgnored private var database: StarhopDatabase?
    @ObservationIgnored private var workers: [String: Task<Void, Never>] = [:]
    /// The run each file in flight was started under, so an answer from before `stop()` is ignored.
    @ObservationIgnored private var tokens: [String: Int] = [:]
    @ObservationIgnored private var nextToken = 0
    @ObservationIgnored private var timeouts: [String: Int] = [:]
    /// Observed, so a Song page saying "Reading BPM and key…" follows its file through the queue.
    private var pendingFingerprints: Set<String> = []
    private var pendingSongIDs: [String: Int] = [:]
    @ObservationIgnored private var idleWaiters: [CheckedContinuation<Void, Never>] = []

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "analysis")

    /// - Parameters:
    ///   - versions: the whole-file floors (`Analyzer.fullTrackVersions`).
    ///   - maxConcurrent: files read at once (`concurrency(onMac:)`).
    ///   - read: reads one file; the app's is `FullTrackAnalyzer`.
    public init(versions: AnalyzerVersions, maxConcurrent: Int, read: @escaping Read) {
        self.versions = versions
        self.maxConcurrent = max(1, maxConcurrent)
        self.read = read
    }

    // MARK: - Driving it

    /// Adds files to read into `database`, after any already waiting. A file already waiting or in flight
    /// isn't added twice; one with no fingerprint can't find its song and is let go.
    public func enqueue(_ jobs: [Job], into database: StarhopDatabase) {
        self.database = database
        // A new run counts from nothing.
        if !isBusy {
            runDone = 0
            failures = [:]
            outcomes = [:]
        }
        for job in jobs where !job.fingerprint.isEmpty && !pendingFingerprints.contains(job.fingerprint) {
            waiting.append(job)
            pendingFingerprints.insert(job.fingerprint)
            if let id = job.songID { pendingSongIDs[id, default: 0] += 1 }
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
        resumeIdleWaiters()
    }

    /// Returns once nothing is waiting or in flight.
    public func waitUntilIdle() async {
        guard isBusy else { return }
        await withCheckedContinuation { idleWaiters.append($0) }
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
            let outcome = await Self.process(job, database: database, versions: versions, read: read)
            self?.finish(job, token: token, outcome)
        }
    }

    private func finish(_ job: Job, token: Int, _ outcome: Outcome) {
        let fingerprint = job.fingerprint
        // Stopped meanwhile: that run is over.
        guard tokens[fingerprint] == token else { return }
        tokens[fingerprint] = nil
        workers[fingerprint] = nil
        inFlight[fingerprint] = nil
        switch outcome {
        case .cancelled:
            // Only the queue cancels a reading (the app went to the background; `stop()`'s answers never get
            // here), and the app may be back in front before the answer comes: first in line either way.
            waiting.insert(job, at: 0)
        case .failed(.timedOut) where timeouts[fingerprint, default: 0] < Self.retriesAfterTimeout:
            // Usually iCloud still downloading it: once more, after the rest.
            timeouts[fingerprint, default: 0] += 1
            waiting.append(job)
        default:
            done(job, outcome)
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

    // MARK: - One file

    /// Reads the file and writes what the ladder allows, off the main actor.
    @concurrent
    nonisolated static func process(
        _ job: Job, database: StarhopDatabase, versions: AnalyzerVersions, read: Read
    ) async -> Outcome {
        let tempoRange = (try? await database.reader.read { db in try SettingsRepository.settings(db).tempoFoldRange })
            ?? SyncedSettings.defaultTempoFoldRange
        let reading = await read(job.file.url, tempoRange)
        switch reading {
        case .cancelled:
            return .cancelled
        case let .failed(failure):
            return .failed(failure)
        case let .read(estimates):
            guard !estimates.isEmpty else { return .failed(.silent) }
            do {
                let write = try database.songs.applyEstimates(
                    estimates, toFile: job.fingerprint, landedOn: job.songID, versions: versions
                )
                if write.songs.isEmpty { return .noSong }
                return write.changed.isEmpty ? .unchanged : .written
            } catch {
                return .failed(.notSaved)
            }
        }
    }
}
