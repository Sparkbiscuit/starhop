import AVFoundation
import AnalysisEval
import Foundation
import StarhopAnalysis
import StarhopCore
import Testing

/// The whole-file pipeline and the labels-from-a-file path. The audio is written here with AVFoundation from
/// synthetic signals (a drum loop over a chord), never real music, and read back through
/// `FullTrackAnalyzer` the way the app reads an import.
@Suite("analysis-eval: whole files, and labels outside the repo")
struct FilePipelineTests {
    // MARK: - Fixtures

    /// A folder for files a test writes, under the checkout's build/ (ignored), removed when the test is done.
    struct Scratch {
        let url: URL

        init(_ name: String = #function) {
            let safe = name.filter { $0.isLetter || $0.isNumber }
            url = EvalPaths.repo.appending(path: "build/analysis-eval-tests/\(safe)-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }

        func file(_ name: String) -> URL {
            url.appending(path: name)
        }

        func remove() {
            try? FileManager.default.removeItem(at: url)
        }
    }

    static let rate = 44100.0

    /// A four-on-the-floor loop at 128 BPM, a hat on every eighth, over an A minor triad with its root two
    /// octaves down: four bars is exactly 7.5 s, tiled to `seconds`.
    static func loop(seconds: Double, rate: Double = rate) -> [Float] {
        let bpm = 128.0
        let beat = 60 / bpm
        let tileSeconds = 16 * beat
        let n = Int(tileSeconds * rate)
        var x = [Double](repeating: 0, count: n)
        func hz(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }
        for note in [33.0, 57, 60, 64] {
            for h in 1...5 {
                let w = 2 * Double.pi * hz(note) * Double(h) / rate
                let amp = (note < 40 ? 0.12 : 0.06) / Double(h)
                for i in 0..<n { x[i] += amp * sin(w * Double(i)) }
            }
        }
        var noise: UInt32 = 11
        for b in 0..<16 {
            let start = Int((Double(b) * beat * rate).rounded())
            var phase = 0.0
            for j in 0..<Int(0.15 * rate) where start + j < n {
                let t = Double(j) / rate
                phase += 2 * Double.pi * (45 + 120 * exp(-t / 0.02)) / rate
                x[start + j] += 0.7 * sin(phase) * exp(-t / 0.06)
            }
            for half in 0..<2 {
                let hs = start + Int(Double(half) * beat / 2 * rate)
                for j in 0..<Int(0.03 * rate) where hs + j < n {
                    noise = noise &* 1_664_525 &+ 1_013_904_223
                    x[hs + j] += 0.1 * (Double(noise) / 4_294_967_296 - 0.5) * exp(-Double(j) / rate / 0.008)
                }
            }
        }
        let peak = x.map(abs).max() ?? 1
        let tile = x.map { Float($0 * 0.9 / peak) }
        return (0..<Int(seconds * rate)).map { tile[$0 % tile.count] }
    }

    enum Format {
        case aac, alac, wav, aiff

        var fileExtension: String {
            switch self {
            case .aac, .alac: "m4a"
            case .wav: "wav"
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
            }
            return s
        }
    }

    /// Writes `channels` (one or two, one length) at `rate`.
    static func write(_ channels: [[Float]], rate: Double, format: Format, to url: URL) throws {
        let file = try AVAudioFile(
            forWriting: url, settings: format.settings(rate: rate, channels: channels.count),
            commonFormat: .pcmFormatFloat32, interleaved: false
        )
        let pcm = AVAudioFormat(standardFormatWithSampleRate: rate, channels: AVAudioChannelCount(channels.count))!
        let chunk = 1 << 16
        var start = 0
        while start < channels[0].count {
            let n = min(chunk, channels[0].count - start)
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

    /// Thirty seconds is one analysis window (a file under 45 s reads as a preview does), a third of the work
    /// of `long`, which has three windows. A debug build is slow, so most tests use `short`.
    static let short = 30.0
    static let long = 50.0

    // MARK: - The whole-file pipeline

    @Test("Whole files in AAC, WAV and AIFF, stereo and mono, come out as file lines with the right tempo and key")
    func readsWrittenFiles() async throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        let mono = [Self.loop(seconds: Self.short)]
        let stereo = [mono[0], mono[0]]
        try Self.write(stereo, rate: Self.rate, format: .aac, to: scratch.file("aac-stereo.m4a"))
        try Self.write(mono, rate: Self.rate, format: .wav, to: scratch.file("wav-mono.wav"))
        try Self.write(stereo, rate: Self.rate, format: .aiff, to: scratch.file("aiff-stereo.aiff"))

        let run = try await Extraction.runFiles(directory: scratch.url)
        #expect(run.failures.isEmpty, "\(run.failures)")
        #expect(run.noAudio.isEmpty)
        #expect(run.lines.map(\.id) == ["aac-stereo", "aiff-stereo", "wav-mono"], "id order")
        for line in run.lines {
            #expect(line.pipeline == "file" && line.decoder == "avfoundation", "\(line.id): pipeline and decoder")
            #expect(line.format == FeatureLine.currentFormat)
            #expect(line.analyzerVersion == Analyzer.version)
            #expect(line.sampleRate == 44100 && line.tempoRange == [78, 156])
            #expect(abs(line.seconds - Self.short) < 0.1, "\(line.id): analyzed \(line.seconds) s")
            #expect((line.analysisMs ?? 0) > 0 && line.decodeMs == nil, "\(line.id): the whole call is the analysis time")
            #expect(BPMVerdict(estimate: line.bpm, truth: 128) == .strict, "\(line.id): \(line.bpm) BPM")
            #expect(line.key == MusicalKey(tonic: 9, mode: .minor), "\(line.id): key \(line.key)")
            #expect(line.keyConfidence > 0 && line.rankedKeys.first == line.key)
        }
    }

    @Test("A file line survives features.jsonl, and scores as a whole-file set")
    func fileLinesScore() async throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        try Self.write([Self.loop(seconds: Self.long)], rate: Self.rate, format: .aac, to: scratch.file("a.m4a"))
        let run = try await Extraction.runFiles(directory: scratch.url)
        let line = try #require(run.lines.first)
        #expect(abs(line.seconds - Self.long) < 0.1, "all of the file was read, in its windows")

        let data = try FeatureFile.encode(run.lines)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains("\"pipeline\":\"file\"") && text.contains("\"decoder\":\"avfoundation\""))
        #expect(!text.contains("decodeMs"), "no decode time is written when there isn't one")
        #expect(try FeatureFile.decode(data) == [line])

        let labels = LabelSet(set: "t", kind: .file, about: "", tracks: [
            Label(id: "a", artist: "A", title: "a", genre: "dance", split: "heldout", bpm: 128, key: "A minor"),
        ])
        let scoring = Scoring(labels: labels, lines: run.lines)
        let m = scoring.all
        #expect(m.bpmN == 1 && m.bpmStrict == 1 && m.keyN == 1 && m.keyExact == 1)
        #expect(scoring.provenance == "file/avfoundation/v\(Analyzer.version)")
        let report = Report.render(scoring)
        #expect(report.contains("whole tracks") && report.contains("0.77"), "the whole-file targets are the ones printed")
    }

