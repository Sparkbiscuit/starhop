/// Where everything on the map goes (docs/design/m0-screens.md and m1-screens.md, Map). Pure and
/// deterministic, in plain Doubles.
///
/// Each side is laid out in step and breadth: the step runs away from the focus along the axis, and the
/// cards of one step stack across it. Then step and breadth map to x and y: left to right for a
/// horizontal map (before on the left), top to bottom for a vertical one (before above). The focus card is
/// centred on the origin, so a point's coordinates say where it sits relative to the focus.
///
/// The side fans out from the focus a step at a time. Step 1 is centred on the focus; at each step after
/// it, each parent's children sit centred on their parent as one group, and where groups would collide
/// they're pushed apart evenly, in order, so no line crosses another. So a step is only as broad as its
/// own cards, however deep the tree goes: four steps leave the focus and step 1 as compact as two did
/// (the web's `layoutSide` centred each parent on all its descendants, which at four steps spread step 1
/// over thousands of points), and the far steps trail out from their parents.
///
/// Siblings come sorted from `MapTree`, and each parent shows up to its step's limit; the rest go into
/// one "N more" slot, unless that parent is expanded. Left to right, the slot follows the shown ones down
/// their column. Top to bottom, where a row across the screen is the narrow way, it sits in a lane of its
/// own just past the row, centred on the gap between the two shown siblings nearest their middle and clear
/// of the lines leaving the row, and the next step moves out to make room. A card alone in its row can be wider (`loneNodeAcross`, on iPhone portrait). A
/// side with nothing on it gets an empty slot at step 1, the size of the card that would land there alone
/// in its row (or `emptyLength` long, when given).
public struct MapLayout: Sendable, Hashable {
    /// Where a card sits relative to the focus.
    public enum Side: String, Sendable, Hashable {
        case focus
        case after
        case before
    }

    public struct Card: Sendable, Hashable, Identifiable {
        /// The card's identity across layouts, for animating a refocus: the song ID where the song first
        /// appears (the focus, then step 1 after, step 1 before, step 2 after, and so on, each in
        /// breadth order), and the tree key for a repeat. A claimed key (`MapTree.claim`) takes its song's
        /// ID instead.
        public let id: String
        public let songID: String
        /// The ported tree's path-unique key ("out/<transition id>/..."); "focus" for the focus.
        public let key: String
        public let side: Side
        /// 0 for the focus, 1 next to it, up to 4 farthest out.
        public let step: Int
        public let frame: MapRect
        /// The edge joining this card to its parent: from the parent for an after card, into it for a
        /// before card. Nil for the focus.
        public let edge: TransitionGraph.Edge?
        /// The song one step nearer the focus.
        public let parentSongID: String?
        /// The parent card's identity.
        public let parentID: String?
        /// Branches past the last step that this card would lead on to.
        public let continues: Int

        public var isFocus: Bool { side == .focus }
    }

    /// One connector, drawn as a cubic curve from the from-song's card to the to-song's.
    public struct Edge: Sendable, Hashable, Identifiable {
        /// The transition's ID (with "r" for a mashup's way back) where it first appears; the child card's
        /// tree key for a repeat.
        public let id: String
        public let edge: TransitionGraph.Edge
        public let side: Side
        /// The step of the card farther from the focus.
        public let step: Int
        /// The card this edge joins to its parent (the farther one).
        public let cardID: String
        /// The from-song's facing edge centre.
        public let start: MapPoint
        public let control1: MapPoint
        public let control2: MapPoint
        /// The to-song's facing edge centre, where the arrival dot sits.
        public let end: MapPoint

        public var fromSongID: String { edge.from }
        public var toSongID: String { edge.to }
        public var transition: Transition { edge.transition }

        /// The curve's point at `t` (0 at `start`, 1 at `end`).
        public func point(at t: Double) -> MapPoint {
            let u = 1 - t
            let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
            return MapPoint(
                x: a * start.x + b * control1.x + c * control2.x + d * end.x,
                y: a * start.y + b * control1.y + c * control2.y + d * end.y
            )
        }
    }

