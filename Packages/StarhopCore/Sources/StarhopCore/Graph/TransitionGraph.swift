import Foundation

/// The map of saved transitions between songs, ported from the web's `web/src/lib/graph.ts` with its tests.
///
/// Nodes are song IDs and edges are transitions. A mashup has no direction, so it's an edge both ways (the
/// reverse one marked `reversed`). Edge lists are sorted best first: higher rating, then starred, then
/// older, then the order the transitions came in. That last tie-break makes the order explicit where the
/// web relies on JavaScript's stable sort, and every list here keeps the web's order, so the same library
/// draws the same map on every device. Dictionaries only answer lookups; anything ordered is an array.
public struct TransitionGraph: Sendable {
    /// One way across a transition (the web's `Edge`).
    public struct Edge: Sendable, Hashable {
        public let transition: Transition
        public let from: String
        public let to: String
        /// True for the second, backwards edge a mashup makes.
        public let reversed: Bool

        public init(transition: Transition, from: String, to: String, reversed: Bool) {
            self.transition = transition
            self.from = from
            self.to = to
            self.reversed = reversed
        }
    }

    /// Edges leaving each song, best first (the web's `out`).
    public let outgoing: [String: [Edge]]
    /// Edges arriving at each song, best first (the web's `inn`).
    public let incoming: [String: [Edge]]
    /// Every song with at least one transition, in the order first seen (the web's `nodes`, a Set that
    /// iterates in insertion order).
    public let nodes: [String]

    /// Builds the graph (the web's `buildGraph`). A transition from a song to itself is skipped, and so is
    /// a tombstoned one: the web has no tombstones, and a deleted transition shouldn't route a path.
    public init(_ transitions: some Sequence<Transition>) {
        var outgoing: [String: [(edge: Edge, arrival: Int)]] = [:]
        var incoming: [String: [(edge: Edge, arrival: Int)]] = [:]
        var nodes: [String] = []
        var seen: Set<String> = []
        var arrival = 0

        func addNode(_ id: String) {
            if seen.insert(id).inserted {
                nodes.append(id)
            }
        }
        func push(_ edge: Edge) {
            outgoing[edge.from, default: []].append((edge, arrival))
            incoming[edge.to, default: []].append((edge, arrival))
            arrival += 1
        }

        for transition in transitions where !transition.isDeleted && transition.from != transition.to {
            addNode(transition.from)
            addNode(transition.to)
            push(Edge(transition: transition, from: transition.from, to: transition.to, reversed: false))
            if transition.kind == .mashup {
                push(Edge(transition: transition, from: transition.to, to: transition.from, reversed: true))
            }
        }

        self.outgoing = outgoing.mapValues(Self.sortedBestFirst)
        self.incoming = incoming.mapValues(Self.sortedBestFirst)
        self.nodes = nodes
    }

    /// The web's order: `(b.rating - a.rating) || (b.highlighted - a.highlighted) || (a.createdAt - b.createdAt)`,
    /// then arrival order, which is what JavaScript's stable sort leaves ties in.
    private static func sortedBestFirst(_ edges: [(edge: Edge, arrival: Int)]) -> [Edge] {
        edges.sorted { lhs, rhs in
            let a = lhs.edge.transition, b = rhs.edge.transition
            if a.rating != b.rating { return a.rating > b.rating }
            if a.starred != b.starred { return a.starred }
            if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
            return lhs.arrival < rhs.arrival
        }
        .map(\.edge)
    }

    public func outEdges(_ id: String) -> [Edge] {
        outgoing[id] ?? []
    }

    public func inEdges(_ id: String) -> [Edge] {
        incoming[id] ?? []
    }

    /// How many edges leave and arrive at a song (the web's `degree`). A mashup counts both ways.
    public func degree(of id: String) -> Degree {
        Degree(outgoing: outEdges(id).count, incoming: inEdges(id).count)
    }

    public struct Degree: Sendable, Hashable {
        public let outgoing: Int
        public let incoming: Int
    }

    /// What crossing an edge costs a path: 1 per hop, plus 0.08 per flame short of 5, plus 0.05 for an
    /// untried idea. So paths prefer fewer hops, then higher-rated, tested transitions. Evaluated in the
    /// web's order, `1 + (5 - rating) * 0.08 + idea`, so path costs match it to the last bit.
    ///
    /// Only `idea` pays the penalty, as on the web; `heard` (new in the native model) counts as tried.
    public static func edgeCost(_ edge: Edge) -> Double {
        1 + Double(5 - edge.transition.rating.value) * 0.08 + (edge.transition.status == .idea ? 0.05 : 0)
    }
}

extension TransitionGraph.Edge {
    /// The key this edge's `from` song is played in for the hop, when not its own: a mashup's backwards edge
    /// swaps the transition's ends, and so its keys.
    public var fromPlayedKey: MusicalKey? { reversed ? transition.toKey : transition.fromKey }

    /// The key this edge's `to` song is played in for the hop, when not its own.
    public var toPlayedKey: MusicalKey? { reversed ? transition.fromKey : transition.toKey }
}
