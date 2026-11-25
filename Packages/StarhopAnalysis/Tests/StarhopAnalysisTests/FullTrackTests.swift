import AVFoundation
import Foundation
import StarhopCore
import Synchronization
import Testing
@testable import StarhopAnalysis

// Step 1 of docs/plans/analyzer.md: whole files, decoded once and read in windows. Every file here is
// written by the test from synthetic audio, except the two committed fixtures (Fixtures/, made by
// Tests/make-fixtures.py), which are synthetic too.

private let aMinor = MusicalKey(tonic: 9, mode: .minor)

struct FormatCase: Sendable, CustomTestStringConvertible {
    var format: WrittenFormat
    var channels: Int
    var rate: Double

    var testDescription: String {
        "\(format.rawValue), \(channels == 1 ? "mono" : "stereo"), \(Int(rate)) Hz"
    }

    /// Every format, channel count and rate, less AAC at 96 kHz: Apple's AAC encoder refuses that rate
    /// (ExtAudioFile error -66567), so no app writes it with AVFoundation. `aacAt96k` keeps that true.
    static let all: [FormatCase] = [WrittenFormat.aac, .alac, .wav, .aiff].flatMap { format in
        [1, 2].flatMap { channels in [44100.0, 48000, 96000].map { FormatCase(format: format, channels: channels, rate: $0) } }
    }.filter { !($0.format == .aac && $0.rate == 96000) }
}

@Suite("Full track: formats")
struct FullTrackFormatTests {
    @Test("Decodes files AVFoundation writes", arguments: FormatCase.all)
    func written(_ c: FormatCase) async throws {
        let folder = ScratchFolder("\(c.format)\(c.channels)\(Int(c.rate))")
        defer { folder.remove() }
        let url = folder.file("loop.\(c.format.fileExtension)")
        let mono = Synth.loop(bpm: 124, seconds: 8, kickBeats: [0, 1, 2, 3], rate: c.rate)
        let channels = c.channels == 1 ? [mono] : [mono, mono.map { $0 * 0.8 }]
        try AudioFiles.write(channels, rate: c.rate, format: c.format, to: url)

        let a = try await FullTrackAnalyzer.analyze(url)
        #expect(abs(a.duration - 8) < 0.1, "decoded \(a.duration) s")
        #expect(abs(a.bpm - 124) <= 0.3, "read \(a.bpm) BPM")
        #expect(a.key == aMinor, "read \(a.key)")
        #expect(a.energy >= 1 && a.energy <= 10)
        #expect(a.loudness > -30)
    }

