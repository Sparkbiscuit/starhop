import StarhopCore
import SwiftUI

/// The geometry of a line on screen (docs/design/star-map.md, Lines).
enum StarMapGeometry {
    /// A quadratic from rim to rim.
    struct Curve {
        var start: CGPoint
        var control: CGPoint
        var end: CGPoint

        func point(at t: Double) -> CGPoint {
            let u = 1 - t
            return CGPoint(
                x: u * u * start.x + 2 * u * t * control.x + t * t * end.x,
                y: u * u * start.y + 2 * u * t * control.y + t * t * end.y
            )
        }

        /// The direction of travel at `t`, unit length.
        func tangent(at t: Double) -> CGVector {
            let dx = 2 * (1 - t) * (control.x - start.x) + 2 * t * (end.x - control.x)
            let dy = 2 * (1 - t) * (control.y - start.y) + 2 * t * (end.y - control.y)
            let l = max(hypot(dx, dy), 1e-9)
            return CGVector(dx: dx / l, dy: dy / l)
        }

        func points(segments: Int) -> [MapPoint] {
            (0...max(1, segments)).map { k in
                let p = point(at: Double(k) / Double(max(1, segments)))
                return MapPoint(x: p.x, y: p.y)
            }
        }

        func prefix(_ progress: Double) -> Curve {
            Curve(
                start: start,
                control: CGPoint(x: start.x + (control.x - start.x) * progress, y: start.y + (control.y - start.y) * progress),
                end: point(at: progress)
            )
        }
    }

    /// Off each core's rim, where a line starts and ends.
    static let rimGap = 3.0

    /// A Constellations line between two stars' centres on screen: bending 12% of its length to its right,
    /// so a pair saved both ways bows apart. Nil when the cores are too close for a line.
    static func constellationCurve(a: MapPoint, b: MapPoint, ra: Double, rb: Double) -> Curve? {
        line(a: CGPoint(x: a.x, y: a.y), b: CGPoint(x: b.x, y: b.y), ra: ra, rb: rb, wheelness: 0, dial: .zero, fromKey: nil, toKey: nil)
    }

    /// A line between two stars' centres on screen, its bend `wheelness` of the way from the Constellations
    /// curve to the Wheel's chord (`WheelLayout.chordControl`, about the dial's centre `dial`), trimmed
    /// `rimGap` off each core along the curve.
    static func line(
        a: CGPoint, b: CGPoint, ra: Double, rb: Double, wheelness: Double, dial: CGPoint, fromKey: CamelotKey?, toKey: CamelotKey?
    ) -> Curve? {
        let dx = b.x - a.x, dy = b.y - a.y
        let length = hypot(dx, dy)
        guard length > ra + rb + 2 * rimGap + 2 else { return nil }
        var control = CGPoint(x: (a.x + b.x) / 2 - dy * NetworkLayout.lineBend, y: (a.y + b.y) / 2 + dx * NetworkLayout.lineBend)
        if wheelness > 0.001 {
            let chord = WheelLayout.chordControl(
                from: MapPoint(x: a.x, y: a.y), to: MapPoint(x: b.x, y: b.y), center: MapPoint(x: dial.x, y: dial.y),
                fromKey: fromKey, toKey: toKey
            )
            control = CGPoint(x: control.x + (chord.x - control.x) * wheelness, y: control.y + (chord.y - control.y) * wheelness)
        }
        func toward(_ p: CGPoint, from q: CGPoint, by d: Double) -> CGPoint {
            let vx = p.x - q.x, vy = p.y - q.y
            let l = hypot(vx, vy)
            guard l > 1e-6 else {
                return CGPoint(x: q.x + (dx / length) * d * (q == a ? 1 : -1), y: q.y + (dy / length) * d * (q == a ? 1 : -1))
            }
            return CGPoint(x: q.x + vx / l * d, y: q.y + vy / l * d)
        }
        let start = toward(control, from: a, by: ra + rimGap)
        let end = toward(control, from: b, by: rb + rimGap)
        return Curve(start: start, control: control, end: end)
    }
}

