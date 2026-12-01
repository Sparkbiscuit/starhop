// The wordmark's comet (docs/design/wordmark.md, round 5b), drawn the same way by the round 5b sheet and the film.
// Nick on round 5: the r's arm should "narrow ... as it approaches the star's trail, such that it looks like the
// star's trail is not separate from the R, but actually both coming from and a part of the R's arm", fading from the
// r's ink to the star's gold "such that the R itself is untouched, but there's not a perceptible transition point",
// and "Stardust is the way to go ... on both light and dark".
//
// So it's one stroke. A1's arm keeps its nib off the stem and thins into the h (letters.py comet_arm), its ink turning
// to the band's gold on the way; it passes behind the h. The trail leaves the h's far side at the width and colour the
// arm went in with, solid, and loosens into the icon's stardust as it grows into the star. It needs nothing from the
// program that includes it: build the mark with cometMark(words:outline:) from words.json and its own path reader.
import CoreGraphics
import Foundation

let cometSpace = CGColorSpace(name: CGColorSpace.sRGB)!

/// The mark in font units (y up, the baseline at 0), as letters.py writes it to words.json.
struct CometMark {
    var base: CGPath          // the word with the r's stem alone (hop.base)
    var arm: CGPath           // the r's arm, narrowing into the h (comet.arm)
    var flight: [CGPoint]     // the comet's way: A1's arm's line, on through the h and out over "op" (hop.flight)
    var fadeFrom: CGPoint     // where the arm's ink starts turning gold
    var fadeTo: CGPoint       // where the arm meets the h's stem, gold
    var neck: Double          // the arm's width there, in units
}

/// The mark from words.json (Tools/promo/identity/letters.py), with the includer's reader for its SVG path data.
func cometMark(words json: [String: Any], outline: (String) -> CGPath) -> CometMark? {
    func d(_ k: String) -> String? { (json[k] as? [String: Any])?["d"] as? String }
    func pt(_ a: Any?) -> CGPoint? { (a as? [Double]).map { CGPoint(x: $0[0], y: $0[1]) } }
    guard let base = d("hop.base"), let arm = d("comet.arm"), let fade = json["comet.fade"] as? [String: Any],
          let pts = (json["hop.flight"] as? [String: Any])?["pts"] as? [[Double]],
          let from = pt(fade["from"]), let to = pt(fade["to"]), let w = fade["w"] as? Double
    else { return nil }
    return CometMark(base: outline(base), arm: outline(arm), flight: pts.map { CGPoint(x: $0[0], y: $0[1]) }, fadeFrom: from, fadeTo: to, neck: w)
}

/// The mark's colours on one ground.
struct CometInk {
    var word: CGColor
    var body: UInt32          // the band's gold: the arm's colour where it meets the h, and the trail's where it leaves
    var grain: [UInt32]       // the stardust, most of it the first
    var glow: UInt32, glowAlpha: Double
    var core: [UInt32]        // the star, middle to rim
}

func cometColor(_ hex: UInt32, _ a: Double = 1) -> CGColor {
    CGColor(colorSpace: cometSpace, components: [Double((hex >> 16) & 255) / 255, Double((hex >> 8) & 255) / 255, Double(hex & 255) / 255, a])!
}
/// On the night: the icon's pale gold, its warm glow, a white-hot star.
let cometNight = CometInk(word: cometColor(0xFFFFFF), body: 0xFFD98A, grain: [0xFFE6B0, 0xFFD27A, 0xFFFFFF],
                          glow: 0xFFB347, glowAlpha: 0.5, core: [0xFFFFFF, 0xFFF1CC, 0xFFD98A])
/// On light: the night's star, as little changed as white allows (Nick: "the dark-text star/trail needs to be more
/// luminous to read as more star, less yellow blob ... the star itself actually shouldn't change much, only to the
/// degree that it needs to to be clearly readable against the white background"). The same make-up, a near-white
/// middle, a gold rim, a warm light round it and pale grain, each gold a step richer so it holds against white.
let cometDay = CometInk(word: cometColor(0x0E1220), body: 0xF0B23C, grain: [0xF7C04A, 0xFFD878, 0xE19A22],
                        glow: 0xFFA22E, glowAlpha: 0.34, core: [0xFFF8E6, 0xFFDC80, 0xEFA632])

/// The star's radius, in units: about a sixth of the cap height across, a little under the stem.
let cometHeadR = 60.0
/// The h's stem's far side: the trail shows from here.
let cometHRight = 2096.0

