// The wordmark's comet (docs/design/wordmark.md, round 5b), drawn the same way by the round 5b sheet and the film.
// Nick on round 5: the r's arm should "narrow ... as it approaches the star's trail, such that it looks like the
// star's trail is not separate from the R, but actually both coming from and a part of the R's arm", fading from the
// r's ink to the star's gold "such that the R itself is untouched, but there's not a perceptible transition point",
// and "Stardust is the way to go ... on both light and dark".
//
// So it's one stroke. A1's arm keeps its nib off the stem and thins into the h (letters.py comet_arm), its ink turning
// to the band's gold on the way; it passes behind the h. The trail leaves the h's far side at the width and colour the
// arm went in with, solid, and loosens into the icon's stardust as it grows into the star. The including program
// defines `sRGB`.
import CoreGraphics
import Foundation

/// The mark in font units (y up, the baseline at 0), as letters.py writes it to words.json.
struct CometMark {
    var base: CGPath          // the word with the r's stem alone (hop.base)
    var arm: CGPath           // the r's arm, narrowing into the h (comet.arm)
    var flight: [CGPoint]     // the comet's way: A1's arm's line, on through the h and out over "op" (hop.flight)
    var fadeFrom: CGPoint     // where the arm's ink starts turning gold
    var fadeTo: CGPoint       // where the arm meets the h's stem, gold
    var neck: Double          // the arm's width there, in units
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
    CGColor(colorSpace: sRGB, components: [Double((hex >> 16) & 255) / 255, Double((hex >> 8) & 255) / 255, Double(hex & 255) / 255, a])!
}
/// On the night: the icon's pale gold, its warm glow, a white-hot star.
let cometNight = CometInk(word: cometColor(0xFFFFFF), body: 0xFFD98A, grain: [0xFFE6B0, 0xFFD27A, 0xFFFFFF],
                          glow: 0xFFB347, glowAlpha: 0.5, core: [0xFFFFFF, 0xFFF1CC, 0xFFD98A])
/// On light: the same band in the golds that read on white (GoldText's family), a bead of a star, a breath of glow.
let cometDay = CometInk(word: cometColor(0x0E1220), body: 0xC88A22, grain: [0xC88A22, 0xE0A63C, 0x8D5E04],
                        glow: 0xF5A623, glowAlpha: 0.16, core: [0xF2BE58, 0xE0A63C, 0xB7771A])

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

