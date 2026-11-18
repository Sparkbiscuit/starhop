import AVFoundation
import CoreMedia
import Foundation
import Synchronization

/// What's known about a file before it's decoded.
struct SourceInfo: Sendable, Hashable {
    var hasAudio = true
    var isProtected = false
    /// Seconds, 0 when unknown.
    var duration = 0.0
    /// 1 or 2: the channels to decode (more than two are mixed to stereo).
    var channels = 2
}

/// Where whole-file audio comes from: a file through AVFoundation, or a test's stub.
protocol AudioSource: Sendable {
    associatedtype Opened: OpenedAudio
    /// Reads what's known before decoding. May never return (a file iCloud hasn't downloaded), so the
    /// analyzer races it against a deadline. Throws `FullTrackError` where it knows why.
    func open() async throws -> Opened
}

protocol OpenedAudio: Sendable {
    var info: SourceInfo { get }
    /// Decodes start to end at `FullTrackAnalyzer.decodeRate` as 32-bit float, `channels` interleaved,
    /// handing each buffer to `consume`. Stops when `consume` throws and rethrows that; throws
    /// `FullTrackError.damaged` when decoding fails. Releases everything it opened before returning.
    func read(channels: Int, _ consume: (UnsafeBufferPointer<Float>) throws -> Void) throws
}

/// A local file, read once from start to end with `AVAssetReader`. No seeking: in variable-rate MP3s it
/// lands off the mark.
struct FileSource: AudioSource {
    let url: URL
    var probe: Probe?

    func open() async throws -> OpenedFile {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            throw FullTrackError.notFound
        }
        let asset = AVURLAsset(url: url)
        let isProtected: Bool
        let duration: CMTime
        let tracks: [AVAssetTrack]
        do {
            (isProtected, duration) = try await asset.load(.hasProtectedContent, .duration)
            tracks = try await asset.loadTracks(withMediaType: .audio)
        } catch {
            throw FullTrackError.damaged
        }
        var info = SourceInfo(isProtected: isProtected)
        info.duration = duration.isNumeric ? max(0, duration.seconds) : 0
        guard let track = tracks.first else {
            info.hasAudio = false
            return OpenedFile(info: info, asset: asset, track: nil, probe: probe)
        }
        let formats = (try? await track.load(.formatDescriptions)) ?? []
        if let format = formats.first, let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format) {
            info.channels = asbd.pointee.mChannelsPerFrame == 1 ? 1 : 2
        }
        return OpenedFile(info: info, asset: asset, track: track, probe: probe)
    }
}

struct OpenedFile: OpenedAudio {
    var info: SourceInfo
    let asset: AVURLAsset
    /// AVAssetTrack isn't marked Sendable (a fragmented asset's tracks can change). This one belongs to a
    /// plain file asset, is only read, and passes from the opening task to the reading one exactly once.
    nonisolated(unsafe) let track: AVAssetTrack?
    let probe: Probe?

    func read(channels: Int, _ consume: (UnsafeBufferPointer<Float>) throws -> Void) throws {
        guard let track else { throw FullTrackError.noAudio }
        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            throw FullTrackError.damaged
        }
        var layout = AudioChannelLayout()
        layout.mChannelLayoutTag = channels == 1 ? kAudioChannelLayoutTag_Mono : kAudioChannelLayoutTag_Stereo
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: FullTrackAnalyzer.decodeRate,
            AVNumberOfChannelsKey: channels,
            AVChannelLayoutKey: Data(bytes: &layout, count: MemoryLayout<AudioChannelLayout>.size),
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw FullTrackError.damaged }
        reader.add(output)
        guard reader.startReading() else {
            throw (reader.error as? AVError)?.code == .contentIsProtected ? FullTrackError.protected : .damaged
        }
        probe?.readerOpened()
        defer {
            if reader.status == .reading { reader.cancelReading() }
            probe?.readerClosed()
        }

        var scratch = [Float]()
        while let sample = output.copyNextSampleBuffer() {
            probe?.noteThread()
            guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
            let bytes = CMBlockBufferGetDataLength(block)
            let count = bytes / MemoryLayout<Float>.size
            guard count > 0 else { continue }
            if scratch.count < count { scratch = [Float](repeating: 0, count: count) }
            let status = scratch.withUnsafeMutableBytes { raw in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: count * MemoryLayout<Float>.size, destination: raw.baseAddress!)
            }
            guard status == kCMBlockBufferNoErr else { throw FullTrackError.damaged }
            try scratch.withUnsafeBufferPointer { try consume(UnsafeBufferPointer(rebasing: $0[0..<count])) }
        }
        if reader.status == .failed {
            throw (reader.error as? AVError)?.code == .contentIsProtected ? FullTrackError.protected : .damaged
        }
    }
}

