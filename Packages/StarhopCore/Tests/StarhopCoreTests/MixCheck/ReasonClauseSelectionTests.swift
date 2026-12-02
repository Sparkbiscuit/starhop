import Testing
@testable import StarhopCore

struct ReasonClauseSelectionTests {
    let candidates = ReasonClauseSelection.candidates(
        reasons: ["trick", "a very long middle", "key", "energy"],
        basis: ["partial", "estimated"]
    )

    @Test func keepsTheBasisAtTheEndAndTriesLaterClauses() {
        let fit = candidates.first { $0.joined(separator: ", ").count <= 30 }
        #expect(fit == ["trick", "key", "partial", "estimated"])
        #expect(candidates.first == ["trick", "a very long middle", "key", "energy", "partial", "estimated"])
    }

    @Test func keepsTheOpeningAndUsesAnEmptyFallback() {
        #expect(candidates.first { $0.joined(separator: ", ").count <= 5 } == ["trick"])
        #expect(candidates.first { $0.joined(separator: ", ").count <= 4 } == [])
        #expect(ReasonClauseSelection.candidates(reasons: [], basis: ["estimated"]) == [["estimated"], []])
    }
}
