import Foundation

/// Which songs the Network shows (docs/design/m1-network.md, Show; docs/design/usability-1.md, 2).
public enum NetworkShow: String, Sendable, Hashable, CaseIterable {
    /// Every song with at least one transition.
    case linked
    /// Every song (the default, so the sky's count is the Library's): the unlinked ones in a loose belt round
    /// the constellations, grouped by key (`NetworkLayout.addingBelt`).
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
    public private(set) var show: NetworkShow
    /// Whether x and y were swapped for a canvas taller than wide (`swappingAxes()`).
    public private(set) var isSwapped = false
    /// The unlinked songs in the belt round the constellations (All Songs).
    public private(set) var belt: Set<String> = []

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
    /// aren't both in `songIDs` are left out. The forces lay out the songs those leave with a link; Linked
    /// Songs keeps only them, and All Songs puts every other song in a belt round them, grouped by its key
    /// in `keys` (`addingBelt`), so the constellations sit where they would under Linked Songs.
    ///
    /// `pins` are stars placed by hand (docs/design/star-map.md, Dragging), in the chart's own axes (not
    /// turned for a tall canvas): they hold there, and the rest settle round them. A pin for a song that
    /// isn't charted is ignored. With pins the forces don't re-centre the chart, which would pull everything
    /// else away from them.
    ///
    /// `including` are songs charted whatever Show says: a route's unlinked stops join Linked Songs as
    /// visitors while the route shows. One that isn't in `songIDs` is ignored.
    ///
    /// `keyedAt` orders a key's songs in the belt: when each song's key arrived (`addingBelt`).
    ///
    /// Pure and deterministic. A few milliseconds for Nick's library; meant to run off the main actor.
    public static func compute(
        songIDs: some Sequence<String>, transitions: some Sequence<Transition>, show: NetworkShow,
        pins: [String: MapPoint] = [:], including: Set<String> = [], keys: [String: CamelotKey] = [:],
        keyedAt: [String: Double] = [:]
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
        let core = constellations(known: known, kept: kept, links: links, pins: pins, including: show == .linked ? including : [])
        guard show == .all else { return core }
        return core.addingBelt(known.subtracting(core.stars.map(\.id)), keys: keys, pins: pins, keyedAt: keyedAt)
    }

    /// The forces' part: the linked songs (and `including`), from d3's start.
    private static func constellations(
        known: Set<String>, kept: [Transition], links: [String: Int], pins: [String: MapPoint], including: Set<String>
    ) -> NetworkLayout {
        let ids = known.filter { links[$0] != nil || including.contains($0) }.sorted()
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
        return NetworkLayout(stars: stars, lines: lines, show: .linked, indexByID: indexByID)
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
        copy.belt = belt
        return copy
    }

    // MARK: - The belt

    /// Kept clear between the constellations and the belt's inner edge, in layout points.
    public static let beltGap = 90.0
    /// Between two stars along a row of the belt, at least, and between its rows.
    public static let beltSpacing = 34.0
    /// The belt's inner edge round an empty sky.
    public static let beltMinimumRadius = 60.0

    /// All Songs (docs/design/usability-1.md, 2): this chart with `ids` (songs with no transitions) added in
    /// a loose belt round it. The belt follows the constellations' shape, an ellipse `beltGap` outside them,
    /// gently uneven, in as many rows as it needs `beltSpacing` apart. Its songs go round it grouped by key in
    /// the wheel's order, clockwise from just past 6 o'clock (7A, 7B, 8A ... 6B), and those with no key
    /// (missing from `keys`) sit together at 6 o'clock. A song with a pin stays at its pin. Nothing already
    /// charted moves; deterministic, and linear in the songs.
    ///
    /// Its places are stable (docs/plans/belt-stable-slots.md): a key found moves that one star.
    /// - Each key's group takes its songs' count rounded up to a whole `beltGroupStep` of slots, its songs
    ///   from its leading end in the order their keys arrived (`keyedAt`, then ID), so the spare slots sit
    ///   at its trailing (clockwise) end and a key that arrives takes the next one.
    /// - The songs with no key take slots their IDs hash to, about `beltNoKeyLoad` full, so one leaving
    ///   takes nothing with it.
    /// The belt is laid out anew, every star in a new place, only when a group outgrows its slots or the
    /// no-key group steps down a size (`beltNoKeySlots`).
    public func addingBelt(
        _ ids: some Sequence<String>, keys: [String: CamelotKey], pins: [String: MapPoint] = [:],
        keyedAt: [String: Double] = [:]
    ) -> NetworkLayout {
        let fresh = Set(ids).filter { indexByID[$0] == nil }
        var copy = addingVisitors(Self.beltPlaces(fresh, keys: keys, around: stars.map(\.position), pins: pins, keyedAt: keyedAt))
        copy.show = .all
        copy.belt = belt.union(fresh)
        return copy
    }