/// Everything one frame of the Star Map draws, as plain values (built on the main actor by the canvas, so
/// the drawing touches no model).
struct StarMapScene: Sendable {
    struct Label: Sendable {
        let index: Int
        let spot: LabelSpot
        let alpha: Double
    }

    var size: CGSize = .zero
    var visible: CGRect = .zero
    var origin: CGPoint = .zero
    var zoom: Double = 1
    var starScale: Double = 1
    var chartAlpha: Double = 1
    /// A showcase sky's words, the names, the Wheel's codes and its hub: 0 lets them go and leaves the stars and
    /// lines (onboarding's page 4, `NetworkModel.setWordsShown`).
    var wordsAlpha: Double = 1
    var positions: [MapPoint] = []
    var looks: [StarLook] = []
    var lines: [LineLook] = []
    var starAlpha: [Double] = []
    var glow: [Double] = []
    var scale: [Double] = []
    var spikes: [Double] = []
    var ringSelected: [Double] = []
    var ringHover: [Double] = []
    var appear: [Double] = []
    var wheelness: [Double] = []
    var lineAlpha: [Double] = []
    /// Screen-point widths for a chart that gives its lines a different emphasis.
    var lineWidths: [Double] = []
    /// How far each line has drawn on (onboarding's intro, `NetworkModel.playIntro`); empty: every line whole.
    var lineDraw: [Double] = []
    var labels: [Label] = []
    /// The Wheel's radius R in layout points, while the dial shows.
    var wheelRadius: Double?
    /// How far outside the rim the B codes' middles sit, on screen: `WheelLayout.outerCodeOffset`, grown with the
    /// codes at larger text sizes (docs/design/map-larger-text.md).
    var codeOffset: Double = WheelLayout.outerCodeOffset
    /// How far below its default place the hub's tempo goes as it grows with the type (`NetworkModel.hubTempoDrop`).
    var hubTempoDrop: Double = 0
    var dialTrim: Double = 0
    var dialFade: Double = 0
    var cellAlpha: [Double] = []
    var hubAlpha: Double = 0
    var playing: Int?
    var highContrast = false
    /// A route's stars in order, and how many of its hops have drawn on.
    var route: [Int] = []
    var routeProgress: Double = 0
    /// Hops drawn dashed when the route records an untried mix.
    var routeDashedHops: Set<Int> = []

    /// A hop between two stars, by index.
    struct Hop: Sendable, Hashable {
        let from: Int
        let to: Int
    }

    /// Hops lit whole as a route's are, apart from any route: the week card's transitions saved that week.
    var litHops: [Hop] = []

    /// A selection's nebula overlay and how far it has faded in.
    struct Lit: @unchecked Sendable {
        let field: NebulaField
        let alpha: Double
    }

    /// The nebulae, pre-rendered, and how far each shows.
    var wheelField: NebulaField?
    var constellationField: NebulaField?
    var wheelFieldAlpha: Double = 0
    var constellationFieldAlpha: Double = 0
    var litFields: [Lit] = []
    /// Find a Path's lane of cloud along the lit route, and how far each shows.
    var laneFields: [Lit] = []
    /// 1, 0.5 with Reduce Transparency, 0 with Increase Contrast (thin arcs instead).
    var nebulaStrength: Double = 1
    /// The Wheel's A codes (iPhone: from zoom 1.2).
    var showsInnerCodes = true
    /// A route's unlinked stops: drawn as open rings, a finder chart's mark for a target not yet found.
    var visitors: Set<Int> = []
    /// Where "No key yet" sits on screen, over the cluster below the Wheel's 6 o'clock, while there is one.
    var noKeyCaption: CGPoint?
    /// Where no line is drawn, on screen: Booth's band knocks its lines out round a name that had no spot clear of
    /// them, as the Wheel's lines are round its codes (`BoothMapBand`).
    var lineKnockouts: [CGRect] = []
}

/// The tags of the canvas's resolved text.
enum StarMapSymbol: Hashable {
    case label(Int)
    /// A Camelot code, by its index in `CamelotKey.all`.
    case code(Int)
    case hubCode
    case hubTempo
    case badge
    case noKeyCaption
}

