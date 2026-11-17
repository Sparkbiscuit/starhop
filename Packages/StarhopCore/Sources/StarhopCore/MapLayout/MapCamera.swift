/// Where the map's camera goes and how far it zooms (docs/design/m0-screens.md, Map, Canvas): Fit, and the
/// camera after a refocus. Pure math on a layout computed at zoom 1; the layout scales linearly with zoom,
/// so a point here times the zoom is the point on the zoomed map.
public enum MapCamera {
    /// The zoom the map allows, by pinch or by ⌘+ and ⌘−.
    public static let zoomRange: ClosedRange<Double> = 0.6...1.6
    /// Fit shows the whole tree only if that needs at least this zoom...
    public static let wholeTreeMinimumZoom: Double = 0.8
    /// ...and otherwise never goes below this either, so a card's title stays at 12pt or more. A busy tree
    /// that needs less runs off the edges as whole cards to pan to, with the focus in the middle; a pinch can
    /// still go down to 0.6.
    public static let fitMinimumZoom: Double = 0.8
    /// ...and never zooms in past this.
    public static let fitMaximumZoom: Double = 1.0
    /// At accessibility text sizes the map opens at this zoom.
    public static let accessibilityZoom: Double = 1.25
    /// An overflowing tree puts the focus this far along the axis, so "after" gets the room.
    public static let overflowFocusFraction: Double = 0.42

    public struct Placement: Sendable, Hashable {
        public let zoom: Double
        /// The point, in zoom-1 layout coordinates, that goes at the middle of the visible area.
        public let center: MapPoint

        public init(zoom: Double, center: MapPoint) {
            self.zoom = zoom
            self.center = center
        }
    }

    /// Fit: the whole tree if that needs zoom 0.8 or more, capped at `maximumZoom` (1.0, or 1.25 at
    /// accessibility sizes); otherwise the focus plus step 1, at the zoom that needs but never below
    /// `fitMinimumZoom` (0.8). `layout` is computed at zoom 1; `visible` is the area the map can be seen in
    /// (the canvas minus the bars and the player), and `margin` stays clear round the edge.
    public static func fit(
        _ layout: MapLayout, visible: MapSize, margin: Double, maximumZoom: Double = fitMaximumZoom
    ) -> Placement {
        let room = available(visible, margin)
        let whole = layout.bounds
        let wholeZoom = min(room.width / max(whole.width, 1), room.height / max(whole.height, 1))
        let zoom: Double
        if wholeZoom >= wholeTreeMinimumZoom {
            zoom = min(wholeZoom, maximumZoom)
        } else {
            let near = layout.bounds(throughStep: 1)
            let nearZoom = min(room.width / max(near.width, 1), room.height / max(near.height, 1))
            zoom = min(max(nearZoom, fitMinimumZoom), maximumZoom)
        }
        return Placement(zoom: zoom, center: center(for: layout, zoom: zoom, visible: visible, margin: margin))
    }

    /// The camera at `zoom`: the whole tree centred when it fits; otherwise the focus along the axis at 42%
    /// of the visible length, kept clear of empty sky past the tree's ends, and never cutting off the focus
    /// and step 1 when they fit, nor the focus and the step after it when only they fit.
    public static func center(for layout: MapLayout, zoom: Double, visible: MapSize, margin: Double) -> MapPoint {
        let whole = layout.bounds
        let near = layout.bounds(throughStep: 1)
        let ahead = aheadBounds(layout)
        let focus = layout.focus?.frame.center ?? .zero
        let halfWidth = (visible.width / 2 - margin) / zoom
        let halfHeight = (visible.height / 2 - margin) / zoom
        let alongX = layout.axis == .horizontal
        // Where the camera would put the focus if the tree overflows: 42% along the axis, centred across.
        let shiftX = alongX ? (0.5 - overflowFocusFraction) * visible.width / zoom : 0
        let shiftY = alongX ? 0 : (0.5 - overflowFocusFraction) * visible.height / zoom
        let x = place(
            desired: focus.x + shiftX, whole: (whole.minX, whole.maxX), near: (near.minX, near.maxX),
            ahead: alongX ? (ahead.minX, ahead.maxX) : nil, half: halfWidth, edge: (visible.width / 2) / zoom
        )
        let y = place(
            desired: focus.y + shiftY, whole: (whole.minY, whole.maxY), near: (near.minY, near.maxY),
            ahead: alongX ? nil : (ahead.minY, ahead.maxY), half: halfHeight, edge: (visible.height / 2) / zoom
        )
        return MapPoint(x: x, y: y)
    }

