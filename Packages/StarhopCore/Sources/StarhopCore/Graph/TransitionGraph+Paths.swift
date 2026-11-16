extension TransitionGraph {
    /// A route through saved transitions (the web's `Path`).
    public struct Path: Sendable, Hashable {
        /// Song IDs from start to end.
        public let nodes: [String]
        /// The edges between them; one fewer than `nodes`.
        public let edges: [Edge]
        /// The sum of `edgeCost` along the path. For `longestChain`, minus the chain's score.
        public let cost: Double

        public init(nodes: [String], edges: [Edge], cost: Double) {
            self.nodes = nodes
            self.edges = edges
            self.cost = cost
        }
    }

    /// Hops from every song that can reach `target`, following saved transitions forward (the web's
    /// `hopsTo`). The target itself is 0. A breadth-first search over incoming edges.
    public func hopsTo(_ target: String) -> [String: Int] {
        var distance: [String: Int] = [target: 0]
        var queue = [target]
        var head = 0
        while head < queue.count {
            let id = queue[head]
            head += 1
            for edge in inEdges(id) where distance[edge.from] == nil {
                distance[edge.from] = distance[id]! + 1
                queue.append(edge.from)
            }
        }
        return distance
    }

    /// An ordered pair of songs, for banning the edges between them. A pair, not the web's "a>b" string, so
    /// IDs that contain ">" can't collide.
    private struct SongPair: Hashable {
        let from: String
        let to: String
    }

    /// The web's `dijkstra`, line for line: a linear scan for the nearest open node (the first one wins a
    /// tie), relaxing with `<`, and nil when `to` is unreachable or is `from`.
    private func dijkstra(from: String, to: String, bannedEdges: Set<SongPair>, bannedNodes: Set<String>) -> Path? {
        var distance: [String: Double] = [from: 0]
        var previous: [String: Edge] = [:]
        var done: Set<String> = []
        var open = [from]
        while !open.isEmpty {
            var best = 0
            for i in open.indices.dropFirst() where distance[open[i]]! < distance[open[best]]! {
                best = i
            }
            let u = open.remove(at: best)
            if done.contains(u) { continue }
            done.insert(u)
            if u == to { break }
            for edge in outEdges(u) {
                if bannedNodes.contains(edge.to) || bannedEdges.contains(SongPair(from: edge.from, to: edge.to)) {
                    continue
                }
                let candidate = distance[u]! + Self.edgeCost(edge)
                if candidate < (distance[edge.to] ?? .infinity) {
                    distance[edge.to] = candidate
                    previous[edge.to] = edge
                    open.append(edge.to)
                }
            }
        }
        guard let cost = distance[to], from != to else { return nil }
        var edges: [Edge] = []
        var current = to
        while current != from {
            guard let edge = previous[current] else { return nil }
            edges.insert(edge, at: 0)
            current = edge.from
        }
        return Path(nodes: [from] + edges.map(\.to), edges: edges, cost: cost)
    }

    /// Yen's k shortest simple paths from `from` to `to` (the web's `bestPaths`), cheapest first. The cost
    /// prefers fewer hops, then higher-rated, tested transitions (`edgeCost`).
    ///
    /// Like the web, it always returns the shortest path when there is one, even for `k` below 1, and
    /// returns no paths when `from` is `to`. Candidates tied on cost keep the order they were found in.
    public func bestPaths(from: String, to: String, k: Int = 5) -> [Path] {
        guard let first = dijkstra(from: from, to: to, bannedEdges: [], bannedNodes: []) else { return [] }
        var accepted = [first]
        var candidates: [Path] = []
        var kIndex = 1
        while kIndex < k {
            let last = accepted[kIndex - 1]
            for i in 0..<(last.nodes.count - 1) {
                let spur = last.nodes[i]
                let rootNodes = Array(last.nodes[0...i])
                let rootEdges = Array(last.edges[0..<i])
                var bannedEdges: Set<SongPair> = []
                for path in accepted where path.nodes.count > i && Array(path.nodes[0...i]) == rootNodes {
                    // The web bans "a>undefined" when the path ends at i, which bans nothing.
                    if i + 1 < path.nodes.count {
                        bannedEdges.insert(SongPair(from: path.nodes[i], to: path.nodes[i + 1]))
                    }
                }
                let bannedNodes = Set(rootNodes.dropLast())
                guard let spurPath = dijkstra(from: spur, to: to, bannedEdges: bannedEdges, bannedNodes: bannedNodes) else {
                    continue
                }
                let total = Path(
                    nodes: Array(rootNodes.dropLast()) + spurPath.nodes,
                    edges: rootEdges + spurPath.edges,
                    // Summed in the web's order, root edges first from zero, then the spur's cost.
                    cost: rootEdges.reduce(0) { $0 + Self.edgeCost($1) } + spurPath.cost
                )
                if !accepted.contains(where: { $0.nodes == total.nodes }), !candidates.contains(where: { $0.nodes == total.nodes }) {
                    candidates.append(total)
                }
            }
            if candidates.isEmpty { break }
            // A stable sort by cost, as JavaScript's sort is.
            candidates = candidates.enumerated()
                .sorted { ($0.element.cost, $0.offset) < ($1.element.cost, $1.offset) }
                .map(\.element)
            accepted.append(candidates.removeFirst())
            kIndex += 1
        }
        return accepted
    }

    /// The longest chain of saved transitions from `start`, never revisiting a song or entering one in
    /// `avoid` (the web's `longestChain`). Each edge scores 10 plus its rating, so length wins and ratings
    /// break ties; the first chain found keeps a tie. The search is depth-first in edge order and stops
    /// exploring once `budget` has passed, as the web's does after `budgetMs`; on a big library the answer
    /// is the best found in time. `cost` is minus the score.
    ///
    /// The web recurses once per song on the chain. Here the same search runs on an explicit stack, because
    /// a frame per song overflows a background thread's 512 KB stack after a few hundred songs in a debug
    /// build (a couple of thousand in release) and crashes the app.
    public func longestChain(from start: String, budget: Duration = .milliseconds(40), avoid: Set<String> = []) -> Path {
        let clock = ContinuousClock()
        let started = clock.now
        var best = Path(nodes: [start], edges: [], cost: 0)
        var bestScore = 0
        var path = [start]
        var edges: [Edge] = []
        var seen = avoid.union([start])
        var score = 0
        // One entry per song on the current chain: its edges out, and the next one to try. Every entry but
        // the first was reached by the matching edge in `edges`.
        var stack: [(edges: [Edge], next: Int)] = []

        /// The web's `dfs(u)` on reaching a song: false when the budget has run out.
        func reach(_ u: String) -> Bool {
            if clock.now - started > budget { return false }
            let s = edges.count * 10 + score
            if s > bestScore {
                bestScore = s
                best = Path(nodes: path, edges: edges, cost: -Double(s))
            }
            stack.append((outEdges(u), 0))
            return true
        }

        guard reach(start) else { return best }
        while let top = stack.indices.last {
            let candidates = stack[top].edges
            var i = stack[top].next
            while i < candidates.count, seen.contains(candidates[i].to) {
                i += 1
            }
            guard i < candidates.count else {
                // Every edge out of this song is tried: step back along the edge that reached it.
                stack.removeLast()
                if let edge = edges.popLast() {
                    seen.remove(edge.to)
                    path.removeLast()
                    score -= edge.transition.rating.value
                }
                continue
            }
            stack[top].next = i + 1
            let edge = candidates[i]
            seen.insert(edge.to)
            path.append(edge.to)
            edges.append(edge)
            score += edge.transition.rating.value
            // Time only moves on, so once the budget has run out the web's search just unwinds without
            // touching `best`. Stopping here gives the same answer.
            if !reach(edge.to) { break }
        }
        return best
    }
}
