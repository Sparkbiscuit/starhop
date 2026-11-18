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

    /// The edge fade (docs/design/m1-screens.md): the map's content fades to nothing over this at the
    /// leading, trailing and bottom edges of the visible map where the tree runs on past them
    /// (`MapEdgeFade`), 24 on iPhone and 40 on iPad and the Mac.
    public var edgeFade: Double { self == .phone ? 24 : 40 }

    /// What Fit keeps clear round a tree it frames whole: the art bar's margins, 16 on iPhone and 20 on
    /// iPad and the Mac. Nothing crosses an edge then, so there's no fade and the tree is crisp (art
    /// director, M1 re-gate: Wasted's whole chain at 0.805 on an iPad in landscape, as in M0).
    public var margin: Double { self == .phone ? 16 : 20 }

    /// What Fit and the camera keep clear when the tree overflows, where the fade is on: the fade plus 8,
    /// so 32 on iPhone and 48 on iPad and the Mac. Nothing you can tap at step 1 sits in the fade at Fit
    /// (art director, M1 gate). The keyboard ring's reveal keeps the same.
    public var overflowMargin: Double { edgeFade + 8 }

    /// The most Fit zooms in on a tree that has room to spare: 1.0 on iPhone, 1.25 on iPad and the Mac,
    /// where a small tree in a big window sat small in the middle of it (Nick, build 143: "doesn't take
    /// advantage of the space"). What zoom leaves over, `MapSpread` spreads.
    public var fitMaximumZoom: Double { self == .phone ? MapCamera.fitMaximumZoom : 1.25 }

    /// How far the tree may spread on this screen on a map running along `axis` (`MapSpread.Limits`).
    public func spreadLimits(axis: MapAxis) -> MapSpread.Limits { .standard(device: self, axis: axis) }

    /// Fit's two margins: `margin` round a whole tree, `overflowMargin` round one that runs off.
    public var fitMargins: MapCamera.Margins { MapCamera.Margins(whole: margin, overflow: overflowMargin) }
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
    /// Between neighbouring cards in one step that share a parent, across the axis.
    public var siblingGap: Double
    /// Between neighbouring cards at step 1, where one parent (the focus) has all the children: the sibling
    /// gap, or more on a wide window (`MapSpread`), so the first column fills the height there is.
    public var nearSiblingGap: Double
    /// Between neighbouring cards in one step whose parents differ: twice the sibling gap by default, so
    /// each parent's children read as one group as the steps fan out.
    public var groupGap: Double
    /// How many cards show under one parent at step 1, 2, and so on; the last carries on. The rest go into
    /// an "N more" slot.
    public var limits: [Int]
    /// How many steps each side shows: four (two in M0).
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
    /// A node card alone in its row (no siblings on its side at its step) is this wide across the axis, so
    /// long titles and artists fit; nil keeps `nodeSize`. iPhone portrait only (gate round 2): there a row
    /// is across the screen, and a lone card had 110pt of sky either side while its text was cut off.
    public var loneNodeAcross: Double?
    /// The empty side's slot along the axis ("Nothing before this yet"): the app sizes it to its text, so
    /// a tree with an empty side fits at a higher zoom. Nil makes it a node card's length.
    public var emptyLength: Double?
    /// The zoom these lengths are scaled by (1 for the table's values).
    public private(set) var zoom: Double
    /// The most ghost cards (`MapTree.Suggestions`) an empty side shows: 3, where they stack in step 1's
    /// column beside the add slot (left to right), and 2 on iPhone portrait, where they sit in one row of
    /// node cards past it and a third would run off the screen.
    public var suggestionLimit: Int

    public init(
        focusStyle: FocusStyle, focusSize: MapSize, focusArt: Double, nodeSize: MapSize, nodeArt: Double,
        stepGap: Double, siblingGap: Double, groupGap: Double? = nil, nearSiblingGap: Double? = nil,
        limits: [Int], steps: Int = 4,
        moreBreadthHorizontal: Double = 32, moreBreadthVertical: Double = 88, moreThickness: Double = 28,
        moreGap: Double = 8, minimumControlOffset: Double = 40, loneNodeAcross: Double? = nil,
        emptyLength: Double? = nil, suggestionLimit: Int = 3
    ) {
        self.suggestionLimit = suggestionLimit
        self.focusStyle = focusStyle
        self.focusSize = focusSize
        self.focusArt = focusArt
        self.nodeSize = nodeSize
        self.nodeArt = nodeArt
        self.stepGap = stepGap
        self.siblingGap = siblingGap
        self.nearSiblingGap = nearSiblingGap ?? siblingGap
        self.groupGap = groupGap ?? 2 * siblingGap
        self.limits = limits
        self.steps = steps
        self.moreBreadthHorizontal = moreBreadthHorizontal
        self.moreBreadthVertical = moreBreadthVertical
        self.moreThickness = moreThickness
        self.moreGap = moreGap
        self.minimumControlOffset = minimumControlOffset
        self.loneNodeAcross = loneNodeAcross
        self.emptyLength = emptyLength
        self.zoom = 1
    }

    /// Cards a parent shows at steps 1 to 4 (docs/design/m1-screens.md, Map: four steps): 3, 2, 1, 1 on
    /// iPhone and 6, 3, 1, 1 on iPad and the Mac. Steps 3 and 4 show each card's single best next card,
    /// the rest behind "N more", so far steps read as trails rather than a wall.
    public static let phoneLimits = [3, 2, 1, 1]
    public static let wideLimits = [6, 3, 1, 1]

    /// A card's opacity at steps 1 to 4, the last carrying on: it fades with distance (m1-screens.md). A
    /// line takes the opacity of the card it reaches out to.
    public static let stepOpacities: [Double] = [1, 0.85, 0.7, 0.55]

    /// The opacity of a card at `step`, or of the line out to it; 1 for the focus.
    public static func opacity(atStep step: Int) -> Double {
        guard step > 0, let last = stepOpacities.last else { return 1 }
        return step <= stepOpacities.count ? stepOpacities[step - 1] : last
    }

    /// iPhone portrait: top to bottom, the compact focus card (338×148, art 132), nodes 176×72 with art 56,
    /// or 260 wide when a card is alone in its row. Two ghost cards a side, side by side in 364pt.
    public static let phonePortrait = MapMetrics(
        focusStyle: .compact, focusSize: MapSize(width: 338, height: 148), focusArt: 132,
        nodeSize: MapSize(width: 176, height: 72), nodeArt: 56, stepGap: 40, siblingGap: 12, limits: phoneLimits,
        loneNodeAcross: 260, suggestionLimit: 2
    )

    /// iPhone landscape: left to right, the compact focus card, nodes 208×56 with art 40.
    public static let phoneLandscape = MapMetrics(
        focusStyle: .compact, focusSize: MapSize(width: 338, height: 148), focusArt: 132,
        nodeSize: MapSize(width: 208, height: 56), nodeArt: 40, stepGap: 56, siblingGap: 10, limits: phoneLimits
    )

    /// iPad: the hero focus card, 256 wide with art 240; nodes 240×64 with art 48. The step gap is 64, not
    /// the table's 80, so Wasted's four cards fit an 11-inch iPad in landscape at zoom 0.8 (gate round 1).
    /// The hero is as tall as a one-line title needs; `withHeroTitle(lines:)` makes room for two.
    public static let pad = MapMetrics(
        focusStyle: .hero, focusSize: MapSize(width: 256, height: heroHeight(art: 240)), focusArt: 240,
        nodeSize: MapSize(width: 240, height: 64), nodeArt: 48, stepGap: 64, siblingGap: 12, limits: wideLimits
    )

    /// Mac: the hero focus card, 240 wide with art 224; nodes 224×56 with art 40.
    public static let mac = MapMetrics(
        focusStyle: .hero, focusSize: MapSize(width: 240, height: heroHeight(art: 224)), focusArt: 224,
        nodeSize: MapSize(width: 224, height: 56), nodeArt: 40, stepGap: 72, siblingGap: 10, limits: wideLimits
    )

    /// The most cards any screen shows under a parent at each step: what `MapTree` builds by default, so
    /// one tree lays out for every screen.
    public static var widestLimits: [Int] {
        let all = [phonePortrait, phoneLandscape, pad, mac].map(\.limits).filter { !$0.isEmpty }
        let count = all.map(\.count).max() ?? 0
        return (0..<count).map { i in all.map { $0[min(i, $0.count - 1)] }.max() ?? 1 }
    }

    /// The hero card's height for its art, its title's lines and its artists' lines (1 or 2 each): padding
    /// 8, the art, 10, the 17pt title (21 a line), 2, the 14pt artists (18 a line), 10, the stats row (the
    /// large key badge, 30) and 10 at the bottom. Sized to the text, so a one-line title leaves no gap above
    /// the stats (gate round 2), and a long list of artists shows whole, as on the iPhone's focus card.
    public static func heroHeight(art: Double, titleLines: Int = 1, artistLines: Int = 1) -> Double {
        8 + art + 10 + 21 * Double(min(max(titleLines, 1), 2)) + 2 + 18 * Double(min(max(artistLines, 1), 2))
            + 10 + 30 + 10
    }

    /// The hero card sized for a focus whose title takes `lines` lines and whose artists take
    /// `artistLines`; the compact card is unchanged.
    public func withHeroTitle(lines: Int, artistLines: Int = 1) -> MapMetrics {
        guard focusStyle == .hero else { return self }
        var m = self
        m.focusSize.height = Self.heroHeight(art: focusArt / zoom, titleLines: lines, artistLines: artistLines) * zoom
        return m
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
        m.nearSiblingGap = nearSiblingGap * factor
        m.groupGap = groupGap * factor
        m.moreBreadthHorizontal = moreBreadthHorizontal * factor
        m.moreBreadthVertical = moreBreadthVertical * factor
        m.moreThickness = moreThickness * factor
        m.moreGap = moreGap * factor
        m.minimumControlOffset = minimumControlOffset * factor
        m.loneNodeAcross = loneNodeAcross.map { $0 * factor }
        m.emptyLength = emptyLength.map { $0 * factor }
        m.zoom = zoom * factor
        return m
    }

    /// These metrics with `spread` applied: every gap between steps multiplied by `along`, and the gap
    /// between step 1's cards set to `across` times the sibling gap. Apply it to the zoom-1 table, then
    /// `scaled(_:)`, so a zoomed layout stays the zoom-1 layout scaled.
    public func spread(_ spread: MapSpread) -> MapMetrics {
        var m = self
        m.stepGap = stepGap * max(1, spread.along)
        m.nearSiblingGap = siblingGap * max(1, spread.across)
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