/// Draws a `StarMapScene` into the chart's one `Canvas` (docs/design/star-map.md, Drawing it at 60fps):
/// the dial, the hub, the lines, the blooms, the cores, the spikes and rings, then the labels, culled to
/// the visible area.
enum StarMapRenderer {
    static func draw(_ s: StarMapScene, in context: inout GraphicsContext, includesNebulae: Bool = true) {
        guard !s.looks.isEmpty, s.positions.count == s.looks.count else { return }
        let cull = s.visible.insetBy(dx: -60, dy: -60)
        if includesNebulae { drawNebulae(s, in: &context) }
        var codeRects: [CGRect] = []
        if let r = s.wheelRadius, s.dialFade > 0.001 || s.dialTrim > 0.001 {
            codeRects = drawDial(s, radius: r * s.zoom, in: &context)
        }
        let points = s.positions.map { CGPoint(x: s.origin.x + $0.x * s.zoom, y: s.origin.y + $0.y * s.zoom) }
        let onRoute = Set(s.route)
        let cores = s.looks.indices.map { magnitude(s, $0, onRoute).coreDiameter / 2 * s.starScale * s.scale[$0] }
        // Lines pass under the codes, knocked out 3pt round each (docs/design/desk/2026-11-17-nebula-build.md, 5).
        var lineContext = context
        if !codeRects.isEmpty {
            var clip = Path(s.visible.insetBy(dx: -200, dy: -200))
            for rect in codeRects { clip.addRect(rect.insetBy(dx: -3, dy: -3)) }
            lineContext.clip(to: clip, style: FillStyle(eoFill: true))
        }
        knockOut(s.lineKnockouts, in: &lineContext, visible: s.visible)
        drawLines(s, points: points, cores: cores, cull: cull, in: &lineContext)
        if s.route.count > 1 { drawRoute(s, points: points, cores: cores, in: &lineContext) }
        for hop in s.litHops {
            drawHop(s, from: hop.from, to: hop.to, shown: 1, dashed: false, points: points, cores: cores, in: &lineContext)
        }
        drawStars(s, points: points, cores: cores, cull: cull, in: &context)
        drawLabels(s, points: points, in: &context)
    }

    /// Clips `rects` out of `context`, one at a time, so where two overlap nothing comes back.
    static func knockOut(_ rects: [CGRect], in context: inout GraphicsContext, visible: CGRect) {
        for rect in rects {
            var clip = Path(visible.insetBy(dx: -200, dy: -200))
            clip.addRect(rect)
            context.clip(to: clip, style: FillStyle(eoFill: true))
        }
    }

    // MARK: - The dial

    private static func point(_ center: CGPoint, angle: Double, radius: Double) -> CGPoint {
        CGPoint(x: center.x + sin(angle) * radius, y: center.y - cos(angle) * radius)
    }

    /// An arc from `a0` to `a1` (radians clockwise from 12 o'clock) as a polyline.
    private static func arc(_ path: inout Path, center: CGPoint, radius: Double, from a0: Double, to a1: Double, move: Bool) {
        let steps = max(2, Int(abs(a1 - a0) / (Double.pi / 60)))
        for k in 0...steps {
            let p = point(center, angle: a0 + (a1 - a0) * Double(k) / Double(steps), radius: radius)
            if k == 0, move { path.move(to: p) } else { path.addLine(to: p) }
        }
    }

    /// The nebulae (docs/design/desk/2026-11-17-nebula.md): pre-rendered images through the camera, added
    /// together, under everything else. Off under Increase Contrast, half strength with Reduce Transparency.
    static func drawNebulae(_ s: StarMapScene, in context: inout GraphicsContext) {
        guard s.nebulaStrength > 0 else { return }
        func draw(_ field: NebulaField?, _ alpha: Double) {
            guard let field, alpha > 0.003 else { return }
            let rect = CGRect(
                x: s.origin.x + field.minX * s.zoom, y: s.origin.y + field.minY * s.zoom,
                width: field.width * s.zoom, height: field.height * s.zoom
            )
            guard rect.intersects(s.visible) else { return }
            var ctx = context
            ctx.blendMode = .plusLighter
            ctx.opacity = alpha * s.nebulaStrength * s.chartAlpha
            ctx.draw(Image(decorative: field.image, scale: 1), in: rect)
        }
        draw(s.constellationField, s.constellationFieldAlpha)
        draw(s.wheelField, s.wheelFieldAlpha)
        for lit in s.litFields { draw(lit.field, lit.alpha * s.wheelFieldAlpha) }
        // The route's lane, in the same additive layer, so it lies under the route's halo and line.
        for lane in s.laneFields { draw(lane.field, lane.alpha) }
    }

