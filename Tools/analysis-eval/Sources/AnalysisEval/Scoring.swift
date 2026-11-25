import Foundation
import StarhopCore

/// How an estimated key stands to the truth: the MIREX relations, worked out as web/tools/analyzer-eval/eval.ts does.
public enum MirexRelation: String, Codable, Sendable, CaseIterable {
    case exact, fifth, relative, parallel, wrong

    /// MIREX weighting: 1 exact, 0.5 a fifth, 0.3 the relative, 0.2 the parallel.
    public var weight: Double {
        switch self {
        case .exact: 1
        case .fifth: 0.5
        case .relative: 0.3
        case .parallel: 0.2
        case .wrong: 0
        }
    }

    /// The spec's clash: not exact, relative or a fifth. A parallel key counts as a clash.
    public var isClash: Bool {
        self == .parallel || self == .wrong
    }

    public init(estimate: MusicalKey, truth: MusicalKey) {
        if estimate == truth {
            self = .exact
            return
        }
        let d = (estimate.tonic - truth.tonic + 12) % 12
        if estimate.mode == truth.mode, d == 7 || d == 5 {
            self = .fifth
        } else if estimate.mode != truth.mode, truth.mode == .major, d == 9 {
            self = .relative
        } else if estimate.mode != truth.mode, truth.mode == .minor, d == 3 {
            self = .relative
        } else if estimate.mode != truth.mode, d == 0 {
            self = .parallel
        } else {
            self = .wrong
        }
    }
}

/// A tempo against the published one.
public enum BPMVerdict: String, Codable, Sendable {
    /// Within 2% as detected.
    case strict
    /// Within 2% only at double or half the detected tempo.
    case folded
    case wrong

    public static let tolerance = 0.02

    public init(estimate: Double, truth: Double) {
        func within(_ a: Double) -> Bool { abs(a - truth) / truth <= Self.tolerance }
        if within(estimate) {
            self = .strict
        } else if within(estimate * 2) || within(estimate * 0.5) {
            self = .folded
        } else {
            self = .wrong
        }
    }

    /// Counts toward "within 2%, folded": strict also does.
    public var isFolded: Bool {
        self != .wrong
    }
}

/// What a wrong tempo is: the detected tempo against the published one, by the ratio between them. `correct` is
/// within 2% (the metric's own tolerance); each other class is a simple ratio within 4% of it (a mis-locked
/// peak is rarely exact). `other` is everything else, and the songs table lists each one's ratio.
public enum TempoError: String, Codable, Sendable, CaseIterable {
    case correct
    /// Double and half: an octave.
    case double = "x2"
    case half = "x1/2"
    case threeHalves = "x3/2"
    case twoThirds = "x2/3"
    case fourThirds = "x4/3"
    case threeQuarters = "x3/4"
    case other

    public static let correctTolerance = 0.02
    public static let ratioTolerance = 0.04

    /// The ratio each class stands for, `correct` excluded.
    var ratio: Double? {
        switch self {
        case .correct, .other: nil
        case .double: 2
        case .half: 0.5
        case .threeHalves: 1.5
        case .twoThirds: 2.0 / 3
        case .fourThirds: 4.0 / 3
        case .threeQuarters: 0.75
        }
    }

    /// `estimate / truth`. A detector that found no tempo (0) is `other`.
    public init(estimate: Double, truth: Double) {
        guard estimate > 0, truth > 0 else {
            self = .other
            return
        }
        let r = estimate / truth
        if abs(r - 1) <= Self.correctTolerance {
            self = .correct
            return
        }
        self = Self.allCases.first { kind in
            kind.ratio.map { abs(r / $0 - 1) <= Self.ratioTolerance } ?? false
        } ?? .other
    }
}

/// One labelled track joined with its features and judged.
public struct ScoredTrack: Sendable {
    public var label: Label
    public var line: FeatureLine
    /// Nil when the label has no counted tempo.
    public var verdict: BPMVerdict?
    /// What kind of error the tempo is, `correct` when it's within 2%. Nil when there's no counted tempo.
    public var tempoError: TempoError?
    /// Against the labelled key, confirmed or not. Nil when the label has no key. No key found is `.wrong`.
    public var relation: MirexRelation?
    /// The labelled key's place in the answer, 1 for the winner. Nil when it isn't among the candidates.
    public var keyRank: Int?

