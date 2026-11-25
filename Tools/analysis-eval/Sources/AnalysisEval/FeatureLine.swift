import Foundation
import StarhopAnalysis
import StarhopCore

/// One track's features: one line of a set's `features.jsonl`. The format is written out in the README.
///
/// Decoders ignore fields they don't know, so a later pipeline can add measures without breaking the
/// scoring. Scoring reads only `bpm`, `key`, `keyCandidates` and the timings.
public struct FeatureLine: Codable, Sendable, Hashable {
    public static let currentFormat = 1

    public var format: Int
    /// The label's `id` (the audio file's name without its extension).
    public var id: String
    /// "clip": `Analyzer.analyze` over the first 45 seconds, as the app reads a preview. "file":
    /// `FullTrackAnalyzer.analyze` over the whole file, as the app reads an import.
    public var pipeline: String
    /// "audiotoolbox": `PreviewDecoder`, the app's own. "f32": the web harness's ffmpeg decode, raw interleaved
    /// stereo float at 44.1 kHz. "avfoundation": the whole-file analyzer's own reader.
    public var decoder: String
    /// `Analyzer.version` when this was made. A line from an older version is stale.
    public var analyzerVersion: Int
    /// Seconds of audio analyzed, and the rate it was analyzed at.
    public var seconds: Double
    public var sampleRate: Double
    /// The tempo fold used: lower bound, upper bound (exclusive).
    public var tempoRange: [Double]

    public var bpm: Double
    public var bpmConfidence: Double
    /// The best first, then the double or half and the strongest rival.
    public var bpmCandidates: [TempoCandidate]
    public var beatOffset: Double

    public var key: MusicalKey
    public var keyConfidence: Double
    /// The best first. Three from the clip analyzer.
    public var keyCandidates: [KeyCandidate]
    public var tuningCents: Double

    public var energy: Int
    public var webEnergy: Int
    public var loudness: Double
    /// `AnalysisFeatures`, by name: the raw measures behind the energy.
    public var measures: [String: Double]
    /// The reranker's inputs (`StarhopAnalysis.KeyFeatures`), from the whole-file pipeline. Absent on clip lines.
    public var keyFeatures: KeyFeatures?

    /// Wall time to decode and to analyze, in milliseconds. Machine-dependent: never gated.
    public var decodeMs: Double?
    public var analysisMs: Double?

    public init(
        id: String, pipeline: String, decoder: String, sampleRate: Double, tempoRange: Range<Double>,
        result a: AnalysisResult, keyFeatures: KeyFeatures? = nil, decodeMs: Double? = nil, analysisMs: Double? = nil
    ) {
        format = Self.currentFormat
        self.id = id
        self.pipeline = pipeline
        self.decoder = decoder
        analyzerVersion = a.analyzerVersion
        seconds = a.duration
        self.sampleRate = sampleRate
        self.tempoRange = [tempoRange.lowerBound, tempoRange.upperBound]
        bpm = a.bpm
        bpmConfidence = a.bpmConfidence
        bpmCandidates = a.bpmCandidates
        beatOffset = a.beatOffset
        key = a.key
        keyConfidence = a.keyConfidence
        keyCandidates = a.keyCandidates
        tuningCents = a.tuningCents
        energy = a.energy
        webEnergy = a.webEnergy
        loudness = a.loudness
        measures = Self.measures(a.features)
        self.keyFeatures = keyFeatures
        self.decodeMs = decodeMs
        self.analysisMs = analysisMs
    }

    static func measures(_ f: AnalysisFeatures) -> [String: Double] {
        [
            "lufs": f.lufs, "peakLoudness": f.peakLoudness, "lowLevel": f.lowLevel, "brightness": f.brightness,
            "onsetRate": f.onsetRate, "fluxMean": f.fluxMean, "pulseClarity": f.pulseClarity,
            "doubleRatio": f.doubleRatio, "offbeatRatio": f.offbeatRatio, "lowOffbeatRatio": f.lowOffbeatRatio,
            "kickConcentration": f.kickConcentration, "lowShare": f.lowShare, "midShare": f.midShare,
            "highShare": f.highShare, "crestDB": f.crestDB, "tuningStrength": f.tuningStrength, "bpm": f.bpm,
        ]
    }

