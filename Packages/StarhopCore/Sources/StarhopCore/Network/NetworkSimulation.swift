import Foundation

/// The web's d3-force simulation (d3-force 3), ported: link distance 110 and strength 0.7, many-body charge
/// −420 over all pairs (no Barnes-Hut under 1,000 songs), collide at the layout radius + 18, forceX(0) at
/// 0.04, forceY(0) at 0.06, forceCenter(0, 0), alpha from 1 with decay 0.03 down to 0.001 (227 ticks),
/// velocity decay 0.4. Forces run in the web's order each tick, then every song moves by its velocity, as in
/// d3's `tick`.
///
/// Two uses (docs/design/star-map.md, Dragging):
/// - **The layout,** run once to the end from d3's phyllotaxis start (`NetworkLayout.compute`). Pinned
///   stars (`fixed`) hold their place and the rest settle round them.
/// - **A drag,** stepped a tick a frame: the dragged star is pinned under the finger, only the stars near it
///   are `free` (the rest push and pull on them but stay put), and alpha rises towards `alphaTarget` 0.3,
///   so the constellation follows like a mobile. On the drop the target goes to 0 and the forces cool.
///
/// With every star free and none pinned, a run is exactly the one the Network has always had, so the same
/// library gives the same sky it did.
public struct NetworkSimulation: Sendable {
    public static let linkDistance = 110.0
    public static let linkStrength = 0.7
    public static let charge = -420.0
    public static let collidePadding = 18.0
    public static let xStrength = 0.04
    public static let yStrength = 0.06
    public static let alphaDecay = 0.03
    public static let alphaMin = 0.001
    /// d3's `velocityDecay(0.4)` keeps 60% of the velocity each tick.
    static let velocityKeep = 1 - 0.4
    /// d3's phyllotaxis start.
    static let initialRadius = 10.0
    static let initialAngle = Double.pi * (3 - 5.0.squareRoot())

    /// While a star is dragged (d3's `alphaTarget(0.3)`).
    public static let dragAlphaTarget = 0.3
    /// After the drop the forces cool faster than the layout's do: about a second and a half, from 0.3.
    public static let dropAlphaDecay = 0.06

    public private(set) var x: [Double]
    public private(set) var y: [Double]
    private var vx: [Double]
    private var vy: [Double]
    /// d3's `fx` and `fy`: a pinned star stays exactly there.
    public private(set) var fixed: [MapPoint?]
    /// Which stars move. The others still push and pull on the free ones.
    public private(set) var free: [Bool]
    private var anyFixed = false
    private var allFree = true

    public var alpha: Double
    public var alphaTarget: Double = 0
    public var alphaDecay: Double = NetworkSimulation.alphaDecay
    /// d3's forceCenter: on for the layout, off for a drag (it would move the stars that are meant to stay).
    public var centers: Bool
    /// The pull to the middle on each axis. A chart turned for a tall canvas swaps them, so the pull still
    /// runs along the chart's own long axis.
    public var axisStrength: (x: Double, y: Double) = (NetworkSimulation.xStrength, NetworkSimulation.yStrength)

    private let links: [(source: Int, target: Int)]
    private let bias: [Double]
    private let radii: [Double]
    private var random = LCG()
    public private(set) var ticks = 0

    public var count: Int { x.count }

    /// A simulation of `count` stars. `positions` are where they start (d3's phyllotaxis when nil); `links`
    /// are pairs of indices; `radii` are the layout radii (`NetworkLayout.layoutRadius`). Every star is
    /// free and none pinned; alpha starts at 1, as a new layout's does.
    public init(count n: Int, positions: [MapPoint]? = nil, links: [(Int, Int)], radii layoutRadii: [Double]) {
        if let positions, positions.count == n {
            x = positions.map(\.x)
            y = positions.map(\.y)
        } else {
            x = (0..<n).map { i in Self.initialRadius * (0.5 + Double(i)).squareRoot() * cos(Double(i) * Self.initialAngle) }
            y = (0..<n).map { i in Self.initialRadius * (0.5 + Double(i)).squareRoot() * sin(Double(i) * Self.initialAngle) }
        }
        vx = Array(repeating: 0, count: n)
        vy = Array(repeating: 0, count: n)
        fixed = Array(repeating: nil, count: n)
        free = Array(repeating: true, count: n)
        alpha = 1
        centers = true
        self.links = links.map { (source: $0.0, target: $0.1) }
        var count = Array(repeating: 0, count: n)
        for (s, t) in links {
            count[s] += 1
            count[t] += 1
        }
        bias = links.map { s, t in Double(count[s]) / Double(count[s] + count[t]) }
        radii = layoutRadii.map { $0 + Self.collidePadding }
    }

    // MARK: - Pins and the free set

    /// Pins star `i` at `point` (d3's `fx`, `fy`), or lets it go with nil. A pinned star moves there at once.
    public mutating func pin(_ i: Int, at point: MapPoint?) {
        guard x.indices.contains(i) else { return }
        fixed[i] = point
        if let point {
            x[i] = point.x
            y[i] = point.y
            vx[i] = 0
            vy[i] = 0
        }
        anyFixed = fixed.contains { $0 != nil }
    }