    public init(label: Label, line: FeatureLine) {
        self.label = label
        self.line = line
        verdict = label.countedBPM.map { BPMVerdict(estimate: line.bpm, truth: $0) }
        tempoError = label.countedBPM.map { TempoError(estimate: line.bpm, truth: $0) }
        if let truth = label.labelledKey {
            let ranked = line.rankedKeys
            relation = ranked.first.map { MirexRelation(estimate: $0, truth: truth) } ?? .wrong
            keyRank = ranked.firstIndex(of: truth).map { $0 + 1 }
        }
    }

    public var countsForKey: Bool {
        label.hasConfirmedKey
    }
}

/// The counts behind every metric for a group of tracks. Counts, not percentages, so recorded.json holds
/// exactly what was measured and a percentage can never drift from its count.
public struct Metrics: Codable, Sendable, Hashable {
    /// Tracks scored (labelled and with features).
    public var songs = 0
    /// With a counted tempo; within 2% as detected; within 2% at double or half too.
    public var bpmN = 0
    public var bpmStrict = 0
    public var bpmFolded = 0
    /// With a confirmed key: the headline key metrics. Exact, in the first two, in the first three.
    public var keyN = 0
    public var keyExact = 0
    public var keyTop2 = 0
    public var keyTop3 = 0
    /// The other relations among the confirmed keys. Exact is `keyExact`.
    public var fifth = 0
    public var relative = 0
    public var parallel = 0
    public var wrong = 0
    /// With any key label, confirmed or not (RESULTS.md's "all songs" row), and the exact ones.
    public var keyAllN = 0
    public var keyAllExact = 0

    public init() {}

    public init(_ tracks: [ScoredTrack]) {
        songs = tracks.count
        for t in tracks {
            if let verdict = t.verdict {
                bpmN += 1
                if verdict == .strict { bpmStrict += 1 }
                if verdict.isFolded { bpmFolded += 1 }
            }
            guard let relation = t.relation else { continue }
            keyAllN += 1
            if relation == .exact { keyAllExact += 1 }
            guard t.countsForKey else { continue }
            keyN += 1
            switch relation {
            case .exact: keyExact += 1
            case .fifth: fifth += 1
            case .relative: relative += 1
            case .parallel: parallel += 1
            case .wrong: wrong += 1
            }
            if let rank = t.keyRank {
                if rank <= 2 { keyTop2 += 1 }
                if rank <= 3 { keyTop3 += 1 }
            }
        }
    }

    public var clash: Int {
        parallel + wrong
    }

    /// 0 to 1 over the confirmed keys.
    public var mirex: Double {
        keyN == 0 ? 0 : (Double(keyExact) + 0.5 * Double(fifth) + 0.3 * Double(relative) + 0.2 * Double(parallel)) / Double(keyN)
    }

    /// A percentage (0 to 100) of `n`, nil when there's nothing to divide by.
    public static func percent(_ k: Int, of n: Int) -> Double? {
        n == 0 ? nil : 100 * Double(k) / Double(n)
    }

    public var bpmStrictPercent: Double? { Self.percent(bpmStrict, of: bpmN) }
    public var bpmFoldedPercent: Double? { Self.percent(bpmFolded, of: bpmN) }
    public var keyExactPercent: Double? { Self.percent(keyExact, of: keyN) }
    public var keyTop2Percent: Double? { Self.percent(keyTop2, of: keyN) }
    public var keyTop3Percent: Double? { Self.percent(keyTop3, of: keyN) }
    public var clashPercent: Double? { Self.percent(clash, of: keyN) }
}

/// How many of a group's counted tempos fall in each `TempoError` class.
public struct TempoErrors: Sendable, Hashable {
    public var counts: [TempoError: Int] = [:]
    public var n = 0

    public init(_ tracks: [ScoredTrack]) {
        for t in tracks {
            guard let kind = t.tempoError else { continue }
            counts[kind, default: 0] += 1
            n += 1
        }
    }

    public subscript(kind: TempoError) -> Int {
        counts[kind] ?? 0
    }
}

