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
    /// The widest a label is drawn at the default text size: a longer title ends in an ellipsis. Bigger names
    /// are wider (`maximumWidth(fontSize:mapWidth:)`).
    public static let maximumWidth = 120.0
    /// Unlinked stars (All Songs) are named only from this zoom up, unless pinned; more with bigger names
    /// (`unlinkedZoomFactor(fontSize:)`).
    public static let unlinkedMinimumZoom = 1.0

    // MARK: - Larger Text

    // docs/design/map-larger-text.md: every name the map draws grows with Dynamic Type to exactly twice its
    // default size and stops. A bigger name is wider, darker-edged and may take two lines; it never shrinks,
    // so fewer fit, and the placement order decides which. At the default size (and below it) every number
    // here is what it always was.

    /// A star's name at the default text size: `.caption2`, 11pt.
    public static let defaultFontSize = 11.0
    /// The biggest a name grows: twice its default (between AX1's 20pt and AX2's 24pt).
    public static let maximumFontSize = 22.0
    /// The size names stopped at before they grew to twice (1.36 times 11). Past it the unlinked stars wait
    /// for a closer zoom.
    public static let unlinkedFontSize = 15.0
    /// The widest a Wheel name grows.
    public static let wheelGrownMaximumWidth = 160.0
    /// Between the Wheel's unlinked stars being named and not: Fit times this, at names up to
    /// `unlinkedFontSize`.
    public static let wheelUnlinkedFitFactor = 1.25

    /// A name's point size for the text size, from `.caption2` scaled (`scaled`, 11 at Large): it follows
    /// Dynamic Type to `maximumFontSize` and stops there.
    public static func fontSize(scaled: Double) -> Double {
        min(scaled, maximumFontSize)
    }

    /// How much a name of `fontSize` has grown from the default: 1 at or below it, 2 at most.
    public static func growth(fontSize: Double) -> Double {
        max(1, min(fontSize, maximumFontSize) / defaultFontSize)
    }

    /// The widest a Constellations name is drawn at `fontSize`: 120pt at the default size, 120 × size ÷ 11
    /// above it and never more than half the map's width (`mapWidth`).
    public static func maximumWidth(fontSize: Double, mapWidth: Double) -> Double {
        guard fontSize > defaultFontSize else { return maximumWidth }
        return min(maximumWidth * growth(fontSize: fontSize), mapWidth / 2)
    }

    /// The widest a Wheel name is drawn at `fontSize`: 96pt at the default size, 96 × size ÷ 11 above it, at
    /// most 160.
    public static func wheelMaximumWidth(fontSize: Double) -> Double {
        guard fontSize > defaultFontSize else { return wheelMaximumWidth }
        return min(wheelMaximumWidth * growth(fontSize: fontSize), wheelGrownMaximumWidth)
    }

    /// The radius of the `nightNavy` shadow drawn twice under a name: 2pt at the default size, 2 × size ÷ 11
    /// above it, at most 4, so a big name keeps its edge on a bright cloud.
    public static func shadowRadius(fontSize: Double) -> Double {
        min(2 * growth(fontSize: fontSize), 4)
    }

    /// How much closer the camera must come before the unlinked stars are named: 1 for names up to 15pt,
    /// size ÷ 15 past it (1.47 at 22pt). Fewer names, never smaller ones.
    public static func unlinkedZoomFactor(fontSize: Double) -> Double {
        fontSize > unlinkedFontSize ? min(fontSize, maximumFontSize) / unlinkedFontSize : 1
    }

    /// Constellations: the zoom from which the unlinked stars are named, for names of `fontSize`.
    public static func unlinkedMinimumZoom(fontSize: Double) -> Double {
        unlinkedMinimumZoom * unlinkedZoomFactor(fontSize: fontSize)
    }

    /// The Wheel: the zoom from which the unlinked stars are named, for names of `fontSize` and the Wheel's
    /// Fit zoom `fit`: Fit × 1.25, × size ÷ 15 past 15pt (Fit × 1.83 at 22pt).
    public static func wheelUnlinkedMinimumZoom(fit: Double, fontSize: Double) -> Double {
        fit * wheelUnlinkedFitFactor * unlinkedZoomFactor(fontSize: fontSize)
    }

    /// A name set in two lines at most (docs/design/map-larger-text.md, Two lines before none).
    public struct NameLines: Sendable, Hashable {
        /// One line, or two broken between words.
        public let lines: [String]
        /// The widest line, as measured.
        public let width: Double

        public init(lines: [String], width: Double) {
            self.lines = lines
            self.width = width
        }
    }

    /// `title` in at most two lines no wider than `width` each, as `measure` (a string's drawn width) has
    /// them: whole on one line when it fits; else broken between two words, at the break that leaves the
    /// lines most even (the narrowest block); nil when no break fits both lines, or the title is one word too
    /// wide, so the name isn't drawn (the nameplate and VoiceOver still have it). Never a third line, never an
    /// ellipsis. Breaks only at spaces a line may break at (not a no-break space).
    public static func lines(_ title: String, width: Double, measure: (String) -> Double) -> NameLines? {
        let whole = measure(title)
        if whole <= width { return NameLines(lines: [title], width: whole) }
        let words = title.split(whereSeparator: isBreakingSpace).map(String.init)
        guard words.count > 1 else { return nil }
        var best: NameLines?
        for k in 1..<words.count {
            let first = words[..<k].joined(separator: " ")
            let a = measure(first)
            // Each later break makes the first line longer: once it's too wide, so is every one after.
            guard a <= width else { break }
            let second = words[k...].joined(separator: " ")
            let b = measure(second)
            guard b <= width else { continue }
            let widest = max(a, b)
            if best.map({ widest < $0.width }) ?? true {
                best = NameLines(lines: [first, second], width: widest)
            }
        }
        return best
    }

    private static func isBreakingSpace(_ c: Character) -> Bool {
        c.isWhitespace && c != "\u{00A0}" && c != "\u{202F}" && c != "\u{2007}"
    }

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
    /// core's rim or above it, at most `maximum` wide (a bigger name's is wider: `maximumWidth(fontSize:mapWidth:)`).
    public static func rect(
        center: MapPoint, coreRadius: Double, size: MapSize, side: Side, maximum: Double = maximumWidth
    ) -> MapRect {
        let width = min(size.width, maximum)
        let y = side == .below ? center.y + coreRadius + gap : center.y - coreRadius - gap - size.height
        return MapRect(x: center.x - width / 2, y: y, width: width, height: size.height)
    }

    // MARK: - Any arrangement

    /// How a placed label's text lines up in its rect.
    public enum Alignment: String, Sendable, Hashable {
        case leading
        case center
        case trailing
    }

    /// One place a label could go: its rect on screen and how its text lines up there.
    public struct Spot: Sendable, Hashable {
        public let rect: MapRect
        public let alignment: Alignment

        public init(rect: MapRect, alignment: Alignment) {
            self.rect = rect
            self.alignment = alignment
        }
    }

    /// In the Wheel a label goes outward along its star's radius (docs/design/star-map.md, Labels).
    public static let wheelGap = 6.0
    /// The widest a Wheel label is drawn.
    public static let wheelMaximumWidth = 96.0
    /// Within this many degrees of 12 or 6 o'clock a Wheel label is centred over or under its star.
    public static let wheelCentredDegrees = 20.0
    /// Within this many degrees of 12 or 6 o'clock a Wheel label stays inside the rim (`wheelSpots`).
    public static let wheelRimDegrees = 60.0
    /// How far inside the rim such a label keeps.
    public static let wheelRimMargin = 4.0
    /// How far a centred Wheel label may slide sideways off its star to clear a dial code.
    public static let wheelNudge = 10.0
    /// Kept clear beside a dial code, past the labels' own padding: a name level with "11B" and nearer than
    /// this read with it as one phrase ("11B Spring"; art director, 2026-11-25). Above and below it the
    /// padding alone keeps them apart.
    public static let codeClearance = 12.0

    /// A dial code centred at `center`, as an obstacle for the labels (`place`): wider by `codeClearance` on
    /// each side.
    public static func codeObstacle(center: MapPoint, size: MapSize) -> MapRect {
        MapRect(
            x: center.x - size.width / 2 - codeClearance, y: center.y - size.height / 2,
            width: size.width + 2 * codeClearance, height: size.height
        )
    }

    /// Where a Wheel label tries to go, best first: outward along the radius from the dial's centre
    /// (`dialCenter`), 6pt past the core, leading on the right half, trailing on the left, centred within
    /// 20° of the top and bottom, the text upright; then under the star, then over it.
    ///
    /// With `rim` (the rim's radius on screen), a star within `wheelRimDegrees` of 12 or 6 o'clock keeps its
    /// label inside the rim, `wheelRimMargin` clear of it. There a name runs along the ring of codes, and past
    /// the rim it sat in their row ("11B Spring Outside" across the top of a busy Wheel; first-use walk,
    /// 2026-11-24); on the sides a name runs out between the codes, clear of them. A star that is always named
    /// (`mayCross`: selected, playing, hovered) still tries the spots past the rim, after the ones inside. A star
    /// past the rim itself (in the "No key yet" cluster) is named as before.
    ///
    /// After those, each centred spot slid `wheelNudge` to either side, for a name that would sit too near a
    /// dial code (`codeClearance`).
    ///
    /// A bigger name is up to `maximum` wide (`wheelMaximumWidth(fontSize:)`). One set in two lines
    /// (`twoLines`) goes only over or under its star, centred, never outward along the radius
    /// (docs/design/map-larger-text.md).
    public static func wheelSpots(
        center: MapPoint, dialCenter: MapPoint, coreRadius: Double, size: MapSize, rim: Double? = nil,
        mayCross: Bool = false, maximum: Double = wheelMaximumWidth, twoLines: Bool = false
    ) -> [Spot] {
        let spots = allWheelSpots(
            center: center, dialCenter: dialCenter, coreRadius: coreRadius, size: size, rim: rim, mayCross: mayCross,
            maximum: maximum
        )
        return twoLines ? spots.filter { $0.alignment == .center } : spots
    }

    private static func allWheelSpots(
        center: MapPoint, dialCenter: MapPoint, coreRadius: Double, size: MapSize, rim: Double?, mayCross: Bool,
        maximum: Double
    ) -> [Spot] {
        let width = min(size.width, maximum)
        let dx = center.x - dialCenter.x, dy = center.y - dialCenter.y
        let d = max((dx * dx + dy * dy).squareRoot(), 1e-9)
        let ux = dx / d, uy = dy / d
        let anchor = MapPoint(x: center.x + ux * (coreRadius + wheelGap), y: center.y + uy * (coreRadius + wheelGap))
        // Degrees from 12 o'clock, clockwise.
        let angle = WheelLayout.angle(of: MapPoint(x: dx, y: dy)) * 180 / .pi
        let outward: Spot
        if angle <= wheelCentredDegrees || angle >= 360 - wheelCentredDegrees {
            outward = Spot(rect: MapRect(x: anchor.x - width / 2, y: anchor.y - size.height, width: width, height: size.height), alignment: .center)
        } else if abs(angle - 180) <= wheelCentredDegrees {
            outward = Spot(rect: MapRect(x: anchor.x - width / 2, y: anchor.y, width: width, height: size.height), alignment: .center)
        } else if angle < 180 {
            outward = Spot(rect: MapRect(x: anchor.x, y: anchor.y - size.height / 2, width: width, height: size.height), alignment: .leading)
        } else {
            outward = Spot(rect: MapRect(x: anchor.x - width, y: anchor.y - size.height / 2, width: width, height: size.height), alignment: .trailing)
        }
        let narrow = MapSize(width: width, height: size.height)
        func centred(_ side: Side) -> Spot {
            Spot(rect: rect(center: center, coreRadius: coreRadius, size: narrow, side: side, maximum: width), alignment: .center)
        }
        var spots = [outward, centred(.below), centred(.above)]
        spots += spots.filter { $0.alignment == .center }.flatMap { spot in
            [-wheelNudge, wheelNudge].map { dx in
                let r = spot.rect
                return Spot(rect: MapRect(x: r.minX + dx, y: r.minY, width: r.width, height: r.height), alignment: .center)
            }
        }
        // Stars past the rim (the "No key yet" cluster under 6 o'clock) are named as before.
        guard let rim, d < rim, min(angle, 360 - angle) <= wheelRimDegrees || abs(angle - 180) <= wheelRimDegrees else {
            return spots
        }
        let limit = rim - wheelRimMargin
        func inside(_ spot: Spot) -> Bool {
            let r = spot.rect
            return [(r.minX, r.minY), (r.maxX, r.minY), (r.minX, r.maxY), (r.maxX, r.maxY)].allSatisfy { x, y in
                let cx = x - dialCenter.x, cy = y - dialCenter.y
                return cx * cx + cy * cy <= limit * limit
            }
        }
        let within = spots.filter(inside)
        return mayCross ? within + spots.filter { !inside($0) } : within
    }

    /// Where a Constellations label tries to go: 5pt under the core, then over it; over first when one of
    /// the star's own lines (`curves`, polylines on screen) leaves through the bottom and not the top. A bigger
    /// name is up to `maximum` wide (`maximumWidth(fontSize:mapWidth:)`).
    public static func constellationSpots(
        center: MapPoint, coreRadius: Double, size: MapSize, curves: [[MapPoint]], maximum: Double = maximumWidth
    ) -> [Spot] {
        let below = rect(center: center, coreRadius: coreRadius, size: size, side: .below, maximum: maximum)
        let above = rect(center: center, coreRadius: coreRadius, size: size, side: .above, maximum: maximum)
        let crossesBelow = curves.contains { crosses($0, below) }
        let crossesAbove = curves.contains { crosses($0, above) }
        let spots = [Spot(rect: below, alignment: .center), Spot(rect: above, alignment: .center)]
        return crossesBelow && !crossesAbove ? spots.reversed() : spots
    }

    /// Places labels where they fit, as a star chart does: stars in `order` (forced ones first: they always
    /// get a label), each taking its first spot in `spots` that keeps `clearance` (`padding` unless given)
    /// from every label placed before it and `padding` from the other stars' cores and from `obstacles` (the
    /// Wheel's codes), and stays inside `bounds` when there are bounds. A forced star with no such spot takes its
    /// first spot that's at least clear of the labels before it (inside the bounds, then anywhere), so two
    /// labels never run together while the star's other side is free of them; failing that, its first spot.
    /// With `forcedKeepsClear` (accessibility sizes; docs/design/map-larger-text.md), a forced star tries first
    /// for a spot clear of the labels, the bounds and the obstacles too, and lets only the other stars' cores go:
    /// a big selected name ran into the Wheel's centre readout ("Glasshouse124"), the docked nameplate and the
    /// view control, which were in its way and not in the stars'.
    /// `codes` (the Wheel's ring of key codes, as `codeObstacle`s) are obstacles too, and a forced star keeps clear
    /// of them in the same way at every size: with no spot that fits, it takes its first spot clear of the labels,
    /// the bounds and the codes before one clear of the labels and the bounds alone (docs/design/map-larger-text.md,
    /// fix 3; the Nick pass, 2026-12-02: a selected star near the rim read "9BGlasshouse").
    /// Returns, by star index, the spot taken. Everything is in screen points.
    public static func place(
        spots: [[Spot]], cores: [MapPoint], coreRadii: [Double], order: [Int], forced: Set<Int> = [],
        obstacles: [MapRect] = [], codes: [MapRect] = [], bounds: MapRect? = nil, clearance: Double = padding,
        forcedKeepsClear: Bool = false
    ) -> [Int: Spot] {
        var placed: [MapRect] = []
        var result: [Int: Spot] = [:]
        let forcedFirst = order.filter { forced.contains($0) } + order.filter { !forced.contains($0) }
        for i in forcedFirst where result[i] == nil && spots.indices.contains(i) {
            let options = spots[i]
            guard !options.isEmpty else { continue }
            func inBounds(_ spot: Spot) -> Bool {
                guard let bounds else { return true }
                return spot.rect.minX >= bounds.minX && spot.rect.maxX <= bounds.maxX
                    && spot.rect.minY >= bounds.minY && spot.rect.maxY <= bounds.maxY
            }
            func clearOfLabels(_ spot: Spot) -> Bool {
                let padded = spot.rect.outset(by: clearance)
                return !placed.contains(where: { $0.overlaps(padded) })
            }
            func fits(_ spot: Spot) -> Bool {
                // `clearance` is between labels; the stars and the obstacles keep the usual padding.
                let padded = spot.rect.outset(by: padding)
                if !inBounds(spot) || !clearOfLabels(spot) { return false }
                if !clearOfObstacles(spot) { return false }
                for j in cores.indices where j != i {
                    if circle(cores[j], radius: coreRadii[j], overlaps: padded) { return false }
                }
                return true
            }
            func clearOfCodes(_ spot: Spot) -> Bool {
                let padded = spot.rect.outset(by: padding)
                return !codes.contains(where: { $0.overlaps(padded) })
            }
            func clearOfObstacles(_ spot: Spot) -> Bool {
                let padded = spot.rect.outset(by: padding)
                return !obstacles.contains(where: { $0.overlaps(padded) }) && clearOfCodes(spot)
            }
            let spot: Spot
            if let fit = options.first(where: fits) {
                spot = fit
            } else if forced.contains(i) {
                let clear = forcedKeepsClear
                    ? options.first { clearOfLabels($0) && inBounds($0) && clearOfObstacles($0) }
                    : nil
                spot = clear
                    ?? options.first { clearOfLabels($0) && inBounds($0) && clearOfCodes($0) }
                    ?? options.first { clearOfLabels($0) && inBounds($0) }
                    ?? options.first(where: clearOfLabels) ?? options[0]
            } else {
                continue
            }
            result[i] = spot
            placed.append(spot.rect)
        }
        return result
    }

    /// Where a forced name may go at accessibility sizes when none of its usual `spots` is clear
    /// (docs/design/map-larger-text.md; the art director's 1.1 gate, 2026-12-02: a big selected name on the Wheel
    /// had nowhere to go between "9B" and the centre readout, and ran into "124"): each spot moved by up to
    /// `across` sideways and `down` up or down, in `step`s, the nearest moves first and, at a distance, the earlier
    /// spots first. The unmoved spots aren't repeated. `place` tries them after the usual ones.
    public static func nearbySpots(_ spots: [Spot], across: Double, down: Double, step: Double = 6) -> [Spot] {
        guard step > 0 else { return [] }
        let columns = Int(across / step), rows = Int(down / step)
        var moved: [(distance: Double, order: Int, spot: Spot)] = []
        for (order, spot) in spots.enumerated() {
            for i in -columns...columns {
                for j in -rows...rows where i != 0 || j != 0 {
                    let dx = Double(i) * step, dy = Double(j) * step
                    let r = spot.rect
                    moved.append((
                        (dx * dx + dy * dy).squareRoot(), order,
                        Spot(rect: MapRect(x: r.minX + dx, y: r.minY + dy, width: r.width, height: r.height), alignment: spot.alignment)
                    ))
                }
            }
        }
        return moved.sorted { ($0.distance, $0.order) < ($1.distance, $1.order) }.map(\.spot)
    }

    // MARK: - A word beside a star

    /// Where a word that names a star's part in a route goes (onboarding's Now and Request), best first: on the
    /// far side of the star from its `label` (above a label that's below it, and so on; above when it has
    /// none), centred across it at the label's gap; then that side with the word's edge at the star's centre,
    /// to either side; then beside the star on either side, raised off a label under it (its foot at the star's
    /// centre) or lowered off one over it, then level with the star; then the same 4pt and 8pt farther out.
    public static func farSideSpots(center: MapPoint, coreRadius: Double, size: MapSize, label: MapRect?) -> [Spot] {
        let w = size.width, h = size.height
        let dx = label.map { $0.midX - center.x } ?? 0
        let dy = label.map { $0.midY - center.y } ?? 1
        // A label wholly under or over the star (slid off it or not) has its far side over or under it.
        let level = label.map { $0.minY <= center.y && $0.maxY >= center.y } ?? false
        let reach = coreRadius + gap
        func besideSpots(top: Double, out: Double = 0) -> [Spot] {
            [
                Spot(rect: MapRect(x: center.x - reach - out - w, y: top, width: w, height: h), alignment: .trailing),
                Spot(rect: MapRect(x: center.x + reach + out, y: top, width: w, height: h), alignment: .leading),
            ]
        }
        let beside = besideSpots(top: center.y - h / 2)
        if level, abs(dx) > abs(dy) {
            // A label beside the star: the word on the other side, level, then over and under it.
            let far = dx > 0 ? beside[0] : beside[1]
            return [
                far,
                Spot(rect: rect(center: center, coreRadius: coreRadius, size: size, side: .above), alignment: .center),
                Spot(rect: rect(center: center, coreRadius: coreRadius, size: size, side: .below), alignment: .center),
            ]
        }
        let side: Side = dy > 0 ? .above : .below
        let centred = rect(center: center, coreRadius: coreRadius, size: size, side: side)
        return [
            Spot(rect: centred, alignment: .center),
            Spot(rect: MapRect(x: center.x - w, y: centred.minY, width: w, height: h), alignment: .trailing),
            Spot(rect: MapRect(x: center.x, y: centred.minY, width: w, height: h), alignment: .leading),
        ] + [0.0, 4, 8].flatMap { out in
            besideSpots(top: side == .above ? center.y - h : center.y, out: out) + besideSpots(top: center.y - h / 2, out: out)
        }
    }

    /// A route star's label spots when its label may slide off the star to keep off the star's own lines
    /// (onboarding's sky): `spots` (centred under or over it), then each slid so its trailing or leading edge
    /// meets the star's centre; those clear of `curves` (the star's lines, polylines on screen) first, each
    /// group in that order.
    public static func slidingSpots(_ spots: [Spot], center: MapPoint, curves: [[MapPoint]]) -> [Spot] {
        let slid = spots.filter { $0.alignment == .center }.flatMap { spot in
            let r = spot.rect
            return [
                Spot(rect: MapRect(x: center.x - r.width, y: r.minY, width: r.width, height: r.height), alignment: .trailing),
                Spot(rect: MapRect(x: center.x, y: r.minY, width: r.width, height: r.height), alignment: .leading),
            ]
        }
        let all = spots + slid
        func clear(_ spot: Spot) -> Bool { !curves.contains { crosses($0, spot.rect.outset(by: 2)) } }
        return all.filter(clear) + all.filter { !clear($0) }
    }

    /// The first of `spots` for star `star`'s word that keeps `clearance` from `placed` (the other labels and
    /// words before it) and `padding` from the star's own `label` (the two read together), from `obstacles`
    /// and from the other stars' cores, crosses none of the star's own lines (`curves`, polylines on screen),
    /// and stays inside `bounds`. Failing that, the first inside the bounds that's clear of the labels and the
    /// other stars, then of the labels and the lines, then of the labels alone, then the first spot. Nil only
    /// when there are no spots.
    public static func placeWord(
        _ spots: [Spot], star: Int, cores: [MapPoint], coreRadii: [Double], curves: [[MapPoint]], placed: [MapRect],
        label: MapRect? = nil, obstacles: [MapRect] = [], bounds: MapRect? = nil, clearance: Double = padding
    ) -> Spot? {
        func inBounds(_ spot: Spot) -> Bool {
            guard let bounds else { return true }
            return spot.rect.minX >= bounds.minX && spot.rect.maxX <= bounds.maxX
                && spot.rect.minY >= bounds.minY && spot.rect.maxY <= bounds.maxY
        }
        func clearOfLabels(_ spot: Spot) -> Bool {
            if let label, label.overlaps(spot.rect.outset(by: padding)) { return false }
            let padded = spot.rect.outset(by: clearance)
            return !placed.contains { $0.overlaps(padded) }
        }
        func clearOfLines(_ spot: Spot) -> Bool {
            let padded = spot.rect.outset(by: 2)
            return !curves.contains { crosses($0, padded) }
        }
        func clearOfStars(_ spot: Spot) -> Bool {
            let padded = spot.rect.outset(by: padding)
            if obstacles.contains(where: { $0.overlaps(padded) }) { return false }
            return !cores.indices.contains { $0 != star && circle(cores[$0], radius: coreRadii[$0], overlaps: padded) }
        }
        return spots.first { inBounds($0) && clearOfLabels($0) && clearOfLines($0) && clearOfStars($0) }
            ?? spots.first { inBounds($0) && clearOfLabels($0) && clearOfStars($0) }
            ?? spots.first { inBounds($0) && clearOfLabels($0) && clearOfLines($0) }
            ?? spots.first { inBounds($0) && clearOfLabels($0) }
            ?? spots.first
    }

    // MARK: - Geometry

    private static func circle(_ center: MapPoint, radius: Double, overlaps rect: MapRect) -> Bool {
        let x = min(max(center.x, rect.minX), rect.maxX)
        let y = min(max(center.y, rect.minY), rect.maxY)
        let dx = center.x - x, dy = center.y - y
        return dx * dx + dy * dy < radius * radius
    }

    /// Whether a polyline passes through a rect.
    public static func crosses(_ points: [MapPoint], _ rect: MapRect) -> Bool {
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