    /// Draws the dial and returns where its codes sit on screen, for the lines' knockout.
    @discardableResult
    private static func drawDial(_ s: StarMapScene, radius r: Double, in context: inout GraphicsContext) -> [CGRect] {
        let c = s.origin
        let fade = s.dialFade * s.chartAlpha
        // Increase Contrast: no nebulae, so thin key-colour arcs along each band keep the wheel readable.
        if s.nebulaStrength == 0, fade > 0.001 {
            for (k, key) in CamelotKey.all.enumerated() {
                let middle = (key.letter == .b ? 0.87 : 0.57) * r
                let a = WheelLayout.angle(of: key.number)
                let half = Double.pi / 12 - 2 / max(middle, 1)
                var path = Path()
                arc(&path, center: c, radius: middle, from: a - half, to: a + half, move: true)
                let alpha = (k < s.cellAlpha.count ? s.cellAlpha[k] : 0.6) * fade
                context.stroke(path, with: .color(KeyPalette.base(Camelot.fromCamelot(key)).opacity(alpha)), lineWidth: 1)
            }
        }
        // The rim, a hairline at 1.04R, and a tick at each key, drawn on from 12 o'clock.
        let trim = s.dialTrim
        if trim > 0.001, s.chartAlpha > 0.001 {
            // Whole while it draws on; fading with the dial on the way out.
            let rimFade = (trim < 1 ? 1 : s.dialFade) * s.chartAlpha
            var rim = Path()
            arc(&rim, center: c, radius: r * WheelLayout.rimRadius, from: 0, to: 2 * .pi * trim, move: true)
            context.stroke(rim, with: .color(.white.opacity((s.highContrast ? 0.3 : 0.08) * rimFade)), lineWidth: 0.75)
            var ticks = Path()
            let r0 = r * WheelLayout.rimRadius
            for n in 0..<12 {
                let angle = Double(n) * .pi / 6
                guard angle <= 2 * .pi * trim else { break }
                ticks.move(to: point(c, angle: angle, radius: r0))
                ticks.addLine(to: point(c, angle: angle, radius: r0 + 6))
            }
            context.stroke(ticks, with: .color(.white.opacity(0.18 * rimFade)), lineWidth: 0.75)
        }
        // The codes, upright: B outside the rim, A inside at 0.40R (iPhone: from zoom 1.2), under the lines. They
        // go with a showcase sky's words, and the lines close over them.
        let wordsFade = fade * s.wordsAlpha
        var rects: [CGRect] = []
        if wordsFade > 0.001 {
            for (k, key) in CamelotKey.all.enumerated() where key.letter == .b || s.showsInnerCodes {
                guard let symbol = context.resolveSymbol(id: StarMapSymbol.code(k)) else { continue }
                let a = WheelLayout.angle(of: key.number)
                let d = key.letter == .b
                    ? r * WheelLayout.rimRadius + s.codeOffset
                    : r * NetworkModel.innerCodeRadius
                let p = point(c, angle: a, radius: d)
                var ctx = context
                ctx.opacity = wordsFade
                ctx.draw(symbol, at: p, anchor: .center)
                if wordsFade > 0.5 {
                    rects.append(CGRect(x: p.x - symbol.size.width / 2, y: p.y - symbol.size.height / 2, width: symbol.size.width, height: symbol.size.height))
                }
            }
        }
        // "No key yet", in ink2 over the cluster below 6 o'clock (docs/design/usability-1.md, 2).
        if let caption = s.noKeyCaption, wordsFade > 0.001, let symbol = context.resolveSymbol(id: StarMapSymbol.noKeyCaption) {
            var ctx = context
            ctx.opacity = wordsFade
            ctx.draw(symbol, at: caption, anchor: .center)
            if wordsFade > 0.5 {
                rects.append(CGRect(
                    x: caption.x - symbol.size.width / 2, y: caption.y - symbol.size.height / 2,
                    width: symbol.size.width, height: symbol.size.height
                ))
            }
        }
        // The hub: the selected star's key, under the lines.
        if s.hubAlpha > 0.001, wordsFade > 0.001 {
            var ctx = context
            ctx.opacity = s.hubAlpha * wordsFade
            if let code = ctx.resolveSymbol(id: StarMapSymbol.hubCode) {
                ctx.draw(code, at: CGPoint(x: c.x, y: c.y - 8), anchor: .center)
            }
            // The code alone: the key's name is the Song page's detail, and the sky stays calm.
            if let tempo = ctx.resolveSymbol(id: StarMapSymbol.hubTempo) {
                ctx.draw(tempo, at: CGPoint(x: c.x, y: c.y + 16 + s.hubTempoDrop), anchor: .center)
            }
        }
        return rects
    }