/// Analysis time over a group. Machine-dependent, so it's reported and never recorded or gated.
public struct Timing: Sendable, Hashable {
    public var n = 0
    public var meanAnalysisMs = 0.0
    public var maxAnalysisMs = 0.0
    public var meanDecodeMs = 0.0

    public init(_ tracks: [ScoredTrack]) {
        let analysis = tracks.compactMap(\.line.analysisMs)
        let decode = tracks.compactMap(\.line.decodeMs)
        n = analysis.count
        meanAnalysisMs = analysis.isEmpty ? 0 : analysis.reduce(0, +) / Double(analysis.count)
        maxAnalysisMs = analysis.max() ?? 0
        meanDecodeMs = decode.isEmpty ? 0 : decode.reduce(0, +) / Double(decode.count)
    }
}

/// A set's labels joined with its features.
public struct Scoring: Sendable {
    public var labels: LabelSet
    public var tracks: [ScoredTrack]
    /// Labelled tracks with no feature line: they aren't scored, and the report says so.
    public var missing: [Label]
    /// Feature lines whose id has no label.
    public var unlabelled: [String]
    public var lines: [FeatureLine]

    /// `lines` are scored with their keys as this build ranks them (`FeatureLine.rankedByThisBuild`).
    public init(labels: LabelSet, lines: [FeatureLine]) {
        self.labels = labels
        let lines = lines.map { $0.rankedByThisBuild() }
        self.lines = lines
        let byID = Dictionary(lines.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        tracks = labels.tracks.compactMap { label in byID[label.id].map { ScoredTrack(label: label, line: $0) } }
        missing = labels.tracks.filter { byID[$0.id] == nil }
        let known = Set(labels.tracks.map(\.id))
        unlabelled = lines.map(\.id).filter { !known.contains($0) }
    }

    public static func load(_ set: String, data: URL = EvalPaths.data, features: URL? = nil) throws -> Scoring {
        let labels = try LabelSet.load(set, data: data)
        return Scoring(labels: labels, lines: try FeatureFile.read(features ?? FeatureFile.url(set: set, data: data)))
    }

    /// A set whose labels live in a file of their own, outside `data/` (and outside the repo): the features
    /// default to `features.jsonl` beside the labels. Nothing of this is ever recorded.
    public static func load(labelsFile: URL, set: String? = nil, features: URL? = nil) throws -> Scoring {
        let labels = try LabelSet.load(file: labelsFile, expecting: set)
        let lines = try FeatureFile.read(features ?? labelsFile.deletingLastPathComponent().appending(path: "features.jsonl"))
        return Scoring(labels: labels, lines: lines)
    }

    /// The tracks the pooled numbers count: every one that isn't in a `train` split. A model trained on those
    /// would score itself.
    public var evaluated: [ScoredTrack] {
        tracks.filter { $0.label.split != Split.train }
    }

    /// Whether the set has songs a model trains on.
    public var hasTrain: Bool {
        tracks.contains { $0.label.split == Split.train }
    }

    public var all: Metrics {
        Metrics(evaluated)
    }

    public func metrics(split: String) -> Metrics {
        Metrics(tracks.filter { $0.label.split == split })
    }

    /// The tempo error classes over the evaluated songs, or one split's.
    public func tempoErrors(split: String? = nil) -> TempoErrors {
        TempoErrors(split.map { s in tracks.filter { $0.label.split == s } } ?? evaluated)
    }

    /// By genre over the evaluated songs, never the training ones.
    public func metrics(genre: String) -> Metrics {
        Metrics(evaluated.filter { $0.label.genre == genre })
    }

    /// What recorded.json keeps: pooled (the evaluated songs) and each split, with `train` when the set has one.
    public var recordable: [String: Metrics] {
        var scores = ["all": all, Split.tuning: metrics(split: Split.tuning), Split.heldout: metrics(split: Split.heldout)]
        if hasTrain { scores[Split.train] = metrics(split: Split.train) }
        return scores
    }

    /// What the cached lines were made with, when they all agree: "clip/audiotoolbox/v2".
    public var provenance: String {
        let kinds = Set(lines.map { "\($0.pipeline)/\($0.decoder)/v\($0.analyzerVersion)" })
        return kinds.sorted().joined(separator: ", ")
    }
}
