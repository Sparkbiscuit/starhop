import Foundation
import Testing
@testable import StarhopCore

/// The Try Next widget's pairs (docs/design/widgets.md, Afternoon rulings, b).
@Suite("Try Next picks: untried, most-used first, Should work first, no song twice")
struct TryNextPicksTests {
    static func song(_ id: String, bpm: Double, key: String, deleted: Bool = false) -> Song {
        MixCheckTests.song(id, bpm: bpm, key: key, deleted: deleted)
    }

    static func link(_ from: String, _ to: String) -> Transition {
        Transition(from: from, to: to, status: .tested, createdAt: MixCheckTests.epoch)
    }

    static func picks(_ songs: [Song], _ transitions: [Transition] = [], limit: Int = 7) -> [TryNextPicks.Pick] {
        let graph = TransitionGraph(transitions)
        return TryNextPicks.picks(songs: songs, graph: graph, context: MixCheck.Context(graph: graph), limit: limit)
    }

    static func rank(_ band: MixBand) -> Int {
        TryNextPicks.bands.firstIndex(of: band) ?? .max
    }

    @Test("No library, or one song, has nothing to pick")
    func nothingToPick() {
        #expect(Self.picks([]).isEmpty)
        #expect(Self.picks([Self.song("a", bpm: 126, key: "8A")]).isEmpty)
    }

    @Test("Up to seven pairs, and no song in two of them")
    func sevenWithoutRepeats() {
        let songs = (0..<20).map { Self.song("s\($0)", bpm: 126, key: "8A") }
        let picks = Self.picks(songs)
        #expect(picks.count == 7)
        let ids = picks.flatMap { [$0.from.id, $0.into.id] }
        #expect(Set(ids).count == ids.count)
        #expect(Self.picks(songs, limit: 3).count == 3)
        #expect(Self.picks(songs, limit: 0).isEmpty)
    }

    @Test("A pair that's already a transition is never picked")
    func untriedOnly() {
        let songs = [Self.song("a", bpm: 126, key: "8A"), Self.song("b", bpm: 126, key: "8A"), Self.song("c", bpm: 127, key: "9A")]
        let picks = Self.picks(songs, [Self.link("a", "b")])
        #expect(!picks.isEmpty)
        for pick in picks {
            #expect(!(pick.from.id == "a" && pick.into.id == "b"))
        }
        // The other way round hasn't been tried, so it can be.
        let both = Self.picks(songs, [Self.link("a", "b"), Self.link("a", "c"), Self.link("c", "a")])
        #expect(both.allSatisfy { !($0.from.id == "a" && ["b", "c"].contains($0.into.id)) && !($0.from.id == "c" && $0.into.id == "a") })
    }

    @Test("Pairs start from the songs in the most transitions")
    func mostUsedFirst() {
        let songs = ["a", "b", "c", "d", "e", "f"].map { Self.song($0, bpm: 126, key: "8A") }
        // "e" is in three transitions, "f" in one, the rest in none.
        let picks = Self.picks(songs, [Self.link("e", "a"), Self.link("b", "e"), Self.link("e", "f")])
        #expect(picks.first?.from.id == "e")
        #expect(picks.first?.into.id != "a")
        #expect(picks.first?.into.id != "f")
    }

    @Test("Should work before Needs a trick, and only bands that fit")
    func shouldWorkFirst() {
        // The most used pair needs a trick (a 9% jump in tempo); the quieter one should work.
        let songs = [
            Self.song("a", bpm: 120, key: "8A"), Self.song("b", bpm: 131, key: "8A"),
            Self.song("c", bpm: 100, key: "3B"), Self.song("d", bpm: 100, key: "3B"),
        ]
        let picks = Self.picks(songs, [Self.link("x", "a"), Self.link("y", "a"), Self.link("z", "b")])
        let bands = picks.map(\.result.band)
        #expect(bands.contains(.shouldWork))
        #expect(bands.contains(.needsTrick))
        #expect(bands.allSatisfy { $0.isFit })
        #expect(bands.map(Self.rank) == bands.map(Self.rank).sorted())
        #expect(picks.first.map { [$0.from.id, $0.into.id].sorted() } == ["c", "d"])
    }

    @Test("Deleted songs are never picked")
    func deletedLeftOut() {
        let songs = [Self.song("a", bpm: 126, key: "8A"), Self.song("b", bpm: 126, key: "8A", deleted: true), Self.song("c", bpm: 126, key: "8A")]
        let picks = Self.picks(songs)
        #expect(picks.count == 1)
        #expect(picks.allSatisfy { $0.from.id != "b" && $0.into.id != "b" })
    }

    @Test("The same library picks the same pairs")
    func stable() {
        let songs = (0..<12).map { Self.song("s\($0)", bpm: Double(118 + $0), key: ["8A", "9A", "8B"][$0 % 3]) }
        let first = Self.picks(songs).map { "\($0.from.id)>\($0.into.id)" }
        let second = Self.picks(songs.reversed()).map { "\($0.from.id)>\($0.into.id)" }
        #expect(first == second)
        #expect(!first.isEmpty)
    }
}
