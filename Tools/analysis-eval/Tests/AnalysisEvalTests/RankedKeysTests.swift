import AnalysisEval
import Foundation
import StarhopAnalysis
import StarhopCore
import Testing

/// Cached whole-file lines are scored with their keys as this build ranks them, so the key reranker (and any
/// later ranking change) is measured with no audio (README, The limit).
@Suite("analysis-eval: keys ranked by this build")
struct RankedKeysTests {
    /// The first fma-keys line that carries features, from the committed cache.
    static func cachedFileLine() throws -> FeatureLine {
        let lines = try FeatureFile.read(FeatureFile.url(set: "fma-keys"))
        return try #require(lines.first { $0.keyFeatures != nil })
    }

    @Test("A file line's key is rankKey over its features, whatever the line was made with")
    func fileLine() throws {
        var line = try Self.cachedFileLine()
        let features = try #require(line.keyFeatures)
        // As if an older build had answered something else.
        line.key = MusicalKey(tonic: (line.key.tonic + 6) % 12, mode: line.key.mode)
        line.keyConfidence = 0.5
        line.keyCandidates = []
        let ranked = line.rankedByThisBuild()
        let expected = FullTrackAnalyzer.rankKey(features)
        #expect(ranked.key == expected.key)
        #expect(ranked.keyConfidence == expected.confidence)
        #expect(ranked.keyCandidates == expected.candidates)
        #expect(ranked.keyCandidates.count == 3)
        // Nothing else moves.
        #expect(ranked.bpm == line.bpm && ranked.energy == line.energy && ranked.keyFeatures == line.keyFeatures)
    }

    @Test("Scoring ranks the lines it's given; a line without features is as made")
    func scoringRanks() throws {
        let line = try Self.cachedFileLine()
        let labels = try LabelSet.load("fma-keys")
        let scoring = Scoring(labels: labels, lines: [line])
        #expect(scoring.lines.first?.key == FullTrackAnalyzer.rankKey(try #require(line.keyFeatures)).key)

        let clip = try #require(try FeatureFile.read(FeatureFile.url(set: "previews-71")).first)
        #expect(clip.keyFeatures == nil)
        #expect(clip.rankedByThisBuild() == clip)
    }

    @Test("With no reranker, a file line ranks in the template order")
    func templateOrder() throws {
        let line = try Self.cachedFileLine()
        let features = try #require(line.keyFeatures)
        let best = try #require(features.templateScores.indices.max { features.templateScores[$0] < features.templateScores[$1] })
        let ranked = line.rankedByThisBuild(reranker: nil)
        #expect(ranked.key == MusicalKey(tonic: best % 12, mode: best < 12 ? .major : .minor))
    }
}
