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
/// Coordinates are layout points (zoom 1), centred near the origin. Stars don't move once placed: no live
/// simulation and no dragging, unlike the web.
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
    /// Pure and deterministic. A few milliseconds for Nick's library; meant to run off the main actor.
    public static func compute(songIDs: some Sequence<String>, transitions: some Sequence<Transition>, show: NetworkShow) -> NetworkLayout {
        let known = Set(songIDs)
        let kept = transitions
            .filter { !$0.isDeleted && $0.from != $0.to && known.contains($0.from) && known.contains($0.to) }
            .sorted { $0.id < $1.id }
        var links: [String: Int] = [:]
        for transition in kept {
            links[transition.from, default: 0] += 1
            links[transition.to, default: 0] += 1
        }
        let ids = known.filter { show == .all || links[$0] != nil }.sorted()
        var indexByID: [String: Int] = [:]
        for (i, id) in ids.enumerated() { indexByID[id] = i }
        let lines = kept.map { Line(transition: $0, from: indexByID[$0.from]!, to: indexByID[$0.to]!) }
        let radii = ids.map { layoutRadius(links: links[$0] ?? 0) }

        var forces = NetworkForces(count: ids.count, links: lines.map { ($0.from, $0.to) }, radii: radii)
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

/// The web's d3-force simulation (d3-force 3), ported for one run to the end: link distance 110 and
/// strength 0.7, many-body charge −420 over all pairs (no Barnes-Hut under 1,000 songs), collide at the
/// layout radius + 18, forceX(0) at 0.04, forceY(0) at 0.06, forceCenter(0, 0), alpha from 1 with decay
/// 0.03 down to 0.001 (227 ticks), velocity decay 0.4. Forces run in the web's order each tick, then every
/// song moves by its velocity, as in d3's `tick`.
struct NetworkForces {
    static let linkDistance = 110.0
    static let linkStrength = 0.7
    static let charge = -420.0
    static let collidePadding = 18.0
    static let xStrength = 0.04
    static let yStrength = 0.06
    static let alphaDecay = 0.03
    static let alphaMin = 0.001
    /// d3's `velocityDecay(0.4)` keeps 60% of the velocity each tick.
    static let velocityKeep = 1 - 0.4
    /// d3's phyllotaxis start.
    static let initialRadius = 10.0
    static let initialAngle = Double.pi * (3 - 5.0.squareRoot())

    private(set) var x: [Double]
    private(set) var y: [Double]
    private var vx: [Double]
    private var vy: [Double]
    private let links: [(source: Int, target: Int)]
    private let bias: [Double]
    private let radii: [Double]
    private var random = LCG()
    private(set) var ticks = 0

    init(count n: Int, links: [(Int, Int)], radii layoutRadii: [Double]) {
        x = (0..<n).map { i in Self.initialRadius * (0.5 + Double(i)).squareRoot() * cos(Double(i) * Self.initialAngle) }
        y = (0..<n).map { i in Self.initialRadius * (0.5 + Double(i)).squareRoot() * sin(Double(i) * Self.initialAngle) }
        vx = Array(repeating: 0, count: n)
        vy = Array(repeating: 0, count: n)
        self.links = links.map { (source: $0.0, target: $0.1) }
        var count = Array(repeating: 0, count: n)
        for (s, t) in links {
            count[s] += 1
            count[t] += 1
        }
        bias = links.map { s, t in Double(count[s]) / Double(count[s] + count[t]) }
        radii = layoutRadii.map { $0 + Self.collidePadding }
    }

    /// Ticks until alpha falls under 0.001, as d3's timer does.
    mutating func run() {
        guard !x.isEmpty else { return }
        var alpha = 1.0
        while alpha >= Self.alphaMin {
            alpha += (0 - alpha) * Self.alphaDecay
            tick(alpha)
        }
    }

    private mutating func tick(_ alpha: Double) {
        ticks += 1
        link(alpha)
        manyBody(alpha)
        collide()
        let n = x.count
        for i in 0..<n {
            vx[i] += (0 - x[i]) * Self.xStrength * alpha
            vy[i] += (0 - y[i]) * Self.yStrength * alpha
        }
        // forceCenter(0, 0): moves positions, not velocities, and ignores alpha.
        var sx = 0.0, sy = 0.0
        for i in 0..<n {
            sx += x[i]
            sy += y[i]
        }
        sx /= Double(n)
        sy /= Double(n)
        for i in 0..<n {
            x[i] -= sx
            y[i] -= sy
        }
        for i in 0..<n {
            vx[i] *= Self.velocityKeep
            x[i] += vx[i]
            vy[i] *= Self.velocityKeep
            y[i] += vy[i]
        }
    }

    /// d3's forceLink, one iteration: each link pulls or pushes its ends towards 110 apart, the less-linked
    /// end moving more (`bias`).
    private mutating func link(_ alpha: Double) {
        for (i, link) in links.enumerated() {
            let s = link.source, t = link.target
            var dx = x[t] + vx[t] - x[s] - vx[s]
            if dx == 0 { dx = random.jiggle() }
            var dy = y[t] + vy[t] - y[s] - vy[s]
            if dy == 0 { dy = random.jiggle() }
            var l = (dx * dx + dy * dy).squareRoot()
            l = (l - Self.linkDistance) / l * alpha * Self.linkStrength
            dx *= l
            dy *= l
            let b = bias[i]
            vx[t] -= dx * b
            vy[t] -= dy * b
            vx[s] += dx * (1 - b)
            vy[s] += dy * (1 - b)
        }
    }

    /// d3's forceManyBody at −420, exact over all pairs: each pair pushes apart with a force falling off
    /// with distance, limited under 1pt. Each pair is worked out once and applied to both songs.
    private mutating func manyBody(_ alpha: Double) {
        let n = x.count
        let strength = Self.charge * alpha
        x.withUnsafeBufferPointer { x in
            y.withUnsafeBufferPointer { y in
                vx.withUnsafeMutableBufferPointer { vx in
                    vy.withUnsafeMutableBufferPointer { vy in
                        for i in 0..<n {
                            let xi = x[i], yi = y[i]
                            var ax = 0.0, ay = 0.0
                            for j in (i + 1)..<n {
                                var dx = x[j] - xi
                                var dy = y[j] - yi
                                var l = dx * dx + dy * dy
                                if dx == 0 {
                                    dx = random.jiggle()
                                    l += dx * dx
                                }
                                if dy == 0 {
                                    dy = random.jiggle()
                                    l += dy * dy
                                }
                                if l < 1 { l = l.squareRoot() }
                                let w = strength / l
                                ax += dx * w
                                ay += dy * w
                                vx[j] -= dx * w
                                vy[j] -= dy * w
                            }
                            vx[i] += ax
                            vy[i] += ay
                        }
                    }
                }
            }
        }
    }

    /// d3's forceCollide, strength 1, one iteration: two songs nearer than their radii together are pushed
    /// apart, the smaller one moving more. Visited in d3's order (each song against the ones after it,
    /// from where it'll be next tick).
    private mutating func collide() {
        let n = x.count
        x.withUnsafeBufferPointer { x in
            y.withUnsafeBufferPointer { y in
                vx.withUnsafeMutableBufferPointer { vx in
                    vy.withUnsafeMutableBufferPointer { vy in
                        radii.withUnsafeBufferPointer { radii in
                            for i in 0..<n {
                                let ri = radii[i], ri2 = ri * ri
                                let xi = x[i] + vx[i], yi = y[i] + vy[i]
                                for j in (i + 1)..<n {
                                    let rj = radii[j], r = ri + rj
                                    var dx = xi - x[j] - vx[j]
                                    guard abs(dx) < r else { continue }
                                    var dy = yi - y[j] - vy[j]
                                    guard abs(dy) < r else { continue }
                                    var l = dx * dx + dy * dy
                                    guard l < r * r else { continue }
                                    if dx == 0 {
                                        dx = random.jiggle()
                                        l += dx * dx
                                    }
                                    if dy == 0 {
                                        dy = random.jiggle()
                                        l += dy * dy
                                    }
                                    let d = l.squareRoot()
                                    let k = (r - d) / d
                                    dx *= k
                                    dy *= k
                                    let rj2 = rj * rj
                                    let share = rj2 / (ri2 + rj2)
                                    vx[i] += dx * share
                                    vy[i] += dy * share
                                    vx[j] -= dx * (1 - share)
                                    vy[j] -= dy * (1 - share)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// d3-force's random source: a linear congruential generator seeded with 1.
    struct LCG {
        private var state: UInt64 = 1

        mutating func next() -> Double {
            state = (1_664_525 &* state &+ 1_013_904_223) % 4_294_967_296
            return Double(state) / 4_294_967_296
        }

        /// d3's `jiggle`: a nudge under a millionth of a point.
        mutating func jiggle() -> Double {
            (next() - 0.5) * 1e-6
        }
    }
}
