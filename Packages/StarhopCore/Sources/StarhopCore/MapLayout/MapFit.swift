/// Fit with the spread: the zoom and camera `MapCamera.fit` gives the compact tree, then the tree spread into
/// whatever room that leaves (`MapSpread`), and the camera placed on the spread tree.
public enum MapFit {
    public struct Result: Sendable, Hashable {
        /// The zoom, and the camera centre in zoom-1 points of the spread layout.
        public let placement: MapCamera.Placement
        /// What to lay the tree out with (`MapMetrics.spread(_:)`) so the camera's framing holds.
        public let spread: MapSpread

        public var zoom: Double { placement.zoom }
    }

    /// Fits `tree` along `axis` in `visible`. `metricsAt` gives the zoom-1 table sized for a map drawn at a
    /// zoom (the hero card's height depends on how its title wraps at that zoom, `MapMetrics.withHeroTitle`),
    /// and `startZoom` is the zoom the map is drawn at now: Fit works out the zoom on the table for that, and
    /// again on the table for the zoom it picked if that differs, so it fits the card that's drawn.
    public static func fit(
        tree: MapTree, axis: MapAxis, metricsAt: (Double) -> MapMetrics, startZoom: Double, visible: MapSize,
        margins: MapCamera.Margins, limits: MapSpread.Limits, maximumZoom: Double = MapCamera.fitMaximumZoom
    ) -> Result {
        var metrics = metricsAt(startZoom)
        var compact = MapLayout.compute(tree: tree, axis: axis, metrics: metrics)
        var placement = MapCamera.fit(compact, visible: visible, margins: margins, maximumZoom: maximumZoom)
        if placement.zoom != startZoom {
            let again = metricsAt(placement.zoom)
            let layout = MapLayout.compute(tree: tree, axis: axis, metrics: again)
            if layout.bounds != compact.bounds {
                metrics = again
                compact = layout
                placement = MapCamera.fit(layout, visible: visible, margins: margins, maximumZoom: maximumZoom)
            }
        }
        return spreading(
            placement, tree: tree, axis: axis, metrics: metrics, visible: visible, margins: margins, limits: limits
        )
    }

    /// `placement` (on the compact tree) with the tree spread into the room it leaves, and the camera moved
    /// to frame the spread tree the same way.
    static func spreading(
        _ placement: MapCamera.Placement, tree: MapTree, axis: MapAxis, metrics: MapMetrics, visible: MapSize,
        margins: MapCamera.Margins, limits: MapSpread.Limits
    ) -> Result {
        let spread = MapSpread.solve(
            tree: tree, axis: axis, metrics: metrics, zoom: placement.zoom, visible: visible, margins: margins,
            limits: limits
        )
        guard !spread.isNone else { return Result(placement: placement, spread: .none) }
        let layout = MapLayout.compute(tree: tree, axis: axis, metrics: metrics.spread(spread))
        let center = MapCamera.center(for: layout, zoom: placement.zoom, visible: visible, margins: margins)
        return Result(placement: MapCamera.Placement(zoom: placement.zoom, center: center), spread: spread)
    }
}
