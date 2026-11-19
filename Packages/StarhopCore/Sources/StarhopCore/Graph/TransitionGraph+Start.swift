extension TransitionGraph {
    /// Where the map starts when there's no last focus: the song where the longest run of saved transitions
    /// begins (the web's first-focus pick in `web/src/views/MapView.tsx`).
    ///
    /// Each song scores twice the number of songs it reaches by transitions (mashups don't lead anywhere),
    /// plus its edges out, minus half its edges in, so a song that starts a long run beats one in its
    /// middle. The first song in `songIDs` keeps a tie, as the web keeps its first. Nil when `songIDs` is
    /// empty; a library with no transitions starts on its first song.
    ///
    /// The web searched from every song in turn, which took seconds on a big library. Here the counts come
    /// from `reachableCounts()`, once for the whole graph, and the scores and ties are the web's.
    public func chainStart(among songIDs: some Sequence<String>) -> String? {
        let reach = reachableCounts()
        var best: String?
        var bestScore = -Double.infinity
        for id in songIDs {
            let d = degree(of: id)
            let score = Double((reach[id] ?? 1) * 2) + Double(d.outgoing) - Double(d.incoming) * 0.5
            if score > bestScore {
                bestScore = score
                best = id
            }
        }
        return best
    }

    /// How many songs each song reaches by transitions, itself included (mashups don't lead anywhere), for
    /// every song in `nodes`. A song with no transitions reaches only itself.
    ///
    /// Songs that reach each other (a strongly connected component: a loop of transitions) reach the same
    /// songs, so each component is counted once. Tarjan's algorithm finds the components, each after every
    /// component it leads to, so a component's reach is its own songs plus the reach of the ones it leads to,
    /// kept as bitsets over the songs. To bound the memory on a big library, the songs are counted in blocks
    /// of 4,096, one pass each. The time is about edges × songs ÷ 64 word operations, against the web's
    /// edges × songs hashed lookups: a few milliseconds for 2,000 songs and 10,000 transitions.
    func reachableCounts() -> [String: Int] {
        let n = nodes.count
        guard n > 0 else { return [:] }
        var index: [String: Int] = [:]
        index.reserveCapacity(n)
        for (i, id) in nodes.enumerated() {
            index[id] = i
        }
        let adjacency: [[Int]] = nodes.map { id in
            outEdges(id).compactMap { edge in edge.transition.kind == .mashup ? nil : index[edge.to] }
        }
        let (component, componentCount) = Self.stronglyConnectedComponents(adjacency)

        // Songs laid out component by component, in the order Tarjan finished them.
        var start = [Int](repeating: 0, count: componentCount + 1)
        for c in component {
            start[c + 1] += 1
        }
        for c in 0..<componentCount {
            start[c + 1] += start[c]
        }

        // The components each one leads to, once each. Every one finished earlier, so it sits earlier.
        var successors = [[Int]](repeating: [], count: componentCount)
        var lastSeen = [Int](repeating: -1, count: componentCount)
        for c in 0..<componentCount {
            lastSeen[c] = c
        }
        var members = [[Int]](repeating: [], count: componentCount)
        for v in 0..<n {
            members[component[v]].append(v)
        }
        for c in 0..<componentCount {
            for v in members[c] {
                for w in adjacency[v] {
                    let d = component[w]
                    if lastSeen[d] != c {
                        lastSeen[d] = c
                        successors[c].append(d)
                    }
                }
            }
        }

        var counts = [Int](repeating: 0, count: componentCount)
        let blockBits = 4_096
        var low = 0
        while low < n {
            let high = min(n, low + blockBits)
            let words = (high - low + 63) / 64
            var bits = [UInt64](repeating: 0, count: componentCount * words)
            bits.withUnsafeMutableBufferPointer { bits in
                for c in 0..<componentCount {
                    // A component reaches only songs laid out up to its own last one.
                    guard start[c + 1] > low else { continue }
                    let base = c * words
                    let first = max(start[c], low), end = min(start[c + 1], high)
                    if first < end {
                        for position in first..<end {
                            let bit = position - low
                            bits[base + bit >> 6] |= 1 << UInt64(bit & 63)
                        }
                    }
                    for d in successors[c] where start[d + 1] > low {
                        let other = d * words
                        for w in 0..<words {
                            bits[base + w] |= bits[other + w]
                        }
                    }
                    var count = 0
                    for w in 0..<words {
                        count += bits[base + w].nonzeroBitCount
                    }
                    counts[c] += count
                }
            }
            low = high
        }

        var reach: [String: Int] = [:]
        reach.reserveCapacity(n)
        for v in 0..<n {
            reach[nodes[v]] = counts[component[v]]
        }
        return reach
    }

    /// The strongly connected components of a graph given as adjacency lists, by Tarjan's algorithm with an
    /// explicit stack (a long run of transitions would overflow the call stack). Components are numbered in
    /// the order they finish, so an edge between two components always runs from a higher number to a lower.
    static func stronglyConnectedComponents(_ adjacency: [[Int]]) -> (component: [Int], count: Int) {
        let n = adjacency.count
        var order = [Int](repeating: -1, count: n)
        var low = [Int](repeating: 0, count: n)
        var onStack = [Bool](repeating: false, count: n)
        var stack: [Int] = []
        var component = [Int](repeating: -1, count: n)
        var count = 0
        var next = 0
        var frames: [(node: Int, edge: Int)] = []

        for root in 0..<n where order[root] < 0 {
            order[root] = next
            low[root] = next
            next += 1
            stack.append(root)
            onStack[root] = true
            frames.append((root, 0))
            while let frame = frames.last {
                let v = frame.node
                if frame.edge < adjacency[v].count {
                    frames[frames.count - 1].edge += 1
                    let w = adjacency[v][frame.edge]
                    if order[w] < 0 {
                        order[w] = next
                        low[w] = next
                        next += 1
                        stack.append(w)
                        onStack[w] = true
                        frames.append((w, 0))
                    } else if onStack[w] {
                        low[v] = min(low[v], order[w])
                    }
                    continue
                }
                frames.removeLast()
                if let parent = frames.last?.node {
                    low[parent] = min(low[parent], low[v])
                }
                if low[v] == order[v] {
                    while let w = stack.popLast() {
                        onStack[w] = false
                        component[w] = count
                        if w == v { break }
                    }
                    count += 1
                }
            }
        }
        return (component, count)
    }
}