    /// This line with its key as this build ranks it (`FullTrackAnalyzer.rankKey` over `keyFeatures`): what the
    /// whole-file pipeline would answer for the same audio now, because the features are the very numbers it
    /// ranks. So a change to the ranking, such as the key reranker (analyzer version 5), is scored on the cached
    /// lines with no audio (README, The limit). A line without features, every clip line among them, is as made.
    public func rankedByThisBuild(reranker: KeyReranker? = KeyReranker.bundled) -> FeatureLine {
        guard let keyFeatures else { return self }
        let ranked = FullTrackAnalyzer.rankKey(keyFeatures, reranker: reranker)
        var line = self
        line.key = ranked.key
        line.keyConfidence = ranked.confidence
        line.keyCandidates = ranked.candidates
        return line
    }

    /// The labelled key's rank in this line's answer: the key first, then the candidates in order, each key
    /// once. Nil when the analyzer found no key (confidence 0: a silent clip's C major isn't an answer).
    public var rankedKeys: [MusicalKey] {
        guard keyConfidence > 0 else { return [] }
        return [key] + keyCandidates.map(\.key).filter { $0 != key }
    }
}

public enum FeatureFileError: Error, CustomStringConvertible {
    case missing(URL)
    case invalid(line: Int, reason: String)

    public var description: String {
        switch self {
        case .missing(let url): "no features at \(url.path)"
        case .invalid(let line, let reason): "features line \(line) won't decode: \(reason)"
        }
    }
}

/// Reading and writing `features.jsonl`: one compact JSON object per line, keys sorted, so a refresh that
/// changes nothing but timings is a small diff. Not a number is written as the text "nan", so a bad
/// measure can't stop the file from being written.
public enum FeatureFile {
    public static func url(set: String, data: URL = EvalPaths.data) -> URL {
        LabelSet.directory(set, data: data).appending(path: "features.jsonl")
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return decoder
    }

    public static func encode(_ lines: [FeatureLine]) throws -> Data {
        let encoder = encoder()
        var out = Data()
        for line in lines {
            out.append(try encoder.encode(line))
            out.append(0x0A)
        }
        return out
    }

    public static func decode(_ data: Data) throws -> [FeatureLine] {
        let decoder = decoder()
        var lines: [FeatureLine] = []
        for (index, raw) in data.split(separator: 0x0A, omittingEmptySubsequences: true).enumerated() {
            do {
                lines.append(try decoder.decode(FeatureLine.self, from: Data(raw)))
            } catch {
                throw FeatureFileError.invalid(line: index + 1, reason: String(describing: error))
            }
        }
        return lines
    }

    public static func read(_ url: URL) throws -> [FeatureLine] {
        guard let data = try? Data(contentsOf: url) else { throw FeatureFileError.missing(url) }
        return try decode(data)
    }

    public static func write(_ lines: [FeatureLine], to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encode(lines).write(to: url, options: .atomic)
    }

    /// Adds `new` lines to the file at `url`, a new line replacing an old one with the same id, and writes it
    /// back in `order` (the labels' order; an id not in it goes last, by id). A set too big to hold its audio
    /// at once is read in batches, each merged in as its audio is deleted. Returns the lines now in the file.
    @discardableResult
    public static func merge(_ new: [FeatureLine], into url: URL, order: [String]) throws -> Int {
        var byID: [String: FeatureLine] = [:]
        if FileManager.default.fileExists(atPath: url.path) {
            for line in try read(url) { byID[line.id] = line }
        }
        for line in new { byID[line.id] = line }
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let merged = byID.values.sorted { a, b in
            let (ra, rb) = (rank[a.id] ?? Int.max, rank[b.id] ?? Int.max)
            return ra != rb ? ra < rb : a.id < b.id
        }
        try write(merged, to: url)
        return merged.count
    }
}
