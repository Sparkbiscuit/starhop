import Foundation
import StarhopCore
import Testing
@testable import StarhopAnalysis

// The key reranker as the app loads it (docs/plans/analyzer.md, step 7): the installed model is the one
// Tools/analysis-train trained for this version, it gives Python's numbers, it stays small, and when it can't
// be used the whole-file key is the template order, never a crash or a blank key.

/// `Tools/analysis-train/export.sh --install` copies the model's 100 reference examples here.
private struct Reference: Decodable {
    var input: String
    var output: String
    var analyzerVersion: Int
    var inputs: [[Double]]
    var outputs: [[Double]]

    static func load() throws -> Reference {
        let url = try #require(Bundle.module.url(forResource: "KeyReranker-reference", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(Reference.self, from: Data(contentsOf: url))
    }
}

/// Features with the 61 numbers given, in `modelInputs` order.
private func features(_ x: [Double]) -> KeyFeatures {
    KeyFeatures(
        chroma: Array(x[0..<12]), bassChroma: Array(x[12..<24]), chromaSpread: Array(x[48..<60]),
        templateScores: Array(x[24..<48]), tuningStrength: x[60]
    )
}

/// A key's index in the model's output: the 12 major keys from C, then the 12 minor.
private func index(_ key: MusicalKey) -> Int {
    key.tonic + (key.mode == .minor ? 12 : 0)
}

@Suite("Key reranker")
struct KeyRerankerTests {
    @Test("The installed model loads on the CPU and was trained for this analyzer version")
    func bundled() throws {
        let reranker = try #require(KeyReranker.bundled)
        #expect(reranker.analyzerVersion == Analyzer.version)
        #expect(try Reference.load().analyzerVersion == Analyzer.version)
    }

    @Test("Core ML gives the Python model's probabilities on its 100 reference examples, within 1e-4")
    func referenceOutputs() throws {
        let reranker = try #require(KeyReranker.bundled)
        let reference = try Reference.load()
        #expect(reference.input == KeyReranker.inputName && reference.output == KeyReranker.outputName)
        #expect(reference.inputs.count == 100 && reference.outputs.count == 100)
        var worst = 0.0
        for (x, expected) in zip(reference.inputs, reference.outputs) {
            #expect(x.count == KeyReranker.inputCount)
            let p = try #require(reranker.probabilities(features(x)))
            #expect(features(x).modelInputs == x)
            #expect(p.count == KeyReranker.outputCount)
            for (a, b) in zip(p, expected) { worst = max(worst, abs(a - b)) }
        }
        #expect(worst < 1e-4, "worst difference \(worst)")
    }

