import Foundation
import Testing
@testable import StarhopCore

/// The Try Next widget with no picks: "every pair is already a transition" only when it's true.
@Suite("Try Next shortfall: all tried only when two songs can be compared")
struct TryNextShortfallTests {
    static func song(_ id: String, bpm: Double? = nil, key: String? = nil, deleted: Bool = false) -> Song {
        MixCheckTests.song(id, bpm: bpm, key: key, deleted: deleted)
    }

    @Test("Songs with no key or BPM yet are still being read")
    func stillReading() {
        #expect(TryNextPicks.shortfall(songs: []) == .stillReading)
        let bare = (0..<5).map { Self.song("s\($0)") }
        #expect(TryNextPicks.shortfall(songs: bare) == .stillReading)
        // A key with no BPM, or a BPM with no key, can't be compared either.
        let half = [Self.song("a", bpm: 126), Self.song("b", key: "8A"), Self.song("c", bpm: 124), Self.song("d", key: "9A")]
        #expect(TryNextPicks.comparableCount(in: half) == 0)
        #expect(TryNextPicks.shortfall(songs: half) == .stillReading)
    }

    @Test("One song with both is still not enough; two are")
    func twoAreEnough() {
        let one = [Self.song("a", bpm: 126, key: "8A"), Self.song("b"), Self.song("c", bpm: 120)]
        #expect(TryNextPicks.comparableCount(in: one) == 1)
        #expect(TryNextPicks.shortfall(songs: one) == .stillReading)
        let two = one + [Self.song("d", bpm: 127, key: "9A")]
        #expect(TryNextPicks.comparableCount(in: two) == 2)
        #expect(TryNextPicks.shortfall(songs: two) == .allTried)
    }

    @Test("A deleted song isn't comparable")
    func deletedDoesNotCount() {
        let songs = [Self.song("a", bpm: 126, key: "8A"), Self.song("b", bpm: 127, key: "8A", deleted: true)]
        #expect(TryNextPicks.comparableCount(in: songs) == 1)
        #expect(TryNextPicks.shortfall(songs: songs) == .stillReading)
    }

    @Test("Where there are picks the shortfall is never asked; where two songs are linked it's all tried")
    func allTriedWhenEveryPairIsATransition() {
        let a = Self.song("a", bpm: 126, key: "8A")
        let b = Self.song("b", bpm: 126, key: "8A")
        let graph = TransitionGraph([TryNextPicksTests.link("a", "b"), TryNextPicksTests.link("b", "a")])
        let picks = TryNextPicks.picks(songs: [a, b], graph: graph, context: MixCheck.Context(graph: graph))
        #expect(picks.isEmpty)
        #expect(TryNextPicks.shortfall(songs: [a, b]) == .allTried)
    }
}