    /// "N more": the children of one parent past its limit, as one slot after the shown ones.
    public struct More: Sendable, Hashable, Identifiable {
        public let id: String
        /// The parent's tree key; expanding it shows all its children.
        public let parentKey: String
        public let side: Side
        public let step: Int
        public let count: Int
        /// The songs it hides, in sibling order.
        public let hiddenIDs: [String]
        public let frame: MapRect
    }

    /// A side with nothing on it: the slot its text sits in, at step 1.
    public struct EmptySlot: Sendable, Hashable, Identifiable {
        public enum Reason: String, Sendable, Hashable {
            /// Nothing on this side yet: "Nothing before this yet" / "Nothing after this yet".
            case nothingOnThisSide
            /// The library has no transitions at all: "Nothing saved yet".
            case noTransitions
        }

        public let side: Side
        public let reason: Reason
        public let frame: MapRect

        public var id: String { side.rawValue }
    }

    /// A ghost card: a song the mix check suggests for an empty side (`MapTree.Suggestions`), beside its add
    /// slot. It isn't on the map: no line reaches it and it's no card's parent. Left to right the slot and
    /// its ghosts stack in step 1's column, the slot first, centred on the focus; top to bottom the ghosts
    /// sit in one row of node cards just past the slot (then `suggestionSlotLength` long), centred. Either way they're a sibling gap from the
    /// slot and from each other, so nothing touches the focus card, the slot or a neighbour.
    public struct Suggestion: Sendable, Hashable, Identifiable {
        public let songID: String
        public let side: Side
        /// Its place among its side's ghosts, best first from 0.
        public let index: Int
        public let frame: MapRect

        /// "suggestion.after.<song ID>": never a card's identity, which is a song ID or a tree key.
        public var id: String { "suggestion." + side.rawValue + "." + songID }
    }

    /// Top to bottom, an empty side's slot with ghosts past it is this long at zoom 1 (a 44pt target and
    /// room round its words), not a card's 72: the ghosts are the card-sized things there.
    public static let suggestionSlotLength = 48.0

    public let axis: MapAxis
    public let metrics: MapMetrics
    /// Every card, in play order: before step 4 to before step 1, the focus, then after step 1 to after
    /// step 4, each step in breadth order. VoiceOver reads them this way.
    public let cards: [Card]
    /// Step 1 first, then outward a step at a time, each in breadth order, after side first.
    public let edges: [Edge]
    public let more: [More]
    public let empties: [EmptySlot]
    /// The ghost cards beside the empty sides' slots, before side first, best first.
    public let suggestions: [Suggestion]
    /// Everything drawn: cards, "N more" slots, empty slots and ghost cards.
    public let bounds: MapRect
    /// The cards and "N more" slots, without the empty sides' slots and their ghosts: what the edge fade
    /// fades where it runs on past an edge (`MapEdgeFade`). An empty side's slot and its ghosts never need
    /// the fade: they show only whole.
    public let treeBounds: MapRect

    public var focus: Card? { cards.first(where: \.isFocus) }

    public func card(id: String) -> Card? {
        cards.first { $0.id == id }
    }

    /// Everything up to and including `step` on either side: the focus plus step 1 is `bounds(throughStep: 1)`.
    public func bounds(throughStep step: Int) -> MapRect {
        var rect = focus?.frame ?? MapRect(x: 0, y: 0, width: 0, height: 0)
        for card in cards where card.step <= step { rect = rect.union(card.frame) }
        for slot in more where slot.step <= step { rect = rect.union(slot.frame) }
        for empty in empties { rect = rect.union(empty.frame) }
        for suggestion in suggestions { rect = rect.union(suggestion.frame) }
        return rect
    }

    // MARK: - Computing

