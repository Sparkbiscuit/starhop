import Foundation

/// What the map draws around one song: the trees of what comes after it and what leads into it, plus what
/// the layout needs to order and name the cards.
///
/// The trees are the ported `buildTree`'s simple paths, but capped as they're built: at each place a song
/// sits, its next songs are sorted by the spec's order (rating, then starred, then status, then title) and
/// only the first `limits` of them are followed further; the rest are kept as names, for "N more". So the
/// cards that show are the best ones by that order, not by the graph's, and four steps cost a few hundred
/// places rather than every simple path (which grows exponentially with the steps).
public struct MapTree: Sendable, Hashable {
    /// The "Show" picker: which sides of the focus the map draws.
    public enum Show: String, Sendable, Hashable, CaseIterable {
        case both
        case before
        case after

        public var showsBefore: Bool { self != .after }
        public var showsAfter: Bool { self != .before }
    }

    public let focusID: String
    /// What the focus leads to; nil when the map shows only what comes before.
    ///
    /// Each node's `children` are the songs followed further, in sibling order; its `hidden` and
    /// `hiddenIDs` are the rest, also in sibling order. At the last step nothing is followed, and `hidden`
    /// counts where the song could go on to.
    public let after: TransitionGraph.TreeNode?
    /// What leads into the focus; nil when the map shows only what comes after.
    public let before: TransitionGraph.TreeNode?
    /// How many steps each side goes.
    public let steps: Int
    /// The title each song sorts by among its siblings (the display title). A missing one sorts as "".
    public let titles: [String: String]
    /// Tree keys whose "N more" was tapped: those parents show all their children.
    public let expanded: Set<String>
    /// A tree key whose card takes its song's ID as its identity even if the song appears earlier, so a
    /// tapped repeat can grow into the focus card.
    public let claim: String?
    /// True when the library has no transitions at all.
    public let libraryHasTransitions: Bool
    /// Songs the mix check suggests for an empty side, drawn as ghost cards beside its add slot
    /// (docs/design/usability-1.md, 7): the caller decides when (a focus with no transitions at all).
    public let suggestions: Suggestions

    /// The ghost cards' songs, by side, best first. `MapLayout` shows its metrics' `suggestionLimit` of each,
    /// and only on a side with nothing on it.
    public struct Suggestions: Sendable, Hashable {
        /// Songs that could lead into the focus.
        public var before: [String]
        /// Songs the focus could mix into.
        public var after: [String]

        public init(before: [String] = [], after: [String] = []) {
            self.before = before
            self.after = after
        }

        public static let none = Suggestions()

        public var isEmpty: Bool { before.isEmpty && after.isEmpty }
    }

    /// `limits` caps the songs followed from each place at step 1, 2, and so on (the last carries on); a
    /// parent in `expanded` follows all of them. The default is the widest any screen shows, so one tree
    /// lays out for every screen: `MapLayout` shows its metrics' limit of what's here.
    public init(
        graph: TransitionGraph, focusID: String, steps: Int = 4, limits: [Int] = MapMetrics.widestLimits,
        show: Show = .both, titles: [String: String] = [:], expanded: Set<String> = [], claim: String? = nil,
        suggestions: Suggestions = .none
    ) {
        let depth = max(1, steps)
        self.focusID = focusID
        self.steps = depth
        self.titles = titles
        self.expanded = expanded
        self.claim = claim
        self.suggestions = suggestions
        self.libraryHasTransitions = !graph.nodes.isEmpty
        let builder = Builder(graph: graph, depth: depth, limits: limits, expanded: expanded, titles: titles)
        after = show.showsAfter ? builder.tree(root: focusID, direction: .outgoing) : nil
        before = show.showsBefore ? builder.tree(root: focusID, direction: .incoming) : nil
    }

