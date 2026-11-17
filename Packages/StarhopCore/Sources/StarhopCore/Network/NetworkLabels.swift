import Foundation

/// Which stars the Network names, and on which side (docs/design/m1-network.md, Labels): name what fits, as
/// a star chart or Maps does.
///
/// Labels are placed one at a time in priority order: the pinned stars (the ringed one, the playing one, the
/// hovered one), then the most links, then by title. Each goes 5pt under its core; if that rect, padded 4pt,
/// overlaps a label already placed or another star's core, it tries 5pt above; if that fails too, the star
/// goes unnamed. A label whose own line leaves through the bottom tries above first. Pinned stars always
/// get a label, on the first side that fits or on the first side tried if neither does.
///
/// Pure and deterministic, in screen points at one zoom (a star's place is its layout position times the
/// zoom; its core is `NetworkMetrics`'s size at that zoom). The app runs it when a zoom is committed (after
/// a pinch, a zoom command or Fit), not during a pinch, and when the pinned stars change.
public enum NetworkLabels {
    public enum Side: String, Sendable, Hashable {
        case below
        case above
    }

    /// Between a core's rim and its label.
    public static let gap = 5.0
    /// Kept clear round a label, against the labels placed before it and the other stars' cores.
    public static let padding = 4.0
    /// The widest a label is drawn: a longer title ends in an ellipsis.
    public static let maximumWidth = 120.0
    /// Unlinked stars (All Songs) are named only from this zoom up, unless pinned.
    public static let unlinkedMinimumZoom = 1.0

    /// Where each named star's label goes. `sizes` are the labels' sizes on screen (the title measured in the
    /// label's font; the width is capped at `maximumWidth` here), and a star with no size isn't named.
    /// `pinned` are the ringed, playing and hovered stars, in that order (missing ones and repeats are
    /// skipped). `titles` order stars with the same number of links; the song ID breaks a tie.
    public static func place(
        _ layout: NetworkLayout, zoom: Double, sizes: [String: MapSize], pinned: [String] = [],
        titles: [String: String] = [:]
    ) -> [String: Side] {
        place(
            stars: layout.stars, lines: layout.lines.map { ($0.from, $0.to) }, zoom: zoom, sizes: sizes,
            pinned: pinned, titles: titles
        )
    }

    /// The same for stars placed by hand: `lines` are pairs of indices into `stars`.
    public static func place(
        stars: [NetworkLayout.Star], lines: [(from: Int, to: Int)], zoom: Double, sizes: [String: MapSize],
        pinned: [String] = [], titles: [String: String] = [:]
    ) -> [String: Side] {
        let scale = NetworkMetrics.starScale(zoom: zoom)
        let centers = stars.map { $0.position.scaled(zoom) }
        let radii = stars.map { NetworkMetrics.coreDiameter(links: $0.links) * scale / 2 }
        var index: [String: Int] = [:]
        for (i, star) in stars.enumerated() where index[star.id] == nil {
            index[star.id] = i
        }
        // Each star's lines, as polylines on screen, for the side its label tries first.
        var curves = Array(repeating: [[MapPoint]](), count: stars.count)
        for (from, to) in lines where stars.indices.contains(from) && stars.indices.contains(to) {
            guard let curve = NetworkLayout.curve(from: stars[from], to: stars[to], zoom: zoom) else { continue }
            let points = curve.points(segments: 12)
            curves[from].append(points)
            curves[to].append(points)
        }

        var placed: [MapRect] = []
        var result: [String: Side] = [:]
        // Pinned stars are tried first, in their order; their labels always show.
        let pins = pinned.reduce(into: [Int]()) { pins, id in
            if let i = index[id], !pins.contains(i) { pins.append(i) }
        }
        let rest = order(stars, titles: titles).filter { !pins.contains($0) }

        for (rank, i) in (pins + rest).enumerated() {
            let star = stars[i]
            let isPinned = rank < pins.count
            guard result[star.id] == nil, var size = sizes[star.id], size.width > 0, size.height > 0 else { continue }
            if !isPinned, star.links == 0, zoom < unlinkedMinimumZoom { continue }
            size.width = min(size.width, maximumWidth)
            let below = rect(center: centers[i], coreRadius: radii[i], size: size, side: .below)
            let above = rect(center: centers[i], coreRadius: radii[i], size: size, side: .above)
            // A label under a star whose own line leaves through the bottom would sit on that line: above
            // goes first there, if it's clear of the star's lines.
            let crossesBelow = curves[i].contains { crosses($0, below) }
            let crossesAbove = curves[i].contains { crosses($0, above) }
            let sides: [Side] = crossesBelow && !crossesAbove ? [.above, .below] : [.below, .above]
            func fits(_ side: Side) -> Bool {
                let padded = (side == .below ? below : above).outset(by: padding)
                if placed.contains(where: { $0.overlaps(padded) }) { return false }
                for j in centers.indices where j != i {
                    if circle(centers[j], radius: radii[j], overlaps: padded) { return false }
                }
                return true
            }
            guard let side = sides.first(where: fits) ?? (isPinned ? sides[0] : nil) else { continue }
            result[star.id] = side
            placed.append(side == .below ? below : above)
        }
        return result
    }