    // MARK: - Lines

    private static func drawLines(_ s: StarMapScene, points: [CGPoint], cores: [Double], cull: CGRect, in context: inout GraphicsContext) {
        let dial = s.origin
        for (l, line) in s.lines.enumerated() {
            let a = points[line.from], b = points[line.to]
            let minX = min(a.x, b.x), maxX = max(a.x, b.x), minY = min(a.y, b.y), maxY = max(a.y, b.y)
            let box = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY).insetBy(dx: -40, dy: -40)
            guard box.intersects(cull) else { continue }
            let w = (s.wheelness[line.from] + s.wheelness[line.to]) / 2
            guard let whole = StarMapGeometry.line(
                a: a, b: b, ra: cores[line.from], rb: cores[line.to], wheelness: w, dial: dial,
                fromKey: line.fromKey, toKey: line.toKey
            ) else { continue }
            // Drawing on (the intro): the part drawn so far, de Casteljau at `drawn`, as a route's hop draws.
            let drawn = l < s.lineDraw.count ? s.lineDraw[l] : 1
            guard drawn > 0.001 else { continue }
            let curve = drawn >= 1 ? whole : whole.prefix(drawn)
            let alpha = (l < s.lineAlpha.count ? s.lineAlpha[l] : line.restOpacity)
                * min(s.appear[line.from], s.appear[line.to]) * s.chartAlpha
            guard alpha > 0.003 else { continue }
            let baseWidth = l < s.lineWidths.count ? s.lineWidths[l] : line.width
            let width = s.highContrast ? max(1.5, baseWidth) : baseWidth
            let gradient = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [line.fromColor.opacity(alpha), line.toColor.opacity(alpha)]),
                startPoint: curve.start, endPoint: curve.end
            )
            switch line.style {
            case .solid:
                context.fill(taper(curve, width: width), with: gradient)
            case .dashed:
                var path = Path()
                path.move(to: curve.start)
                path.addQuadCurve(to: curve.end, control: curve.control)
                context.stroke(path, with: gradient, style: StrokeStyle(lineWidth: width, lineCap: .butt, dash: [4, 4]))
            case .dotted:
                var path = Path()
                path.move(to: curve.start)
                path.addQuadCurve(to: curve.end, control: curve.control)
                context.stroke(path, with: gradient, style: StrokeStyle(lineWidth: max(width, 1.6), lineCap: .round, dash: [0.01, 4.5]))
            }
            // The arrival dot, in the to-star's colour, once the line has arrived.
            guard line.style != .dotted, drawn >= 1 else { continue }
            let dot = 2.5
            context.fill(
                Path(ellipseIn: CGRect(x: curve.end.x - dot, y: curve.end.y - dot, width: dot * 2, height: dot * 2)),
                with: .color(line.toColor.opacity(alpha))
            )
        }
    }

    /// A route: a glowing path star to star, drawing on hop by hop, each hop in the line language (the
    /// curve or chord, the taper, the key gradient, the arrival dot), over a soft bloom of its own colours.
    private static func drawRoute(_ s: StarMapScene, points: [CGPoint], cores: [Double], in context: inout GraphicsContext) {
        for k in 0..<(s.route.count - 1) {
            let shown = min(max(s.routeProgress - Double(k), 0), 1)
            guard shown > 0.001 else { break }
            drawHop(
                s, from: s.route[k], to: s.route[k + 1], shown: shown, dashed: s.routeDashedHops.contains(k),
                points: points, cores: cores, in: &context
            )
        }
    }

    /// One lit hop from star `i` to star `j`, drawn on as far as `shown` (0 to 1).
    private static func drawHop(
        _ s: StarMapScene, from i: Int, to j: Int, shown: Double, dashed: Bool, points: [CGPoint], cores: [Double],
        in context: inout GraphicsContext
    ) {
        guard i < points.count, j < points.count else { return }
        let w = (s.wheelness[i] + s.wheelness[j]) / 2
        guard let full = StarMapGeometry.line(
            a: points[i], b: points[j], ra: cores[i], rb: cores[j], wheelness: w, dial: s.origin,
            fromKey: s.looks[i].camelot, toKey: s.looks[j].camelot
        ) else { return }
        // The part drawn so far (de Casteljau at `shown`).
        let curve = full.prefix(shown)
        let from = s.looks[i].key == nil ? Color.white : s.looks[i].base
        let to = s.looks[j].key == nil ? Color.white : s.looks[j].base
        var path = Path()
        path.move(to: curve.start)
        path.addQuadCurve(to: curve.end, control: curve.control)
        if dashed {
            context.stroke(
                path, with: .linearGradient(Gradient(colors: [from.opacity(0.95), to.opacity(0.95)]),
                                            startPoint: full.start, endPoint: full.end),
                style: StrokeStyle(lineWidth: 2, dash: [4, 4])
            )
            return
        }
        if !s.highContrast {
            // A soft halo of light, added (never a dark casing under the core): three widening strokes,
            // fainter as they widen.
            var glow = context
            glow.blendMode = .plusLighter
            for (width, alpha) in [(14.0, 0.05), (9.0, 0.08), (5.0, 0.12)] {
                glow.stroke(
                    path,
                    with: .linearGradient(Gradient(colors: [from.opacity(alpha), to.opacity(alpha)]), startPoint: full.start, endPoint: full.end),
                    style: StrokeStyle(lineWidth: width, lineCap: .round)
                )
            }
        }
        context.fill(
            taper(curve, width: 3.2),
            with: .linearGradient(
                Gradient(colors: [from.opacity(0.95), to.opacity(0.95)]), startPoint: full.start, endPoint: full.end
            )
        )
        if shown >= 1 {
            let dot = 3.0
            context.fill(
                Path(ellipseIn: CGRect(x: full.end.x - dot, y: full.end.y - dot, width: dot * 2, height: dot * 2)),
                with: .color(to)
            )
        }
    }

    /// Booth's gold hop uses the map's taper and a halo, in a canvas independent of the chart.
    static func drawMixedInHop(_ full: StarMapGeometry.Curve, drawn: Double, highContrast: Bool, in context: inout GraphicsContext) {
        let curve = full.prefix(drawn)
        if !highContrast {
            var path = Path()
            path.move(to: curve.start)
            path.addQuadCurve(to: curve.end, control: curve.control)
            var glow = context
            glow.blendMode = .plusLighter
            for (width, alpha) in [(16.0, 0.08), (10.0, 0.14), (5.0, 0.22)] {
                glow.stroke(path, with: .color(.starGold.opacity(alpha)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
        }
        context.fill(taper(curve, width: highContrast ? 4 : 3.2), with: .color(.starGold))
    }

    /// Direction as a taper: half the width at the from-star, the full width at the to-star, as one filled
    /// outline (16 samples along the curve).
    private static func taper(_ curve: StarMapGeometry.Curve, width: Double) -> Path {
        let samples = 16
        var left: [CGPoint] = []
        var right: [CGPoint] = []
        left.reserveCapacity(samples + 1)
        right.reserveCapacity(samples + 1)
        for k in 0...samples {
            let t = Double(k) / Double(samples)
            let p = curve.point(at: t)
            let d = curve.tangent(at: t)
            let half = width * (0.5 + 0.5 * t) / 2
            left.append(CGPoint(x: p.x - d.dy * half, y: p.y + d.dx * half))
            right.append(CGPoint(x: p.x + d.dy * half, y: p.y - d.dx * half))
        }
        var path = Path()
        path.move(to: left[0])
        for p in left.dropFirst() { path.addLine(to: p) }
        for p in right.reversed() { path.addLine(to: p) }
        path.closeSubpath()
        return path
    }

    // MARK: - Stars

    /// A star's magnitude as drawn: a route's unlinked stops (visitors) shine as one-link stars.
    private static func magnitude(_ s: StarMapScene, _ i: Int, _ onRoute: Set<Int>) -> StarMagnitude {
        let m = s.looks[i].magnitude
        return m == .fifth && onRoute.contains(i) ? .fourth : m
    }

    private static func drawStars(_ s: StarMapScene, points: [CGPoint], cores: [Double], cull: CGRect, in context: inout GraphicsContext) {
        let onRoute = Set(s.route)
        let n = s.looks.count
        // Blooms first, under every core.
        if !s.highContrast {
            for i in 0..<n {
                let look = s.looks[i]
                let m = magnitude(s, i, onRoute)
                guard m.bloomDiameter > 0, !s.visitors.contains(i) else { continue }
                let p = points[i]
                let radius = m.bloomDiameter / 2 * s.starScale * s.scale[i]
                guard cull.insetBy(dx: -radius, dy: -radius).contains(p) else { continue }
                let alpha = s.starAlpha[i] * s.appear[i] * s.chartAlpha
                let peak = (look.key == nil ? 0.08 : m.bloomPeak) * s.glow[i] * alpha
                guard peak > 0.002 else { continue }
                // No key yet: neutral, `ink3`.
                let color: Color = look.base
                let rect = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: color.opacity(peak), location: 0),
                            .init(color: color.opacity(peak * 0.4), location: 0.25),
                            .init(color: color.opacity(peak * 0.12), location: 0.5),
                            .init(color: color.opacity(0), location: 1),
                        ]),
                        center: p, startRadius: 0, endRadius: radius
                    )
                )
            }
        }
        for i in 0..<n {
            let look = s.looks[i]
            let p = points[i]
            let r = cores[i]
            guard cull.insetBy(dx: -r * 3, dy: -r * 3).contains(p) else { continue }
            var alpha = s.starAlpha[i] * s.appear[i] * s.chartAlpha
            let unlinked = magnitude(s, i, onRoute) == .fifth
            // An unlinked star: 70% size (its magnitude) at 60% (docs/design/usability-1.md, 2).
            if unlinked { alpha *= 0.6 }
            guard alpha > 0.002 else { continue }
            let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
            if s.visitors.contains(i) {
                // A visitor: an open ring in its key's colour, until a transition is saved to or from it.
                let color = look.key == nil ? Color.white : look.glow
                context.stroke(Path(ellipseIn: rect.insetBy(dx: 0.6, dy: 0.6)), with: .color(color.opacity(0.95 * alpha)), lineWidth: 1.2)
            } else if unlinked, look.key != nil {
                // Too small for a white-hot middle: all key colour, its glow to its base.
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(
                        Gradient(colors: [look.glow.opacity(alpha), look.base.opacity(alpha)]),
                        center: p, startRadius: 0, endRadius: r
                    )
                )
            } else if look.key != nil {
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: .white.opacity(0.95 * alpha), location: 0),
                            .init(color: .white.opacity(0.95 * alpha), location: 0.3),
                            .init(color: look.glow.opacity(alpha), location: 0.7),
                            .init(color: look.base.opacity(alpha), location: 1),
                        ]),
                        center: p, startRadius: 0, endRadius: r
                    )
                )
            } else {
                // No key yet: a neutral `ink3` star.
                context.fill(Path(ellipseIn: rect), with: .color(Color.ink3.opacity(alpha)))
            }
            if s.highContrast {
                context.stroke(Path(ellipseIn: rect), with: .color((look.key == nil ? Color.white : look.base).opacity(alpha)), lineWidth: 1)
            }
            // Spikes: four hairlines, the mark's sparkle (not on a visitor's open ring).
            let spike = s.visitors.contains(i) ? 0 : s.spikes[i] * alpha
            if spike > 0.01 {
                drawSpikes(at: p, core: r, color: look.key == nil ? .white : look.glow, alpha: spike, in: &context)
            }
            // Rings: gold while playing, white when selected, fainter on hover.
            let ringRadius = r + 6
            let ring = CGRect(x: p.x - ringRadius, y: p.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2)
            if s.playing == i {
                context.stroke(Path(ellipseIn: ring), with: .color(.starGold), lineWidth: 1.5)
                if let badge = context.resolveSymbol(id: StarMapSymbol.badge) {
                    context.draw(badge, at: CGPoint(x: p.x + ringRadius * 0.707, y: p.y - ringRadius * 0.707), anchor: .center)
                }
            } else {
                let selected = s.ringSelected[i] * 0.7, hover = s.ringHover[i] * 0.4
                let ringAlpha = max(selected, hover) * s.appear[i] * s.chartAlpha
                if ringAlpha > 0.005 {
                    context.stroke(Path(ellipseIn: ring), with: .color(.white.opacity(ringAlpha)), lineWidth: 1)
                }
            }
        }
    }

    /// Four hairline spikes at 0°, 90°, 180° and 270°, 2.2 times the core's diameter long from the centre,
    /// 1.2pt wide at the core tapering to nothing, white fading through the key's colour to clear.
    private static func drawSpikes(at p: CGPoint, core r: Double, color: Color, alpha: Double, in context: inout GraphicsContext) {
        let length = 2.2 * 2 * r
        for (dx, dy) in [(0.0, -1.0), (1.0, 0.0), (0.0, 1.0), (-1.0, 0.0)] {
            let tip = CGPoint(x: p.x + dx * length, y: p.y + dy * length)
            let half = 0.6
            var path = Path()
            path.move(to: CGPoint(x: p.x - dy * half, y: p.y + dx * half))
            path.addLine(to: tip)
            path.addLine(to: CGPoint(x: p.x + dy * half, y: p.y - dx * half))
            path.closeSubpath()
            context.fill(path, with: .linearGradient(
                Gradient(stops: [
                    .init(color: .white.opacity(0.7 * alpha), location: 0),
                    .init(color: .white.opacity(0.7 * alpha), location: r / length),
                    .init(color: color.opacity(0.45 * alpha), location: 0.55),
                    .init(color: color.opacity(0), location: 1),
                ]),
                startPoint: p, endPoint: tip
            ))
        }
    }

    // MARK: - Labels

    static func drawLabels(_ s: StarMapScene, in context: inout GraphicsContext) {
        let points = s.positions.map { CGPoint(x: s.origin.x + $0.x * s.zoom, y: s.origin.y + $0.y * s.zoom) }
        drawLabels(s, points: points, in: &context)
    }

    private static func drawLabels(_ s: StarMapScene, points: [CGPoint], in context: inout GraphicsContext) {
        for label in s.labels {
            let i = label.index
            guard i < points.count, let symbol = context.resolveSymbol(id: StarMapSymbol.label(i)) else { continue }
            let alpha = label.alpha * max(s.starAlpha[i], 0.55) * s.appear[i] * s.chartAlpha * s.wordsAlpha
            guard alpha > 0.01 else { continue }
            let p = points[i]
            let rect = CGRect(
                x: p.x + label.spot.offset.x, y: p.y + label.spot.offset.y,
                width: label.spot.size.width, height: label.spot.size.height
            )
            var ctx = context
            ctx.opacity = alpha
            switch label.spot.alignment {
            case .leading: ctx.draw(symbol, at: CGPoint(x: rect.minX, y: rect.midY), anchor: .leading)
            case .trailing: ctx.draw(symbol, at: CGPoint(x: rect.maxX, y: rect.midY), anchor: .trailing)
            case .center: ctx.draw(symbol, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
            }
        }
    }
}