    /// Lays out `tree` along `axis` with `metrics` (already scaled by the zoom).
    public static func compute(tree: MapTree, axis: MapAxis, metrics: MapMetrics) -> MapLayout {
        let focusFrame = MapRect(center: .zero, size: metrics.focusSize)
        var placed: [Placed] = []
        var more: [More] = []
        var empties: [EmptySlot] = []
        var suggestions: [Suggestion] = []

        for (side, root) in [(Side.after, tree.after), (Side.before, tree.before)] {
            guard let root else { continue }
            let result = SideLayout(tree: tree, side: side, axis: axis, metrics: metrics).run(root)
            placed += result.placed
            more += result.more
            if result.placed.isEmpty, result.more.isEmpty {
                let geometry = Geometry(axis: axis, metrics: metrics, side: side)
                var seen: Set<String> = [tree.focusID]
                let ghosts = (side == .after ? tree.suggestions.after : tree.suggestions.before)
                    .filter { seen.insert($0).inserted }
                    .prefix(max(0, metrics.suggestionLimit))
                let frames = geometry.emptyFrames(suggestions: ghosts.count)
                empties.append(EmptySlot(
                    side: side,
                    reason: tree.libraryHasTransitions ? .nothingOnThisSide : .noTransitions,
                    frame: frames.slot
                ))
                for (index, (songID, frame)) in zip(ghosts, frames.suggestions).enumerated() {
                    suggestions.append(Suggestion(songID: songID, side: side, index: index, frame: frame))
                }
            }
        }
        // Before side first, as VoiceOver and the cards read.
        suggestions.sort { ($0.side == .before ? 0 : 1, $0.index) < ($1.side == .before ? 0 : 1, $1.index) }

        let ids = identities(placed, focusID: tree.focusID, claim: tree.claim)
        let focusCard = Card(
            id: tree.focusID, songID: tree.focusID, key: "focus", side: .focus, step: 0, frame: focusFrame,
            edge: nil, parentSongID: nil, parentID: nil, continues: 0
        )
        // Keys are path-unique in a real library; a duplicate transition ID mustn't crash the map.
        let placedByKey = Dictionary(placed.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })

        var nodeCards: [Card] = []
        for p in placed {
            let parent = p.parentKey.flatMap { placedByKey[$0] }
            nodeCards.append(Card(
                id: ids[p.key] ?? p.key, songID: p.songID, key: p.key, side: p.side, step: p.step, frame: p.frame,
                edge: p.edge, parentSongID: parent?.songID ?? tree.focusID,
                parentID: parent.map { ids[$0.key] ?? $0.key } ?? tree.focusID, continues: p.continues
            ))
        }

        // Edges, step 1 first, after side first, then breadth order.
        var edges: [Edge] = []
        var seenEdges: Set<String> = []
        let edgeOrder = nodeCards.sorted { a, b in
            if a.step != b.step { return a.step < b.step }
            if a.side != b.side { return a.side == .after }
            return breadth(a.frame, axis) < breadth(b.frame, axis)
        }
        for card in edgeOrder {
            guard let edge = card.edge else { continue }
            let parentFrame = placedByKey[card.key]?.parentKey.flatMap { placedByKey[$0]?.frame } ?? focusFrame
            let transitionKey = edge.transition.id + (edge.reversed ? "r" : "")
            let id = seenEdges.insert(transitionKey).inserted ? transitionKey : "edge:" + card.key
            edges.append(makeEdge(
                id: id, edge: edge, card: card, parentFrame: parentFrame, axis: axis, metrics: metrics
            ))
        }

        // Play order: before (far to near), focus, after (near to far), breadth order within a step.
        let before = nodeCards.filter { $0.side == .before }
            .sorted { ($1.step, breadth($0.frame, axis)) < ($0.step, breadth($1.frame, axis)) }
        let after = nodeCards.filter { $0.side == .after }
            .sorted { ($0.step, breadth($0.frame, axis)) < ($1.step, breadth($1.frame, axis)) }
        let cards = before + [focusCard] + after

        var treeBounds = focusFrame
        for card in nodeCards { treeBounds = treeBounds.union(card.frame) }
        for slot in more { treeBounds = treeBounds.union(slot.frame) }
        var bounds = treeBounds
        for empty in empties { bounds = bounds.union(empty.frame) }
        for suggestion in suggestions { bounds = bounds.union(suggestion.frame) }

