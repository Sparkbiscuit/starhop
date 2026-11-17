import Foundation

/// How the Star Map lays its songs out (docs/design/star-map.md): the free constellations the forces make
/// (`NetworkLayout`), or each song in its key's place on the Camelot wheel (`WheelLayout`). The stars morph
/// between the two. Remembered per window; the Wheel is the default the first time.
public enum NetworkArrangement: String, Sendable, Hashable, CaseIterable, Codable {
    case constellations
    case wheel

    /// The other one.
    public var other: NetworkArrangement { self == .wheel ? .constellations : .wheel }
}

/// A star's magnitude (docs/design/star-map.md, Stars): its size and light come from its links, in five
/// classes, like an atlas. Sizes are screen points at zoom 1.
public enum StarMagnitude: Int, Sendable, Hashable, CaseIterable {
    /// Four links or more: the brightest, with diffraction spikes.
    case first = 1
    case second
    case third
    case fourth
    /// No links (All Songs only): the core alone, faint.
    case fifth

    public init(links: Int) {
        switch links {
        case ...0: self = .fifth
        case 1: self = .fourth
        case 2: self = .third
        case 3: self = .second
        default: self = .first
        }
    }

    public var coreDiameter: Double {
        switch self {
        case .first: 15
        case .second: 12
        case .third: 10
        case .fourth: 8
        case .fifth: 4
        }
    }

    /// The bloom's diameter: 0 for a star with no links, which has none.
    public var bloomDiameter: Double {
        switch self {
        case .first: 68
        case .second: 52
        case .third: 42
        case .fourth: 34
        case .fifth: 0
        }
    }

    /// The bloom's opacity at its middle.
    public var bloomPeak: Double {
        switch self {
        case .first: 0.26
        case .second: 0.22
        case .third: 0.19
        case .fourth: 0.16
        case .fifth: 0
        }
    }

    /// Four hairline spikes, the mark's sparkle: the most linked stars (and the selected and dragged ones).
    public var hasSpikes: Bool { self == .first }
}

/// The Wheel (docs/design/star-map.md, The Wheel): every song with a key sits in its key's cell on the
/// Camelot wheel, minor keys (A) on the inner ring and major keys (B) on the outer, key n at (n mod 12) ×
/// 30° clockwise from 12 o'clock, as on the web's wheel. Within a cell, tempo rises outward and songs spread
/// across the cell's middle 22°, pushed apart so no two overlap. Songs with no key ring the dial in a quiet
/// halo outside its codes, so they're still on the map (and their transitions still show) without
/// pretending to a key.
///
/// Coordinates are layout points (zoom 1) with the dial's centre at the origin and y growing downwards, as
/// on screen. Pure and deterministic.
public struct WheelLayout: Sendable, Equatable {
    /// One song to place.
    public struct Entry: Sendable, Hashable {
        public let id: String
        public let key: CamelotKey?
        public let bpm: Double?
        public let links: Int

        public init(id: String, key: CamelotKey?, bpm: Double?, links: Int) {
            self.id = id
            self.key = key
            self.bpm = bpm
            self.links = links
        }

        /// The core's radius at zoom 1.
        var coreRadius: Double { StarMagnitude(links: links).coreDiameter / 2 }
    }

    /// The minor ring (A), as fractions of the dial's radius R.
    public static let innerBand: ClosedRange<Double> = 0.44...0.70
    /// The major ring (B).
    public static let outerBand: ClosedRange<Double> = 0.74...1.00
    /// The rim, outside the outer ring.
    public static let rimRadius = 1.04
    /// Songs spread over the middle of their cell, this many degrees.
    public static let cellSpread = 22.0
    /// Tempo maps into the band less this share at each edge.
    public static let bandMargin = 0.08
    /// Kept clear between two cores, in points.
    public static let spacing = 6.0
    /// Passes of the push that keeps cores apart.
    public static let collisionPasses = 8
    /// The B codes sit this far outside the rim, in points; the A codes this far inside the inner ring.
    public static let outerCodeOffset = 14.0
    public static let innerCodeOffset = 10.0
    /// The halo of songs with no key sits this far outside the rim, past the codes.
    public static let haloOffset = 40.0
    /// A second halo ring, when the first is full, this much further out.
    public static let haloRingGap = 22.0

