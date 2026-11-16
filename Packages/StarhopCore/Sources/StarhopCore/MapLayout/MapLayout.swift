/// Where everything on the map goes (docs/design/m0-screens.md, Map): a port of the web's `layoutSide`
/// (`web/src/views/MapView.tsx`) with an axis. Pure and deterministic, in plain Doubles.
///
/// Each side is laid out in step and breadth: the step runs away from the focus along the axis, and
/// siblings stack across it, a parent centred on its children, as the web does. Then step and breadth map
/// to x and y: left to right for a horizontal map (before on the left), top to bottom for a vertical one
/// (before above). The focus card is centred on the origin, so a point's coordinates say where it sits
/// relative to the focus.
///
/// Siblings sort by rating, then status, then title, and each parent shows up to its step's limit; the
/// rest go into one "N more" slot, unless that parent is expanded. Left to right, the slot follows the
/// shown ones down their column. Top to bottom, where a row across the screen is the narrow way, it sits
/// in a lane of its own just past the row, under the shown ones and clear of the lines leaving the row,
/// and the next step moves out to make room. A card alone in its row can be wider (`loneNodeAcross`, on
/// iPhone portrait). A side with nothing on it gets an empty slot at step 1, for its "Nothing after this
/// yet" text, as long as that text when the app measures it (`emptyLength`).
public struct MapLayout: Sendable, Hashable {
    /// Where a card sits relative to the focus.
    public enum Side: String, Sendable, Hashable {
        case focus
        case after
        case before
    }

    public struct Card: Sendable, Hashable, Identifiable {
        /// The card's identity across layouts, for animating a refocus: the song ID where the song first
        /// appears (the focus, then step 1 after, step 1 before, step 2 after, step 2 before, each in
        /// breadth order), and the tree key for a repeat. A claimed key (`MapTree.claim`) takes its song's
        /// ID instead.
        public let id: String
        public let songID: String
        /// The ported tree's path-unique key ("out/<transition id>/..."); "focus" for the focus.
        public let key: String
        public let side: Side
        /// 0 for the focus, 1 next to it, 2 one further.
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

    public let axis: MapAxis
    public let metrics: MapMetrics
    /// Every card, in play order: before step 2 to before step 1, the focus, then after step 1 to after
    /// step 2, each step in breadth order. VoiceOver reads them this way.
    public let cards: [Card]
    /// Step 1 before step 2, each in breadth order, after side first.
    public let edges: [Edge]
    public let more: [More]
    public let empties: [EmptySlot]
    /// Everything drawn: cards, "N more" slots and empty slots.
    public let bounds: MapRect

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
        return rect
    }

    // MARK: - Computing

    /// Lays out `tree` along `axis` with `metrics` (already scaled by the zoom).
    public static func compute(tree: MapTree, axis: MapAxis, metrics: MapMetrics) -> MapLayout {
        let focusFrame = MapRect(center: .zero, size: metrics.focusSize)
        var placed: [Placed] = []
        var more: [More] = []
        var empties: [EmptySlot] = []

        for (side, root) in [(Side.after, tree.after), (Side.before, tree.before)] {
            guard let root else { continue }
            let result = SideLayout(tree: tree, side: side, axis: axis, metrics: metrics).run(root)
            placed += result.placed
            more += result.more
            if result.placed.isEmpty, result.more.isEmpty {
                let geometry = Geometry(axis: axis, metrics: metrics, side: side)
                empties.append(EmptySlot(
                    side: side,
                    reason: tree.libraryHasTransitions ? .nothingOnThisSide : .noTransitions,
                    frame: geometry.emptyFrame()
                ))
            }
        }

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

        var bounds = focusFrame
        for card in nodeCards { bounds = bounds.union(card.frame) }
        for slot in more { bounds = bounds.union(slot.frame) }
        for empty in empties { bounds = bounds.union(empty.frame) }

        return MapLayout(axis: axis, metrics: metrics, cards: cards, edges: edges, more: more, empties: empties, bounds: bounds)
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

    /// An empty side's slot at step 1, on the focus's middle: as long as its text (`emptyLength`) when the
    /// app gives one, starting a step gap from the focus.
    func emptyFrame() -> MapRect {
        frame(step: 1, breadthCenter: 0, across: nodeAcross, along: metrics.emptyLength)
    }
}

/// The web's `layoutSide`: leaves stack along a cursor, a parent sits at the middle of its first and last
/// child, a "more" slot follows the shown children, and the side is centred on its step-1 cards.
private struct SideLayout {
    let tree: MapTree
    let side: MapLayout.Side
    let axis: MapAxis
    let metrics: MapMetrics

    struct Result {
        var placed: [Placed] = []
        var more: [MapLayout.More] = []
    }

    private struct RawCard {
        let node: TransitionGraph.TreeNode
        let parentKey: String?
        let breadth: Double
    }

    private struct RawMore {
        let parentKey: String
        let step: Int
        let count: Int
        let hiddenIDs: [String]
        /// Across the axis: where the slot starts in its column (left to right), or the breadth centres of
        /// the first and last shown siblings it sits under (top to bottom).
        let start: Double
        var first = 0.0
        var last = 0.0
    }