        return MapLayout(
            axis: axis, metrics: metrics, cards: cards, edges: edges, more: more, empties: empties,
            suggestions: suggestions, bounds: bounds, treeBounds: treeBounds
        )
    }

    /// The card identities: song ID at a song's first appearance (step by step, after before before,
    /// breadth order within), tree key for repeats; a claimed key wins its song ID.
    private static func identities(_ placed: [Placed], focusID: String, claim: String?) -> [String: String] {
        var taken: Set<String> = [focusID]
        var ids: [String: String] = [:]
        if let claim, let claimed = placed.first(where: { $0.key == claim }), claimed.songID != focusID {
            ids[claimed.key] = claimed.songID
            taken.insert(claimed.songID)
        }
        let order = placed.sorted { a, b in
            if a.step != b.step { return a.step < b.step }
            if a.side != b.side { return a.side == .after }
            return a.breadth < b.breadth
        }
        for p in order where ids[p.key] == nil {
            ids[p.key] = taken.insert(p.songID).inserted ? p.songID : p.key
        }
        return ids
    }

    private static func breadth(_ frame: MapRect, _ axis: MapAxis) -> Double {
        axis == .horizontal ? frame.midY : frame.midX
    }

    private static func makeEdge(
        id: String, edge: TransitionGraph.Edge, card: Card, parentFrame: MapRect, axis: MapAxis, metrics: MapMetrics
    ) -> Edge {
        // The from-song's card and the to-song's: an after card is the "to"; a before card is the "from".
        let (fromFrame, toFrame) = card.side == .after ? (parentFrame, card.frame) : (card.frame, parentFrame)
        let start: MapPoint, end: MapPoint, c1: MapPoint, c2: MapPoint
        switch axis {
        case .horizontal:
            start = MapPoint(x: fromFrame.maxX, y: fromFrame.midY)
            end = MapPoint(x: toFrame.minX, y: toFrame.midY)
            let offset = max(metrics.minimumControlOffset, (end.x - start.x) / 2)
            c1 = MapPoint(x: start.x + offset, y: start.y)
            c2 = MapPoint(x: end.x - offset, y: end.y)
        case .vertical:
            start = MapPoint(x: fromFrame.midX, y: fromFrame.maxY)
            end = MapPoint(x: toFrame.midX, y: toFrame.minY)
            let offset = max(metrics.minimumControlOffset, (end.y - start.y) / 2)
            c1 = MapPoint(x: start.x, y: start.y + offset)
            c2 = MapPoint(x: end.x, y: end.y - offset)
        }
        return Edge(
            id: id, edge: edge, side: card.side, step: card.step, cardID: card.id,
            start: start, control1: c1, control2: c2, end: end
        )
    }
}

// MARK: - One side

/// A card placed on one side, before identities are given out.
private struct Placed {
    let key: String
    let songID: String
    let side: MapLayout.Side
    let step: Int
    let frame: MapRect
    let breadth: Double
    let edge: TransitionGraph.Edge?
    let parentKey: String?
    let continues: Int
}

/// Step and breadth to x and y for one side.
private struct Geometry {
    let axis: MapAxis
    let metrics: MapMetrics
    let side: MapLayout.Side
    /// The steps followed by a lane for their "N more" slots (top to bottom only).
    var lanes: Set<Int> = []

    var nodeAlong: Double { axis == .horizontal ? metrics.nodeSize.width : metrics.nodeSize.height }
    var nodeAcross: Double { axis == .horizontal ? metrics.nodeSize.height : metrics.nodeSize.width }
    var focusAlong: Double { axis == .horizontal ? metrics.focusSize.width : metrics.focusSize.height }
    var laneAlong: Double { metrics.moreGap + metrics.moreThickness }

    /// The distance from the focus centre to the near edge of a card at `step`.
    func near(_ step: Int) -> Double {
        let lanesBefore = lanes.filter { $0 < step }.count
        return focusAlong / 2 + metrics.stepGap + Double(step - 1) * (nodeAlong + metrics.stepGap)
            + Double(lanesBefore) * laneAlong
    }

