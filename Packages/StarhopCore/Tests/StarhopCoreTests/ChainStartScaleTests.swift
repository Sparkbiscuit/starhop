import Foundation
import Testing
@testable import StarhopCore

/// ChainStartRandom: random graphs that depend only on their seed, so a failure can be run again.
private struct ChainStartRandom: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Random libraries for `chainStart`, shaped like a DJ's: most transitions run forward through the songs
/// (sets build), some run back (loops), some are mashups, and some songs have none.
private enum RandomLibrary {
    static func songIDs(_ count: Int) -> [String] {
        (0..<count).map { "am:\($0)" }
    }

    static func transitions(songs: Int, links: Int, backwards: Double, mashups: Double, using rng: inout ChainStartRandom) -> [Transition] {
        let epoch = Date(timeIntervalSince1970: 0)
        return (0..<links).map { n in
            let a = Int.random(in: 0..<songs, using: &rng)
            let span = Int.random(in: 1...max(1, songs / 20), using: &rng)
            let forward = Double.random(in: 0..<1, using: &rng) >= backwards
            let b = forward ? min(songs - 1, a + span) : Int.random(in: 0..<songs, using: &rng)
            let kind: TransitionKind = Double.random(in: 0..<1, using: &rng) < mashups ? .mashup : .transition
            return Transition(
                from: "am:\(a)", to: "am:\(b)", kind: kind, rating: Rating(Int.random(in: 0...5, using: &rng)),
                createdAt: epoch.addingTimeInterval(Double(n))
            )
        }
    }
}

extension TransitionGraph {
    /// The implementation `chainStart` had until 2026-11-18: one breadth-first search per song. Kept here as
    /// the reference the faster one has to agree with, ties included.
    func chainStartByBreadthFirstSearch(among songIDs: some Sequence<String>) -> String? {
        var best: String?
        var bestScore = -Double.infinity
        for id in songIDs {
            var seen: Set<String> = [id]
            var queue = [id]
            var head = 0
            while head < queue.count {
                let u = queue[head]
                head += 1
                for edge in outEdges(u) where edge.transition.kind != .mashup && !seen.contains(edge.to) {
                    seen.insert(edge.to)
                    queue.append(edge.to)
                }
            }
            let d = degree(of: id)
            let score = Double(seen.count * 2) + Double(d.outgoing) - Double(d.incoming) * 0.5
            if score > bestScore {
                bestScore = score
                best = id
            }
        }
        return best
    }
}

@Suite("TransitionGraph.chainStart at scale")
struct ChainStartScaleTests {
    @Test("2,000 songs and 10,000 transitions, inside the time budget")
    func timing() {
        var rng = ChainStartRandom(seed: 2026_11_18)
        let songs = RandomLibrary.songIDs(2_000)
        let graph = TransitionGraph(RandomLibrary.transitions(songs: 2_000, links: 10_000, backwards: 0.1, mashups: 0.05, using: &rng))
        let clock = ContinuousClock()
        var start: String?
        let elapsed = clock.measure { start = graph.chainStart(among: songs) }
        print("chainStart: 2,000 songs, 10,000 transitions: \(elapsed)")
        #expect(start != nil)
        // A debug build on a Mac shared with other builds; the per-song search took seconds here.
        #expect(elapsed < .milliseconds(500), "\(elapsed)")
    }

    /// Random libraries, small and loopy enough for many ties, with songs the graph doesn't know and songs
    /// named twice in `songIDs`, in a shuffled order.
    @Test("Agrees with one search per song on 600 random libraries, ties included", arguments: 0..<6)
    func agreesWithSearch(batch: Int) {
        var rng = ChainStartRandom(seed: UInt64(1_000 + batch))
        for _ in 0..<100 {
            let songs = Int.random(in: 1...40, using: &rng)
            let links = Int.random(in: 0...(songs * 3), using: &rng)
            let transitions = RandomLibrary.transitions(
                songs: songs, links: links, backwards: Double.random(in: 0...1, using: &rng),
                mashups: Double.random(in: 0...0.4, using: &rng), using: &rng
            )
            let graph = TransitionGraph(transitions)
            var ids = RandomLibrary.songIDs(songs) + ["local:unlinked", "am:0"]
            ids.shuffle(using: &rng)
            ids = Array(ids.prefix(Int.random(in: 0...ids.count, using: &rng)))
            #expect(graph.chainStart(among: ids) == graph.chainStartByBreadthFirstSearch(among: ids), "\(transitions.map { "\($0.from)>\($0.to) \($0.kind)" })")
        }
    }

    @Test("Every song's reach matches one search from it, on big random libraries", arguments: [0.0, 0.1, 0.5, 1.0])
    func reachMatchesSearch(backwards: Double) {
        var rng = ChainStartRandom(seed: 77)
        // More than one block of 4,096 songs, so the blocks are checked too.
        let songs = 5_000
        let graph = TransitionGraph(RandomLibrary.transitions(songs: songs, links: 9_000, backwards: backwards, mashups: 0.05, using: &rng))
        let reach = graph.reachableCounts()
        for id in graph.nodes.shuffled(using: &rng).prefix(150) {
            var seen: Set<String> = [id]
            var queue = [id]
            var head = 0
            while head < queue.count {
                let u = queue[head]
                head += 1
                for edge in graph.outEdges(u) where edge.transition.kind != .mashup && seen.insert(edge.to).inserted {
                    queue.append(edge.to)
                }
            }
            #expect(reach[id] == seen.count, "\(id)")
        }
    }

    @Test("A run of 10,000 transitions doesn't overflow the stack, and its first song wins")
    func longRun() {
        let epoch = Date(timeIntervalSince1970: 0)
        let ids = RandomLibrary.songIDs(10_001)
        let graph = TransitionGraph(zip(ids, ids.dropFirst()).map { Transition(from: $0, to: $1, createdAt: epoch) })
        #expect(graph.chainStart(among: ids.reversed()) == "am:0")
        #expect(graph.reachableCounts()["am:0"] == 10_001)
    }
}
