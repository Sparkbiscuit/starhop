import CoreML
import Foundation
import os
import StarhopCore

/// The key reranker (docs/plans/analyzer.md, 3.5; `Tools/analysis-train/MODEL.md`): a small network that
/// reads a whole file's `KeyFeatures` and says which of the template's top keys is right. Trained by
/// `Tools/analysis-train/train_key.py` and installed by its `export.sh --install` as a compiled Core ML model
/// in this package's resources.
///
/// **Loading.** Once, on first use (`bundled`), on the CPU only: one prediction per file is far too small
/// for the GPU or the Neural Engine to pay, and the CPU gives the same numbers everywhere. A model that's
/// missing, won't load or isn't the shape this code expects gives nil, and the whole-file key is then the
/// template order, as before version 5: never a crash, never a blank key.
///
/// Safe to share: predictions take a lock (Core ML doesn't promise more), and one takes well under a
/// millisecond (the test's 100 take 25 ms with the reading of their file).
public final class KeyReranker: @unchecked Sendable {
    /// The resource's name in this package (`<name>.mlmodelc`).
    public static let resourceName = "KeyReranker"
    public static let inputName = "keyFeatures"
    public static let outputName = "keyProbabilities"
    public static let inputCount = 61
    public static let outputCount = 24
    /// How many of the template's keys it may reorder: the winner always comes from the template's top five.
    public static let reordered = 5

    /// Where this package installs the compiled model, nil if it's missing.
    static var bundledURL: URL? {
        Bundle.module.url(forResource: resourceName, withExtension: "mlmodelc")
    }

    /// The installed model, or nil when it can't be used (then the template order stands).
    public static let bundled: KeyReranker? = {
        let reranker = KeyReranker(contentsOf: bundledURL)
        if reranker == nil {
            Logger(subsystem: "app.starhop.analysis", category: "KeyReranker")
                .error("The key reranker didn't load; whole-file keys use the template order")
        }
        return reranker
    }()

    /// `Analyzer.version` the model was trained for, from its metadata (`analyzerVersion`).
    public let analyzerVersion: Int?
    private let model: MLModel
    private let lock = NSLock()

    /// The compiled model at `url`, on the CPU. Nil when there's no URL, the model doesn't load, or its input
    /// and output aren't the 61 and 24 numbers this code feeds and reads.
    public init?(contentsOf url: URL?) {
        guard let url else { return nil }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        guard let model = try? MLModel(contentsOf: url, configuration: configuration) else { return nil }
        let description = model.modelDescription
        guard let input = description.inputDescriptionsByName[Self.inputName]?.multiArrayConstraint,
              input.shape.map(\.intValue).reduce(1, *) == Self.inputCount,
              let output = description.outputDescriptionsByName[Self.outputName]?.multiArrayConstraint,
              output.shape.map(\.intValue).reduce(1, *) == Self.outputCount
        else { return nil }
        let metadata = description.metadata[.creatorDefinedKey] as? [String: String]
        analyzerVersion = metadata?["analyzerVersion"].flatMap { Int($0) }
        self.model = model
    }

    /// The model's 24 probabilities (the 12 major keys from C, then the 12 minor), or nil when the features
    /// aren't 61 finite numbers or Core ML fails.
    public func probabilities(_ features: KeyFeatures) -> [Double]? {
        let inputs = features.modelInputs
        guard inputs.count == Self.inputCount, inputs.allSatisfy(\.isFinite),
              let array = try? MLMultiArray(shape: [NSNumber(value: Self.inputCount)], dataType: .float32)
        else { return nil }
        for (i, value) in inputs.enumerated() { array[i] = NSNumber(value: value) }
        guard let provider = try? MLDictionaryFeatureProvider(dictionary: [Self.inputName: MLFeatureValue(multiArray: array)])
        else { return nil }
        let prediction = lock.withLock { try? model.prediction(from: provider) }
        guard let out = prediction?.featureValue(for: Self.outputName)?.multiArrayValue, out.count == Self.outputCount
        else { return nil }
        let probabilities = (0..<out.count).map { out[$0].doubleValue }
        return probabilities.allSatisfy(\.isFinite) ? probabilities : nil
    }
}

