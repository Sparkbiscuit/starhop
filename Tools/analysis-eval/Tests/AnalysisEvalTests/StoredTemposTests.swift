import AnalysisEval
import Foundation
import StarhopAnalysis
import Testing

/// The stored-tempo table: the app's preview gate (`Analyzer.keepsPreviewTempo`) over hand-made lines.
@Suite("analysis-eval: stored tempos")
struct StoredTemposTests {
    @Test("Counts what the gate keeps and withholds, and which side each wrong and right tempo lands on")
    func counts() throws {
        let c = ScoringTests.key(0, .major)
        let sure = Analyzer.minPreviewTempoConfidence + 0.1
        let weak = Analyzer.minPreviewTempoConfidence - 0.1
        // (id, truth, read, confidence, split)
        let cases: [(String, Double, Double, Double, String)] = [
            ("right-sure", 128, 128, sure, "tuning"),
            ("half-sure", 128, 64, sure, "tuning"), // folded: stored, wrong strict only
            ("wrong-sure", 128, 176, sure, "tuning"), // Strobe's kind: stored and wrong
            ("wrong-weak", 126, 89, weak, "tuning"), // Opus's kind: withheld
            ("right-weak", 135, 135, weak, "heldout"), // withheld though right
            ("none", 120, 0, 0, "heldout"), // no tempo: withheld, wrong
        ]
        var lines: [FeatureLine] = []
        var labels: [Label] = []
        for (id, truth, read, confidence, split) in cases {
            var line = try ScoringTests.line(id, bpm: read, key: c)
            line.bpmConfidence = confidence
            lines.append(line)
            labels.append(ScoringTests.label(id, bpm: truth, split: split))
        }
        labels.append(ScoringTests.label("no-bpm", bpm: nil))
        lines.append(try ScoringTests.line("no-bpm", bpm: 120, key: c))
        let scoring = Scoring(labels: LabelSet(set: "t", kind: .preview, about: "", tracks: labels), lines: lines)

        let all = scoring.storedTempos()
        #expect(all.n == 6, "the song without a counted tempo isn't counted")
        #expect(all.stored == 3)
        #expect(all.storedStrictWrong == 2)
        #expect(all.storedFoldedWrong == 1)
        #expect(all.withheld == 3)
        #expect(all.withheldStrict == 1)
        let tuning = scoring.storedTempos(split: "tuning")
        #expect(tuning.n == 4 && tuning.stored == 3 && tuning.withheld == 1 && tuning.withheldStrict == 0)

        let report = Report.render(scoring)
        #expect(report.contains("Stored tempos"))
        #expect(report.contains("stored and wrong, strict"))
        let files = Scoring(labels: LabelSet(set: "t", kind: .file, about: "", tracks: labels), lines: lines)
        #expect(!Report.render(files).contains("Stored tempos"), "whole files keep every tempo they read")
    }
}