    @Test("AVFoundation still can't write AAC at 96 kHz (if it can, add it to the cases above)")
    func aacAt96k() {
        let folder = ScratchFolder()
        defer { folder.remove() }
        #expect(throws: (any Error).self) {
            try AudioFiles.write([[Float](repeating: 0, count: 9600)], rate: 96000, format: .aac, to: folder.file("x.m4a"))
        }
    }

    @Test("Decodes the MP3 and FLAC fixtures", arguments: ["mp3", "flac"])
    func fixture(_ ext: String) async throws {
        let url = try #require(Bundle.module.url(forResource: "loop-124-a-minor", withExtension: ext, subdirectory: "Fixtures"))
        let a = try await FullTrackAnalyzer.analyze(url)
        #expect(abs(a.duration - 5) < 0.1, "decoded \(a.duration) s")
        #expect(abs(a.bpm - 124) <= 0.3, "read \(a.bpm) BPM")
        #expect(a.key == aMinor, "read \(a.key)")
    }

    @Test("A 30-second file reads exactly as Analyzer.analyze reads its samples, before the key reranker")
    func agreesWithClipAnalyzer() async throws {
        let folder = ScratchFolder()
        defer { folder.remove() }
        let url = folder.file("clip.wav")
        let left = Synth.loop(bpm: 126, seconds: 30, kickBeats: [0, 1, 2, 3], subLevel: 0.15)
        let right = Synth.loop(bpm: 126, seconds: 30, kickBeats: [0, 2], padCutoff: 3000)
        try AudioFiles.write([left, right], rate: 44100, format: .floatWAV, to: url)
        let samples = try AudioFiles.read(url)
        #expect(samples.rate == 44100)

        let clip = Analyzer.analyze(channels: samples.channels, sampleRate: samples.rate)
        let file = try await FullTrackAnalyzer.analyze(
            source: FileSource(url: url), tempoRange: Analyzer.defaultTempoRange, reranker: nil
        ).result
        #expect(file.bpm == clip.bpm)
        #expect(file.bpmCandidates == clip.bpmCandidates)
        #expect(file.bpmConfidence == clip.bpmConfidence)
        #expect(file.beatOffset == clip.beatOffset)
        #expect(file.key == clip.key)
        #expect(file.keyCandidates == clip.keyCandidates)
        #expect(file.keyConfidence == clip.keyConfidence)
        #expect(file.tuningCents == clip.tuningCents)
        // The loudest block is the whole clip, so energy and loudness agree too.
        #expect(file.energy == clip.energy)
        #expect(file.loudness == clip.loudness)
        #expect(file.features == clip.features)
    }

    @Test("Streaming decimation matches Resample.decimate on the whole signal, to the bit")
    func streamingDecimator() {
        var rnd = Synth.LCG(3)
        let x = (0..<200_003).map { _ in Float(rnd.next()) }
        let whole = Resample.decimate(x, factor: 4)
        var stream = StreamingDecimator(factor: 4)
        var out: [Float] = []
        var start = 0
        for size in [1, 7, 4096, 33, 44100, 5, 100_000] where start < x.count {
            let end = min(x.count, start + size)
            stream.push(Array(x[start..<end]), into: &out)
            start = end
        }
        stream.push(Array(x[start...]), into: &out)
        stream.finish(into: &out)
        #expect(out.count == whole.count)
        #expect(out == whole)
    }
}

