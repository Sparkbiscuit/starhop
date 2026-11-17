/// How far the tree spreads out to fill the window it's framed in (Nick on build 143: "the tree view
/// doesn't necessarily take advantage of the space in the way it should").
///
/// Fit picks a zoom from the compact tree, as before. Whatever room that leaves, because the zoom has hit
/// its cap or because the other dimension is the one that limits it, goes into the gaps instead of staying
/// empty sky:
///
/// - `along` multiplies every gap between steps (the lines get longer, and a label has room to sit on
///   one),
/// - `across` multiplies the gap between step 1's cards, so the first column fans out over the height
///   there is. Past step 1 the columns keep their gaps: they hold three cards a parent and then one, so
///   spreading them would only make every trail taller than the window.
///
/// Each is solved against the real layout (a spread layout's bounds, not a formula), so what Fit frames is
/// what's drawn, and each stops at a cap (`Limits`) so a small tree on a big window is airy, never lost.
/// It's computed from the zoom-1 layout and scales with the zoom like everything else, so a pinch never
/// moves a card relative to another; it's worked out again only when the camera frames something new (Fit,
/// a refocus, a change of window).
public struct MapSpread: Sendable, Hashable {
    /// Multiplies the gap between steps. At least 1.
    public var along: Double
    /// Multiplies the gap between step 1's cards. At least 1.
    public var across: Double

    public init(along: Double = 1, across: Double = 1) {
        self.along = along
        self.across = across
    }

    /// The table's gaps, unchanged.
    public static let none = MapSpread()

    public var isNone: Bool { along <= 1 && across <= 1 }

    /// How far a screen lets the tree spread, in zoom-1 points.
    public struct Limits: Sendable, Hashable {
        /// The most the gaps between steps grow by (a multiplier).
        public var along: Double
        /// The widest the gap between step 1's cards goes, in points at zoom 1.
        public var acrossGap: Double

        public init(along: Double, acrossGap: Double) {
            self.along = along
            self.acrossGap = acrossGap
        }

        /// Nothing spreads: iPhone portrait, which runs top to bottom in a column the screen is already
        /// full of, keeps its look (the art director passed it).
        public static let none = Limits(along: 1, acrossGap: 0)

        /// The iPhone in landscape is short, so it spreads only a little; the iPad and the Mac spread both
        /// ways. Cards sit at most a card's own height apart (56 and 64pt), so a fan is airy, not scattered.
        public static func standard(device: MapDevice, axis: MapAxis) -> Limits {
            guard axis == .horizontal else { return .none }
            switch device {
            case .phone: return Limits(along: 1.5, acrossGap: 24)
            case .pad: return Limits(along: 1.8, acrossGap: 64)
            case .mac: return Limits(along: 1.8, acrossGap: 56)
            }
        }
    }

    /// What a framed tree is measured on.
    enum Region {
        /// All of it, inside the whole-tree margins.
        case whole
        /// The focus and step 1, inside the overflow margins.
        case near
    }

    /// The region `layout` (compact) is framed on at `zoom` in `visible`, and the room that leaves for it in
    /// zoom-1 points; nil when even the focus and step 1 overflow, so there's nothing to spread into.
    static func framing(
        _ layout: MapLayout, zoom: Double, visible: MapSize, margins: MapCamera.Margins
    ) -> (region: Region, room: MapSize)? {
        func room(_ margin: Double) -> MapSize {
            MapSize(
                width: max(1, visible.width - 2 * margin) / zoom, height: max(1, visible.height - 2 * margin) / zoom
            )
        }
        let whole = room(margins.whole)
        if layout.bounds.width <= whole.width + 1e-9, layout.bounds.height <= whole.height + 1e-9 {
            return (.whole, whole)
        }
        let near = room(margins.overflow)
        let bounds = layout.bounds(throughStep: 1)
        if bounds.width <= near.width + 1e-9, bounds.height <= near.height + 1e-9 {
            return (.near, near)
        }
        return nil
    }

    /// The spread that fills the room round the tree as the camera frames it at `zoom`: `tree` laid out along
    /// `axis` with `metrics` (the zoom-1 table, its hero card sized for `zoom`), in `visible` with
    /// `margins`. `.none` when the tree already fills the window, or overflows it.
    public static func solve(
        tree: MapTree, axis: MapAxis, metrics: MapMetrics, zoom: Double, visible: MapSize,
        margins: MapCamera.Margins, limits: Limits
    ) -> MapSpread {
        guard limits.along > 1 || limits.acrossGap > metrics.siblingGap, zoom > 0 else { return .none }
        let compact = MapLayout.compute(tree: tree, axis: axis, metrics: metrics)
        guard let (region, room) = framing(compact, zoom: zoom, visible: visible, margins: margins) else { return .none }
        func bounds(_ layout: MapLayout) -> MapRect {
            region == .whole ? layout.bounds : layout.bounds(throughStep: 1)
        }
        func extents(_ rect: MapRect) -> (along: Double, across: Double) {
            axis == .horizontal ? (rect.width, rect.height) : (rect.height, rect.width)
        }
        let roomAlong = axis == .horizontal ? room.width : room.height
        let roomAcross = axis == .horizontal ? room.height : room.width

        // Along first: the gaps between steps grow until the framed part is as long as the room.
        var spread = MapSpread.none
        if limits.along > 1 {
            spread.along = largest(from: 1, to: limits.along, fits: roomAlong) { factor in
                extents(bounds(MapLayout.compute(
                    tree: tree, axis: axis, metrics: metrics.spread(MapSpread(along: factor))
                ))).along
            }
        }
        // Then across, with the gaps along already as they'll be.
        let gap = metrics.siblingGap
        if limits.acrossGap > gap, gap > 0 {
            spread.across = largest(from: 1, to: limits.acrossGap / gap, fits: roomAcross) { factor in
                extents(bounds(MapLayout.compute(
                    tree: tree, axis: axis, metrics: metrics.spread(MapSpread(along: spread.along, across: factor))
                ))).across
            }
        }
        return spread
    }

    /// The largest factor in `low...high` whose `measure` is at most `limit`, where `measure` never shrinks
    /// as the factor grows: `low` if even that is over, `high` if it all fits. A few secant steps on a
    /// measure that's piecewise linear, each one a whole layout, so the answer is kept to the point and
    /// never left over the limit.
    private static func largest(
        from low: Double, to high: Double, fits limit: Double, _ measure: (Double) -> Double
    ) -> Double {
        let tolerance = 0.25
        let lowValue = measure(low)
        guard lowValue <= limit + 1e-9 else { return low }
        let highValue = measure(high)
        if highValue <= limit + 1e-9 { return high }
        var (a, b) = (low, high)
        var (fa, fb) = (lowValue, highValue)
        var best = low
        for _ in 0..<6 {
            // Where the line through both ends reaches the limit.
            let span = fb - fa
            let x = span > 1e-9 ? a + (limit - fa) / span * (b - a) : (a + b) / 2
            let candidate = min(max(x, a + 1e-6), b - 1e-6)
            let value = measure(candidate)
            if value <= limit + 1e-9 {
                best = max(best, candidate)
                (a, fa) = (candidate, value)
                if limit - value <= tolerance { break }
            } else {
                (b, fb) = (candidate, value)
            }
        }
        return best
    }
}