/// Draws the mark into ctx, already in font units (y up), `k` points to the unit (the grain is sized in points).
/// With `comet` false (under 20 points of cap height) it's the word alone, its r's arm whole, in the word's ink.
func drawCometMark(_ ctx: CGContext, _ m: CometMark, k: Double, ink: CometInk, starX: Double = 2760, comet: Bool = true) {
    ctx.saveGState()
    defer { ctx.restoreGState() }
    guard comet else {
        ctx.addPath(m.base); ctx.addPath(m.arm); ctx.setFillColor(ink.word); ctx.fillPath(using: .winding)
        return
    }
    // The arm: the word's ink until the fade, then on to the band's gold where it meets the h.
    ctx.saveGState()
    ctx.addPath(m.arm); ctx.clip()
    ctx.drawLinearGradient(CGGradient(colorsSpace: sRGB, colors: [ink.word, cometColor(ink.body)] as CFArray, locations: [0, 1])!,
                           start: m.fadeFrom, end: m.fadeTo, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    // The trail, from where the arm meets the h to the star.
    let i0 = m.flight.firstIndex { $0.x >= m.fadeTo.x } ?? 0
    let i1 = m.flight.firstIndex { $0.x >= starX } ?? m.flight.count - 1
    let pts = Array(m.flight[i0...i1]), head = pts.last!
    var s = [0.0]
    for i in 1..<pts.count { s.append(s[i - 1] + hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)) }
    let total = s.last!
    // Where it comes out of the h, as a share of its length: solid until a little past there.
    let out = (s[pts.firstIndex { $0.x >= cometHRight } ?? 0]) / total
    let R = cometHeadR, neck = m.neck
    func band(_ u: Double) -> Double { neck * 1.15 + (1.8 * R - neck * 1.15) * pow(u, 1.5) }   // the stardust's spread
    func body(_ u: Double) -> Double { neck + (1.15 * R - neck) * pow(u, 1.3) }              // the solid band under it
    // The body: solid where it leaves the h, easing to a soft core as the grain takes over.
    ctx.saveGState()
    ctx.addPath(cometRibbon(pts, width: body)); ctx.clip()
    let bodyStops: [CGFloat] = [0, out + 0.04, min(0.95, out + 0.4), 1]
    ctx.drawLinearGradient(CGGradient(colorsSpace: sRGB, colors: [cometColor(ink.body), cometColor(ink.body), cometColor(ink.body, 0.5), cometColor(ink.body, 0.62)] as CFArray,
                                      locations: bodyStops)!, start: pts[0], end: head, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
    // The stardust: grain a point or so across whatever the size, thick at the spine and thinning to the band's edges,
    // coming in where the trail leaves the h and densest at the star.
    var g = CometSeeded(s: 7)
    let area = total * R * 0.9 * k * k * 2
    let n = Int(min(18000, area * 2.4))
    for _ in 0..<n {
        let u = out + (1 - out) * pow(g.next(), 0.62)
        let at = u * total
        let j = min(pts.count - 2, max(1, s.firstIndex { $0 >= at } ?? pts.count - 2))
        let a = pts[j - 1], b = pts[j + 1], p = pts[j]
        let d = max(hypot(b.x - a.x, b.y - a.y), 1e-6), nx = -(b.y - a.y) / d, ny = (b.x - a.x) / d
        let gs = sqrt(-2 * log(max(g.next(), 1e-9))) * cos(2 * .pi * g.next())
        let off = max(-1.6, min(1.6, gs * 0.55)) * band(u) / 2
        let rp = (0.25 + 0.4 * g.next()) / k
        let pick = g.next()
        let col = ink.grain[pick < 0.55 ? 0 : (pick < 0.9 ? 1 : 2)]
        let grow = (u - out) / (1 - out)
        ctx.setFillColor(cometColor(col, (0.3 + 0.7 * grow) * (0.45 + 0.55 * g.next())))
        ctx.fillEllipse(in: CGRect(x: p.x + nx * off - rp, y: p.y + ny * off - rp, width: rp * 2, height: rp * 2))
    }
    // The star: the icon's warm glow, then a disc white-hot (on light, a bead) at its middle.
    let a0 = ink.glowAlpha
    let glow = CGGradient(colorsSpace: sRGB, colors: [cometColor(ink.glow, a0), cometColor(ink.glow, a0 * 0.4), cometColor(ink.glow, a0 * 0.12), cometColor(ink.glow, 0)] as CFArray,
                          locations: [0, 0.28, 0.6, 1])!
    ctx.drawRadialGradient(glow, startCenter: head, startRadius: 0, endCenter: head, endRadius: R * 3.0, options: [])
    let disc = CGRect(x: head.x - R * 0.88, y: head.y - R * 0.88, width: R * 1.76, height: R * 1.76)
    ctx.saveGState(); ctx.addEllipse(in: disc); ctx.clip()
    let core = CGGradient(colorsSpace: sRGB, colors: ink.core.map { cometColor($0) } as CFArray, locations: [0, 0.4, 1])!
    ctx.drawRadialGradient(core, startCenter: head, startRadius: 0, endCenter: head, endRadius: R * 0.88, options: [.drawsAfterEndLocation])
    ctx.restoreGState()

    // The word over it all, so the h hides the stroke where it crosses.
    ctx.addPath(m.base); ctx.setFillColor(ink.word); ctx.fillPath(using: .winding)
}
