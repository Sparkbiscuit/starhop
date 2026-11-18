import Foundation

/// Which songs the Network shows (docs/design/m1-network.md, Show).
public enum NetworkShow: String, Sendable, Hashable, CaseIterable {
    /// Every song with at least one transition (the default).
    case linked
    /// Every song: the unlinked ones too, pushed by the same forces into a loose ring round the groups.
    case all
}

/// The Network's star chart (docs/design/m1-network.md, Layout): a place for every song, from the web's
/// d3-force set-up (`web/src/views/NetworkView.tsx`), run to the end once, deterministically. The same
/// library and Show give the same sky every time, on every device: songs start in ID order on d3's
/// phyllotaxis spiral, links go in ID order, and the one random source d3 has (the jiggle that pulls apart
/// two songs on the same spot) is d3's own seeded LCG.
///
/// Coordinates are layout points (zoom 1), centred near the origin. Nothing moves at rest; a star dragged
/// by hand runs the same forces live on its neighbours (`NetworkSimulation`) and stays where it's dropped,
/// and those pins go back into the next layout (`pins`), so the chart keeps the shape it was given.
public struct NetworkLayout: Sendable, Equatable {
    /// One song.
    public struct Star: Sendable, Hashable, Identifiable {
        /// The song's ID.
        public let id: String
        public var position: MapPoint
        /// Transitions touching the song, each counted once (a mashup too). 0 only under All Songs.
        public let links: Int

        public init(id: String, position: MapPoint, links: Int) {
            self.id = id
            self.position = position
            self.links = links
        }

        /// The room the forces keep round it (spacing, not drawing): the web's 16 + min(14, 3 × links),
        /// and 12 for a song with no links.
        public var layoutRadius: Double { NetworkLayout.layoutRadius(links: links) }
    }

    /// One transition, between two stars.
    public struct Line: Sendable, Hashable, Identifiable {
        public let transition: Transition
        /// Indices into `stars`.
        public let from: Int
        public let to: Int

        public var id: String { transition.id }

        public init(transition: Transition, from: Int, to: Int) {
            self.transition = transition
            self.from = from
            self.to = to
        }
    }

    /// In song ID order.
    public private(set) var stars: [Star]
    /// In transition ID order.
    public let lines: [Line]
    /// The smallest rect holding every star's centre (`.zero`-sized at the one star when there's one; zero
    /// with none). Drawing pads it in screen points (`NetworkCamera`).
    public private(set) var bounds: MapRect
    public let show: NetworkShow
    /// Whether x and y were swapped for a canvas taller than wide (`swappingAxes()`).
    public private(set) var isSwapped = false

    private let indexByID: [String: Int]

    public var isEmpty: Bool { stars.isEmpty }

    public func index(of id: String) -> Int? {
        indexByID[id]
    }

    public func star(_ id: String) -> Star? {
        indexByID[id].map { stars[$0] }
    }

    /// The layout radius for a song with `links` transitions.
    public static func layoutRadius(links: Int) -> Double {
        links == 0 ? 12 : 16 + Double(min(14, 3 * links))
    }

    // MARK: - Computing