    func run(_ root: TransitionGraph.TreeNode) -> Result {
        let inLane = axis == .vertical
        var geometry = Geometry(axis: axis, metrics: metrics, side: side)
        let across = geometry.nodeAcross
        let moreAcross = metrics.moreBreadth(axis)
        let gap = metrics.siblingGap
        var cursor = 0.0
        var cards: [RawCard] = []
        var mores: [RawMore] = []

        /// Places `node`'s shown children (and its "more" slot), then returns its breadth centre.
        func place(_ node: TransitionGraph.TreeNode, parentKey: String?) -> Double {
            let step = node.depth + 1
            let sorted = tree.sortedChildren(node)
            let limit = tree.expanded.contains(node.key) ? Int.max : metrics.limit(atStep: step)
            let shown = Array(sorted.prefix(limit))
            let hidden = Array(sorted.dropFirst(shown.count))
            let center: Double
            if shown.isEmpty {
                center = cursor + across / 2
                cursor += across + gap
            } else {
                let centers = shown.map { place($0, parentKey: node.depth == 0 ? nil : node.key) }
                if !hidden.isEmpty {
                    mores.append(RawMore(
                        parentKey: node.key, step: step, count: hidden.count, hiddenIDs: hidden.map(\.songID),
                        start: cursor, first: centers[0], last: centers[centers.count - 1]
                    ))
                    if !inLane { cursor += moreAcross + gap }
                }
                center = (centers[0] + centers[centers.count - 1]) / 2
            }
            if node.depth > 0 {
                cards.append(RawCard(node: node, parentKey: parentKey, breadth: center))
            }
            return center
        }

        // The root is laid out like any parent; only its children become cards.
        let sorted = tree.sortedChildren(root)
        guard !sorted.isEmpty else { return Result() }
        let rootLimit = tree.expanded.contains(root.key) ? Int.max : metrics.limit(atStep: 1)
        let shown = Array(sorted.prefix(rootLimit))
        let hidden = Array(sorted.dropFirst(shown.count))
        let centers = shown.map { place($0, parentKey: nil) }
        if !hidden.isEmpty {
            mores.append(RawMore(
                parentKey: root.key, step: 1, count: hidden.count, hiddenIDs: hidden.map(\.songID), start: cursor,
                first: centers[0], last: centers[centers.count - 1]
            ))
            if !inLane { cursor += moreAcross + gap }
        }
        // Centre the side on its step-1 cards.
        let mid = (centers[0] + centers[centers.count - 1]) / 2
        if inLane { geometry.lanes = Set(mores.map(\.step)) }

        // A card alone in its row (no sibling at its step, shown or hidden) may be wider, about its own
        // middle, where nothing else on this side sits beside it.
        var perStep: [Int: Int] = [:]
        for raw in cards { perStep[raw.node.depth, default: 0] += 1 }
        let stepsWithMore = Set(mores.map(\.step))
        let lone = metrics.loneNodeAcross.map { max($0, across) } ?? across

        var result = Result()
        for raw in cards {
            let step = raw.node.depth
            let b = raw.breadth - mid
            let isLone = perStep[step] == 1 && !stepsWithMore.contains(step)
            result.placed.append(Placed(
                key: raw.node.key, songID: raw.node.songID, side: side, step: step,
                frame: geometry.frame(step: step, breadthCenter: b, across: isLone ? lone : across), breadth: b,
                edge: raw.node.edge, parentKey: raw.parentKey,
                continues: raw.node.children.isEmpty ? raw.node.hidden : 0
            ))
        }
        let lines = inLane ? lineSpans(cards) : [:]
        for raw in mores {
            let frame: MapRect
            if inLane {
                let b = Self.laneCenter(
                    under: (raw.first - across / 2, raw.last + across / 2), width: moreAcross, clearOf: lines[raw.step] ?? []
                ) - mid
                frame = geometry.laneFrame(step: raw.step, breadthCenter: b, across: moreAcross)
            } else {
                frame = geometry.frame(step: raw.step, breadthCenter: raw.start - mid + moreAcross / 2, across: moreAcross)
            }
            result.more.append(MapLayout.More(
                id: raw.parentKey + "#more", parentKey: raw.parentKey, side: side, step: raw.step,
                count: raw.count, hiddenIDs: raw.hiddenIDs, frame: frame
            ))
        }
        return result
    }

    /// The breadth each card's lines to its children cover as they cross the lane past its row, by the
    /// card's step.
    private func lineSpans(_ cards: [RawCard]) -> [Int: [(Double, Double)]] {
        let byKey = Dictionary(cards.map { ($0.node.key, $0) }, uniquingKeysWith: { first, _ in first })
        var spans: [Int: [(Double, Double)]] = [:]
        for child in cards {
            guard let key = child.parentKey, let parent = byKey[key] else { continue }
            let span = (min(parent.breadth, child.breadth), max(parent.breadth, child.breadth))
            spans[parent.node.depth, default: []].append(span)
        }
        return spans
    }

    /// Where a lane's "N more" goes: under the middle of the siblings it follows (`row`, edge to edge),
    /// or as near it as it can sit without covering a line, and never past the row's ends.
    static func laneCenter(under row: (Double, Double), width: Double, clearOf lines: [(Double, Double)]) -> Double {
        let ideal = (row.0 + row.1) / 2
        let half = width / 2, pad = 6.0
        let low = row.0 + half, high = row.1 - half
        guard low <= high else { return ideal }
        func isClear(_ c: Double) -> Bool {
            lines.allSatisfy { c + half + pad <= $0.0 || c - half - pad >= $0.1 }
        }
        let candidates = [ideal] + lines.flatMap { [$0.0 - half - pad, $0.1 + half + pad] }
        return candidates
            .filter { $0 >= low - 1e-9 && $0 <= high + 1e-9 && isClear($0) }
            .min { abs($0 - ideal) < abs($1 - ideal) } ?? ideal
    }
}
