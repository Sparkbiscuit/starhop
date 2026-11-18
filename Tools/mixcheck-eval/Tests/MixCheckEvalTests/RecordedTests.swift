import Foundation
import MixCheckEval
import Testing

/// The CI gate the spec asks for: the mix check's hit@10 never drops below the last recorded run. Nick's
/// library is his own and gitignored, so on a Mac without it the test is skipped, not passed.
@Suite("mixcheck-eval: hit@10 holds")
struct RecordedTests {
    static var dataURL: URL {
        ProcessInfo.processInfo.environment["MIXCHECK_DATA"].map { URL(fileURLWithPath: $0) } ?? Evaluation.defaultData
    }

    @Test(
        "The mix check's hit@10 is at least the recorded value",
        .enabled(if: FileManager.default.fileExists(atPath: RecordedTests.dataURL.path))
    )
    func holds() throws {
        let recorded = try JSONDecoder().decode(Evaluation.Report.self, from: Data(contentsOf: Evaluation.recordURL))
        let report = Evaluation.run(
            try Evaluation.load(Self.dataURL), data: Self.dataURL.lastPathComponent, folds: recorded.folds,
            holdOut: recorded.holdOut, seed: recorded.seed
        )
        for ranker in [Evaluation.Ranker.mixCheck, .shipped] {
            let floor = try #require(recorded.score(ranker)).hitAt10
            let now = try #require(report.score(ranker)).hitAt10
            #expect(now >= floor - 1e-9, "\(ranker.rawValue) hit@10 fell from \(floor) to \(now)")
        }
    }

    @Test("A fold hides the same transitions every run")
    func repeatable() {
        var a = SplitMix64(seed: 7)
        var b = SplitMix64(seed: 7)
        #expect((0..<5).map { _ in a.next() } == (0..<5).map { _ in b.next() })
    }
}