    /// The constellations alone: this chart without its belt.
    public func removingBelt() -> NetworkLayout {
        guard !belt.isEmpty else { return self }
        let kept = stars.filter { !belt.contains($0.id) }
        var index: [String: Int] = [:]
        for (i, star) in kept.enumerated() { index[star.id] = i }
        let relinked = lines.compactMap { line -> Line? in
            guard let from = index[stars[line.from].id], let to = index[stars[line.to].id] else { return nil }
            return Line(transition: line.transition, from: from, to: to)
        }
        var copy = NetworkLayout(stars: kept, lines: relinked, show: .linked, indexByID: index)
        copy.isSwapped = isSwapped
        return copy
    }

    /// A key's group in the belt takes its songs' count rounded up to a whole number of these slots.
    public static let beltGroupStep = 4
    /// The songs with no key fill their slots to about this share, as the Wheel's cluster does, so each takes
    /// the slot its ID hashes to.
    public static let beltNoKeyLoad = 0.75

    /// How many slots the belt gives `count` songs with no key: a size from a ladder about a quarter apart,
    /// the smallest that keeps them at most `beltNoKeyLoad` full. It steps down only every so many keys found.
    public static func beltNoKeySlots(for count: Int) -> Int {
        guard count > 0 else { return 0 }
        var slots = 4
        while Double(count) > (Double(slots) * beltNoKeyLoad).rounded(.down) {
            slots = Int((Double(slots) * 1.25).rounded(.up))
        }
        return slots
    }