    /// The "N more" slot in the lane past the row at `step`, centred on `breadthCenter`.
    func laneFrame(step: Int, breadthCenter: Double, across: Double) -> MapRect {
        let start = near(step) + nodeAlong + metrics.moreGap
        let along0 = side == .after ? start : -start - metrics.moreThickness
        let across0 = breadthCenter - across / 2
        switch axis {
        case .horizontal: return MapRect(x: along0, y: across0, width: metrics.moreThickness, height: across)
        case .vertical: return MapRect(x: across0, y: along0, width: across, height: metrics.moreThickness)
        }
    }

    /// A slot at `step`, centred on `breadthCenter` across the axis, `across` wide and `along` long (a node
    /// card's length unless given).
    func frame(step: Int, breadthCenter: Double, across: Double, along: Double? = nil) -> MapRect {
        let length = along ?? nodeAlong
        let along0 = side == .after ? near(step) : -near(step) - length
        let across0 = breadthCenter - across / 2
        switch axis {
        case .horizontal: return MapRect(x: along0, y: across0, width: length, height: across)
        case .vertical: return MapRect(x: across0, y: along0, width: across, height: length)
        }
    }

    /// A card alone in its row across the axis: `loneNodeAcross` where the metrics give one (iPhone
    /// portrait), else a node card's.
    var loneAcross: Double { max(metrics.loneNodeAcross ?? 0, nodeAcross) }

    /// An empty side's slot at step 1, on the focus's middle, where the first card would land: the size of
    /// the card it stands in for, which would be alone in its row (260 wide on iPhone portrait, art
    /// director, M1 gate: the slot was a sibling card's 176), or `emptyLength` long when given.
    func emptyFrame() -> MapRect {
        frame(step: 1, breadthCenter: 0, across: loneAcross, along: metrics.emptyLength)
    }

    /// An empty side's slot with `count` ghost cards beside it (`MapLayout.Suggestion`), each a node card's
    /// size and a sibling gap from its neighbours. With none, the slot is `emptyFrame()`.
    ///
    /// - Left to right: the slot and the ghosts are one column at step 1, the slot first (top), the column
    ///   centred on the focus's middle as step 1's cards would be.
    /// - Top to bottom: the slot stays at step 1, 48 long rather than a card's 72 (`suggestionSlotLength`),
    ///   and the ghosts are one row just past it, centred, so the row never reaches back over the slot or
    ///   the focus, and on an iPhone 17 Pro the whole map fits at zoom 1 clear of the view control floating
    ///   at the bottom.
    func emptyFrames(suggestions count: Int) -> (slot: MapRect, suggestions: [MapRect]) {
        guard count > 0 else { return (emptyFrame(), []) }
        let gap = metrics.siblingGap
        switch axis {
        case .horizontal:
            let total = loneAcross + Double(count) * (nodeAcross + gap)
            let top = -total / 2
            let slot = frame(step: 1, breadthCenter: top + loneAcross / 2, across: loneAcross, along: metrics.emptyLength)
            let ghosts = (0..<count).map { i in
                let start = top + loneAcross + gap + Double(i) * (nodeAcross + gap)
                return frame(step: 1, breadthCenter: start + nodeAcross / 2, across: nodeAcross)
            }
            return (slot, ghosts)
        case .vertical:
            let slotAlong = min(metrics.emptyLength ?? nodeAlong, MapLayout.suggestionSlotLength * metrics.zoom)
            let slot = frame(step: 1, breadthCenter: 0, across: loneAcross, along: slotAlong)
            let start = near(1) + slotAlong + gap
            let total = Double(count) * nodeAcross + Double(count - 1) * gap
            let ghosts = (0..<count).map { i in
                let center = -total / 2 + Double(i) * (nodeAcross + gap) + nodeAcross / 2
                let along0 = side == .after ? start : -start - nodeAlong
                return MapRect(x: center - nodeAcross / 2, y: along0, width: nodeAcross, height: nodeAlong)
            }
            return (slot, ghosts)
        }
    }

