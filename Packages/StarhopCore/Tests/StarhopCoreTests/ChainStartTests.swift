import Foundation
import Testing
@testable import StarhopCore

@Suite("TransitionGraph.chainStart")
struct ChainStartTests {
    private func link(_ from: String, _ to: String, kind: TransitionKind = .transition, rating: Int = 0) -> Transition {
        Transition(from: from, to: to, kind: kind, rating: Rating(rating), createdAt: Date(timeIntervalSince1970: 0))
    }

    @Test("The start of the longest run wins over a song in its middle")
    func longestRun() {
        let graph = TransitionGraph([link("b", "c"), link("a", "b"), link("c", "d"), link("x", "y")])
        #expect(graph.chainStart(among: ["x", "c", "b", "a", "d", "y"]) == "a")
    }

    @Test("Mashups don't extend a run")
    func mashups() {
        // "m" reaches two songs only through mashups; "p" reaches two by transitions.
        let graph = TransitionGraph([
            link("m", "n", kind: .mashup), link("n", "o", kind: .mashup),
            link("p", "q"), link("q", "r"),
        ])
        #expect(graph.chainStart(among: ["m", "n", "o", "p", "q", "r"]) == "p")
    }

    @Test("The first song keeps a tie; no transitions starts on the first song; nothing gives nil")
    func ties() {
        let graph = TransitionGraph([link("a", "b"), link("c", "d")])
        #expect(graph.chainStart(among: ["c", "a", "b", "d"]) == "c")
        #expect(TransitionGraph([]).chainStart(among: ["s1", "s2"]) == "s1")
        #expect(TransitionGraph([]).chainStart(among: [String]()) == nil)
    }
}