    /// The dial's radius R, in points: at least the radius asked for, more if a crowded cell needed room.
    public let radius: Double
    /// Every placed song's centre, by ID.
    public let positions: [String: MapPoint]
    /// Songs with no key, in the order given, round the halo.
    public let unkeyed: [String]
    /// The outermost halo ring's radius, or nil when every song has a key.
    public let haloRadius: Double?

    /// How far out the dial reaches, in points from its centre: the codes outside the rim (half an 11pt
    /// line beyond them) or the halo.
    public var extent: Double {
        let codes = radius * Self.rimRadius + Self.outerCodeOffset + 8
        return max(codes, (haloRadius ?? 0) + 10)
    }

    // MARK: - Geometry

    /// Key `number`'s angle, in radians clockwise from 12 o'clock: 12 at the top, 3 at the right.
    public static func angle(of number: Int) -> Double {
        Double(((number % 12) + 12) % 12) * .pi / 6
    }

    /// The point at `angle` (clockwise from 12 o'clock) and `radius` from the centre, y down.
    public static func point(angle: Double, radius: Double) -> MapPoint {
        MapPoint(x: sin(angle) * radius, y: -cos(angle) * radius)
    }

    /// A point's angle round the centre, clockwise from 12 o'clock, in 0..<2π.
    public static func angle(of point: MapPoint) -> Double {
        let a = atan2(point.x, -point.y)
        return a < 0 ? a + 2 * .pi : a
    }

    /// The ring a letter sits on, as fractions of R.
    public static func band(_ letter: CamelotKey.Letter) -> ClosedRange<Double> {
        letter == .a ? innerBand : outerBand
    }

    /// The smallest difference between two angles, in radians, 0...π.
    public static func angularDistance(_ a: Double, _ b: Double) -> Double {
        var d = (a - b).truncatingRemainder(dividingBy: 2 * .pi)
        if d < 0 { d += 2 * .pi }
        return min(d, 2 * .pi - d)
    }

    /// `a − b` wrapped into −π...π.
    static func signedDifference(_ a: Double, _ b: Double) -> Double {
        var d = (a - b).truncatingRemainder(dividingBy: 2 * .pi)
        if d > .pi { d -= 2 * .pi }
        if d < -.pi { d += 2 * .pi }
        return d
    }

    // MARK: - Computing

    /// The Wheel for `entries` on a dial of `radius` points (R; the app gives half the visible area's smaller
    /// side, less room for the codes, so the dial fits at zoom 1). When a cell is too crowded to keep its
    /// cores `spacing` apart, R grows until it isn't (up to about 4 times).
    public static func compute(_ entries: [Entry], radius: Double) -> WheelLayout {
        var seen: Set<String> = []
        let unique = entries.filter { seen.insert($0.id).inserted }
        let keyed = unique.filter { $0.key != nil }.sorted { $0.id < $1.id }
        let unkeyed = unique.filter { $0.key == nil }
        let tempo = TempoScale(keyed.compactMap(\.bpm))

        var r = max(radius, 40)
        var positions: [MapPoint] = []
        for attempt in 0..<12 {
            positions = place(keyed, radius: r, tempo: tempo)
            if attempt == 11 || !hasOverlap(keyed, positions) { break }
            r *= 1.15
        }

        var result: [String: MapPoint] = [:]
        for (entry, p) in zip(keyed, positions) { result[entry.id] = p }
        let halo = Self.halo(unkeyed, radius: r)
        for (id, p) in halo.positions { result[id] = p }
        return WheelLayout(radius: r, positions: result, unkeyed: unkeyed.map(\.id), haloRadius: halo.outer)
    }

    /// The order a screen reader reads the Wheel in (docs/design/star-map.md, Accessibility): clockwise from
    /// 12B round the outer ring, then from 12A round the inner one, each cell by BPM (slowest first, no BPM
    /// last), then the halo.
    public static func readingOrder(_ entries: [Entry]) -> [String] {
        let keyed = entries.filter { $0.key != nil }.sorted { a, b in
            let ka = a.key!, kb = b.key!
            if ka.letter != kb.letter { return ka.letter == .b }
            let ca = ka.number % 12, cb = kb.number % 12
            if ca != cb { return ca < cb }
            switch (a.bpm, b.bpm) {
            case let (x?, y?) where x != y: return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.id < b.id
            }
        }
        return keyed.map(\.id) + entries.filter { $0.key == nil }.map(\.id)
    }