    /// Across the axis, where the line from a card at `step` (breadth `from`) to its child at the next step
    /// (breadth `to`) runs as it crosses the lane past the card's row: the curve `MapLayout` draws, between
    /// the lane's near and far edges. The curve leaves its card straight along the axis, so near the row it
    /// is still close to the card's middle, however far over its child sits.
    func laneCrossing(step: Int, from: Double, to: Double) -> (Double, Double) {
        let start = near(step) + nodeAlong, end = near(step + 1)
        let offset = max(metrics.minimumControlOffset, (end - start) / 2)
        let c1 = start + offset, c2 = end - offset
        func along(_ t: Double) -> Double {
            let u = 1 - t
            return u * u * u * start + 3 * u * u * t * c1 + 3 * u * t * t * c2 + t * t * t * end
        }
        // Along the axis the curve only moves outward, so the lane's edges are found by halving.
        func t(at distance: Double) -> Double {
            var low = 0.0, high = 1.0
            for _ in 0..<48 {
                let mid = (low + high) / 2
                if along(mid) < distance { low = mid } else { high = mid }
            }
            return (low + high) / 2
        }
        func breadth(_ t: Double) -> Double { from + (to - from) * t * t * (3 - 2 * t) }
        let laneStart = start + metrics.moreGap
        let a = breadth(t(at: laneStart)), b = breadth(t(at: laneStart + metrics.moreThickness))
        return (min(a, b), max(a, b))
    }
}

/// One side fanned out from the focus, a step at a time (see `MapLayout`).
private struct SideLayout {
    let tree: MapTree
    let side: MapLayout.Side
    let axis: MapAxis
    let metrics: MapMetrics

    struct Result {
        var placed: [Placed] = []
        var more: [MapLayout.More] = []
    }

    /// A card in a step's column.
    private struct Slot {
        let node: TransitionGraph.TreeNode
        /// The parent's tree key; nil at step 1, whose parent is the focus.
        let parentKey: String?
        var across = 0.0
        var center = 0.0
    }

    /// One parent's "N more": the children past its limit.
    private struct Extra {
        let parentKey: String
        let count: Int
        let hiddenIDs: [String]
        /// The parent's first and last shown children, in the column's cards.
        let first: Int
        let last: Int
        var center = 0.0
    }

    /// One parent's shown children (and, left to right, its "N more" after them) in a column.
    private struct Group {
        let cards: Range<Int>
        let extra: Int?
        /// Where the middle of its first and last cards wants to be: its parent's middle.
        let ideal: Double
        /// Its length across the axis, and how far in from its start that middle is.
        var length = 0.0
        var anchor = 0.0
    }

    private struct Column {
        var cards: [Slot] = []
        var extras: [Extra] = []
        var groups: [Group] = []
    }