extension KeyFeatures {
    /// The reranker's 61 inputs in the plan's order: chroma, bass chroma, the 24 template scores, chroma
    /// spread, tuning strength (`Tools/analysis-train/keydata.py`, FEATURE_ORDER).
    public var modelInputs: [Double] {
        chroma + bassChroma + templateScores + chromaSpread + [tuningStrength]
    }
}

extension Key {
    /// The whole-file key from its pooled template scores: the template's estimate, with its top five
    /// reordered by the reranker when there is one and it answers. The one function both `Windows.pool` and
    /// `FullTrackAnalyzer.rankKey` call, so the harness ranks a cached line as the pipeline ranks audio.
    static func wholeFile(_ features: KeyFeatures?, scores: [Double], reranker: KeyReranker?) -> Estimate {
        let template = estimate(scores: scores)
        guard template.confidence > 0, let features, let probabilities = reranker?.probabilities(features) else {
            return template
        }
        return reranked(scores: scores, probabilities: probabilities)
    }

    /// The template order's first `KeyReranker.reordered` keys in the model's order (ties keep the template's),
    /// best first. The confidence maps the winner's share of those five keys' probability, 0.2 (no
    /// preference) to 1, onto 0.45 to 0.75, the template's band (a ranking signal, not a probability; the UI
    /// shows none). The candidates are the first three, each scored by its share. Python's `reranked`
    /// (`train_key.py`) is the same order.
    static func reranked(scores: [Double], probabilities: [Double]) -> Estimate {
        let head = Array(templateOrder(scores).prefix(KeyReranker.reordered))
        func probability(_ key: MusicalKey) -> Double {
            probabilities[key.tonic + (key.mode == .minor ? 12 : 0)]
        }
        let ordered = stableSorted(head) { probability($0) > probability($1) }
        let total = head.map(probability).reduce(0, +)
        let share: (MusicalKey) -> Double = { total > 0 ? probability($0) / total : 1 / Double(head.count) }
        let floor = 1 / Double(head.count)
        let lift = max(0, min(1, (share(ordered[0]) - floor) / (1 - floor)))
        return Estimate(
            key: ordered[0], confidence: 0.45 + 0.3 * lift,
            candidates: ordered.prefix(3).map { KeyCandidate(key: $0, score: round3(share($0))) }
        )
    }

    /// All 24 keys in the template's order, best first, ties as `estimate(scores:)` breaks them.
    static func templateOrder(_ scores: [Double]) -> [MusicalKey] {
        var all: [(key: MusicalKey, score: Double)] = []
        for t in 0..<12 {
            all.append((MusicalKey(tonic: t, mode: .major), scores[t]))
            all.append((MusicalKey(tonic: t, mode: .minor), scores[12 + t]))
        }
        return stableSorted(all) { $0.score > $1.score }.map(\.key)
    }
}

extension FullTrackAnalyzer {
    /// A whole file's key, as `analyze` ranks it, from the numbers behind it.
    public struct RankedKey: Sendable, Hashable {
        public var key: MusicalKey
        /// As `AnalysisResult.keyConfidence`: 0 when there's no key.
        public var confidence: Double
        /// The best first, three of them.
        public var candidates: [KeyCandidate]
    }

    /// The key `analyze` answers for a file whose pooled numbers are `features`: their template scores ranked,
    /// the top five reordered by `reranker`. For the evaluation harness, which ranks cached feature lines with
    /// this build's code (Tools/analysis-eval, The limit).
    public static func rankKey(_ features: KeyFeatures, reranker: KeyReranker? = KeyReranker.bundled) -> RankedKey {
        let estimate = Key.wholeFile(features, scores: features.templateScores, reranker: reranker)
        return RankedKey(key: estimate.key, confidence: round3(estimate.confidence), candidates: estimate.candidates)
    }
}