    /// Where tempo goes: the library's 5th to 95th percentile BPM spans the band.
    struct TempoScale {
        let low: Double?
        let high: Double?

        init(_ bpms: [Double]) {
            let sorted = bpms.filter { $0.isFinite && $0 > 0 }.sorted()
            guard !sorted.isEmpty else {
                low = nil
                high = nil
                return
            }
            low = Self.percentile(sorted, 0.05)
            high = Self.percentile(sorted, 0.95)
        }

        static func percentile(_ sorted: [Double], _ p: Double) -> Double {
            let position = p * Double(sorted.count - 1)
            let i = Int(position.rounded(.down)), j = min(i + 1, sorted.count - 1)
            let t = position - Double(i)
            return sorted[i] * (1 - t) + sorted[j] * t
        }

        /// 0 at the slow edge, 1 at the fast one; 0.5 with no BPM or no spread.
        func fraction(_ bpm: Double?) -> Double {
            guard let bpm, bpm.isFinite, bpm > 0, let low, let high, high - low > 0.5 else { return 0.5 }
            return min(max((bpm - low) / (high - low), 0), 1)
        }
    }

    /// The golden ratio's fractional part: consecutive songs in a cell land far apart across it.
    private static let goldenStep = 0.618_033_988_749_895

    /// Each keyed song's place (in `entries` order), pushed apart.
    private static func place(_ entries: [Entry], radius r: Double, tempo: TempoScale) -> [MapPoint] {
        let spread = cellSpread * .pi / 180
        var countInCell: [CamelotKey: Int] = [:]
        // Polar: angle (clockwise from 12) and distance from the centre, in points.
        var theta: [Double] = []
        var rho: [Double] = []
        var limits: [(angle: Double, low: Double, high: Double)] = []
        for entry in entries {
            let key = entry.key!
            let k = countInCell[key, default: 0]
            countInCell[key] = k + 1
            let middle = angle(of: key.number)
            let offset = ((0.5 + Double(k) * goldenStep).truncatingRemainder(dividingBy: 1) - 0.5) * spread
            let band = band(key.letter)
            let width = band.upperBound - band.lowerBound
            let low = (band.lowerBound + width * bandMargin) * r
            let high = (band.upperBound - width * bandMargin) * r
            theta.append(middle + offset)
            rho.append(low + (high - low) * tempo.fraction(entry.bpm))
            limits.append((middle, low, high))
        }
        let n = entries.count
        let radii = entries.map(\.coreRadius)
        let pairs = neighbourPairs(entries)
        for _ in 0..<collisionPasses {
            var moved = false
            for (i, j) in pairs {
                do {
                    let need = radii[i] + radii[j] + spacing
                    let pi = point(angle: theta[i], radius: rho[i]), pj = point(angle: theta[j], radius: rho[j])
                    var dx = pi.x - pj.x, dy = pi.y - pj.y
                    var d = (dx * dx + dy * dy).squareRoot()
                    guard d < need else { continue }
                    if d < 1e-9 {
                        // On the same spot: apart along the circle, the earlier song anticlockwise.
                        let tangent = MapPoint(x: cos(theta[i]), y: sin(theta[i]))
                        dx = -tangent.x
                        dy = -tangent.y
                        d = 1
                    }
                    let push = (need - d) / 2
                    let ux = dx / d, uy = dy / d
                    for (index, sign) in [(i, 1.0), (j, -1.0)] {
                        // Split the push into along the circle and out from the centre: the angle takes all
                        // of its share, the radius half, so songs spread across the cell before they stack.
                        let radial = MapPoint(x: sin(theta[index]), y: -cos(theta[index]))
                        let tangential = MapPoint(x: cos(theta[index]), y: sin(theta[index]))
                        let px = ux * push * sign, py = uy * push * sign
                        let along = px * tangential.x + py * tangential.y
                        let out = px * radial.x + py * radial.y
                        let limit = limits[index]
                        theta[index] += along / max(rho[index], 1)
                        let offset = signedDifference(theta[index], limit.angle)
                        theta[index] = limit.angle + min(max(offset, -spread / 2), spread / 2)
                        rho[index] = min(max(rho[index] + out * 0.5, limit.low), limit.high)
                    }
                    moved = true
                }
            }
            if !moved { break }
        }
        return (0..<n).map { point(angle: theta[$0], radius: rho[$0]) }
    }