@Suite("Full track: windows")
struct FullTrackWindowTests {
    @Test("Six minutes with a quiet intro and a breakdown in another key read as the body")
    func sixMinutes() async throws {
        let reading = try await FullTrackAnalyzer.analyze(source: StubSource.samples(Synth.sixMinutes), tempoRange: Analyzer.defaultTempoRange)
        let a = reading.result
        #expect(abs(a.duration - 360) < 0.01)
        #expect(abs(a.bpm - 126) <= 0.2, "read \(a.bpm) BPM")
        #expect(a.key == aMinor, "read \(a.key)")
        #expect(a.bpmConfidence > 0.5)

        let windows = reading.windows
        #expect(windows.count == 23)
        for w in windows {
            let inIntro = w.end <= 45, inBreakdown = w.start >= 180 && w.end <= 240
            let inBody = (w.start >= 45 && w.end <= 180) || w.start >= 240
            let line = "\(Int(w.start))-\(Int(w.end)) s: level \(w.level), pulse \(w.pulse), onsets/s \(w.onsetRate), \(w.bpm) BPM"
            print("WINDOW \(line)\(w.kept ? " kept" : "")")
            if inIntro || inBreakdown { #expect(!w.kept, "kept \(line)") }
            if inBody { #expect(w.kept, "dropped \(line)") }
        }
        // The BPM was read again on the longest run of body windows: the first body (45 to 180 s, nine
        // windows with the one reaching back into the intro) against the second's eight.
        let span = reading.tempoSpan
        #expect(span.lowerBound >= 30 && span.upperBound <= 195 && span.upperBound - span.lowerBound >= 120, "span \(span)")
    }

    @Test("Window layout: one window under 45 seconds, else 30 seconds every 15, flush with the end")
    func layout() {
        let fs = FullTrackAnalyzer.analysisRate
        #expect(Windows.ranges(count: Int(44 * fs), fs: fs) == [0..<Int(44 * fs)])
        let r = Windows.ranges(count: Int(100 * fs), fs: fs)
        #expect(r.count == 6)
        #expect(r.first == 0..<Int(30 * fs))
        #expect(r.last?.upperBound == Int(100 * fs))
        #expect(r.allSatisfy { $0.count == Int(30 * fs) })
    }
}

@Suite("Full track: memory")
struct FullTrackMemoryTests {
    /// Stereo noise whose level follows `gain` (frame to gain).
    static func noise(_ gain: @escaping @Sendable (Int) -> Float) -> @Sendable (Int, Int, Int) -> [Float] {
        { start, count, channels in
            var rnd = Synth.LCG(UInt32(truncatingIfNeeded: start &+ 1))
            var out = [Float](repeating: 0, count: count * channels)
            for i in 0..<count {
                let v = Float(rnd.next()) * gain(start + i)
                for c in 0..<channels { out[i * channels + c] = v }
            }
            return out
        }
    }

    @Test("No more than two full-rate blocks at once, whether the loudest block comes first or last", arguments: [true, false])
    func blocks(rising: Bool) {
        let probe = Probe()
        do {
            var stream = FullTrackStream(channels: 2, expectedSeconds: 210, probe: probe)
            let frames = 210 * 44100
            let make = Self.noise { rising ? Float($0) / Float(frames) : 1 - Float($0) / Float(frames) }
            var start = 0
            while start < frames {
                let n = min(44100, frames - start)
                make(start, n, 2).withUnsafeBufferPointer { try! stream.append($0) }
                start += n
            }
            let decoded = stream.finish()
            #expect(decoded.loudest.count == 2)
            #expect(decoded.loudest[0].count == 30 * 44100)
            // The loudest block is the last when rising, the first when falling.
            let level = decoded.loudest[0].reduce(0) { $0 + abs($1) } / Float(decoded.loudest[0].count)
            #expect(level > 0.2)
            #expect(decoded.decimated.count == (frames - 1) / 4 + 1)
        }
        let counts = probe.counts
        #expect(counts.peakBlocks <= 2, "peak \(counts.peakBlocks) blocks")
        #expect(counts.peakBlocks == 2)
        #expect(counts.liveBlocks == 0)
    }

    @Test("Decimation stops at 15 minutes, even when the file said it was shorter")
    func fifteenMinutes() async {
        let fed = StubSource.Fed()
        let probe = Probe()
        var source = StubSource(
            info: SourceInfo(duration: 600, channels: 1), frames: 16 * 60 * 44100, make: Self.noise { _ in 0.5 }
        )
        source.fed = fed
        await #expect(throws: FullTrackError.tooLong) {
            _ = try await FullTrackAnalyzer.analyze(source: source, tempoRange: Analyzer.defaultTempoRange, probe: probe)
        }
        let cap = Int(FullTrackAnalyzer.maxDuration * FullTrackAnalyzer.analysisRate)
        #expect(probe.counts.peakDecimated <= cap)
        #expect(probe.counts.peakDecimated > cap - 11025)
        #expect(fed.frames <= 15 * 60 * 44100 + 44100, "fed \(Double(fed.frames) / 44100) s")
        #expect(probe.counts.liveBlocks == 0)
    }
}

@Suite("Full track: failures")
struct FullTrackFailureTests {
    @Test("No file")
    func notFound() async {
        let folder = ScratchFolder()
        defer { folder.remove() }
        await #expect(throws: FullTrackError.notFound) {
            _ = try await FullTrackAnalyzer.analyze(folder.file("gone.m4a"))
        }
    }