    @Test("A file line carries the key features behind its key; a line without them leaves the field out")
    func keyFeaturesOnFileLines() async throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        try Self.write([Self.loop(seconds: Self.short)], rate: Self.rate, format: .aac, to: scratch.file("a.m4a"))
        let with = try await Extraction.fileLine(id: "a", url: scratch.file("a.m4a"))
        let features = try #require(with.keyFeatures)
        #expect(features.chroma.count == 12 && features.bassChroma.count == 12 && features.chromaSpread.count == 12)
        #expect(features.templateScores.count == 24)
        // The template scores are the ones that ranked the key.
        let best = try #require(features.templateScores.enumerated().max { $0.element < $1.element })
        #expect(MusicalKey(tonic: best.offset % 12, mode: best.offset < 12 ? .major : .minor) == with.key)
        // The plain analyzer says the same thing about the same file.
        let plain = try await FullTrackAnalyzer.analyze(scratch.file("a.m4a"))
        #expect(plain.key == with.key && plain.bpm == with.bpm && plain.keyCandidates == with.keyCandidates)

        var without = with
        without.keyFeatures = nil
        let decoded = try FeatureFile.decode(try FeatureFile.encode([with, without]))
        #expect(decoded.map(\.keyFeatures) == [features, nil])
        let text = try #require(String(data: try FeatureFile.encode([without]), encoding: .utf8))
        #expect(!text.contains("keyFeatures"))
    }

    @Test("A file that won't read is a failure with its reason, and the rest still run")
    func failuresAreNamed() async throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        try Self.write([Self.loop(seconds: Self.short)], rate: Self.rate, format: .aac, to: scratch.file("good.m4a"))
        try Data("this is not audio".utf8).write(to: scratch.file("damaged.m4a"))
        try Self.write([[Float](repeating: 0, count: Int(10 * Self.rate))], rate: Self.rate, format: .wav, to: scratch.file("quiet.wav"))
        try Data("notes".utf8).write(to: scratch.file("notes.txt"))

