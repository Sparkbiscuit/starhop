import Foundation

/// What the map draws around one song: the trees of what comes after it and what leads into it, from the
/// ported `buildTree`, plus what the layout needs to order and name the cards.
///
/// The trees are built with no per-step cap: `MapLayout` sorts siblings by the spec's order (rating, then
/// status, then title) before it applies the limits, so the cards that show are the best ones by that
/// order, not by the graph's.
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
    /// True when the library has no transitions at all: both empty sides then read "Nothing saved yet".
    public let libraryHasTransitions: Bool

    public init(
        graph: TransitionGraph, focusID: String, steps: Int = 2, show: Show = .both,
        titles: [String: String] = [:], expanded: Set<String> = [], claim: String? = nil
    ) {
        let depth = max(1, steps)
        self.focusID = focusID
        self.steps = depth
        self.titles = titles
        self.expanded = expanded
        self.claim = claim
        self.libraryHasTransitions = !graph.nodes.isEmpty
        // Int.max: every child comes back, and MapLayout applies the limits after sorting.
        after = show.showsAfter
            ? graph.buildTree(root: focusID, direction: .outgoing, depth: depth, limits: [Int.max])
            : nil
        before = show.showsBefore
            ? graph.buildTree(root: focusID, direction: .incoming, depth: depth, limits: [Int.max])
            : nil
    }

    /// The spec's sibling order: higher rating first, then status (played, tested, heard, idea), then
    /// title ignoring case and accents, then song ID and transition ID, so the order is total and the same
    /// library draws the same map everywhere.
    func sortedChildren(_ node: TransitionGraph.TreeNode) -> [TransitionGraph.TreeNode] {
        node.children.sorted { a, b in
            let ea = a.edge?.transition, eb = b.edge?.transition
            let ra = ea?.rating.value ?? 0, rb = eb?.rating.value ?? 0
            if ra != rb { return ra > rb }
            let sa = ea?.status ?? .idea, sb = eb?.status ?? .idea
            if sa != sb { return sa > sb }
            let ta = titles[a.songID] ?? "", tb = titles[b.songID] ?? ""
            let order = ta.compare(tb, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive, .numeric])
            if order != .orderedSame { return order == .orderedAscending }
            if a.songID != b.songID { return a.songID < b.songID }
            return a.key < b.key
        }
    }
}