/// A seeded generator, so the stardust falls the same way every time and every frame.
struct CometSeeded { var s: UInt64; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) } }

/// A ribbon along pts, `width(u)` units across at share u of its length.
func cometRibbon(_ pts: [CGPoint], width: (Double) -> Double) -> CGPath {
    var s = [0.0]
    for i in 1..<pts.count { s.append(s[i - 1] + hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)) }
    var l: [CGPoint] = [], r: [CGPoint] = []
    for i in pts.indices {
        let a = pts[max(i - 1, 0)], b = pts[min(i + 1, pts.count - 1)]
        let d = max(hypot(b.x - a.x, b.y - a.y), 1e-6), tx = (b.x - a.x) / d, ty = (b.y - a.y) / d
        let w = width(s[i] / s.last!) / 2
        l.append(CGPoint(x: pts[i].x - ty * w, y: pts[i].y + tx * w)); r.append(CGPoint(x: pts[i].x + ty * w, y: pts[i].y - tx * w))
    }
    let p = CGMutablePath(); p.addLines(between: l + r.reversed()); p.closeSubpath(); return p
}

/// The mix of a CGColor (sRGB) toward another, f of the way.
func cometMix(_ a: CGColor, _ b: CGColor, _ f: Double) -> CGColor {
    let x = a.converted(to: cometSpace, intent: .defaultIntent, options: nil)?.components ?? [1, 1, 1, 1]
    let y = b.converted(to: cometSpace, intent: .defaultIntent, options: nil)?.components ?? [1, 1, 1, 1]
    return CGColor(colorSpace: cometSpace, components: (0..<4).map { x[$0] + (y[$0] - x[$0]) * f })!
}

