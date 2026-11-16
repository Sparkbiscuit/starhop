extension TransitionGraph {
    /// Weakly connected groups of linked songs, biggest first (the web's `components`). Each group lists
    /// songs in the web's discovery order (a stack, out edges before in edges), and groups of the same size
    /// keep the order of their first song in `nodes`.
    public func components() -> [[String]] {
        var seen: Set<String> = []
        var groups: [[String]] = []
        for node in nodes where !seen.contains(node) {
            var group: [String] = []
            var stack = [node]
            seen.insert(node)
            while let u = stack.popLast() {
                group.append(u)
                for edge in outEdges(u) + inEdges(u) {
                    for v in [edge.from, edge.to] where !seen.contains(v) {
                        seen.insert(v)
                        stack.append(v)
                    }
                }
            }
            groups.append(group)
        }
        return groups.enumerated()
            .sorted { $0.element.count != $1.element.count ? $0.element.count > $1.element.count : $0.offset < $1.offset }
            .map(\.element)
    }
}