    @Test("A movie with no audio track")
    func noAudio() async throws {
        let folder = ScratchFolder()
        defer { folder.remove() }
        let url = folder.file("picture.mov")
        try await AudioFiles.writeSilentMovie(to: url)
        await #expect(throws: FullTrackError.noAudio) {
            _ = try await FullTrackAnalyzer.analyze(url)
        }
        let stub = StubSource(info: SourceInfo(hasAudio: false), frames: 0, make: { _, _, _ in [] })
        await #expect(throws: FullTrackError.noAudio) {
            _ = try await FullTrackAnalyzer.analyze(source: stub, tempoRange: Analyzer.defaultTempoRange)
        }
    }

    @Test("Copy-protected (a stub asset)")
    func protected() async {
        let probe = Probe()
        let stub = StubSource(info: SourceInfo(isProtected: true, duration: 200), frames: 200 * 44100, make: { _, n, c in [Float](repeating: 0.1, count: n * c) })
        await #expect(throws: FullTrackError.protected) {
            _ = try await FullTrackAnalyzer.analyze(source: stub, tempoRange: Analyzer.defaultTempoRange, probe: probe)
        }
        #expect(probe.counts.buffers == 0)
    }

    @Test("Bytes that aren't audio, and an M4A cut in half")
    func damaged() async throws {
        let folder = ScratchFolder()
        defer { folder.remove() }
        let garbage = folder.file("garbage.m4a")
        var rnd = Synth.LCG(5)
        try Data((0..<50_000).map { _ in UInt8(truncatingIfNeeded: Int((rnd.next() + 0.5) * 256)) }).write(to: garbage)
        await #expect(throws: FullTrackError.damaged) {
            _ = try await FullTrackAnalyzer.analyze(garbage)
        }

        let whole = folder.file("whole.m4a")
        try AudioFiles.write([Synth.loop(bpm: 124, seconds: 10, kickBeats: [0, 1, 2, 3])], rate: 44100, format: .aac, to: whole)
        let data = try Data(contentsOf: whole)
        let half = folder.file("half.m4a")
        try data.prefix(data.count / 2).write(to: half)
        await #expect(throws: FullTrackError.damaged) {
            _ = try await FullTrackAnalyzer.analyze(half)
        }
    }

    @Test("Over 15 minutes, from the file's own length")
    func tooLong() async throws {
        let folder = ScratchFolder()
        defer { folder.remove() }
        let url = folder.file("mix.wav")
        // 15 minutes 5 seconds of near-silence at 8 kHz keeps the file small (14 MB, deleted after).
        let rate = 8000.0
        let x = [Float](repeating: 0.001, count: Int(905 * rate))
        try AudioFiles.write([x], rate: rate, format: .wav, to: url)
        await #expect(throws: FullTrackError.tooLong) {
            _ = try await FullTrackAnalyzer.analyze(url)
        }
        // Refused from its length, before decoding a buffer.
        let probe = Probe()
        await #expect(throws: FullTrackError.tooLong) {
            _ = try await FullTrackAnalyzer.analyze(source: FileSource(url: url, probe: probe), tempoRange: Analyzer.defaultTempoRange, probe: probe)
        }
        #expect(probe.counts.buffers == 0)
        #expect(probe.counts.liveReaders == 0)
    }

    @Test("Silence")
    func silent() async throws {
        let folder = ScratchFolder()
        defer { folder.remove() }
        let url = folder.file("silence.wav")
        try AudioFiles.write([[Float](repeating: 0, count: 441_000), [Float](repeating: 0, count: 441_000)], rate: 44100, format: .wav, to: url)
        await #expect(throws: FullTrackError.silent) {
            _ = try await FullTrackAnalyzer.analyze(url)
        }
    }

    @Test("A file that never opens times out on time")
    func timedOut() async {
        var stub = StubSource(info: SourceInfo(duration: 10), frames: 0, make: { _, _, _ in [] })
        stub.hangs = true
        let start = ContinuousClock.now
        await #expect(throws: FullTrackError.timedOut) {
            _ = try await FullTrackAnalyzer.analyze(source: stub, tempoRange: Analyzer.defaultTempoRange, openLimit: .milliseconds(200))
        }
        // 0.2 s asked, and the stub would hang for 30. The slack is for a busy test process: in Debug the
        // other tests' synthesis fills the cooperative pool, and this test's task waits for a thread to
        // carry on (14 s once, on a Mac at load 200).
        #expect(ContinuousClock.now - start < .seconds(20))
    }
}