    @Test("The installed model is under 500 KB, the plan's limit for every model together")
    func size() throws {
        let url = try #require(KeyReranker.bundledURL)
        let files = try #require(FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]))
        var bytes = 0
        for case let file as URL in files {
            bytes += (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        }
        #expect(bytes > 0 && bytes < 500_000, "\(bytes) bytes")
    }

    @Test("A model that's missing or isn't one loads as nil, and the key is then the template's")
    func loadFailure() async throws {
        #expect(KeyReranker(contentsOf: nil) == nil)
        let folder = ScratchFolder()
        defer { folder.remove() }
        #expect(KeyReranker(contentsOf: folder.file("KeyReranker.mlmodelc")) == nil)
        // A folder with the right name and nothing a model needs.
        let broken = folder.file("Broken.mlmodelc")
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try Data("not a model".utf8).write(to: broken.appending(path: "coremldata.bin"))
        #expect(KeyReranker(contentsOf: broken) == nil)

        // With no reranker, a whole file reads its key in the template order: a key, never blank.
        let reading = try await FullTrackAnalyzer.analyze(
            source: StubSource.samples(Synth.sixMinutes), tempoRange: Analyzer.defaultTempoRange, reranker: nil
        )
        let f = try #require(reading.keyFeatures)
        let template = Key.estimate(scores: f.templateScores)
        #expect(reading.result.key == template.key)
        #expect(reading.result.keyCandidates == template.candidates)
        #expect(reading.result.keyConfidence > 0)
        #expect(FullTrackAnalyzer.rankKey(f, reranker: nil).key == template.key)
    }

    @Test("Features that aren't 61 finite numbers get no prediction, and the template order stands")
    func badFeatures() throws {
        let reranker = try #require(KeyReranker.bundled)
        var x = try Reference.load().inputs[0]
        x[5] = .nan
        #expect(reranker.probabilities(features(x)) == nil)
        let short = KeyFeatures(chroma: [1], bassChroma: [], chromaSpread: [], templateScores: [], tuningStrength: 0)
        #expect(reranker.probabilities(short) == nil)
        let f = features(x)
        #expect(Key.wholeFile(f, scores: f.templateScores, reranker: reranker).key == Key.estimate(scores: f.templateScores).key)
    }

    @Test("The winner comes from the template's top five, in the model's order; the band is 0.45 to 0.75")
    func reorder() throws {
        // E minor's profile shape, so the template ranks a spread of keys.
        var chroma = [Double](repeating: 0.1, count: 12)
        chroma[4] = 1; chroma[7] = 0.8; chroma[11] = 0.9; chroma[2] = 0.4; chroma[9] = 0.3
        let scores = Key.templateScores(chroma)
        let order = Key.templateOrder(scores)
        #expect(order.count == 24 && Set(order).count == 24)
        #expect(order.first == Key.estimate(scores: scores).key)

        // The model prefers the template's fourth: it wins, and the others follow by probability.
        var p = [Double](repeating: 0.001, count: 24)
        p[index(order[3])] = 0.6
        p[index(order[0])] = 0.2
        p[index(order[2])] = 0.1
        let ranked = Key.reranked(scores: scores, probabilities: p)
        #expect(ranked.key == order[3])
        #expect(ranked.candidates.map(\.key) == [order[3], order[0], order[2]])
        #expect((0.45...0.75).contains(ranked.confidence))
        #expect(ranked.candidates[0].score > ranked.candidates[1].score)

        // A key the template ranks sixth can't win, however sure the model is.
        var outside = [Double](repeating: 0.01, count: 24)
        outside[index(order[5])] = 0.9
        let kept = Key.reranked(scores: scores, probabilities: outside)
        #expect(kept.key == order[0], "equal shares keep the template's order")
        #expect(!kept.candidates.map(\.key).contains(order[5]))
        #expect(abs(kept.confidence - 0.45) < 1e-9, "no preference among the five is the band's floor")

        // All of it on one key is the band's top.
        var sure = [Double](repeating: 0, count: 24)
        sure[index(order[1])] = 1
        let top = Key.reranked(scores: scores, probabilities: sure)
        #expect(top.key == order[1] && abs(top.confidence - 0.75) < 1e-9)
    }

    @Test("A reading with no pitch keeps no key, reranker or not")
    func noPitch() throws {
        let reranker = try #require(KeyReranker.bundled)
        let flat = KeyFeatures(
            chroma: [Double](repeating: 0, count: 12), bassChroma: [Double](repeating: 0, count: 12),
            chromaSpread: [Double](repeating: 0, count: 12), templateScores: [Double](repeating: 0, count: 24),
            tuningStrength: 0
        )
        #expect(FullTrackAnalyzer.rankKey(flat, reranker: reranker).confidence == 0)
    }

    @Test("rankKey over a reading's own features gives that reading's key: the harness ranks as the pipeline does")
    func harnessAgrees() async throws {
        let reading = try await FullTrackAnalyzer.analyze(source: StubSource.samples(Synth.sixMinutes), tempoRange: Analyzer.defaultTempoRange)
        let f = try #require(reading.keyFeatures)
        let ranked = FullTrackAnalyzer.rankKey(f)
        #expect(ranked.key == reading.result.key)
        #expect(ranked.confidence == reading.result.keyConfidence)
        #expect(ranked.candidates == reading.result.keyCandidates)
    }
}