    /// Where the belt puts each song (`addingBelt`).
    static func beltPlaces(
        _ ids: Set<String>, keys: [String: CamelotKey], around core: [MapPoint], pins: [String: MapPoint],
        keyedAt: [String: Double] = [:]
    ) -> [String: MapPoint] {
        var places: [String: MapPoint] = [:]
        var free: [String] = []
        for id in ids {
            if let pin = pins[id], pin.x.isFinite, pin.y.isFinite {
                places[id] = pin
            } else {
                free.append(id)
            }
        }
        guard !free.isEmpty else { return places }
        // The wheel's order from just past 6 o'clock, A before B; each key's songs in the order their keys
        // arrived, then by ID.
        var groups = Array(repeating: [String](), count: 24)
        var unkeyed: [String] = []
        for id in free {
            if let key = keys[id] {
                groups[((key.number - 7 + 12) % 12) * 2 + (key.letter == .a ? 0 : 1)].append(id)
            } else {
                unkeyed.append(id)
            }
        }
        for g in groups.indices {
            groups[g].sort { a, b in
                let ta = keyedAt[a] ?? 0, tb = keyedAt[b] ?? 0
                return ta == tb ? a < b : ta < tb
            }
        }
        let step = beltGroupStep
        let groupSlots = groups.map { ($0.count + step - 1) / step * step }
        let noKeySlots = beltNoKeySlots(for: unkeyed.count)
        let total = groupSlots.reduce(0, +) + noKeySlots

        // The base ellipse: round the constellations' bounds, scaled until it holds every star, then out by
        // the gap. Round the middle of an empty sky.
        var a = beltMinimumRadius, b = beltMinimumRadius
        var center = MapPoint(x: 0, y: 0)
        if !core.isEmpty {
            let box = Self.bounds(of: core.map { Star(id: "", position: $0, links: 0) })
            center = MapPoint(x: box.midX, y: box.midY)
            let hw = max(box.width / 2, 30), hh = max(box.height / 2, 30)
            var t = 1.0
            for p in core {
                let u = (p.x - center.x) / hw, v = (p.y - center.y) / hh
                t = max(t, (u * u + v * v).squareRoot())
            }
            a = t * hw + beltGap
            b = t * hh + beltGap
        }

        // The base curve, sampled clockwise from 12 o'clock, with a gentle wobble so it reads as loose, and its
        // outward normals: each row is the curve moved out along them, so rows stay `beltSpacing` apart.
        // One song in an empty sky sits in its middle.
        if core.isEmpty, free.count == 1 {
            places[free[0]] = center
            return places
        }
        let samples = 720
        var base: [MapPoint] = []
        base.reserveCapacity(samples)
        // Gentler on a small belt, where a full wobble would fold the outer rows over themselves.
        let wobbleScale = min(1, min(a, b) / 300)
        for k in 0..<samples {
            let theta = 2 * .pi * Double(k) / Double(samples)
            let wobble = (7 * sin(3 * theta + 0.8) + 4 * sin(5 * theta + 2.1)) * wobbleScale
            base.append(MapPoint(x: center.x + (a + wobble) * sin(theta), y: center.y - (b + wobble) * cos(theta)))
        }
        var normals: [MapPoint] = []
        normals.reserveCapacity(samples)
        for k in 0..<samples {
            let p = base[(k + samples - 1) % samples], q = base[(k + 1) % samples]
            let tx = q.x - p.x, ty = q.y - p.y
            let l = max((tx * tx + ty * ty).squareRoot(), 1e-9)
            // Clockwise on screen (y down), outward is the travel turned a quarter anticlockwise: at 12
            // o'clock the curve runs right and outward is up.
            normals.append(MapPoint(x: ty / l, y: -tx / l))
        }
        func row(_ r: Int) -> (points: [MapPoint], cumulative: [Double]) {
            let d = Double(r) * beltSpacing
            let points = (0..<samples).map { MapPoint(x: base[$0].x + normals[$0].x * d, y: base[$0].y + normals[$0].y * d) }
            var cumulative = [0.0]
            cumulative.reserveCapacity(samples + 1)
            for k in 0..<samples {
                let p = points[k], q = points[(k + 1) % samples]
                cumulative.append(cumulative[k] + ((q.x - p.x) * (q.x - p.x) + (q.y - p.y) * (q.y - p.y)).squareRoot())
            }
            return (points, cumulative)
        }

        // As many rows as hold every song `beltSpacing` apart; each row's share by its length.
        var rows: [(points: [MapPoint], cumulative: [Double])] = []
        var capacity = 0.0
        while capacity < Double(total) || rows.isEmpty {
            let next = row(rows.count)
            capacity += next.cumulative[samples] / beltSpacing
            rows.append(next)
        }
        let length = rows.reduce(0.0) { $0 + $1.cumulative[samples] }
        var counts = rows.map { Int((Double(total) * $0.cumulative[samples] / length).rounded(.down)) }
        var short = total - counts.reduce(0, +)
        var r = rows.count - 1
        while short > 0 {
            counts[r] += 1
            short -= 1
            r = r == 0 ? rows.count - 1 : r - 1
        }

        // Every slot's place along the belt (0 to 1, from 12 o'clock), staggered row to row, in order.
        var slots: [(fraction: Double, point: MapPoint)] = []
        slots.reserveCapacity(total)
        for (r, count) in counts.enumerated() where count > 0 {
            let row = rows[r]
            let rowLength = row.cumulative[samples]
            let stagger = (Double(r) * 0.618_033_988_749_895).truncatingRemainder(dividingBy: 1)
            for j in 0..<count {
                let fraction = (Double(j) + stagger) / Double(count)
                slots.append((fraction, Self.point(at: fraction * rowLength, on: row.points, cumulative: row.cumulative)))
            }
        }
        slots.sort { $0.fraction < $1.fraction }
        // The no-key slots centre on the slot nearest 6 o'clock; the keys' groups follow clockwise.
        let bottom = slots.indices.min { abs(slots[$0].fraction - 0.5) < abs(slots[$1].fraction - 0.5) } ?? 0
        let first = ((bottom - noKeySlots / 2) % total + total) % total
        func slot(_ k: Int) -> MapPoint { slots[(first + k) % total].point }
        // The songs with no key: each the slot its ID hashes to, else the next its ID hashes to that's free,
        // in the order of their hashes. A song leaving frees one slot, and only a song that had wanted that
        // slot moves into it.
        if noKeySlots > 0 {
            var taken = Array(repeating: false, count: noKeySlots)
            struct Hashed { let id: String; let hash: UInt64 }
            var hashed: [Hashed] = []
            hashed.reserveCapacity(unkeyed.count)
            for id in unkeyed { hashed.append(Hashed(id: id, hash: WheelLayout.stableHash(id))) }
            hashed.sort { a, b in a.hash == b.hash ? a.id < b.id : a.hash < b.hash }
            let size = UInt64(noKeySlots)
            for song in hashed {
                var probe = song.hash, tries = 0
                var k = Int(probe % size)
                while taken[k] {
                    tries += 1
                    if tries < 64 {
                        probe = Self.mix(probe)
                        k = Int(probe % size)
                    } else {
                        k = (k + 1) % noKeySlots
                    }
                }
                taken[k] = true
                places[song.id] = slot(k)
            }
        }
        // Each key's group from its leading end, its spare slots at its trailing end.
        var k = noKeySlots
        for (g, songs) in groups.enumerated() {
            for (j, id) in songs.enumerated() { places[id] = slot(k + j) }
            k += groupSlots[g]
        }
        return places
    }

    /// SplitMix64's finalizer: the next of a song's slots to try, from the last.
    private static func mix(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// The point `distance` along a closed polyline, from its first point.
    private static func point(at distance: Double, on points: [MapPoint], cumulative: [Double]) -> MapPoint {
        var low = 0, high = points.count
        while low < high {
            let mid = (low + high) / 2
            if cumulative[mid + 1] < distance { low = mid + 1 } else { high = mid }
        }
        let k = min(low, points.count - 1)
        let span = max(cumulative[k + 1] - cumulative[k], 1e-9)
        let t = min(max((distance - cumulative[k]) / span, 0), 1)
        let p = points[k], q = points[(k + 1) % points.count]
        return MapPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t)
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