    /// The stars' indices in the order their labels are placed after the pinned ones: more links first, then
    /// by title, then by ID.
    public static func order(_ stars: [NetworkLayout.Star], titles: [String: String]) -> [Int] {
        stars.indices.sorted { a, b in
            let sa = stars[a], sb = stars[b]
            if sa.links != sb.links { return sa.links > sb.links }
            let ta = titles[sa.id] ?? sa.id, tb = titles[sb.id] ?? sb.id
            let order = ta.localizedStandardCompare(tb)
            return order == .orderedSame ? sa.id < sb.id : order == .orderedAscending
        }
    }

    /// A label's rect on screen, its star's centre at `center`: centred across the star, `gap` under the
    /// core's rim or above it.
    public static func rect(center: MapPoint, coreRadius: Double, size: MapSize, side: Side) -> MapRect {
        let width = min(size.width, maximumWidth)
        let y = side == .below ? center.y + coreRadius + gap : center.y - coreRadius - gap - size.height
        return MapRect(x: center.x - width / 2, y: y, width: width, height: size.height)
    }

    // MARK: - Geometry

    private static func circle(_ center: MapPoint, radius: Double, overlaps rect: MapRect) -> Bool {
        let x = min(max(center.x, rect.minX), rect.maxX)
        let y = min(max(center.y, rect.minY), rect.maxY)
        let dx = center.x - x, dy = center.y - y
        return dx * dx + dy * dy < radius * radius
    }

    /// Whether a polyline passes through a rect.
    static func crosses(_ points: [MapPoint], _ rect: MapRect) -> Bool {
        guard points.count > 1 else { return false }
        for k in 1..<points.count where segment(points[k - 1], points[k], meets: rect) {
            return true
        }
        return false
    }

    /// Liang and Barsky's clip: whether segment a–b has any point strictly inside `rect`.
    private static func segment(_ a: MapPoint, _ b: MapPoint, meets rect: MapRect) -> Bool {
        let dx = b.x - a.x, dy = b.y - a.y
        var t0 = 0.0, t1 = 1.0
        let edges: [(p: Double, q: Double)] = [
            (-dx, a.x - rect.minX), (dx, rect.maxX - a.x), (-dy, a.y - rect.minY), (dy, rect.maxY - a.y),
        ]
        for (p, q) in edges {
            if p == 0 {
                if q <= 0 { return false }
            } else {
                let t = q / p
                if p < 0 {
                    if t > t1 { return false }
                    t0 = max(t0, t)
                } else {
                    if t < t0 { return false }
                    t1 = min(t1, t)
                }
            }
        }
        return t0 < t1
    }
}

extension MapRect {
    /// The rect grown by `amount` on every side.
    public func outset(by amount: Double) -> MapRect {
        MapRect(x: minX - amount, y: minY - amount, width: width + 2 * amount, height: height + 2 * amount)
    }
}

/// A line as it's drawn (docs/design/m1-network.md, Lines): a quadratic curve from rim to rim, 3pt off each
/// core, bending 12% of its length to its right, in screen points at one zoom.
public struct NetworkCurve: Sendable, Hashable {
    public let start: MapPoint
    public let control: MapPoint
    public let end: MapPoint

    /// The point at `t` (0 at the start, 1 at the end).
    public func point(at t: Double) -> MapPoint {
        let u = 1 - t
        return MapPoint(
            x: u * u * start.x + 2 * u * t * control.x + t * t * end.x,
            y: u * u * start.y + 2 * u * t * control.y + t * t * end.y
        )
    }

    /// The curve as `segments` straight pieces.
    public func points(segments: Int) -> [MapPoint] {
        let n = max(1, segments)
        return (0...n).map { point(at: Double($0) / Double(n)) }
    }
}

extension NetworkLayout {
    /// Off each core's rim, where a line starts and ends.
    public static let lineRimGap = 3.0
    /// How far a line bends to its right, as a share of its length.
    public static let lineBend = 0.12

    /// `line` as drawn at `zoom`, with stars at their layout positions times the zoom (add the content's
    /// origin to put it on the canvas). Nil when the two cores are too close for a line between them.
    public func curve(_ line: Line, zoom: Double) -> NetworkCurve? {
        Self.curve(from: stars[line.from], to: stars[line.to], zoom: zoom)
    }

    /// A line from one star to another, as drawn at `zoom`.
    public static func curve(from: Star, to: Star, zoom: Double) -> NetworkCurve? {
        let scale = NetworkMetrics.starScale(zoom: zoom)
        let a = from.position.scaled(zoom), b = to.position.scaled(zoom)
        let dx = b.x - a.x, dy = b.y - a.y
        let length = max((dx * dx + dy * dy).squareRoot(), 0.001)
        let ux = dx / length, uy = dy / length
        let startOff = NetworkMetrics.coreDiameter(links: from.links) * scale / 2 + lineRimGap
        let endOff = NetworkMetrics.coreDiameter(links: to.links) * scale / 2 + lineRimGap
        guard length > startOff + endOff + 2 else { return nil }
        let start = MapPoint(x: a.x + ux * startOff, y: a.y + uy * startOff)
        let end = MapPoint(x: b.x - ux * endOff, y: b.y - uy * endOff)
        // The web's bend: the middle of the trimmed line, 12% of the full length to its right.
        let control = MapPoint(x: (start.x + end.x) / 2 - dy * lineBend, y: (start.y + end.y) / 2 + dx * lineBend)
        return NetworkCurve(start: start, control: control, end: end)
    }
}
