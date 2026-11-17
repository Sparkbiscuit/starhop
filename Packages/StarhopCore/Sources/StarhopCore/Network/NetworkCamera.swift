/// Where the Network's camera goes and how far it zooms (docs/design/m1-network.md, Moving around). Pure
/// math on a `NetworkLayout` at zoom 1: a star's place on screen is its layout position times the zoom, and
/// its drawn size is in screen points (`NetworkMetrics`), so Fit pads the stars' bounds in screen points.
public enum NetworkCamera {
    /// Pinch, ⌘+ and ⌘−.
    public static let zoomRange: ClosedRange<Double> = 0.3...2.5
    /// ⌘+ and ⌘− step by this.
    public static let zoomStep = 1.25
    /// Fit never zooms in past this, so one star or a pair sits modestly in the middle of the sky.
    public static let fitMaximumZoom = 1.5
    /// At accessibility text sizes the Network opens at Fit × this (capped at `fitMaximumZoom`).
    public static let accessibilityFitFactor = 1.25

    /// Screen points round the stars' centres that Fit keeps in view: the biggest halo (2.2 × 24pt × 1.3,
    /// halved) at the sides and top, and below it room for a label (5pt under the core, up to 15pt tall).
    public static let starPadding = 32.0
    public static let labelPadding = 22.0

    public struct Placement: Sendable, Hashable {
        public let zoom: Double
        /// The layout point (zoom 1) that goes in the middle of the visible area.
        public let center: MapPoint

        public init(zoom: Double, center: MapPoint) {
            self.zoom = zoom
            self.center = center
        }
    }

    /// Fit: the whole sky in `visible` with `margin` clear round it (40pt, 24 on iPhone), its stars and
    /// labels padded in screen points, at no more than 1.5 and no less than 0.3. Unlike the tree's Fit it may
    /// go right down to 0.3, because the sky is the point. `factor` scales the zoom first (1.25 at
    /// accessibility text sizes).
    public static func fit(_ bounds: MapRect, visible: MapSize, margin: Double, factor: Double = 1) -> Placement {
        let roomX = max(1, visible.width - 2 * margin - 2 * starPadding)
        let roomY = max(1, visible.height - 2 * margin - 2 * starPadding - labelPadding)
        let zoomX = bounds.width > 0 ? roomX / bounds.width : fitMaximumZoom
        let zoomY = bounds.height > 0 ? roomY / bounds.height : fitMaximumZoom
        let zoom = min(max(min(zoomX, zoomY) * factor, zoomRange.lowerBound), fitMaximumZoom)
        // The label hangs below the lowest stars: the middle sits half of it lower, in layout points.
        let center = MapPoint(x: bounds.midX, y: bounds.midY + labelPadding / 2 / zoom)
        return Placement(zoom: zoom, center: center)
    }

    /// The zoom after a pinch or a zoom command, kept in range.
    public static func clampedZoom(_ zoom: Double) -> Double {
        min(max(zoom, zoomRange.lowerBound), zoomRange.upperBound)
    }
}

/// The Network's drawing sizes (docs/design/m1-network.md, Stars and Labels), as numbers: the app draws
/// them.
public enum NetworkMetrics {
    /// A star's drawn size follows the zoom between these and holds outside them, so stars never balloon
    /// or vanish.
    public static let starScaleRange: ClosedRange<Double> = 0.6...1.3

    /// The core's diameter at zoom 1: 6pt with no links (All Songs only), 13, 17, 20, then 24pt for four
    /// or more.
    public static func coreDiameter(links: Int) -> Double {
        switch links {
        case ...0: 6
        case 1: 13
        case 2: 17
        case 3: 20
        default: 24
        }
    }

    /// How much a star is scaled at `zoom`.
    public static func starScale(zoom: Double) -> Double {
        min(max(zoom, starScaleRange.lowerBound), starScaleRange.upperBound)
    }

    /// The halo's diameter, as a multiple of the core's.
    public static let haloFactor = 2.2

    /// A bright star (3 or more links) keeps its label when the rest are hidden, as a star chart names
    /// its bright stars.
    public static func isBright(links: Int) -> Bool {
        links >= 3
    }

    /// Every label shows from this zoom up...
    public static let labelsOnZoom = 0.9
    /// ...and they hide again under this, so a pinch that hovers round 0.9 doesn't flicker them.
    public static let labelsOffZoom = 0.85

    /// Whether every label shows at `zoom`, given whether they did before (hysteresis).
    public static func showsAllLabels(zoom: Double, before: Bool) -> Bool {
        before ? zoom >= labelsOffZoom : zoom >= labelsOnZoom
    }
}