    func run(_ root: TransitionGraph.TreeNode) -> Result {
        let inLane = axis == .vertical
        var geometry = Geometry(axis: axis, metrics: metrics, side: side)
        var columns: [Column] = []

        // Column by column outward, each placed on the one before.
        var parents: [(node: TransitionGraph.TreeNode, center: Double)] = [(root, 0)]
        for step in 1...max(1, tree.steps) {
            var column = Column()
            for (node, center) in parents {
                let limit = tree.expanded.contains(node.key) ? Int.max : metrics.limit(atStep: step)
                let shown = node.children.prefix(limit)
                guard !shown.isEmpty else { continue }
                let extraNodes = node.children.dropFirst(shown.count)
                let start = column.cards.count
                for child in shown {
                    column.cards.append(Slot(node: child, parentKey: step == 1 ? nil : node.key))
                }
                var extra: Int?
                let hidden = extraNodes.count + node.hidden
                if hidden > 0 {
                    extra = column.extras.count
                    column.extras.append(Extra(
                        parentKey: node.key, count: hidden, hiddenIDs: extraNodes.map(\.songID) + node.hiddenIDs,
                        first: start, last: column.cards.count - 1
                    ))
                }
                column.groups.append(Group(cards: start..<column.cards.count, extra: extra, ideal: center))
            }
            guard !column.cards.isEmpty else { break }
            place(&column, inLane: inLane, step: step)
            parents = column.cards.map { ($0.node, $0.center) }
            columns.append(column)
        }
        guard !columns.isEmpty else { return Result() }
        if inLane {
            geometry.lanes = Set(columns.indices.filter { !columns[$0].extras.isEmpty }.map { $0 + 1 })
        }

        var result = Result()
        for (index, column) in columns.enumerated() {
            let step = index + 1
            for slot in column.cards {
                result.placed.append(Placed(
                    key: slot.node.key, songID: slot.node.songID, side: side, step: step,
                    frame: geometry.frame(step: step, breadthCenter: slot.center, across: slot.across),
                    breadth: slot.center, edge: slot.node.edge, parentKey: slot.parentKey,
                    continues: slot.node.children.isEmpty ? slot.node.hidden : 0
                ))
            }
            let moreAcross = metrics.moreBreadth(axis)
            // The lines leaving this row, where they cross the lane past it (top to bottom only), and where the
            // lane's other capsules already sit.
            var lines: [(Double, Double)]?
            var taken: [(Double, Double)] = []
            for extra in column.extras {
                let frame: MapRect
                if inLane {
                    // In the lane past the row: under the shown siblings, clear of the lines crossing it. It
                    // may reach half the group gap past them: under one card (steps 3 and 4 show one), its
                    // line runs straight down the middle, and the slot sits just beside it.
                    let first = column.cards[extra.first], last = column.cards[extra.last]
                    let slack = metrics.groupGap / 2
                    if lines == nil {
                        let centers = Dictionary(
                            column.cards.map { ($0.node.key, $0.center) }, uniquingKeysWith: { first, _ in first }
                        )
                        lines = index + 1 < columns.count
                            ? columns[index + 1].cards.compactMap { child in
                                child.parentKey.flatMap { centers[$0] }.map {
                                    geometry.laneCrossing(step: step, from: $0, to: child.center)
                                }
                            }
                            : []
                    }
                    let center = Self.laneCenter(
                        under: (first.center - first.across / 2 - slack, last.center + last.across / 2 + slack),
                        at: Self.middleGap(column.cards[extra.first...extra.last]),
                        width: moreAcross,
                        clearOf: lines ?? [],
                        avoiding: taken
                    )
                    taken.append((center - moreAcross / 2, center + moreAcross / 2))
                    frame = geometry.laneFrame(step: step, breadthCenter: center, across: moreAcross)
                } else {
                    frame = geometry.frame(step: step, breadthCenter: extra.center, across: moreAcross)
                }
                result.more.append(MapLayout.More(
                    id: extra.parentKey + "#more", parentKey: extra.parentKey, side: side, step: step,
                    count: extra.count, hiddenIDs: extra.hiddenIDs, frame: frame
                ))
            }
        }
        return result
    }

    /// Places one column across the axis: each group centred on its parent where there's room, groups that
    /// would collide pushed apart evenly, in order. Left to right, a group's "N more" follows its cards.
    private func place(_ column: inout Column, inLane: Bool, step: Int) {
        let geometry = Geometry(axis: axis, metrics: metrics, side: side)
        // Step 1 may be spread out to fill a wide window (`MapSpread`); the steps past it keep their gap.
        let gap = step == 1 ? metrics.nearSiblingGap : metrics.siblingGap
        let moreAcross = metrics.moreBreadth(axis)
        // A card alone in its row (no sibling, shown or hidden) may be wider, about its own middle.
        let isLone = column.cards.count == 1 && column.extras.isEmpty
        let across = isLone ? geometry.loneAcross : geometry.nodeAcross
        for i in column.cards.indices { column.cards[i].across = across }
        for g in column.groups.indices {
            let count = Double(column.groups[g].cards.count)
            var length = count * across + (count - 1) * gap
            // The middle of the first and last cards: the group's own middle, before its "N more".
            column.groups[g].anchor = length / 2
            if !inLane, column.groups[g].extra != nil { length += gap + moreAcross }
            column.groups[g].length = length
        }

        let starts = Self.pack(column.groups, gap: metrics.groupGap)
        for (g, group) in column.groups.enumerated() {
            var cursor = starts[g]
            for i in group.cards {
                column.cards[i].center = cursor + across / 2
                cursor += across + gap
            }
            if !inLane, let extra = group.extra {
                column.extras[extra].center = cursor + moreAcross / 2
            }
        }
    }

