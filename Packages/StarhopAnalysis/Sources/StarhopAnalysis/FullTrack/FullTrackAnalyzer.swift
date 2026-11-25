import Foundation
import StarhopCore
import Synchronization

/// Why a whole file wasn't read. Each case is its own state in the app (docs/plans/analyzer.md, 3.6), so
/// none of them is a catch-all.
public enum FullTrackError: Error, Sendable, Hashable {
    /// Nothing at the URL: moved, renamed, or on a drive that's unplugged.
    case notFound
    /// The file opened but holds no audio track (or an empty one).
    case noAudio
    /// Copy-protected (old iTunes purchases, Apple Music downloads). Nothing is wrong with the file; no app
    /// can read it.
    case protected
    /// Not media AVFoundation can read, or it failed part way through.
    case damaged
    /// Longer than `FullTrackAnalyzer.maxDuration`: a recorded mix, with no single BPM or key.
    case tooLong
    /// It decoded, but there's nothing to hear.
    case silent
    /// It didn't open within `FullTrackAnalyzer.openTimeLimit`, usually a file iCloud hasn't downloaded yet.
    /// Worth trying again later.
    case timedOut
    /// The caller's task was cancelled. Nothing is left behind.
    case cancelled
}

/// BPM, key and energy from a whole local file (docs/plans/analyzer.md, 3.1).
///
/// The file is decoded once from start to end, never seeking, as 44.1 kHz 32-bit float in its own channel
/// count (mono stays mono, more than two are mixed to stereo). Each buffer is mixed to mono and decimated
/// to 11,025 Hz as it arrives, which is all BPM and key need: six minutes is about 16 MB, and the decoding
/// stops at `maxDuration` (about 40 MB). Full-rate audio is kept only for the loudest 30-second block so
/// far and the block being filled, two at most (about 21 MB in stereo); loudness and energy read the
/// loudest one with `Analyzer`'s own code (a mono file as two equal channels), so a file's energy and a
/// preview's stay comparable. `features` are that block's too, consistent with its energy.
///
/// BPM and key come from 30-second windows 15 seconds apart. Windows much quieter than the track's loud
/// stretches, or with no clear pulse next to its body's, are dropped, which skips intros, outros and
/// breakdowns. Each kept window votes a tempo: the votes are folded into one octave and clustered within
/// 1.5%, and the longest run of neighbouring windows in the heaviest cluster is read again as one stretch,
/// which sets the BPM, its octave (the off-beat rule, as on previews) and the beat offset. The key pools
/// the kept windows' chroma, louder windows counting more, against the same 24 profiles, and since version 5
/// the key reranker (`KeyReranker`) reorders the profiles' top five. A file under 45 seconds is one window,
/// so a 30-second file reads exactly as `Analyzer.analyze` reads its samples, but for that reordering.
///
/// Safe to call from any task. Opening is async; decoding and reading run on a GCD thread at utility
/// priority (user-initiated if the task is), never on the main thread or Swift's cooperative pool, and
/// stop at the next buffer when the task is cancelled. The caller holds any security scope.
public enum FullTrackAnalyzer {
    /// The longest file read, in seconds. Anything longer is a mix and fails as `.tooLong`.
    public static let maxDuration = 15.0 * 60

    /// How long opening a file may take before it fails as `.timedOut` (AVFoundation can wait forever on a
    /// file iCloud hasn't downloaded).
    public static let openTimeLimit: Duration = .seconds(10)

    /// Analyzes the file at `url`. `progress` gets 0 to 1 in order, ending at 1, about a hundred times at
    /// most, on the analyzing thread; hop to the main actor yourself to show it.
    @concurrent
    public static func analyze(
        _ url: URL, tempoRange: Range<Double> = Analyzer.defaultTempoRange, progress: (@Sendable (Double) -> Void)? = nil
    ) async throws(FullTrackError) -> AnalysisResult {
        try await analyze(source: FileSource(url: url), tempoRange: tempoRange, progress: progress).result
    }

    /// `analyze`, and the numbers behind its key (`KeyFeatures`): the pooled chroma and template scores that
    /// pick the key, and the bass chroma, spread and tuning strength the reranker reads with them. The result
    /// is exactly what `analyze` returns for the same file. For the evaluation harness.
    @concurrent
    public static func analyzeWithKeyFeatures(
        _ url: URL, tempoRange: Range<Double> = Analyzer.defaultTempoRange, progress: (@Sendable (Double) -> Void)? = nil
    ) async throws(FullTrackError) -> (result: AnalysisResult, keyFeatures: KeyFeatures) {
        let reading = try await analyze(source: FileSource(url: url), tempoRange: tempoRange, progress: progress)
        guard let features = reading.keyFeatures else { throw .damaged }
        return (reading.result, features)
    }

    // MARK: - Internals, open to tests

    /// The decoding rate and the decimation factor down to the analysis rate (11,025 Hz).
    static let decodeRate = 44100.0
    static let factor = 4
    static var analysisRate: Double { decodeRate / Double(factor) }
    /// Full-rate audio is kept in blocks this long.
    static let blockSeconds = 30.0
    /// Analysis windows and their spacing.
    static let windowSeconds = 30.0
    static let windowHop = 15.0
    /// A file shorter than this is read as one window, as a preview is.
    static let singleWindowBelow = 45.0
    /// A window more than this many dB under the track's loud stretches is dropped.
    static let quietDropDB = 9.0
    /// A window whose pulse, or onset rate, is under this share of the body's is dropped.
    static let weakPulseShare = 0.5
    static let sparseOnsetShare = 0.35
    /// Tempo votes within this ratio cluster together.
    static let clusterTolerance = 0.015

