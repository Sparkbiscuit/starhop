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
    /// No links (unlinked songs, shown by default): the core alone, 70% of a one-link star's size, at 60%
    /// opacity, in its key's colour (docs/design/usability-1.md, 2).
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
        case .fifth: 5.6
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
/// across the cell's middle 22°, pushed apart so no two overlap.
///
/// With `unlinkedOutside` (every song shown, docs/design/usability-1.md, 2), a song with no transitions sits
/// in the outer part of its key's ring, nearer the rim than the linked songs, which keep the inner part.
///
/// Songs with no key yet sit in a small cluster below 6 o'clock, under the codes and a "No key yet"
/// caption, so they're still on the map (and their transitions still show) without pretending to a key.
/// Each takes a slot picked from its ID, so one leaving for its key's place moves no other.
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
    /// With `unlinkedOutside`: the share of a ring's tempo span the linked songs keep (its inner part), and
    /// the gap before the unlinked songs' outer part, as shares of that span.
    public static let linkedShare = 0.55
    public static let unlinkedGap = 0.04
    /// Unlinked songs may spread over this many degrees of their cell.
    public static let unlinkedSpread = 26.0
    /// The "No key yet" caption's middle sits about this far below the rim, under the 6B code, at zoom 1.
    public static let captionOffset = 36.0
    /// The cluster's top row sits this far below the rim, under the caption: room for the code and the
    /// caption, which keep their screen size, down to a zoom of about 0.55.
    public static let clusterOffset = 72.0
    /// The cluster's slots are filled to at most this share, so a song can take a slot from its ID alone.
    public static let clusterLoad = 0.6

    /// The dial's radius R, in points: at least the radius asked for, more if a crowded cell needed room.
    public let radius: Double
    /// Every placed song's centre, by ID.
    public let positions: [String: MapPoint]
    /// Songs with no key, in the order given, in the cluster below 6 o'clock.
    public let unkeyed: [String]
    /// The middle of the "No key yet" caption at zoom 1, or nil when every song has a key. (The app draws it
    /// midway between the 6B code and the cluster on screen, since the code keeps its screen distance from
    /// the rim as the dial zooms.)
    public let captionCenter: MapPoint?
    /// The rect the cluster's slots fill (their centres), or nil when every song has a key.
    public let cluster: MapRect?
    /// How much the codes have grown with the text size, 1 to 2 (docs/design/map-larger-text.md): the B codes'
    /// distance outside the rim, and the caption's and the cluster's below it, grow with them, so a bigger code
    /// keeps its room. 1 at the default size.
    public let codeScale: Double

    /// How far outside the rim the B codes' middles sit, in points: `outerCodeOffset`, grown with the codes.
    public var codeOffset: Double {
        Self.outerCodeOffset * codeScale
    }

    /// How far out the dial reaches, in points from its centre: the codes outside the rim (half an 11pt
    /// line beyond them, at the default size).
    public var extent: Double {
        radius * Self.rimRadius + codeOffset + 8 * codeScale
    }

    /// What Fit frames: the dial and its codes, and below them the caption and the cluster (with room for a
    /// star's halo and label under it).
    public var bounds: MapRect {
        let e = extent
        var bottom = e
        if let cluster { bottom = max(bottom, cluster.maxY + 16) }
        return MapRect(x: -e, y: -e, width: 2 * e, height: e + bottom)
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
    /// cores `spacing` apart, R grows until it isn't (up to about 4 times). With `unlinkedOutside`, songs with
    /// no links take the outer part of their ring, and tempo spreads by the linked songs' (when there are a
    /// few), so an unlinked song finding its key moves no linked one. `codeScale` is how much the codes have
    /// grown with the text size (1 at the default size).
    public static func compute(
        _ entries: [Entry], radius: Double, unlinkedOutside: Bool = false, codeScale: Double = 1
    ) -> WheelLayout {
        var seen: Set<String> = []
        let unique = entries.filter { seen.insert($0.id).inserted }
        let keyed = unique.filter { $0.key != nil }.sorted { $0.id < $1.id }
        let unkeyed = unique.filter { $0.key == nil }
        let linkedTempos = keyed.filter { $0.links > 0 }.compactMap(\.bpm)
        let tempo = TempoScale(unlinkedOutside && linkedTempos.count >= 4 ? linkedTempos : keyed.compactMap(\.bpm))

        // A crowded library starts near the size its fullest cell needs, rather than growing a dozen times.
        var r = max(radius, 40, 0.85 * packedRadius(keyed, unlinkedOutside: unlinkedOutside))
        var positions: [MapPoint] = []
        for attempt in 0..<12 {
            positions = place(keyed, radius: r, tempo: tempo, unlinkedOutside: unlinkedOutside)
            if attempt == 11 || !hasOverlap(keyed, positions) { break }
            r *= 1.15
        }

        var result: [String: MapPoint] = [:]
        for (entry, p) in zip(keyed, positions) { result[entry.id] = p }
        let cluster = Self.cluster(unkeyed, radius: r, codeScale: codeScale)
        for (id, p) in cluster.positions { result[id] = p }
        return WheelLayout(
            radius: r, positions: result, unkeyed: unkeyed.map(\.id),
            captionCenter: unkeyed.isEmpty ? nil : MapPoint(x: 0, y: r * rimRadius + captionOffset * codeScale),
            cluster: cluster.rect, codeScale: codeScale
        )
    }

    /// The order a screen reader reads the Wheel in (docs/design/star-map.md, Accessibility): clockwise from
    /// 12B round the outer ring, then from 12A round the inner one, each cell by BPM (slowest first, no BPM
    /// last), then the songs with no key.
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

    /// A cell, and whether it's the unlinked songs' part of it.
    private struct Cell: Hashable {
        let key: CamelotKey
        let outside: Bool
    }

    /// Each keyed song's place (in `entries` order), pushed apart.
    private static func place(_ entries: [Entry], radius r: Double, tempo: TempoScale, unlinkedOutside: Bool) -> [MapPoint] {
        var countInCell: [Cell: Int] = [:]
        // Polar: angle (clockwise from 12) and distance from the centre, in points.
        var theta: [Double] = []
        var rho: [Double] = []
        var limits: [(angle: Double, low: Double, high: Double, spread: Double)] = []
        for entry in entries {
            let key = entry.key!
            let outside = unlinkedOutside && entry.links == 0
            // Linked and unlinked songs count apart, so one joining the other part moves no song here.
            let cell = Cell(key: key, outside: outside)
            let k = countInCell[cell, default: 0]
            countInCell[cell] = k + 1
            let middle = angle(of: key.number)
            let spread = (outside ? unlinkedSpread : cellSpread) * .pi / 180
            let offset = ((0.5 + Double(k) * goldenStep).truncatingRemainder(dividingBy: 1) - 0.5) * spread
            let band = band(key.letter)
            let width = band.upperBound - band.lowerBound
            var low = (band.lowerBound + width * bandMargin) * r
            var high = (band.upperBound - width * bandMargin) * r
            if unlinkedOutside {
                let span = high - low
                if outside {
                    low += span * (linkedShare + unlinkedGap)
                } else {
                    high = low + span * linkedShare
                }
            }
            theta.append(middle + offset)
            rho.append(low + (high - low) * tempo.fraction(entry.bpm))
            limits.append((middle, low, high, spread))
        }
        let n = entries.count
        let radii = entries.map(\.coreRadius)
        let reach = 2 * (radii.max() ?? 0) + spacing
        for _ in 0..<collisionPasses {
            var moved = false
            // The pairs near enough to touch as this pass starts.
            let pairs = nearPairs((0..<n).map { point(angle: theta[$0], radius: rho[$0]) }, reach: reach)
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
                        theta[index] = limit.angle + min(max(offset, -limit.spread / 2), limit.spread / 2)
                        rho[index] = min(max(rho[index] + out * 0.5, limit.low), limit.high)
                    }
                    moved = true
                }
            }
            if !moved { break }
        }
        return (0..<n).map { point(angle: theta[$0], radius: rho[$0]) }
    }

    /// About the smallest R at which each cell's songs, packed edge to edge, fill no more than its room: the
    /// part of its ring it may use, across its spread.
    private static func packedRadius(_ entries: [Entry], unlinkedOutside: Bool) -> Double {
        var area: [Cell: Double] = [:]
        for entry in entries {
            guard let key = entry.key else { continue }
            let pitch = 2 * entry.coreRadius + spacing
            area[Cell(key: key, outside: unlinkedOutside && entry.links == 0), default: 0] += pitch * pitch * 0.866
        }
        var r = 0.0
        for (cell, needed) in area {
            let band = band(cell.key.letter)
            var depth = (band.upperBound - band.lowerBound) * (1 - 2 * bandMargin)
            if unlinkedOutside { depth *= cell.outside ? 1 - linkedShare - unlinkedGap : linkedShare }
            let middle = (band.lowerBound + band.upperBound) / 2
            let spread = (cell.outside ? unlinkedSpread : cellSpread) * .pi / 180
            // The room is depth × R by spread × middle × R.
            r = max(r, (needed / (depth * spread * middle)).squareRoot())
        }
        return r
    }

    /// Whether any two cores sit closer than they should (half a point of slack).
    private static func hasOverlap(_ entries: [Entry], _ positions: [MapPoint]) -> Bool {
        let reach = 2 * (entries.map(\.coreRadius).max() ?? 0) + spacing
        for (i, j) in nearPairs(positions, reach: reach) {
            let need = entries[i].coreRadius + entries[j].coreRadius + spacing - 0.5
            let dx = positions[i].x - positions[j].x, dy = positions[i].y - positions[j].y
            if dx * dx + dy * dy < need * need { return true }
        }
        return false
    }

    /// A square of the grid `nearPairs` sorts points into.
    private struct Bucket: Hashable {
        let x: Int
        let y: Int
    }

    /// Every pair of points (i < j, in that order) that could be within `reach` of each other: those in the
    /// same square of a `reach` grid or the next one round. Linear in the points, so 2,000 songs (Show All on
    /// a big library) stay quick where checking every pair in neighbouring keys didn't.
    private static func nearPairs(_ points: [MapPoint], reach: Double) -> [(Int, Int)] {
        let size = max(reach, 1)
        var buckets: [Bucket: [Int]] = [:]
        var home: [Bucket] = []
        home.reserveCapacity(points.count)
        for (i, p) in points.enumerated() {
            let b = Bucket(x: Int((p.x / size).rounded(.down)), y: Int((p.y / size).rounded(.down)))
            home.append(b)
            buckets[b, default: []].append(i)
        }
        var pairs: [(Int, Int)] = []
        var near: [Int] = []
        for i in points.indices {
            near.removeAll(keepingCapacity: true)
            let b = home[i]
            for dx in -1...1 {
                for dy in -1...1 {
                    guard let others = buckets[Bucket(x: b.x + dx, y: b.y + dy)] else { continue }
                    for j in others where j > i { near.append(j) }
                }
            }
            near.sort()
            for j in near { pairs.append((i, j)) }
        }
        return pairs
    }

    /// Songs with no key, in a hexagonal cluster below 6 o'clock, under the codes and the caption: rings round
    /// a middle slot, as many as keep the slots at most `clusterLoad` full. Up to seven songs fill the middle
    /// and the first ring by ID; more each take the slot their ID hashes to (or the next free one), so a song
    /// leaving for its key's place takes nothing else with it, until the cluster is small enough to lose a
    /// ring.
    private static func cluster(
        _ entries: [Entry], radius r: Double, codeScale: Double
    ) -> (positions: [String: MapPoint], rect: MapRect?) {
        guard !entries.isEmpty else { return ([:], nil) }
        let biggest = entries.map(\.coreRadius).max() ?? 2.8
        let pitch = 2 * biggest + spacing
        let rings = clusterRings(for: entries.count)
        let rowHeight = pitch * 3.0.squareRoot() / 2
        let top = r * rimRadius + clusterOffset * codeScale
        let middle = MapPoint(x: 0, y: top + Double(rings) * rowHeight)
        let slots = hexSlots(rings: rings).map { q, s in
            MapPoint(x: middle.x + pitch * (Double(q) + Double(s) / 2), y: middle.y + rowHeight * Double(s))
        }
        var positions: [String: MapPoint] = [:]
        let sorted = entries.sorted { $0.id < $1.id }
        if entries.count <= 7 {
            for (entry, slot) in zip(sorted, slots) { positions[entry.id] = slot }
        } else {
            var taken = Array(repeating: false, count: slots.count)
            let hashed: [(id: String, hash: UInt64)] = sorted.map { ($0.id, stableHash($0.id)) }
            let ordered = hashed.sorted { (a: (id: String, hash: UInt64), b: (id: String, hash: UInt64)) -> Bool in
                a.hash == b.hash ? a.id < b.id : a.hash < b.hash
            }
            for (id, hash) in ordered {
                var slot = Int(hash % UInt64(slots.count))
                while taken[slot] { slot = (slot + 1) % slots.count }
                taken[slot] = true
                positions[id] = slots[slot]
            }
        }
        let half = Double(rings) * pitch
        let rect = MapRect(x: middle.x - half, y: top, width: 2 * half, height: 2 * Double(rings) * rowHeight)
        return (positions, rect)
    }

    /// How many rings round its middle slot the cluster takes for `count` songs.
    public static func clusterRings(for count: Int) -> Int {
        guard count > 1 else { return 0 }
        let wanted = count <= 7 ? count : Int((Double(count) / clusterLoad).rounded(.up))
        var k = 1
        while 1 + 3 * k * (k + 1) < wanted { k += 1 }
        return k
    }

    /// A hexagon's slots in axial coordinates (q along a row, s down the rows): the middle first, then ring by
    /// ring, each ring clockwise from straight above.
    public static func hexSlots(rings: Int) -> [(Int, Int)] {
        var slots: [(Int, Int)] = [(0, 0)]
        guard rings > 0 else { return slots }
        for ring in 1...rings {
            var ringSlots: [(q: Int, s: Int, angle: Double)] = []
            for s in -ring...ring {
                for q in -ring...ring where max(abs(q), abs(s), abs(q + s)) == ring {
                    let p = MapPoint(x: Double(q) + Double(s) / 2, y: Double(s) * 3.0.squareRoot() / 2)
                    ringSlots.append((q, s, angle(of: p)))
                }
            }
            slots += ringSlots.sorted { $0.angle < $1.angle }.map { ($0.q, $0.s) }
        }
        return slots
    }

    /// FNV-1a over the ID's UTF-8: the same on every run and device (Swift's own hash is seeded per run).
    public static func stableHash(_ id: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in id.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return hash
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

extension WheelLayout {
    /// The Wheel for a chart, laid out again only when what places its stars changed: a song's key, tempo or
    /// links, which songs are in it, the dial's radius, the codes' size or where the unlinked go. A rating, a
    /// title, a note or a status leaves the entries as they were, so a library change like that costs a
    /// comparison, not a layout (the Star Map laid 2,000 songs out again on every change).
    public struct Memo: Sendable {
        public private(set) var layout: WheelLayout?
        /// How many times it has laid the Wheel out, for the tests.
        public private(set) var computeCount = 0
        private var entries: [Entry] = []
        private var radius = 0.0
        private var unlinkedOutside = false
        private var codeScale = 1.0

        public init() {}

        /// The Wheel for these entries: the last one when nothing that places a star changed.
        public mutating func layout(
            _ entries: [Entry], radius: Double, unlinkedOutside: Bool = false, codeScale: Double = 1
        ) -> WheelLayout {
            if let layout, radius == self.radius, unlinkedOutside == self.unlinkedOutside, codeScale == self.codeScale,
               entries == self.entries {
                return layout
            }
            let new = WheelLayout.compute(
                entries, radius: radius, unlinkedOutside: unlinkedOutside, codeScale: codeScale
            )
            layout = new
            self.entries = entries
            self.radius = radius
            self.unlinkedOutside = unlinkedOutside
            self.codeScale = codeScale
            computeCount += 1
            return new
        }
    }
}