    /// Where each group starts: at its ideal place when it's clear of the others, else in a run of groups
    /// packed `gap` apart and centred so its first and last groups are pushed equally far from where they
    /// want to be. (Halving rather than a weighted mean keeps a zoomed layout exactly the zoom-1 one scaled.)
    private static func pack(_ groups: [Group], gap: Double) -> [Double] {
        struct Run {
            var first: Int
            var last: Int
            var start: Double
            var length: Double
        }
        var runs: [Run] = []
        for (g, group) in groups.enumerated() {
            var run = Run(first: g, last: g, start: group.ideal - group.anchor, length: group.length)
            while let previous = runs.last, previous.start + previous.length + gap > run.start + 1e-9 {
                runs.removeLast()
                let length = previous.length + gap + run.length
                let head = groups[previous.first], tail = groups[run.last]
                // Where the first group's middle and the last's sit from the run's start.
                let firstMiddle = head.anchor
                let lastMiddle = length - tail.length + tail.anchor
                let start = ((head.ideal - firstMiddle) + (tail.ideal - lastMiddle)) / 2
                run = Run(first: previous.first, last: run.last, start: start, length: length)
            }
            runs.append(run)
        }
        var starts = [Double](repeating: 0, count: groups.count)
        for run in runs {
            var cursor = run.start
            for g in run.first...run.last {
                starts[g] = cursor
                cursor += groups[g].length + gap
            }
        }
        return starts
    }

    /// Across the axis, the middle of the gap between the two shown siblings nearest their row's centre
    /// (art director, M1 re-gate): after the middle card when there's an odd number, the centre gap when
    /// there's an even number. Nil for a card alone, which has no gap.
    private static func middleGap(_ siblings: ArraySlice<Slot>) -> Double? {
        guard siblings.count >= 2 else { return nil }
        let left = siblings[siblings.startIndex + (siblings.count - 1) / 2]
        let right = siblings[siblings.startIndex + (siblings.count - 1) / 2 + 1]
        return ((left.center + left.across / 2) + (right.center - right.across / 2)) / 2
    }

    /// Where a lane's "N more" goes: centred on `gap` (the gap between the two siblings nearest their row's
    /// centre, `middleGap`), or under a lone sibling's middle, or as near that as it can sit without covering
    /// a line, and never past the row's ends (`row`, the siblings edge to edge). A lone sibling's line runs
    /// straight down its middle, so there the slot sits just beside it.
    ///
    /// When the lines leave no clear place inside the row (a row of many cards, each with children pushed
    /// far to the side, as when "N more" has opened), it sits at the nearest place along the lane that is
    /// clear of them and of the lane's other capsules (`taken`), past the row's end if need be: beside its
    /// siblings is better than under a line (art director, build 143: "the labels are overlapping a bit").
    static func laneCenter(
        under row: (Double, Double), at gap: Double? = nil, width: Double, clearOf lines: [(Double, Double)],
        avoiding taken: [(Double, Double)] = []
    ) -> Double {
        let ideal = gap ?? (row.0 + row.1) / 2
        let half = width / 2, pad = 6.0
        let blocked = lines + taken
        func isClear(_ c: Double) -> Bool {
            // The candidates sit exactly a pad off a line, give or take rounding.
            blocked.allSatisfy { c + half + pad <= $0.0 + 1e-9 || c - half - pad >= $0.1 - 1e-9 }
        }
        let candidates = [ideal] + blocked.flatMap { [$0.0 - half - pad, $0.1 + half + pad] }
        func nearest(_ options: [Double]) -> Double? {
            options.min { abs($0 - ideal) < abs($1 - ideal) }
        }
        let low = row.0 + half, high = row.1 - half
        if low <= high,
           let inside = nearest(candidates.filter { $0 >= low - 1e-9 && $0 <= high + 1e-9 && isClear($0) }) {
            return inside
        }
        return nearest(candidates.filter(isClear)) ?? ideal
    }
}