    /// The spec's sibling order (docs/design/m1-screens.md, Map: four steps): higher rating first, then
    /// starred, then status (played, tested, heard, idea), then title ignoring case and accents, then song
    /// ID and the transition's key, so the order is total and the same library draws the same map
    /// everywhere.
    static func precedes(_ a: SortKey, _ b: SortKey) -> Bool {
        if a.rating != b.rating { return a.rating > b.rating }
        if a.starred != b.starred { return a.starred }
        if a.status != b.status { return a.status > b.status }
        let order = a.title.compare(b.title, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive, .numeric])
        if order != .orderedSame { return order == .orderedAscending }
        if a.songID != b.songID { return a.songID < b.songID }
        return a.keyPart < b.keyPart
    }

    /// What a candidate next song sorts by.
    struct SortKey {
        let rating: Int
        let starred: Bool
        let status: TransitionStatus
        let title: String
        let songID: String
        /// The key's last part: the transition's ID, with "r" for a mashup's way back.
        let keyPart: String
        let edge: TransitionGraph.Edge
    }

    /// Builds one side, capped by `limits`.
    private struct Builder {
        let graph: TransitionGraph
        let depth: Int
        let limits: [Int]
        let expanded: Set<String>
        let titles: [String: String]

        func tree(root: String, direction: TransitionGraph.Direction) -> TransitionGraph.TreeNode {
            build(root, edge: nil, direction: direction, depth: 0, path: [root], key: direction.rawValue)
        }

        /// How many songs a place at depth `d` follows: its children's step limit.
        private func cap(_ d: Int, key: String) -> Int {
            guard !expanded.contains(key) else { return Int.max }
            guard let last = limits.last else { return Int.max }
            return max(1, d < limits.count ? limits[d] : last)
        }

        private func build(
            _ id: String, edge: TransitionGraph.Edge?, direction: TransitionGraph.Direction, depth d: Int,
            path: Set<String>, key: String
        ) -> TransitionGraph.TreeNode {
            let outgoing = direction == .outgoing
            // The ported tree's candidates: simple paths only, and a mashup drawn once, on the way out.
            let edges = (outgoing ? graph.outEdges(id) : graph.inEdges(id)).filter { edge in
                !path.contains(outgoing ? edge.to : edge.from) && (outgoing || edge.transition.kind != .mashup)
            }
            guard d < depth else {
                return TransitionGraph.TreeNode(
                    key: key, songID: id, edge: edge, depth: d, children: [], hidden: edges.count,
                    hiddenIDs: edges.map { outgoing ? $0.to : $0.from }
                )
            }
            let sorted = edges.map { edge -> SortKey in
                let next = outgoing ? edge.to : edge.from
                let t = edge.transition
                return SortKey(
                    rating: t.rating.value, starred: t.starred, status: t.status, title: titles[next] ?? "",
                    songID: next, keyPart: t.id + (edge.reversed ? "r" : ""), edge: edge
                )
            }
            .sorted(by: MapTree.precedes)
            let followed = min(cap(d, key: key), sorted.count)
            var children: [TransitionGraph.TreeNode] = []
            children.reserveCapacity(followed)
            for candidate in sorted.prefix(followed) {
                var nextPath = path
                nextPath.insert(candidate.songID)
                children.append(build(
                    candidate.songID, edge: candidate.edge, direction: direction, depth: d + 1, path: nextPath,
                    key: key + "/" + candidate.keyPart
                ))
            }
            let rest = sorted.dropFirst(followed)
            return TransitionGraph.TreeNode(
                key: key, songID: id, edge: edge, depth: d, children: children, hidden: rest.count,
                hiddenIDs: rest.map(\.songID)
            )
        }
    }
}

/// What a library gives the map to draw from: every transition the graph draws, in the graph's order, with
/// what places, orders and styles its line and card (its songs and direction, rating, star, status and
/// kind), and every song's display title. Two libraries with the same shape draw the same map, so
/// `MapModel.setLibrary` leaves the camera alone when an edit keeps the shape: a transition's notes or cue
/// points, a song's tempo or key. A rating or a status can reorder cards, so it changes the shape.
public struct MapLibraryShape: Sendable, Equatable {
    private struct Line: Sendable, Equatable {
        let id: String
        let from: String
        let to: String
        let reversed: Bool
        let rating: Int
        let starred: Bool
        let status: TransitionStatus
        let kind: TransitionKind
    }

    private let lines: [Line]
    private let titles: [String: String]

    public init(graph: TransitionGraph, titles: [String: String]) {
        var lines: [Line] = []
        for id in graph.nodes {
            for edge in graph.outEdges(id) {
                let t = edge.transition
                lines.append(Line(
                    id: t.id, from: edge.from, to: edge.to, reversed: edge.reversed, rating: t.rating.value,
                    starred: t.starred, status: t.status, kind: t.kind
                ))
            }
        }
        self.lines = lines
        self.titles = titles
    }

    /// No transitions and no songs.
    public static let empty = MapLibraryShape(graph: TransitionGraph([]), titles: [:])
}