/// Counts what a reading holds, for the tests that prove the memory bounds and the clean-up. One per run,
/// so tests running side by side don't share counts.
final class Probe: Sendable {
    struct Counts: Sendable, Hashable {
        /// Full-rate blocks alive now, and the most alive at once.
        var liveBlocks = 0
        var peakBlocks = 0
        /// The most decimated samples held.
        var peakDecimated = 0
        /// Readers started and not yet closed.
        var liveReaders = 0
        /// Whether any decoding ran on the main thread.
        var decodedOnMainThread = false
        /// Buffers decoded.
        var buffers = 0
    }

    private let state = Mutex(Counts())

    var counts: Counts {
        state.withLock { $0 }
    }

    func blockAllocated() {
        state.withLock {
            $0.liveBlocks += 1
            $0.peakBlocks = max($0.peakBlocks, $0.liveBlocks)
        }
    }

    func blockFreed() {
        state.withLock { $0.liveBlocks -= 1 }
    }

    func decimated(_ count: Int) {
        state.withLock { $0.peakDecimated = max($0.peakDecimated, count) }
    }

    func readerOpened() {
        state.withLock { $0.liveReaders += 1 }
    }

    func readerClosed() {
        state.withLock { $0.liveReaders -= 1 }
    }

    func noteThread() {
        let main = pthread_main_np() != 0
        state.withLock {
            $0.buffers += 1
            if main { $0.decodedOnMainThread = true }
        }
    }
}

/// Races an operation against a time limit. A task group would wait for a child that ignores cancelling
/// (lesson 2026-11-17), so this returns on time and drops a late answer.
enum Deadline {
    /// What `operation` returns, or nil when it hasn't answered within `limit` or the caller is cancelled.
    /// The operation is cancelled then; if it ignores that, it runs on and its late answer is dropped.
    static func value<T: Sendable>(
        within limit: Duration, of operation: @escaping @Sendable () async throws -> T
    ) async throws -> T? {
        let gate = Gate<Result<T, any Error>?>()
        let work = Task { try await operation() }
        // The timer is GCD's, so it fires on time even when the cooperative pool is busy.
        let timer = DispatchWorkItem { gate.resolve(nil) }
        let seconds = Double(limit.components.seconds) + Double(limit.components.attoseconds) / 1e18
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + seconds, execute: timer)
        Task {
            let result = await work.result
            gate.resolve(.some(result))
        }
        let outcome = await withTaskCancellationHandler {
            await gate.wait()
        } onCancel: {
            gate.resolve(nil)
        }
        timer.cancel()
        guard let outcome else {
            work.cancel()
            return nil
        }
        return try outcome.get()
    }

    /// Lets exactly one answer through, whether it comes before or after the waiter parks.
    private final class Gate<Value: Sendable>: Sendable {
        private enum State {
            case empty
            case parked(CheckedContinuation<Value, Never>)
            case answered(Value)
            case done
        }

        private let state = Mutex<State>(.empty)

        func resolve(_ value: Value) {
            let waiter: CheckedContinuation<Value, Never>? = state.withLock { state in
                switch state {
                case .empty:
                    state = .answered(value)
                    return nil
                case let .parked(continuation):
                    state = .done
                    return continuation
                case .answered, .done:
                    return nil
                }
            }
            waiter?.resume(returning: value)
        }

        func wait() async -> Value {
            await withCheckedContinuation { continuation in
                let ready: Value? = state.withLock { state in
                    switch state {
                    case .empty:
                        state = .parked(continuation)
                        return nil
                    case let .answered(value):
                        state = .done
                        return value
                    case .parked, .done:
                        preconditionFailure("Deadline.Gate waited on twice")
                    }
                }
                if let ready { continuation.resume(returning: ready) }
            }
        }
    }
}