    /// Only these stars move; nil frees every star.
    public mutating func setFree(_ indices: Set<Int>?) {
        if let indices {
            free = x.indices.map { indices.contains($0) }
            allFree = free.allSatisfy { $0 }
        } else {
            free = Array(repeating: true, count: x.count)
            allFree = true
        }
        for i in x.indices where !free[i] {
            vx[i] = 0
            vy[i] = 0
        }
    }

    /// Moves star `i` without pinning it (a star placed by hand into a running simulation).
    public mutating func move(_ i: Int, to point: MapPoint) {
        guard x.indices.contains(i) else { return }
        x[i] = point.x
        y[i] = point.y
        vx[i] = 0
        vy[i] = 0
    }

    public func position(_ i: Int) -> MapPoint {
        MapPoint(x: x[i], y: y[i])
    }

    public var positions: [MapPoint] {
        x.indices.map { MapPoint(x: x[$0], y: y[$0]) }
    }

    /// Cooled: alpha has fallen under 0.001 and nothing holds it up.
    public var isSettled: Bool {
        alpha < Self.alphaMin && alphaTarget < Self.alphaMin
    }

    /// The stars within `hops` links of `i`, `i` included, through links either way.
    public func neighbourhood(of i: Int, hops: Int) -> Set<Int> {
        var seen: Set<Int> = [i]
        var frontier: Set<Int> = [i]
        for _ in 0..<max(0, hops) {
            var next: Set<Int> = []
            for link in links {
                if frontier.contains(link.source), !seen.contains(link.target) { next.insert(link.target) }
                if frontier.contains(link.target), !seen.contains(link.source) { next.insert(link.source) }
            }
            guard !next.isEmpty else { break }
            seen.formUnion(next)
            frontier = next
        }
        return seen
    }

    // MARK: - Running

    /// Ticks until alpha falls under 0.001, as d3's timer does.
    public mutating func run() {
        guard !x.isEmpty else { return }
        while alpha >= Self.alphaMin || alphaTarget >= Self.alphaMin {
            tick()
            // A held-up alpha never cools by itself: one run is the layout's, with no target.
            if alphaTarget >= Self.alphaMin, ticks > 10_000 { break }
        }
    }

    /// One tick: alpha moves towards its target, the forces act, and the free stars move.
    public mutating func tick() {
        guard !x.isEmpty else { return }
        alpha += (alphaTarget - alpha) * alphaDecay
        ticks += 1
        link(alpha)
        manyBody(alpha)
        collide()
        let n = x.count
        for i in 0..<n {
            vx[i] += (0 - x[i]) * axisStrength.x * alpha
            vy[i] += (0 - y[i]) * axisStrength.y * alpha
        }
        if centers {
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
        }
        for i in 0..<n {
            if anyFixed, let point = fixed[i] {
                x[i] = point.x
                y[i] = point.y
                vx[i] = 0
                vy[i] = 0
                continue
            }
            if !allFree, !free[i] {
                vx[i] = 0
                vy[i] = 0
                continue
            }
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
            if !allFree, !free[s], !free[t] { continue }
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
    /// with distance, limited under 1pt. Each pair is worked out once and applied to both songs; a pair of
    /// two stars that both stay put is skipped.
    private mutating func manyBody(_ alpha: Double) {
        let n = x.count
        let strength = Self.charge * alpha
        let allFree = allFree
        let nextFree = allFree ? [] : Self.firstFree(from: free)
        x.withUnsafeBufferPointer { x in
            y.withUnsafeBufferPointer { y in
                vx.withUnsafeMutableBufferPointer { vx in
                    vy.withUnsafeMutableBufferPointer { vy in
                        free.withUnsafeBufferPointer { free in
                            for i in 0..<n {
                                let xi = x[i], yi = y[i]
                                let freeI = allFree || free[i]
                                var ax = 0.0, ay = 0.0
                                // A star that stays put meets only the free stars after it.
                                var next = freeI ? i + 1 : nextFree[i + 1]
                                while next < n {
                                    let j = next
                                    next = freeI ? j + 1 : nextFree[j + 1]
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
    }

    /// d3's forceCollide, strength 1, one iteration: two songs nearer than their radii together are pushed
    /// apart, the smaller one moving more. Visited in d3's order (each song against the ones after it,
    /// from where it'll be next tick).
    private mutating func collide() {
        let n = x.count
        let allFree = allFree
        let nextFree = allFree ? [] : Self.firstFree(from: free)
        x.withUnsafeBufferPointer { x in
            y.withUnsafeBufferPointer { y in
                vx.withUnsafeMutableBufferPointer { vx in
                    vy.withUnsafeMutableBufferPointer { vy in
                        radii.withUnsafeBufferPointer { radii in
                            free.withUnsafeBufferPointer { free in
                                for i in 0..<n {
                                    let ri = radii[i], ri2 = ri * ri
                                    let xi = x[i] + vx[i], yi = y[i] + vy[i]
                                    let freeI = allFree || free[i]
                                    var next = freeI ? i + 1 : nextFree[i + 1]
                                    while next < n {
                                        let j = next
                                        next = freeI ? j + 1 : nextFree[j + 1]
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
    }

    /// For every index up to `free.count`, the first free star at or after it (`free.count` when none is), so
    /// a star that stays put steps straight from one free star to the next, not through every star between.
    private static func firstFree(from free: [Bool]) -> [Int] {
        var next = [Int](repeating: free.count, count: free.count + 1)
        for k in free.indices.reversed() {
            next[k] = free[k] ? k : next[k + 1]
        }
        return next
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
