/// Where the Network's camera goes and how far it zooms (docs/design/m1-network.md, Moving around). Pure
/// math on a `NetworkLayout` at zoom 1: a star's place on screen is its layout position times the zoom, and
/// its drawn size is in screen points (`NetworkMetrics`), so Fit pads the stars' bounds in screen points.
public enum NetworkCamera {
    /// Pinch, ⌘+ and ⌘−.
    public static let zoomRange: ClosedRange<Double> = 0.2...2.5
    /// ⌘+ and ⌘− step by this.
    public static let zoomStep = 1.25
    /// Fit never zooms in past this, so one star or a pair sits modestly in the middle of the sky.
    public static let fitMaximumZoom = 1.5
    /// At accessibility text sizes the Star Map opens closer, to make room for its bigger names
    /// (docs/design/map-larger-text.md, The camera makes room): Fit × √(size ÷ 11) for names of `fontSize`
    /// points, 1.41 at 22pt. Pinching out still reaches Fit.
    public static func accessibilityFitFactor(fontSize: Double) -> Double {
        NetworkLabels.growth(fontSize: fontSize).squareRoot()
    }

    /// The closest that opening zoom comes, in place of `fitMaximumZoom`.
    public static let accessibilityFitMaximumZoom = 1.6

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
    /// labels padded in screen points, at no more than 1.5 and no less than 0.2. Unlike the tree's Fit it may
    /// go right down to 0.2, because the sky is the point: every song shows by default, and a library of 300
    /// with 30 linked needs about 0.29 on an iPhone, 500 about 0.24. `factor` scales the zoom first
    /// (`accessibilityFitFactor(fontSize:)` at accessibility text sizes). `maximumZoom` raises the 1.5 for a
    /// small sky shown for its own sake (onboarding's sample) or for bigger names, within `zoomRange`.
    public static func fit(
        _ bounds: MapRect, visible: MapSize, margin: Double, factor: Double = 1, maximumZoom: Double = fitMaximumZoom
    ) -> Placement {
        let roomX = max(1, visible.width - 2 * margin - 2 * starPadding)
        let roomY = max(1, visible.height - 2 * margin - 2 * starPadding - labelPadding)
        let zoomX = bounds.width > 0 ? roomX / bounds.width : maximumZoom
        let zoomY = bounds.height > 0 ? roomY / bounds.height : maximumZoom
        let zoom = min(max(min(zoomX, zoomY) * factor, zoomRange.lowerBound), min(maximumZoom, zoomRange.upperBound))
        // The label hangs below the lowest stars: the middle sits half of it lower, in layout points.
        let center = MapPoint(x: bounds.midX, y: bounds.midY + labelPadding / 2 / zoom)
        return Placement(zoom: zoom, center: center)
    }

    /// The zoom after a pinch or a zoom command, kept in range.
    public static func clampedZoom(_ zoom: Double) -> Double {
        min(max(zoom, zoomRange.lowerBound), zoomRange.upperBound)
    }
}

/// The Network's drawing sizes (docs/design/m1-network.md, Stars), as numbers: the app draws them. Which
/// labels show is `NetworkLabels`.
public enum NetworkMetrics {
    /// A star's drawn size follows the zoom between these and holds outside them, so stars never balloon
    /// or vanish. The floor was 0.6, which left a one-link star about 8pt at the iPhone's Fit (gate,
    /// 2026-11-17); at 0.85 it's about 11.
    public static let starScaleRange: ClosedRange<Double> = 0.85...1.3

    /// The core's diameter at zoom 1, by magnitude (docs/design/star-map.md, Stars): 4pt with no links (All
    /// Songs only), 8, 10, 12, then 15pt for four or more. Smaller and hotter than the Network's 6 to 24pt
    /// discs, which read as dots; the bloom round each carries its size.
    public static func coreDiameter(links: Int) -> Double {
        StarMagnitude(links: links).coreDiameter
    }

    /// How much a star is scaled at `zoom`.
    public static func starScale(zoom: Double) -> Double {
        min(max(zoom, starScaleRange.lowerBound), starScaleRange.upperBound)
    }

    /// The halo's diameter, as a multiple of the core's.
    public static let haloFactor = 2.2
}