        let run = try await Extraction.runFiles(directory: scratch.url, only: ["quiet", "good", "damaged", "absent"])
        #expect(run.lines.map(\.id) == ["good"])
        #expect(run.noAudio == ["absent"])
        #expect(run.failures.map(\.id) == ["quiet", "damaged"], "in the order asked")
        let reasons = Dictionary(run.failures.map { ($0.id, $0.reason) }, uniquingKeysWith: { first, _ in first })
        #expect(reasons["quiet"]?.contains("silent") == true, "\(reasons)")
        #expect(reasons["damaged"]?.contains("damaged") == true, "\(reasons)")
        #expect(reasons["damaged"]?.contains("damaged.m4a") == true, "the reason names the file")
    }

    @Test("A folder is read by extension, any case, one id to a stem")
    func wholeFilesByExtension() throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        for name in ["a.m4a", "B.MP3", "c.wav", "d.aiff", "e.flac", "f.caf", "dup.m4a", "dup.wav", "notes.txt", "g.f32", "cover.jpg"] {
            try Data([0]).write(to: scratch.file(name))
        }
        let files = try Extraction.wholeFiles(in: scratch.url)
        #expect(files.keys.sorted() == ["B", "a", "c", "d", "dup", "e", "f"])
        #expect(files["dup"]?.lastPathComponent == "dup.m4a", "the first in name order")
    }

    // MARK: - Labels outside the repo

    static func labelsJSON(set: String = "nick-test", tracks: String) -> String {
        """
        {"set":"\(set)","kind":"file","about":"a test","tracks":[\(tracks)]}
        """
    }

    static let aTrack = """
        {"id":"a","artist":"A","title":"a","genre":"dance","split":"heldout","bpm":128,"key":"A minor"}
        """

    @Test("Labels load from a file outside data/, and the file's own checks still apply")
    func labelsFromAFile() throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        try Data(Self.labelsJSON(tracks: Self.aTrack).utf8).write(to: scratch.file("labels.json"))
        let labels = try LabelSet.load(file: scratch.file("labels.json"))
        #expect(labels.set == "nick-test" && labels.kind == .file && labels.tracks.map(\.id) == ["a"])
        #expect(try LabelSet.load(file: scratch.file("labels.json"), expecting: "nick-test").tracks.count == 1)
        #expect(throws: LabelError.self) { try LabelSet.load(file: scratch.file("labels.json"), expecting: "other") }
        #expect(throws: LabelError.self) { try LabelSet.load(file: scratch.file("nothing.json")) }
        #expect(!LabelSet.available().contains("nick-test"), "nothing under data/ changed")

        let bad = Self.labelsJSON(tracks: Self.aTrack.replacingOccurrences(of: "A minor", with: "H sharp"))
        try Data(bad.utf8).write(to: scratch.file("bad.json"))
        #expect(throws: LabelError.self) { try LabelSet.load(file: scratch.file("bad.json")) }
        let twice = Self.labelsJSON(tracks: Self.aTrack + "," + Self.aTrack)
        try Data(twice.utf8).write(to: scratch.file("twice.json"))
        #expect(throws: LabelError.self) { try LabelSet.load(file: scratch.file("twice.json")) }
    }

    @Test("Scoring takes labels and features from files: features default to the file beside the labels")
    func scoreFromFiles() async throws {
        let scratch = Scratch()
        defer { scratch.remove() }
        let audio = scratch.url.appending(path: "audio", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: audio, withIntermediateDirectories: true)
        try Self.write([Self.loop(seconds: Self.short)], rate: Self.rate, format: .aac, to: audio.appending(path: "a.m4a"))
        try Self.write([Self.loop(seconds: 8)], rate: Self.rate, format: .wav, to: audio.appending(path: "stranger.wav"))

        let run = try await Extraction.runFiles(directory: audio)
        #expect(run.lines.map(\.id) == ["a", "stranger"])
        try FeatureFile.write(run.lines, to: scratch.file("features.jsonl"))
        try Data(Self.labelsJSON(tracks: Self.aTrack + ",{\"id\":\"missing\",\"artist\":\"A\",\"title\":\"m\",\"genre\":\"dance\",\"split\":\"heldout\",\"bpm\":120}").utf8)
            .write(to: scratch.file("labels.json"))

        let beside = try Scoring.load(labelsFile: scratch.file("labels.json"))
        #expect(beside.tracks.map(\.label.id) == ["a"])
        #expect(beside.missing.map(\.id) == ["missing"], "a label with no features is reported")
        #expect(beside.unlabelled == ["stranger"], "a file with no label is counted as unlabelled, never scored")
        #expect(beside.all.bpmStrict == 1 && beside.all.keyExact == 1)
        #expect(Report.render(beside).contains("ignored, no label: stranger"))

        // An explicit features file, and a set name that must agree with the labels'.
        try FileManager.default.moveItem(at: scratch.file("features.jsonl"), to: scratch.file("elsewhere.jsonl"))
        #expect(throws: FeatureFileError.self) { try Scoring.load(labelsFile: scratch.file("labels.json")) }
        let named = try Scoring.load(labelsFile: scratch.file("labels.json"), set: "nick-test", features: scratch.file("elsewhere.jsonl"))
        #expect(named.tracks.count == 1)
        #expect(throws: LabelError.self) {
            try Scoring.load(labelsFile: scratch.file("labels.json"), set: "previews-71", features: scratch.file("elsewhere.jsonl"))
        }
    }

    @Test("build/ is ignored, which is where labels given with --labels belong")
    func buildIsIgnored() throws {
        let gitignore = try String(contentsOf: EvalPaths.repo.appending(path: ".gitignore"), encoding: .utf8)
        #expect(gitignore.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.contains("build/"))
    }
}