    /// A whole-file reading, with the windows behind it for tests and diagnostics.
    struct Reading: Sendable {
        var result: AnalysisResult
        var windows: [WindowReading]
        /// Seconds of the stretch the BPM was read on.
        var tempoSpan: Range<Double>
        /// The numbers behind the key (`analyzeWithKeyFeatures`).
        var keyFeatures: KeyFeatures?
    }

    @concurrent
    static func analyze<Source: AudioSource>(
        source: Source, tempoRange: Range<Double>, progress: (@Sendable (Double) -> Void)? = nil,
        probe: Probe? = nil, openLimit: Duration = openTimeLimit, reranker: KeyReranker? = KeyReranker.bundled
    ) async throws(FullTrackError) -> Reading {
        // 1. Open, raced against a deadline.
        let audio: Source.Opened
        do {
            guard let value = try await Deadline.value(within: openLimit, of: { try await source.open() }) else {
                throw Task.isCancelled ? FullTrackError.cancelled : .timedOut
            }
            audio = value
        } catch let error as FullTrackError {
            throw error
        } catch {
            throw Task.isCancelled ? .cancelled : .damaged
        }
        let info = audio.info
        if info.isProtected { throw .protected }
        guard info.hasAudio else { throw .noAudio }
        guard info.duration <= maxDuration else { throw .tooLong }
        if Task.isCancelled { throw .cancelled }

        // 2. The rest is synchronous: AVAssetReader blocks its thread for every buffer. It runs on a GCD
        //    thread, never the cooperative pool: with every pool thread inside copyNextSampleBuffer, the
        //    readers waited on each other and all of them hung (2026-11-18, twelve at once in the tests).
        let cancel = CancelFlag()
        let qos: DispatchQoS.QoSClass = Task.currentPriority >= .userInitiated ? .userInitiated : .utility
        let outcome: Result<Reading, FullTrackError> = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: qos).async {
                    continuation.resume(returning: Result { () throws(FullTrackError) -> Reading in
                        try read(audio, tempoRange: tempoRange, progress: progress, probe: probe, cancel: cancel, reranker: reranker)
                    })
                }
            }
        } onCancel: {
            cancel.set()
        }
        return try outcome.get()
    }

    /// Decodes, then reads the windows, on the calling thread. Checks `cancel` between buffers and windows.
    private static func read(
        _ audio: some OpenedAudio, tempoRange: Range<Double>, progress: (@Sendable (Double) -> Void)?, probe: Probe?,
        cancel: CancelFlag, reranker: KeyReranker?
    ) throws(FullTrackError) -> Reading {
        let info = audio.info
        var stream = FullTrackStream(channels: info.channels, expectedSeconds: info.duration, probe: probe)
        var reported = -1
        do {
            try audio.read(channels: stream.channels) { buffer in
                if cancel.isSet { throw FullTrackError.cancelled }
                try stream.append(buffer)
                if let progress, info.duration > 0 {
                    let step = Int(70 * min(1, stream.seconds / info.duration))
                    if step > reported {
                        reported = step
                        progress(Double(step) / 100)
                    }
                }
            }
        } catch let error as FullTrackError {
            throw error
        } catch {
            throw cancel.isSet ? .cancelled : .damaged
        }
        if cancel.isSet { throw .cancelled }
        var decoded = stream.finish()
        guard decoded.frames > 0 else { throw .noAudio }

        // 3. Loudness and energy from the loudest block, as a preview's are read. A mono file plays on both
        //    speakers, so it's measured as two equal channels, as a stereo decode would give it (previews
        //    are stereo; one channel would read 3 LU quieter and about a point lower in energy).
        var loudest = decoded.loudest.count == 1 ? [decoded.loudest[0], decoded.loudest[0]] : decoded.loudest
        decoded.loudest = []
        let block = Analyzer.analyze(channels: loudest, sampleRate: decodeRate, tempoRange: tempoRange)
        loudest = []
        if block.isSilent { throw .silent }
        if cancel.isSet { throw .cancelled }

        // 4. BPM and key from the windows, each window's bass chroma read too for the key reranker.
        let windows = try Windows.read(
            decoded.decimated, fs: analysisRate, tempoRange: tempoRange, bass: true, isCancelled: { cancel.isSet }
        ) { done in
            progress?(0.7 + 0.29 * done)
        }
        let pooled = Windows.pool(windows, decimated: decoded.decimated, fs: analysisRate, tempoRange: tempoRange, reranker: reranker)

        var result = block
        result.analyzerVersion = Analyzer.version
        result.duration = Double(decoded.frames) / decodeRate
        result.bpm = pooled.tempo.bpm
        result.bpmConfidence = round3(pooled.tempo.confidence * (0.6 + 0.4 * pooled.agreement))
        result.bpmCandidates = pooled.tempo.candidates
        result.beatOffset = round4(pooled.beatOffset)
        result.key = pooled.key.key
        result.keyConfidence = round3(pooled.key.confidence)
        result.keyCandidates = pooled.key.candidates
        result.tuningCents = jsRound(pooled.tuningCents * 10) / 10
        progress?(1)
        return Reading(result: result, windows: windows, tempoSpan: pooled.tempoSpan, keyFeatures: pooled.features)
    }
}

/// A task's cancelling, readable from the GCD thread doing the work.
final class CancelFlag: Sendable {
    private let flag = Atomic(false)

    var isSet: Bool {
        flag.load(ordering: .relaxed)
    }

    func set() {
        flag.store(true, ordering: .relaxed)
    }
}