    /// The chart for a library: `songIDs` are every song in it (any order; duplicates are dropped), and
    /// `transitions` its transitions. A deleted transition, one from a song to itself, and one whose songs
    /// aren't both in `songIDs` are left out. Linked Songs keeps the songs those leave with a link; All
    /// Songs keeps every song.
    ///
    /// `pins` are stars placed by hand (docs/design/star-map.md, Dragging), in the chart's own axes (not
    /// turned for a tall canvas): they hold there, and the rest settle round them. A pin for a song that
    /// isn't charted is ignored. With pins the forces don't re-centre the chart, which would pull everything
    /// else away from them.
    ///
    /// `including` are songs charted whatever Show says: a route's unlinked stops join Linked Songs as
    /// visitors while the route shows. One that isn't in `songIDs` is ignored.
    ///
    /// Pure and deterministic. A few milliseconds for Nick's library; meant to run off the main actor.
    public static func compute(
        songIDs: some Sequence<String>, transitions: some Sequence<Transition>, show: NetworkShow,
        pins: [String: MapPoint] = [:], including: Set<String> = []
    ) -> NetworkLayout {
        let known = Set(songIDs)
        let kept = transitions
            .filter { !$0.isDeleted && $0.from != $0.to && known.contains($0.from) && known.contains($0.to) }
            .sorted { $0.id < $1.id }
        var links: [String: Int] = [:]
        for transition in kept {
            links[transition.from, default: 0] += 1
            links[transition.to, default: 0] += 1
        }
        let ids = known.filter { show == .all || links[$0] != nil || including.contains($0) }.sorted()
        var indexByID: [String: Int] = [:]
        for (i, id) in ids.enumerated() { indexByID[id] = i }
        let lines = kept.map { Line(transition: $0, from: indexByID[$0.from]!, to: indexByID[$0.to]!) }
        let radii = ids.map { layoutRadius(links: links[$0] ?? 0) }

        var forces = NetworkSimulation(count: ids.count, links: lines.map { ($0.from, $0.to) }, radii: radii)
        var pinned = false
        for (i, id) in ids.enumerated() {
            guard let pin = pins[id], pin.x.isFinite, pin.y.isFinite else { continue }
            forces.pin(i, at: pin)
            pinned = true
        }
        forces.centers = !pinned
        forces.run()

        let stars = ids.enumerated().map { i, id in
            Star(id: id, position: MapPoint(x: forces.x[i], y: forces.y[i]), links: links[id] ?? 0)
        }
        return NetworkLayout(stars: stars, lines: lines, show: show, indexByID: indexByID)
    }

    private init(stars: [Star], lines: [Line], show: NetworkShow, indexByID: [String: Int]) {
        self.stars = stars
        self.lines = lines
        self.show = show
        self.indexByID = indexByID
        self.bounds = Self.bounds(of: stars)
    }

    // MARK: - Visitors

    /// The chart's ordinary hop: the median length of its lines (110, the forces' link distance, with none).
    public var medianLineLength: Double {
        let lengths = lines.map { line in
            let a = stars[line.from].position, b = stars[line.to].position
            return ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
        }.sorted()
        guard !lengths.isEmpty else { return NetworkSimulation.linkDistance }
        return lengths[lengths.count / 2]
    }

    /// Where a route's visitors go (docs/design/desk/2026-11-17-nebula-build.md, 1): each beside the route
    /// neighbour it joins (the stop before it, else the one after), one ordinary hop away, toward the
    /// emptiest of 24 directions (the one whose spot is furthest from every star and visitor already
    /// placed). They chain: a visitor placed is a neighbour for the next. A route with no charted stop starts
    /// at the chart's middle. Nothing already charted moves. Deterministic. Positions are in this chart's
    /// own axes.
    public func visitorPlaces(route: [String], visitors: Set<String>) -> [String: MapPoint] {
        let wanted = visitors.subtracting(stars.map(\.id))
        guard !wanted.isEmpty else { return [:] }
        let hop = medianLineLength
        var placed: [String: MapPoint] = [:]
        var occupied = stars.map(\.position)
        func position(_ id: String) -> MapPoint? { placed[id] ?? star(id)?.position }
        func place(_ id: String, beside anchor: MapPoint) {
            var best: (MapPoint, Double)?
            for k in 0..<24 {
                let angle = Double(k) * .pi / 12
                let p = MapPoint(x: anchor.x + cos(angle) * hop, y: anchor.y + sin(angle) * hop)
                let clearance = occupied.map { ((p.x - $0.x) * (p.x - $0.x) + (p.y - $0.y) * (p.y - $0.y)).squareRoot() }.min() ?? .infinity
                if best == nil || clearance > best!.1 + 1e-9 { best = (p, clearance) }
            }
            let p = best?.0 ?? anchor
            placed[id] = p
            occupied.append(p)
        }
        // Forward from each charted or placed stop, then backward for any that only follow a visitor.
        var progress = true
        while progress, placed.count < wanted.count {
            progress = false
            for (k, id) in route.enumerated() where wanted.contains(id) && placed[id] == nil {
                let before = k > 0 ? position(route[k - 1]) : nil
                let after = k + 1 < route.count ? position(route[k + 1]) : nil
                if let anchor = before ?? after {
                    place(id, beside: anchor)
                    progress = true
                }
            }
            if !progress, let first = route.first(where: { wanted.contains($0) && placed[$0] == nil }) {
                place(first, beside: MapPoint(x: bounds.midX, y: bounds.midY))
                progress = true
            }
        }
        return placed
    }

