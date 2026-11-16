/// Which way the map runs (docs/design/m0-screens.md, Map): top to bottom on a narrow canvas, before
/// above and after below; left to right otherwise, before on the left.
public enum MapAxis: String, Sendable, Hashable, CaseIterable {
    case horizontal
    case vertical

    /// The canvas width under which the map runs top to bottom.
    public static let verticalBelowWidth: Double = 600

    /// Vertical when the canvas is under 600pt wide; otherwise horizontal.
    public static func forCanvasWidth(_ width: Double) -> MapAxis {
        width < verticalBelowWidth ? .vertical : .horizontal
    }
}

/// The kind of screen the map is on, for picking its metrics.
public enum MapDevice: String, Sendable, Hashable, CaseIterable {
    case phone
    case pad
    case mac
}

/// The map's sizes for one kind of screen, from the spec's table (docs/design/m0-screens.md, Map). Every
/// length is in points at zoom 1; `scaled(_:)` multiplies them all, which is how a committed zoom reaches
/// the layout so type stays sharp.
public struct MapMetrics: Sendable, Hashable {
    /// The focus card's layout: art on top (iPad and Mac) or at the leading edge (iPhone).
    public enum FocusStyle: String, Sendable, Hashable {
        case hero
        case compact
    }

    public var focusStyle: FocusStyle
    public var focusSize: MapSize
    public var focusArt: Double
    public var nodeSize: MapSize
    public var nodeArt: Double
    /// Between the facing edges of one step and the next, along the axis.
    public var stepGap: Double
    /// Between neighbouring cards in one step, across the axis.
    public var siblingGap: Double
    /// How many cards show under one parent at step 1, 2, and so on; the last carries on. The rest go into
    /// an "N more" slot.
    public var limits: [Int]
    /// How many steps each side shows. Two in M0; M1 raises it to four.
    public var steps: Int
    /// The "N more" slot's size across the axis, when the map runs left to right and top to bottom.
    public var moreBreadthHorizontal: Double
    public var moreBreadthVertical: Double
    /// On a map that runs top to bottom, "N more" sits in a lane of its own past its row (the row is the
    /// narrow way there, so it never runs off the side): the capsule's height, and its gap from the row.
    public var moreThickness: Double
    public var moreGap: Double
    /// The least control offset for a connector's curve, along the axis.
    public var minimumControlOffset: Double
    /// The zoom these lengths are scaled by (1 for the table's values).
    public private(set) var zoom: Double

    public init(
        focusStyle: FocusStyle, focusSize: MapSize, focusArt: Double, nodeSize: MapSize, nodeArt: Double,
        stepGap: Double, siblingGap: Double, limits: [Int], steps: Int = 2,
        moreBreadthHorizontal: Double = 32, moreBreadthVertical: Double = 88, moreThickness: Double = 28,
        moreGap: Double = 8, minimumControlOffset: Double = 40
    ) {
        self.focusStyle = focusStyle
        self.focusSize = focusSize
        self.focusArt = focusArt
        self.nodeSize = nodeSize
        self.nodeArt = nodeArt
        self.stepGap = stepGap
        self.siblingGap = siblingGap
        self.limits = limits
        self.steps = steps
        self.moreBreadthHorizontal = moreBreadthHorizontal
        self.moreBreadthVertical = moreBreadthVertical
        self.moreThickness = moreThickness
        self.moreGap = moreGap
        self.minimumControlOffset = minimumControlOffset
        self.zoom = 1
    }

    /// iPhone portrait: top to bottom, the compact focus card (338×148, art 132), nodes 176×72 with art 56.
    public static let phonePortrait = MapMetrics(
        focusStyle: .compact, focusSize: MapSize(width: 338, height: 148), focusArt: 132,
        nodeSize: MapSize(width: 176, height: 72), nodeArt: 56, stepGap: 40, siblingGap: 12, limits: [3, 2]
    )

    /// iPhone landscape: left to right, the compact focus card, nodes 208×56 with art 40.
    public static let phoneLandscape = MapMetrics(
        focusStyle: .compact, focusSize: MapSize(width: 338, height: 148), focusArt: 132,
        nodeSize: MapSize(width: 208, height: 56), nodeArt: 40, stepGap: 56, siblingGap: 10, limits: [3, 2]
    )

    /// iPad: the hero focus card, 256 wide with art 240; nodes 240×64 with art 48. The step gap is 64, not
    /// the table's 80, so Wasted's four cards fit an 11-inch iPad in landscape at zoom 0.8 (gate round 1).
    public static let pad = MapMetrics(
        focusStyle: .hero, focusSize: MapSize(width: 256, height: heroHeight(art: 240)), focusArt: 240,
        nodeSize: MapSize(width: 240, height: 64), nodeArt: 48, stepGap: 64, siblingGap: 12, limits: [6, 3]
    )

    /// Mac: the hero focus card, 240 wide with art 224; nodes 224×56 with art 40.
    public static let mac = MapMetrics(
        focusStyle: .hero, focusSize: MapSize(width: 240, height: heroHeight(art: 224)), focusArt: 224,
        nodeSize: MapSize(width: 224, height: 56), nodeArt: 40, stepGap: 72, siblingGap: 10, limits: [6, 3]
    )

    /// The hero card's height for its art: padding 8, the art, 10, a two-line 17pt title (42), 2, the 14pt
    /// artists (18), 10, the stats row (the large key badge, 30) and 10 at the bottom.
    public static func heroHeight(art: Double) -> Double {
        8 + art + 10 + 42 + 2 + 18 + 10 + 30 + 10
    }

    /// The table's row for this screen and axis. A top-to-bottom map always uses iPhone portrait's sizes,
    /// since only a narrow canvas runs that way.
    public static func standard(device: MapDevice, axis: MapAxis) -> MapMetrics {
        if axis == .vertical { return .phonePortrait }
        switch device {
        case .phone: return .phoneLandscape
        case .pad: return .pad
        case .mac: return .mac
        }
    }

    /// Every length multiplied by `factor` (limits and steps don't change). Zoom compounds.
    public func scaled(_ factor: Double) -> MapMetrics {
        var m = self
        m.focusSize = focusSize.scaled(factor)
        m.focusArt = focusArt * factor
        m.nodeSize = nodeSize.scaled(factor)
        m.nodeArt = nodeArt * factor
        m.stepGap = stepGap * factor
        m.siblingGap = siblingGap * factor
        m.moreBreadthHorizontal = moreBreadthHorizontal * factor
        m.moreBreadthVertical = moreBreadthVertical * factor
        m.moreThickness = moreThickness * factor
        m.moreGap = moreGap * factor
        m.minimumControlOffset = minimumControlOffset * factor
        m.zoom = zoom * factor
        return m
    }

    /// How many children show under a parent whose children are at `step` (1 is the focus's own).
    public func limit(atStep step: Int) -> Int {
        guard let last = limits.last else { return Int.max }
        let index = step - 1
        return max(1, index >= 0 && index < limits.count ? limits[index] : last)
    }

    func moreBreadth(_ axis: MapAxis) -> Double {
        axis == .horizontal ? moreBreadthHorizontal : moreBreadthVertical
    }
}
