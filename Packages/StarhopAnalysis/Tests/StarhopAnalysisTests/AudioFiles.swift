import AVFoundation
import Synchronization
import Foundation
@testable import StarhopAnalysis

/// A folder for files a test writes, under the checkout's build/ (ignored), removed when the test is done.
struct ScratchFolder {
    let url: URL

    init(_ name: String = #function, filePath: String = #filePath) {
        // Tests/StarhopAnalysisTests/<file> -> the package -> Packages -> the checkout.
        var root = URL(fileURLWithPath: filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let safe = name.filter { $0.isLetter || $0.isNumber }
        url = root.appending(path: "build/analysis-tests/\(safe)-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func file(_ name: String) -> URL {
        url.appending(path: name)
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}

/// The formats the tests write with AVFoundation.
enum WrittenFormat: String, CaseIterable, Sendable {
    case aac, alac, wav, aiff, floatWAV

    var fileExtension: String {
        switch self {
        case .aac, .alac: "m4a"
        case .wav, .floatWAV: "wav"
        case .aiff: "aiff"
        }
    }

    func settings(rate: Double, channels: Int) -> [String: Any] {
        var s: [String: Any] = [AVSampleRateKey: rate, AVNumberOfChannelsKey: channels]
        switch self {
        case .aac:
            s[AVFormatIDKey] = kAudioFormatMPEG4AAC
            s[AVEncoderBitRateKey] = channels == 1 ? 128_000 : 256_000
        case .alac:
            s[AVFormatIDKey] = kAudioFormatAppleLossless
            s[AVEncoderBitDepthHintKey] = 16
        case .wav, .aiff:
            s[AVFormatIDKey] = kAudioFormatLinearPCM
            s[AVLinearPCMBitDepthKey] = 16
            s[AVLinearPCMIsFloatKey] = false
            s[AVLinearPCMIsBigEndianKey] = self == .aiff
            s[AVLinearPCMIsNonInterleaved] = false
        case .floatWAV:
            s[AVFormatIDKey] = kAudioFormatLinearPCM
            s[AVLinearPCMBitDepthKey] = 32
            s[AVLinearPCMIsFloatKey] = true
            s[AVLinearPCMIsBigEndianKey] = false
            s[AVLinearPCMIsNonInterleaved] = false
        }
        return s
    }
}

enum AudioFiles {
    /// Writes `channels` (one or two, the same length) at `rate` in `format`.
    static func write(_ channels: [[Float]], rate: Double, format: WrittenFormat, to url: URL) throws {
        let file = try AVAudioFile(
            forWriting: url, settings: format.settings(rate: rate, channels: channels.count),
            commonFormat: .pcmFormatFloat32, interleaved: false
        )
        let pcm = AVAudioFormat(standardFormatWithSampleRate: rate, channels: AVAudioChannelCount(channels.count))!
        let chunk = 1 << 16
        var start = 0
        let frames = channels[0].count
        while start < frames {
            let n = min(chunk, frames - start)
            let buffer = AVAudioPCMBuffer(pcmFormat: pcm, frameCapacity: AVAudioFrameCount(n))!
            buffer.frameLength = AVAudioFrameCount(n)
            for c in channels.indices {
                channels[c].withUnsafeBufferPointer { src in
                    buffer.floatChannelData![c].update(from: src.baseAddress! + start, count: n)
                }
            }
            try file.write(from: buffer)
            start += n
        }
        file.close()
    }

    /// Reads a file back as AVAudioFile decodes it: its own rate, float, one array per channel.
    static func read(_ url: URL) throws -> (channels: [[Float]], rate: Double) {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        let n = Int(buffer.frameLength)
        let channels = (0..<Int(buffer.format.channelCount)).map { c in
            Array(UnsafeBufferPointer(start: buffer.floatChannelData![c], count: n))
        }
        return (channels, file.processingFormat.sampleRate)
    }

    /// A short H.264 movie with no audio track.
    static func writeSilentMovie(to url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<10 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var pixels: CVPixelBuffer?
            CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, nil, &pixels)
            adaptor.append(pixels!, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
        }
        input.markAsFinished()
        await writer.finishWriting()
    }
}

/// A source that hands the analyzer audio from memory, or misbehaves on purpose.
struct StubSource: AudioSource {
    var info: SourceInfo
    /// Frames to hand over, at 44.1 kHz.
    var frames: Int
    var bufferFrames = 44100
    /// Makes `count` interleaved frames from frame `start`.
    var make: @Sendable (_ start: Int, _ count: Int, _ channels: Int) -> [Float]
    /// Waits 30 seconds before opening, ignoring cancelling: a file iCloud hasn't downloaded.
    var hangs = false
    var fed: Fed? = nil

    final class Fed: Sendable {
        private let count = Mutex(0)
        var frames: Int {
            count.withLock { $0 }
        }

        func add(_ n: Int) {
            count.withLock { $0 += n }
        }
    }

    func open() async throws -> Opened {
        if hangs {
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                DispatchQueue.global().asyncAfter(deadline: .now() + 30) { done.resume() }
            }
        }
        return Opened(info: info, frames: frames, bufferFrames: bufferFrames, make: make, fed: fed)
    }

    struct Opened: OpenedAudio {
        var info: SourceInfo
        var frames: Int
        var bufferFrames: Int
        var make: @Sendable (Int, Int, Int) -> [Float]
        var fed: Fed?

        func read(channels: Int, _ consume: (UnsafeBufferPointer<Float>) throws -> Void) throws {
            var start = 0
            while start < frames {
                let n = min(bufferFrames, frames - start)
                let buffer = make(start, n, channels)
                try buffer.withUnsafeBufferPointer { try consume($0) }
                fed?.add(n)
                start += n
            }
        }
    }

    /// Mono samples from memory.
    static func samples(_ x: [Float], duration: Double? = nil) -> StubSource {
        StubSource(
            info: SourceInfo(duration: duration ?? Double(x.count) / 44100, channels: 1), frames: x.count,
            make: { start, count, _ in Array(x[start..<(start + count)]) }
        )
    }
}


extension Synth {
    /// Six minutes at 44.1 kHz, mono: a quiet, beatless intro in F sharp major (0 to 45 s), a drum loop at
    /// 126 BPM over A minor (45 to 180 s), a beatless breakdown in E flat major at nearly the body's level
    /// (180 to 240 s), and the loop again to the end. Built from tiles, so it's quick.
    static let sixMinutes: [Float] = {
        let loop = Synth.loop(bpm: 126, seconds: 32 * 60 / 126, kickBeats: [0, 1, 2, 3])
        func chords(_ roots: [Double]) -> [Float] {
            Synth.chords(roots.map { Synth.triad($0, minor: false) }, hold: 2, repeats: 1)
        }
        let intro = chords([66, 71, 73, 66])
        let breakdown = chords([63, 68, 70, 63])
        func rms(_ x: [Float]) -> Float {
            (x.reduce(0) { $0 + $1 * $1 } / Float(x.count)).squareRoot()
        }
        let body = rms(loop)
        func tile(_ x: [Float], seconds: Double, gain: Float) -> [Float] {
            let n = Int(seconds * rate)
            return (0..<n).map { x[$0 % x.count] * gain }
        }
        var track = tile(intro, seconds: 45, gain: 0.05 * body / rms(intro))
        track += tile(loop, seconds: 135, gain: 1)
        track += tile(breakdown, seconds: 60, gain: 0.7 * body / rms(breakdown))
        track += tile(loop, seconds: 120, gain: 1)
        return track
    }()
}