    /// The chart with visitors added where `places` puts them: unlinked stars, in ID order with the rest.
    /// Nothing already charted moves; lines keep their songs.
    public func addingVisitors(_ places: [String: MapPoint]) -> NetworkLayout {
        let fresh = places.filter { indexByID[$0.key] == nil }
        guard !fresh.isEmpty else { return self }
        let all = (stars + fresh.map { Star(id: $0.key, position: $0.value, links: 0) }).sorted { $0.id < $1.id }
        var index: [String: Int] = [:]
        for (i, star) in all.enumerated() { index[star.id] = i }
        let relinked = lines.map { line in
            Line(transition: line.transition, from: index[stars[line.from].id]!, to: index[stars[line.to].id]!)
        }
        var copy = NetworkLayout(stars: all, lines: relinked, show: show, indexByID: index)
        copy.isSwapped = isSwapped
        return copy
    }

    /// The same chart with the stars at `positions` (by index; a shorter array leaves the rest), as a drag
    /// left them.
    public func moving(to positions: [MapPoint]) -> NetworkLayout {
        var copy = self
        for i in copy.stars.indices where i < positions.count {
            copy.stars[i].position = positions[i]
        }
        copy.bounds = Self.bounds(of: copy.stars)
        return copy
    }

    /// The links as pairs of star indices, for a live simulation.
    public var linkPairs: [(Int, Int)] {
        lines.map { ($0.from, $0.to) }
    }

    /// A live simulation of this chart where it stands: every star free, none pinned, cooled (alpha 0), and
    /// no re-centring (`NetworkSimulation`). A turned chart pulls along its own long axis.
    public func simulation() -> NetworkSimulation {
        var sim = NetworkSimulation(
            count: stars.count, positions: stars.map(\.position), links: linkPairs, radii: stars.map(\.layoutRadius)
        )
        sim.alpha = 0
        sim.centers = false
        if isSwapped { sim.axisStrength = (NetworkSimulation.yStrength, NetworkSimulation.xStrength) }
        return sim
    }

    /// The same chart with x and y swapped: the forces make a sky wider than it is tall, so a canvas taller
    /// than wide (iPhone portrait) turns it. Swapping keeps every distance, so nothing else changes.
    public func swappingAxes() -> NetworkLayout {
        var copy = self
        copy.stars = stars.map { star in
            var star = star
            star.position = MapPoint(x: star.position.y, y: star.position.x)
            return star
        }
        copy.bounds = Self.bounds(of: copy.stars)
        copy.isSwapped.toggle()
        return copy
    }

    /// This chart turned to suit a canvas `width` × `height`: swapped when it's taller than wide and the
    /// chart isn't already.
    public func oriented(width: Double, height: Double) -> NetworkLayout {
        let tall = height > width
        return tall == isSwapped ? self : swappingAxes()
    }

    private static func bounds(of stars: [Star]) -> MapRect {
        guard let first = stars.first else { return MapRect(x: 0, y: 0, width: 0, height: 0) }
        var x0 = first.position.x, x1 = x0, y0 = first.position.y, y1 = y0
        for star in stars.dropFirst() {
            x0 = min(x0, star.position.x)
            x1 = max(x1, star.position.x)
            y0 = min(y0, star.position.y)
            y1 = max(y1, star.position.y)
        }
        return MapRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }
}

