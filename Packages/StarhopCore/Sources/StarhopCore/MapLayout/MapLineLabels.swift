/// A transition's label on the map: the pill that shows a line's flames, status and how its two songs relate
/// (docs/design/m1-screens.md, Lines you can tap). Nick on build 143: "the labels are overlapping a bit".
///
/// The old pill sat on its line's middle at one fixed size. Between two columns that is a gap 64 to 72pt
/// wide, and the pill is about 190, so it covered both cards' art and the lines of the siblings beside it.
/// Now the layout places it: `MapLayout.lineLabels` finds, for each line, a spot along its curve where the
/// label touches no card, no "N more" slot, no empty side's slot, no other line and no other label, and
/// gives it the largest of three styles that fits there:
///
/// - `full`: the status glyph, how the keys and tempos relate, and the flames;
/// - `compact`: the status glyph and the flames;
/// - `mark`: the flames, or the status glyph on a line with none.
///
/// A line with no clear spot for even its mark has no label (the card's VoiceOver text and the line's
/// dashes and weight still carry the facts). The guarantee is the point, so it holds for every line at
/// once, at every step count, zoom and text size: the audit in the tests lays all of them out together.
public struct MapLineLabel: Sendable, Hashable, Identifiable {
    /// From the most to the least it says.
    public enum Style: Int, Sendable, Hashable, CaseIterable, Comparable {
        case full
        case compact
        case mark

        public static func < (a: Style, b: Style) -> Bool { a.rawValue < b.rawValue }
    }

    /// The line's `MapLayout.Edge.id`.
    public let id: String
    public let style: Style
    public let frame: MapRect
    /// Where along the curve its middle sits, 0 at the from-song's card and 1 at the to-song's.
    public let t: Double
}

/// How big a label is in each style, for one line, in the layout's points (the zoomed layout, not zoom 1:
/// a label's type doesn't scale with the zoom, so one that fits at 1.0 may not at 0.8). The app measures its
/// pill at the current text size; the tests pass whatever size they like.
public struct MapLabelSizes: @unchecked Sendable {
    public var size: (MapLayout.Edge, MapLineLabel.Style) -> MapSize

    public init(_ size: @escaping (MapLayout.Edge, MapLineLabel.Style) -> MapSize) {
        self.size = size
    }

    /// The same three sizes for every line, scaled by `scale` (the text size's factor: 1 at the default).
    public static func fixed(
        full: MapSize = MapSize(width: 190, height: 30), compact: MapSize = MapSize(width: 84, height: 26),
        mark: MapSize = MapSize(width: 38, height: 22), scale: Double = 1
    ) -> MapLabelSizes {
        MapLabelSizes { _, style in
            switch style {
            case .full: full.scaled(scale)
            case .compact: compact.scaled(scale)
            case .mark: mark.scaled(scale)
            }
        }
    }
}

extension MapLayout {
    /// How far from a card, a slot, a line or another label a label's edge stays.
    public static let labelClearance: Double = 4

    /// How far along its line, from the card nearer the focus toward the farther one, a label likes to sit:
    /// just past the middle, where the lines of a parent's children have spread apart, then outward both
    /// ways.
    private static let preferredSpots: [Double] = [0.55, 0.5, 0.6, 0.45, 0.65, 0.4, 0.7, 0.35, 0.75, 0.3, 0.8, 0.25, 0.85, 0.2]