    /// One dimension: centre the tree if it fits; otherwise start from `desired`, keep the view inside the
    /// tree, and keep `near` (the focus and step 1) in view when it fits. `half` is half the visible length
    /// less the margin, `edge` half of all of it.
    ///
    /// When `near` fits only into the margins, it's centred, so both sides of step 1 show whole with what's
    /// left split evenly, rather than the focus going to 42% and the step before it losing its art past the
    /// edge (Mac gate: Wasted beside the inspector cut brand new chanel$ at the sidebar). When it doesn't fit
    /// at all, the focus stays at 42% so the step after shows whole: along the axis, `ahead` (the focus and
    /// the step after it) is kept inside the margins when it fits there, so that step, often the empty
    /// side's "Add Next…", never sits in the edge fade (art director, M1 gate: an iPad in portrait).
    private static func place(
        desired: Double, whole: (Double, Double), near: (Double, Double), ahead: (Double, Double)?, half: Double,
        edge: Double
    ) -> Double {
        if whole.1 - whole.0 <= 2 * half {
            return (whole.0 + whole.1) / 2
        }
        var c = min(max(desired, whole.0 + half), whole.1 - half)
        if near.1 - near.0 <= 2 * half {
            c = min(max(c, near.1 - half), near.0 + half)
        } else if near.1 - near.0 <= 2 * edge {
            c = (near.0 + near.1) / 2
        } else if let ahead, ahead.1 - ahead.0 <= 2 * half {
            c = min(max(c, ahead.1 - half), ahead.0 + half)
        }
        return c
    }

    /// The focus and everything at step 1 after it: its cards, its "N more" and its empty side's slot.
    private static func aheadBounds(_ layout: MapLayout) -> MapRect {
        var rect = layout.focus?.frame ?? MapRect(x: 0, y: 0, width: 0, height: 0)
        for card in layout.cards where card.side == .after && card.step == 1 { rect = rect.union(card.frame) }
        for slot in layout.more where slot.side == .after && slot.step == 1 { rect = rect.union(slot.frame) }
        for empty in layout.empties where empty.side == .after { rect = rect.union(empty.frame) }
        return rect
    }

    /// What the camera keeps when the area the map is seen in changes: the bars settling at launch, the
    /// player coming or going, the inspector opening, the window resizing.
    public enum Framing: String, Sendable, Hashable {
        /// Placed by Fit (the first look, an import, ⌘0, the Show menu) and not moved since: fit again.
        case fitted
        /// Placed by a refocus at the zoom the map had: put the focus where `center(for:)` says again.
        case focused
        /// Moved by hand (a pan, a pinch, a zoom command, the keyboard ring): keep the same point in the
        /// middle.
        case moved
    }

    /// The camera for `framing` in a new visible area. `layout` is at zoom 1; `zoom` and `center` are where
    /// the camera is now (`center` in zoom-1 layout points).
    public static func reframe(
        _ framing: Framing, layout: MapLayout, zoom: Double, center current: MapPoint, visible: MapSize,
        margin: Double, maximumZoom: Double = fitMaximumZoom
    ) -> Placement {
        switch framing {
        case .fitted:
            return fit(layout, visible: visible, margin: margin, maximumZoom: maximumZoom)
        case .focused:
            return Placement(zoom: zoom, center: center(for: layout, zoom: zoom, visible: visible, margin: margin))
        case .moved:
            return Placement(zoom: zoom, center: current)
        }
    }

    /// The zoom after a pinch or a zoom command, kept in range.
    public static func clampedZoom(_ zoom: Double) -> Double {
        clamp(zoom, zoomRange)
    }

    private static func available(_ visible: MapSize, _ margin: Double) -> MapSize {
        MapSize(width: max(1, visible.width - 2 * margin), height: max(1, visible.height - 2 * margin))
    }

    private static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