@Suite("Full track: cancelling and threads")
struct FullTrackCancelTests {
    @Test("Cancelling mid-file returns promptly and leaves nothing open or held")
    func cancelMidFile() async throws {
        let folder = ScratchFolder()
        defer { folder.remove() }
        let url = folder.file("long.wav")
        // Four minutes of a stereo loop, 16-bit (42 MB, deleted after).
        let loop = Synth.loop(bpm: 124, seconds: 60, kickBeats: [0, 1, 2, 3])
        let x = Array([[Float]](repeating: loop, count: 4).joined())
        try AudioFiles.write([x, x], rate: 44100, format: .wav, to: url)

        let probe = Probe()
        let task = Task {
            try await FullTrackAnalyzer.analyze(source: FileSource(url: url, probe: probe), tempoRange: Analyzer.defaultTempoRange, probe: probe)
        }
        // Wait until decoding is under way, then cancel.
        while probe.counts.buffers < 5 { try await Task.sleep(for: .milliseconds(2)) }
        let start = ContinuousClock.now
        let atCancel = probe.counts.buffers
        task.cancel()
        let result = await task.result
        let waited = ContinuousClock.now - start
        #expect(throws: FullTrackError.cancelled) { try result.get() }
        #expect(waited < .milliseconds(500), "took \(waited)")
        let counts = probe.counts
        #expect(counts.liveReaders == 0)
        #expect(counts.liveBlocks == 0)
        #expect(counts.buffers - atCancel <= 2, "decoded \(counts.buffers - atCancel) buffers after the cancel")
        // Nothing written beside the file.
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).sorted() == ["long.wav"])
    }

    @Test("Decoding runs off the main thread when the caller is on the main actor")
    @MainActor
    func offMain() async throws {
        let folder = ScratchFolder()
        defer { folder.remove() }
        let url = folder.file("clip.m4a")
        try AudioFiles.write([Synth.loop(bpm: 124, seconds: 8, kickBeats: [0, 1, 2, 3])], rate: 44100, format: .aac, to: url)
        let probe = Probe()
        let reading = try await FullTrackAnalyzer.analyze(source: FileSource(url: url, probe: probe), tempoRange: Analyzer.defaultTempoRange, probe: probe)
        #expect(abs(reading.result.bpm - 124) <= 0.3)
        #expect(probe.counts.buffers > 0)
        #expect(!probe.counts.decodedOnMainThread)
        // The public call is @concurrent too, and progress arrives in order, ending at 1.
        let seen = Steps()
        _ = try await FullTrackAnalyzer.analyze(url) { p in seen.add(p) }
        let steps = seen.all
        #expect(steps.last == 1)
        #expect(steps == steps.sorted())
    }
}

/// Progress values as they arrive, from any thread.
final class Steps: Sendable {
    private let values = Mutex<[Double]>([])

    var all: [Double] {
        values.withLock { $0 }
    }

    func add(_ value: Double) {
        values.withLock { $0.append(value) }
    }
}

@Suite("Full track: timing")
struct FullTrackTimingTests {
    #if DEBUG
        static let isRelease = false
    #else
        static let isRelease = true
    #endif

    /// This process's physical footprint in bytes, as Xcode's memory gauge counts it.
    static func footprint() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return status == KERN_SUCCESS ? Double(info.phys_footprint) : 0
    }

    @Test("Seconds per six-minute AAC file, Release build (swift test -c release)", .enabled(if: isRelease))
    func sixMinuteFile() async throws {
        let folder = ScratchFolder()
        defer { folder.remove() }
        let url = folder.file("six-minutes.m4a")
        let x = Synth.sixMinutes
        try AudioFiles.write([x, x.map { $0 * 0.9 }], rate: 44100, format: .aac, to: url)
        let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int ?? 0

        var times: [Double] = []
        var last: AnalysisResult?
        let peak = Steps()
        let baseline = Self.footprint()
        for _ in 0..<3 {
            let start = ContinuousClock.now
            last = try await FullTrackAnalyzer.analyze(url) { _ in peak.add(Self.footprint()) }
            let elapsed = ContinuousClock.now - start
            times.append(Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18)
        }
        let a = try #require(last)
        #expect(abs(a.bpm - 126) <= 0.2)
        #expect(a.key == aMinor)
        let best = times.min()!, median = times.sorted()[1]
        // Sampled at each progress step, so a rough peak; only meaningful when this test runs alone.
        let growth = ((peak.all.max() ?? baseline) - baseline) / 1e6
        print("FULL-TRACK TIMING: six-minute stereo AAC (\(size / 1000) kB): best \(String(format: "%.3f", best)) s, median \(String(format: "%.3f", median)) s, runs \(times.map { String(format: "%.3f", $0) }); footprint grew at most \(String(format: "%.0f", growth)) MB while reading")
        #expect(median < 4, "budget is about 2 s on an iPhone; this Mac should be well under")
    }
}