/// Draws the mark into ctx, already in font units (y up), `k` points to the unit (the grain is sized in points).
/// With `comet` false it's the word alone, its r's arm whole, in the word's ink: under 10 points of cap height, where
/// the star is a speck. Between 10 and 20 the star is drawn a little bigger and its middle solid gold, so it reads as
/// a star and not a ring (optical sizing; nothing changes at 20 and over).
/// In motion (the film's end card): `progress` is how far the star has flown, 0 at the arm's neck behind the h and 1
/// at rest; `blur` (0 to 1) streaks the grain and stretches the star along its way while it's fast; `charge` is how
/// much of the gold has come up the arm (0, the word's ink alone). The trail keeps its shape as it lengthens, so
/// where it leaves the h it always matches the arm.
func drawCometMark(_ ctx: CGContext, _ m: CometMark, k: Double, ink: CometInk, starX: Double = 2760, comet: Bool = true,
                   progress: Double = 1, blur: Double = 0, charge: Double = 1) {
    ctx.saveGState()
    defer { ctx.restoreGState() }
    guard comet else {
        ctx.addPath(m.base); ctx.addPath(m.arm); ctx.setFillColor(ink.word); ctx.fillPath(using: .winding)
        return
    }
    // The arm: the word's ink until the fade, then on to the band's gold where it meets the h.
    ctx.saveGState()
    ctx.addPath(m.arm); ctx.clip()
    ctx.drawLinearGradient(CGGradient(colorsSpace: cometSpace, colors: [ink.word, cometMix(ink.word, cometColor(ink.body), charge)] as CFArray, locations: [0, 1])!,
                           start: m.fadeFrom, end: m.fadeTo, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    // The trail, from where the arm meets the h to the star: its whole way at rest, and as far as the star has got.
    let i0 = m.flight.firstIndex { $0.x >= m.fadeTo.x } ?? 0
    let i1 = m.flight.firstIndex { $0.x >= starX } ?? m.flight.count - 1
    let way = Array(m.flight[i0...i1])
    var sw = [0.0]
    for i in 1..<way.count { sw.append(sw[i - 1] + hypot(way[i].x - way[i - 1].x, way[i].y - way[i - 1].y)) }
    func along(_ d: Double) -> CGPoint {
        let j = max(1, min(way.count - 1, sw.firstIndex { $0 >= d } ?? way.count - 1))
        let f = clampUnit((d - sw[j - 1]) / max(sw[j] - sw[j - 1], 1e-9))
        return CGPoint(x: way[j - 1].x + (way[j].x - way[j - 1].x) * f, y: way[j - 1].y + (way[j].y - way[j - 1].y) * f)
    }
    let full = sw.last!, total = full * clampUnit(progress)
    if total > 2 {
        let ns = max(12, Int(total / 4))
        let pts = (0...ns).map { along(Double($0) / Double(ns) * total) }, head = pts.last!
        let s = (0...ns).map { Double($0) / Double(ns) * total }
        let hd = CGPoint(x: head.x - pts[ns - 1].x, y: head.y - pts[ns - 1].y), hl = max(hypot(hd.x, hd.y), 1e-9)
        let tx = hd.x / hl, ty = hd.y / hl
        // Where it comes out of the h, as a share of its length: solid until a little past there.
        let out = min(1, (s[pts.firstIndex { $0.x >= cometHRight } ?? ns]) / total)
        // Optical sizing: 0 at 20 points of cap height and over, 1 at 10.
        let small = clampUnit((20 - 700 * k) / 10)
        let R = cometHeadR * (1 + 0.3 * small), neck = m.neck
        // The trail holds the arm's width until it's clear of the h (its edges run straight on from the arm's), then
        // widens toward the star.
        func clear(_ u: Double) -> Double { clampUnit((u - out - 0.04) / max(1 - out - 0.04, 1e-6)) }
        func band(_ u: Double) -> Double { neck * 1.15 + (1.8 * R - neck * 1.15) * pow(clear(u), 1.5) }   // the stardust's spread
        func body(_ u: Double) -> Double { neck + (max(neck, 1.15 * R) - neck) * pow(clear(u), 1.6) }     // the solid band under it
        // The body: solid where it leaves the h, easing to a soft core as the grain takes over. Its alpha runs 1 to s1,
        // down to 0.5 by s2, then up to 0.62 at the star, measured along the line from where it leaves the h to the
        // star. Drawn as plain fills, which a PDF keeps (it drops a gradient's alpha): the whole body at 0.5, then the
        // rest in nested cuts across the trail, each adding what the profile gains there.
        ctx.saveGState()
        let ribbon = cometRibbon(pts, width: body)
        ctx.addPath(ribbon); ctx.clip()
        let s1 = min(out + 0.04, 0.96), s2 = max(s1 + 0.01, min(0.98, out + 0.4))
        let ax = head.x - pts[0].x, ay = head.y - pts[0].y, al = max(hypot(ax, ay), 1e-9), ex = ax / al, ey = ay / al
        // Everything on one side of the cut across the line at t (a share of the way to the star).
        func side(_ t: Double, before: Bool) -> CGPath {
            let c = CGPoint(x: pts[0].x + ax * t, y: pts[0].y + ay * t), far = 1e5, d = before ? -far : far
            let p = CGMutablePath()
            p.addLines(between: [CGPoint(x: c.x - ey * far, y: c.y + ex * far), CGPoint(x: c.x + ey * far, y: c.y - ex * far),
                                 CGPoint(x: c.x + ey * far + ex * d, y: c.y - ex * far + ey * d), CGPoint(x: c.x - ey * far + ex * d, y: c.y + ex * far + ey * d)])
            p.closeSubpath()
            return p
        }
        ctx.setFillColor(cometColor(ink.body, 0.5)); ctx.fill(ribbon.boundingBoxOfPath.insetBy(dx: -1, dy: -1))
        // Over the half: b, where 1 - 0.5 (1 - b) is the profile. It's 1 to s1, 0 at s2 and 0.24 at the star.
        let steps = 40
        var cuts: [(t: Double, before: Bool, b: Double)] = (0...steps).map { i in
            let t = s2 - (s2 - s1) * Double(i) / Double(steps), mid = max(s1, t - (s2 - s1) / Double(steps) / 2)
            return (t, true, i == steps ? 1 : 1 - (mid - s1) / (s2 - s1))
        }
        cuts += (0...steps).map { i in
            let t = s2 + (1 - s2) * Double(i) / Double(steps), mid = max(s2, t + (1 - s2) / Double(steps) / 2)
            return (t, false, i == steps ? 0.24 : 0.24 * min(1, (mid - s2) / (1 - s2)))
        }
        for half in [true, false] {
            var had = 0.0
            for c in cuts where c.before == half {
                let a = 1 - (1 - c.b) / max(1 - had, 1e-9)
                had = c.b
                if a <= 0.001 { continue }
                ctx.setFillColor(cometColor(ink.body, a)); ctx.addPath(side(c.t, before: c.before)); ctx.fillPath()
            }
        }
        ctx.restoreGState()
        // The stardust: grain a point or so across whatever the size, thick at the spine and thinning to the band's
        // edges, coming in where the trail leaves the h and densest at the star. As many grains as at rest, whatever
        // the length, each at its own share of the way, so none come or go as the star flies; while it's fast each
        // is a streak back along the way.
        if out < 0.999 {
            var g = CometSeeded(s: 7)
            let n = Int(min(18000, full * R * 0.9 * k * k * 2 * 2.4))
            ctx.setLineCap(.round)
            for _ in 0..<n {
                let u = out + (1 - out) * pow(g.next(), 0.62)
                let at = u * total
                let j = max(1, min(ns - 1, Int(at / total * Double(ns))))
                let a = pts[j - 1], b = pts[j + 1], p = pts[j]
                let d = max(hypot(b.x - a.x, b.y - a.y), 1e-6), ux = (b.x - a.x) / d, uy = (b.y - a.y) / d
                let gs = sqrt(-2 * log(max(g.next(), 1e-9))) * cos(2 * .pi * g.next())
                let off = max(-1.6, min(1.6, gs * 0.55)) * band(u) / 2
                let rp = (0.25 + 0.4 * g.next()) / k
                let pick = g.next()
                let col = ink.grain[pick < 0.55 ? 0 : (pick < 0.9 ? 1 : 2)]
                let grow = (u - out) / (1 - out)
                let c = cometColor(col, (0.3 + 0.7 * grow) * (0.45 + 0.55 * g.next()))
                let q = CGPoint(x: p.x - uy * off, y: p.y + ux * off)
                if blur > 0.02 {
                    let len = blur * (40 + 120 * u)
                    ctx.setStrokeColor(c); ctx.setLineWidth(rp * 2)
                    ctx.move(to: q); ctx.addLine(to: CGPoint(x: q.x - ux * len, y: q.y - uy * len)); ctx.strokePath()
                } else {
                    ctx.setFillColor(c)
                    ctx.fillEllipse(in: CGRect(x: q.x - rp, y: q.y - rp, width: rp * 2, height: rp * 2))
                }
            }
        }
        // The star: the icon's warm glow, then a disc white-hot (on light, a bead) at its middle, stretched along its
        // way while it's fast.
        ctx.saveGState()
        ctx.translateBy(x: head.x, y: head.y); ctx.rotate(by: atan2(ty, tx)); ctx.scaleBy(x: 1 + 1.4 * blur, y: 1 - 0.18 * blur)
        // The glow falls off over 3R: a0 at the middle, 0.4 of it at 0.28, 0.12 at 0.6, nothing at the rim. As discs of
        // plain alpha from the rim in, each adding what the falloff gains there, since a PDF drops a gradient's alpha
        // (the kit's PDFs drew it as a flat orange coin).
        let a0 = ink.glowAlpha
        func falloff(_ x: Double) -> Double {
            let stops: [(Double, Double)] = [(0, a0), (0.28, a0 * 0.4), (0.6, a0 * 0.12), (1, 0)]
            for j in 1..<stops.count where x <= stops[j].0 {
                let (x0, y0) = stops[j - 1], (x1, y1) = stops[j]
                return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
            }
            return 0
        }
        let rings = 64
        var had = 0.0
        for i in 0..<rings {
            let r = R * 3.0 * (1 - Double(i) / Double(rings)), want = falloff(1 - (Double(i) + 0.5) / Double(rings))
            ctx.setFillColor(cometColor(ink.glow, 1 - (1 - want) / (1 - had)))
            ctx.fillEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
            had = want
        }
        ctx.addEllipse(in: CGRect(x: -R * 0.88, y: -R * 0.88, width: R * 1.76, height: R * 1.76)); ctx.clip()
        let core = CGGradient(colorsSpace: cometSpace, colors: [cometMix(cometColor(ink.core[0]), cometColor(ink.core[1]), small),
                                                                cometColor(ink.core[1]), cometMix(cometColor(ink.core[2]), cometColor(ink.core[1]), small * 0.6)] as CFArray,
                              locations: [0, 0.4, 1])!
        ctx.drawRadialGradient(core, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: R * 0.88, options: [.drawsAfterEndLocation])
        ctx.restoreGState()
    }

    // The word over it all, so the h hides the stroke where it crosses.
    ctx.addPath(m.base); ctx.setFillColor(ink.word); ctx.fillPath(using: .winding)
}

func clampUnit(_ x: Double) -> Double { min(1, max(0, x)) }
