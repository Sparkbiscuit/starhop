extension TransitionGraph {
    /// Which way a tree grows from its root.
    public enum Direction: String, Sendable, Hashable, CaseIterable {
        /// Look-ahead: where the root can go next. The raw value starts every node key, as on the web.
        case outgoing = "out"
        /// Look-back: what leads into the root.
        case incoming = "in"
    }

    /// One place a song sits in a tree of paths (the web's `TreeNode`). A song can appear more than once,
    /// at different places.
    public struct TreeNode: Sendable, Hashable {
        /// A path-unique key: the direction, then each edge's transition ID, with "r" for a reversed edge,
        /// joined by "/". It's what `expanded` holds.
        public let key: String
        public let songID: String
        /// The edge that led here; nil at the root.
        public let edge: Edge?
        public let depth: Int
        public var children: [TreeNode]
        /// Branches not shown: past the depth limit, or over the cap for this depth.
        public var hidden: Int
        /// The songs those hidden branches lead to, in edge order.
        public var hiddenIDs: [String]
    }

    /// Every simple path out of (or into) `root`, depth-limited (the web's `buildTree`).
    ///
    /// `limits[d]` caps how many children show at depth `d` (the last limit carries on past the end, and
    /// with no limits the cap is 6); the rest are counted in `hidden`. A node whose key is in `expanded`
    /// shows all its children. A mashup is drawn once, on the way out, so look-back skips mashups.
    public func buildTree(
        root: String, direction: Direction, depth: Int, limits: [Int], expanded: Set<String> = []
    ) -> TreeNode {
        func target(_ edge: Edge) -> String {
            direction == .outgoing ? edge.to : edge.from
        }
        func candidates(_ id: String, avoiding path: Set<String>) -> [Edge] {
            let edges = direction == .outgoing ? outEdges(id) : inEdges(id)
            return edges.filter { edge in
                !path.contains(target(edge)) && (direction == .outgoing || edge.transition.kind != .mashup)
            }
        }
        func build(_ id: String, edge: Edge?, depth d: Int, path: Set<String>, key: String) -> TreeNode {
            var node = TreeNode(key: key, songID: id, edge: edge, depth: d, children: [], hidden: 0, hiddenIDs: [])
            let edges = candidates(id, avoiding: path)
            if d >= depth {
                node.hidden = edges.count
                node.hiddenIDs = edges.map(target)
                return node
            }
            let cap = expanded.contains(key) ? Int.max : (d < limits.count ? limits[d] : (limits.last ?? 6))
            for (i, edge) in edges.enumerated() {
                let next = target(edge)
                if i < cap {
                    var nextPath = path
                    nextPath.insert(next)
                    let childKey = key + "/" + edge.transition.id + (edge.reversed ? "r" : "")
                    node.children.append(build(next, edge: edge, depth: d + 1, path: nextPath, key: childKey))
                } else {
                    node.hidden += 1
                    node.hiddenIDs.append(next)
                }
            }
            return node
        }
        return build(root, edge: nil, depth: 0, path: [root], key: direction.rawValue)
    }
}