    /// A label for each of `only` (every line when nil), placed clear of everything, in line order (step 1
    /// first, then outward). Lines with no clear spot get none.
    ///
    /// The lines leaving one card (or arriving at it) take one style together, so a fan reads as a set: the
    /// largest style that gives the most of them a spot. A line the fan's style leaves out then gets the
    /// largest smaller one that fits it.
    public func lineLabels(
        sizes: MapLabelSizes, only: Set<String>? = nil, clearance: Double = MapLayout.labelClearance
    ) -> [MapLineLabel] {
        var obstacles: [MapRect] = cards.map(\.frame) + more.map(\.frame) + empties.map(\.frame)
        let curves = edges.map { Curve($0) }
        // The lines of each parent's fan, in line order.
        var fans: [[Int]] = []
        var fanOf: [String: Int] = [:]
        let parents = cardParent
        for (i, edge) in edges.enumerated() where only?.contains(edge.id) ?? true {
            let key = edge.side.rawValue + "/" + (parents[edge.cardID] ?? edge.cardID)
            if let n = fanOf[key] { fans[n].append(i) } else { fanOf[key] = fans.count; fans.append([i]) }
        }

        var labels: [MapLineLabel] = []
        for fan in fans {
            func attempt(_ style: MapLineLabel.Style, _ lines: [Int], _ taken: [MapRect]) -> [(Int, MapLineLabel)] {
                var blocked = taken
                var placed: [(Int, MapLineLabel)] = []
                for i in lines {
                    let edge = edges[i]
                    let size = sizes.size(edge, style)
                    guard size.width > 0, size.height > 0,
                          let found = place(
                              edge: edge, size: size, obstacles: blocked, curves: curves,
                              others: curves.indices.filter { $0 != i }, clearance: clearance
                          ) else { continue }
                    placed.append((i, MapLineLabel(id: edge.id, style: style, frame: found.frame, t: found.t)))
                    blocked.append(found.frame)
                }
                return placed
            }
            var best: [(Int, MapLineLabel)] = []
            for style in MapLineLabel.Style.allCases {
                let trial = attempt(style, fan, obstacles)
                if trial.count > best.count { best = trial }
            }
            var taken = obstacles + best.map(\.1.frame)
            let left = fan.filter { i in !best.contains { $0.0 == i } }
            let smaller = MapLineLabel.Style.allCases.filter { style in best.first.map { style > $0.1.style } ?? true }
            for i in left {
                for style in smaller {
                    if let extra = attempt(style, [i], taken).first {
                        best.append(extra)
                        taken.append(extra.1.frame)
                        break
                    }
                }
            }
            obstacles = taken
            labels += best.sorted { $0.0 < $1.0 }.map(\.1)
        }
        // Line order: step 1 first, then outward.
        let order = Dictionary(uniqueKeysWithValues: edges.enumerated().map { ($1.id, $0) })
        return labels.sorted { order[$0.id, default: 0] < order[$1.id, default: 0] }
    }

    /// The label for one line, clear of everything on the map, or nil when there's no room for even its mark.
    public func lineLabel(
        for edgeID: String, sizes: MapLabelSizes, clearance: Double = MapLayout.labelClearance
    ) -> MapLineLabel? {
        lineLabels(sizes: sizes, only: [edgeID], clearance: clearance).first
    }

    /// Each card's parent's identity, so the lines leaving one card can be taken as a fan.
    private var cardParent: [String: String] {
        Dictionary(cards.compactMap { card in card.parentID.map { (card.id, $0) } }, uniquingKeysWith: { first, _ in first })
    }

    private func place(
        edge: Edge, size: MapSize, obstacles: [MapRect], curves: [Curve], others: [Int], clearance: Double
    ) -> (frame: MapRect, t: Double)? {
        for spot in Self.preferredSpots {
            // `spot` runs from the card nearer the focus: an after line starts there (`t` is `spot`), and a
            // before line ends there (`t` is `1 - spot`).
            let t = edge.side == .before ? 1 - spot : spot
            let frame = MapRect(center: edge.point(at: t), size: size)
            let padded = MapRect(
                x: frame.minX - clearance, y: frame.minY - clearance, width: frame.width + 2 * clearance,
                height: frame.height + 2 * clearance
            )
            if obstacles.contains(where: { $0.overlaps(padded) }) { continue }
            if others.contains(where: { curves[$0].crosses(padded) }) { continue }
            return (frame, t)
        }
        return nil
    }

    /// A line as a short run of straight pieces, for asking whether a label's box meets it.
    private struct Curve {
        let points: [MapPoint]
        let bounds: MapRect

        init(_ edge: Edge) {
            let n = 24
            points = (0...n).map { edge.point(at: Double($0) / Double(n)) }
            var rect = MapRect(x: points[0].x, y: points[0].y, width: 0, height: 0)
            for p in points { rect = rect.union(MapRect(x: p.x, y: p.y, width: 0, height: 0)) }
            bounds = rect
        }

        /// True when any piece passes through `box` (touching an edge doesn't count).
        func crosses(_ box: MapRect) -> Bool {
            guard bounds.overlaps(box) else { return false }
            for i in 1..<points.count where Self.segment(points[i - 1], points[i], meets: box) { return true }
            return false
        }

        /// Liang-Barsky: whether the segment from `a` to `b` runs through the open box.
        private static func segment(_ a: MapPoint, _ b: MapPoint, meets box: MapRect) -> Bool {
            var t0 = 0.0, t1 = 1.0
            let dx = b.x - a.x, dy = b.y - a.y
            let checks: [(Double, Double)] = [
                (-dx, a.x - box.minX), (dx, box.maxX - a.x), (-dy, a.y - box.minY), (dy, box.maxY - a.y),
            ]
            for (p, q) in checks {
                if abs(p) < 1e-12 {
                    if q <= 0 { return false }
                } else {
                    let r = q / p
                    if p < 0 {
                        if r > t1 { return false }
                        t0 = max(t0, r)
                    } else {
                        if r < t0 { return false }
                        t1 = min(t1, r)
                    }
                }
            }
            return t1 - t0 > 1e-9
        }
    }
}