    /// Whether any two cores sit closer than they should (half a point of slack).
    private static func hasOverlap(_ entries: [Entry], _ positions: [MapPoint]) -> Bool {
        for (i, j) in neighbourPairs(entries) {
            let need = entries[i].coreRadius + entries[j].coreRadius + spacing - 0.5
            let dx = positions[i].x - positions[j].x, dy = positions[i].y - positions[j].y
            if dx * dx + dy * dy < need * need { return true }
        }
        return false
    }

    /// The pairs of keyed songs that could touch: in the same key number or the next one round, on either
    /// ring. Songs further apart are held in cells too far apart to meet.
    private static func neighbourPairs(_ entries: [Entry]) -> [(Int, Int)] {
        let numbers = entries.map { ($0.key?.number ?? 0) % 12 }
        var pairs: [(Int, Int)] = []
        for i in entries.indices {
            for j in (i + 1)..<entries.count {
                let d = abs(numbers[i] - numbers[j])
                if min(d, 12 - d) <= 1 { pairs.append((i, j)) }
            }
        }
        return pairs
    }

    /// Songs with no key, evenly round one or more rings outside the codes, starting just clockwise of 12
    /// o'clock.
    private static func halo(_ entries: [Entry], radius r: Double) -> (positions: [String: MapPoint], outer: Double?) {
        guard !entries.isEmpty else { return ([:], nil) }
        var positions: [String: MapPoint] = [:]
        var ring = r * rimRadius + haloOffset
        var rest = entries[...]
        var outer = ring
        while !rest.isEmpty {
            let biggest = rest.map(\.coreRadius).max() ?? 4
            let capacity = max(1, Int((2 * .pi * ring) / (2 * biggest + spacing + 8)))
            let here = rest.prefix(capacity)
            rest = rest.dropFirst(here.count)
            let step = 2 * .pi / Double(here.count)
            for (k, entry) in here.enumerated() {
                positions[entry.id] = point(angle: (Double(k) + 0.5) * step, radius: ring)
            }
            outer = ring
            ring += haloRingGap
        }
        return (positions, outer)
    }

    // MARK: - Chords

    /// A transition's line across the dial (docs/design/star-map.md, Lines): the quadratic's control point
    /// for a line from `a` to `b` on a dial centred at `center`, in any one coordinate space (screen or
    /// layout). The middle of the line pulled toward the centre by 0.2 + 0.5 × (the angle between the ends ÷
    /// 180°), so harmonic moves are short arcs near the rim and clashes cut across the middle; within one
    /// cell it bulges outward by 15% of its length; between a key and its relative (the same number, A and
    /// B) it's straight.
    public static func chordControl(
        from a: MapPoint, to b: MapPoint, center: MapPoint, fromKey: CamelotKey?, toKey: CamelotKey?
    ) -> MapPoint {
        let m = MapPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        if let fromKey, let toKey, fromKey.number == toKey.number {
            guard fromKey.letter == toKey.letter else { return m }
            let length = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
            var ox = m.x - center.x, oy = m.y - center.y
            var d = (ox * ox + oy * oy).squareRoot()
            if d < 1e-9 {
                ox = -(b.y - a.y)
                oy = b.x - a.x
                d = max((ox * ox + oy * oy).squareRoot(), 1e-9)
            }
            return MapPoint(x: m.x + ox / d * length * 0.15, y: m.y + oy / d * length * 0.15)
        }
        let rel = { (p: MapPoint) in MapPoint(x: p.x - center.x, y: p.y - center.y) }
        let between = angularDistance(angle(of: rel(a)), angle(of: rel(b)))
        let k = 0.2 + 0.5 * (between / .pi)
        return MapPoint(x: m.x + (center.x - m.x) * k, y: m.y + (center.y - m.y) * k)
    }
}
