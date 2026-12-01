// The star, three more ways (2026-12-01): D one star lit point by point, E hops, F lit stars. After the tally
// and A's plain stars (Nick: "a bit default and plain, but a good backup"). Draws each option where the film shows it: the Jot sheet's input, Booth's how line, and the
// app's transition rows. Run:
// swift docs/design/rating-mark/options-star.swift build/video/sprites docs/design/rating-mark/options-star.png
import AppKit
import CoreText

struct RGB { var r, g, b: Double; func cg(_ a: Double = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) } }
func hex(_ v: Int) -> RGB { RGB(r: Double((v >> 16) & 255) / 255, g: Double((v >> 8) & 255) / 255, b: Double(v & 255) / 255) }
let starGold = hex(0xF7B83D), ink1 = hex(0xE8ECF4), ink2 = hex(0xA5ABB8), ink3 = hex(0x6F7581), white = hex(0xFFFFFF)
let navy = hex(0x06091A)

let args = CommandLine.arguments
let spriteDir = args[1], out = args[2]
func load(_ p: String) -> CGImage { NSImage(contentsOfFile: p)!.cgImage(forProposedRect: nil, context: nil, hints: nil)! }
let sheet = load(spriteDir + "/jot-sheet.png")

let W = 1080, bandH = 705
enum Opt: CaseIterable { case points, hops, lit }
let H = 150 + bandH * Opt.allCases.count + 10
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
ctx.translateBy(x: 0, y: Double(H)); ctx.scaleBy(x: 1, y: -1)   // y down, as the film draws
ctx.setFillColor(hex(0x000000).cg()); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

func font(_ s: Double, _ w: NSFont.Weight = .regular) -> CTFont { NSFont.systemFont(ofSize: s, weight: w) as CTFont }
@discardableResult func text(_ s: String, _ x: Double, _ y: Double, _ f: CTFont, _ c: RGB, align: Double = 0) -> Double {
    let a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: NSColor(cgColor: c.cg())!])
    let line = CTLineCreateWithAttributedString(a)
    let w = CTLineGetTypographicBounds(line, nil, nil, nil)
    ctx.saveGState(); ctx.translateBy(x: x - w * align, y: y); ctx.scaleBy(x: 1, y: -1)
    ctx.textPosition = .zero; CTLineDraw(line, ctx); ctx.restoreGState()
    return w
}

/// Starhop's rating star: five points, a little fuller than a regular star (inner 0.5 of outer), the points softly
/// rounded. `d` is its width across; centred on its own box, not its centre of rotation.
func starPath(_ c: CGPoint, _ d: Double) -> (CGPath, Double) {
    let R = d / 2 / 0.951, j = R * 0.2, Rg = R - j / 2, rg = Rg * 0.5
    let cy = c.y + (R - R * 0.809) / 2   // the box's centre, not the rotation's
    let p = CGMutablePath()
    for i in 0..<10 {
        let a = -Double.pi / 2 + Double(i) * .pi / 5, r = i % 2 == 0 ? Rg : rg
        let pt = CGPoint(x: c.x + r * cos(a), y: cy + r * sin(a))
        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    p.closeSubpath()
    return (p, j)
}
func star(_ c: CGPoint, _ d: Double, lit: Bool, line: Double = 0) {
    let (p, j) = starPath(c, d)
    ctx.saveGState(); ctx.setLineJoin(.round)
    if lit {
        ctx.addPath(p); ctx.setFillColor(starGold.cg()); ctx.fillPath()
        ctx.addPath(p); ctx.setStrokeColor(starGold.cg()); ctx.setLineWidth(j); ctx.strokePath()
    } else {
        // Unset is hollow: a different shape, not only a different colour.
        let (q, _) = starPath(c, d - line)
        ctx.addPath(q); ctx.setStrokeColor(ink3.cg()); ctx.setLineWidth(line); ctx.strokePath()
    }
    ctx.restoreGState()
}
func starUnion(_ c: CGPoint, _ d: Double) -> CGPath {
    let (p, j) = starPath(c, d)
    return p.union(p.copy(strokingWithWidth: j, lineCap: .round, lineJoin: .round, miterLimit: 10))
}
/// D: one star, its five points lit one per point of the rating, clockwise from the top. The star is always whole:
/// unlit points are dim, with an ink3 edge, so the count reads by shape as well as colour.
func pointStar(_ c: CGPoint, _ d: Double, n: Int, line: Double, seam: Double, lit litC: RGB = starGold) {
    let shape = starUnion(c, d)
    let R = d / 2 / 0.951, cy = c.y + (R - R * 0.809) / 2
    let o = CGPoint(x: c.x, y: cy)
    func ray(_ a: Double, _ r: Double) -> CGPoint { CGPoint(x: c.x + r * cos(a), y: cy + r * sin(a)) }
    func wedge(_ k: Int) -> CGPath {
        let a0 = -Double.pi / 2 + (Double(k) - 0.5) * 2 * .pi / 5, a1 = a0 + 2 * .pi / 5
        let w = CGMutablePath(); w.move(to: o)
        w.addLine(to: ray(a0, R * 2)); w.addLine(to: ray((a0 + a1) / 2, R * 2)); w.addLine(to: ray(a1, R * 2)); w.closeSubpath()
        return w
    }
    ctx.saveGState(); ctx.addPath(shape); ctx.clip()
    for k in 0..<5 {
        ctx.addPath(wedge(k)); ctx.setFillColor(k < n ? litC.cg() : ink3.cg(0.38)); ctx.fillPath()
    }
    // hairline seams in the sheet's own dark, so each point counts on its own
    for k in 0..<5 {
        let a = -Double.pi / 2 + (Double(k) - 0.5) * 2 * .pi / 5
        ctx.move(to: o); ctx.addLine(to: ray(a, R * 2))
    }
    ctx.setStrokeColor(navy.cg()); ctx.setLineWidth(seam); ctx.strokePath()
    ctx.restoreGState()
}
/// E: the stars join up. Each set point is a gold star (a dot with a hot middle); the line hops to the next on an arc,
/// as the icon's hop does. Unset points are rings.
func hops(x: Double, mid: Double, pitch: Double, dot: Double, n: Int, line: Double, total: Int = 5, ring: Double) {
    let arcH = pitch * 0.32
    ctx.saveGState(); ctx.setLineCap(.round)
    for k in 0..<max(0, n - 1) {
        let a = CGPoint(x: x + Double(k) * pitch, y: mid), b = CGPoint(x: x + Double(k + 1) * pitch, y: mid)
        ctx.move(to: a); ctx.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2, y: mid - 2 * arcH))
    }
    ctx.setStrokeColor(starGold.cg(0.85)); ctx.setLineWidth(line); ctx.strokePath(); ctx.restoreGState()
    for k in 0..<total {
        let c = CGPoint(x: x + Double(k) * pitch, y: mid)
        if k < n {
            ctx.setFillColor(starGold.cg()); ctx.fillEllipse(in: CGRect(x: c.x - dot / 2, y: c.y - dot / 2, width: dot, height: dot))
            let h = dot * 0.45; ctx.setFillColor(hex(0xFFF4DC).cg()); ctx.fillEllipse(in: CGRect(x: c.x - h / 2, y: c.y - h / 2, width: h, height: h))
        } else {
            let e = dot * 0.8 - ring; ctx.setStrokeColor(ink3.cg()); ctx.setLineWidth(ring)
            ctx.strokeEllipse(in: CGRect(x: c.x - e / 2, y: c.y - e / 2, width: e, height: e))
        }
    }
}
/// F: A's stars, lit the way the icon's star is: a hot middle into gold, and at sheet size a little light round them.
func litStar(_ c: CGPoint, _ d: Double, lit: Bool, line: Double, glow: Bool) {
    guard lit else { star(c, d, lit: false, line: line); return }
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    if glow {
        let g = CGGradient(colorsSpace: space, colors: [starGold.cg(0.30), starGold.cg(0.10), starGold.cg(0)] as CFArray, locations: [0, 0.45, 1])!
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: d * 1.05, options: [])
    }
    let shape = starUnion(c, d)
    ctx.saveGState(); ctx.addPath(shape); ctx.clip()
    let core = CGGradient(colorsSpace: space, colors: [hex(0xFFF8E6).cg(), hex(0xFFD98A).cg(), starGold.cg(), hex(0xE59A22).cg()] as CFArray, locations: [0, 0.22, 0.55, 1])!
    ctx.drawRadialGradient(core, startCenter: c, startRadius: 0, endCenter: c, endRadius: d * 0.55, options: [.drawsAfterEndLocation])
    ctx.restoreGState()
}


/// The compact mark, as lists and Booth show a saved rating, `h` its height; returns its width.
@discardableResult func compact(_ o: Opt, n: Int, x: Double, mid: Double, h: Double) -> Double {
    switch o {
    case .points:
        let d = h * 1.3
        pointStar(CGPoint(x: x + d / 2, y: mid), d, n: n, line: 1, seam: max(1.6, d * 0.05))
        return d
    case .hops:
        let pitch = h * 1.0, dot = h * 0.46
        hops(x: x + dot / 2, mid: mid + h * 0.12, pitch: pitch, dot: dot, n: n, line: max(1.2, h * 0.1), ring: max(1.1, h * 0.08))
        return dot + 4 * pitch
    case .lit:
        let pitch = h * 1.12
        for k in 0..<n { litStar(CGPoint(x: x + h / 2 + Double(k) * pitch, y: mid), h, lit: true, line: 1, glow: false) }
        return h + Double(n - 1) * pitch
    }
}

let names: [Opt: (String, String)] = [
    .points: ("D. One star, lit point by point", "One star per mix, lit a point at a time: a 4 lights four of its five points."),
    .hops: ("E. Hops", "The stars join up as you rate it, the way the map joins songs."),
    .lit: ("F. Lit stars", "A's five stars, lit like the icon's star: a hot middle, a little light round them.")]

text("The star, three more ways", 60, 92, font(44, .bold), white)
text("Each as the video shows it: the Jot sheet, Booth's line, and the app's saved transitions.", 60, 128, font(24), ink2)

for (i, o) in Opt.allCases.enumerated() {
    let top = 150.0 + Double(i * bandH)
    ctx.setStrokeColor(white.cg(0.12)); ctx.setLineWidth(1); ctx.move(to: CGPoint(x: 60, y: top + 10)); ctx.addLine(to: CGPoint(x: 1020, y: top + 10)); ctx.strokePath()
    text(names[o]!.0, 60, top + 62, font(34, .semibold), white)
    text(names[o]!.1, 60, top + 98, font(22), ink2)

    let k = 0.8 * 1080 / 1206, cropTop = 500.0
    let sx = (1080 - 1206 * k) / 2, sy = top + 128
    let shown = CGRect(x: sx, y: sy, width: 1206 * k, height: (973 - cropTop) * k)
    ctx.saveGState()
    let clip = CGPath(roundedRect: shown, cornerWidth: 112 * k, cornerHeight: 112 * k, transform: nil)
    ctx.addPath(clip); ctx.clip()
    ctx.setFillColor(navy.cg()); ctx.fill(shown)
    ctx.saveGState(); ctx.translateBy(x: sx, y: sy - cropTop * k + 973 * k); ctx.scaleBy(x: 1, y: -1)
    ctx.draw(sheet, in: CGRect(x: 0, y: 0, width: 1206 * k, height: 973 * k)); ctx.restoreGState()
    let slotY = sy + (762 - cropTop) * k, px = 3 * k
    switch o {
    case .points:
        let d = 50 * px
        pointStar(CGPoint(x: sx + 44.5 * k + d / 2, y: slotY), d, n: 4, line: 1.6 * px, seam: 1.8 * px)
    case .hops:
        hops(x: sx + 86.5 * k, mid: slotY + 4 * px, pitch: 132 * k, dot: 13 * px, n: 4, line: 2.6 * px, ring: 1.6 * px)
    case .lit:
        for s in 0..<5 { litStar(CGPoint(x: sx + (86.5 + Double(s) * 132) * k, y: slotY), 27 * px, lit: s < 4, line: 1.6 * px, glow: true) }
    }
    ctx.restoreGState()
    ctx.addPath(clip); ctx.setStrokeColor(white.cg(0.13)); ctx.setLineWidth(1.5); ctx.strokePath()

    let kB = 1.75, by = shown.maxY + 78
    text("Up Next", 60, by - 40, font(18, .medium), ink3)
    let hw = text("Blend, 32 bars", 60, by, font(20 * kB), ink1)
    compact(o, n: 4, x: 60 + hw + 14 * kB, mid: by - 7 * kB, h: 15 * kB)

    let pt = 2.4, lx = 560.0, ly = shown.maxY + 22
    text("Saved transitions", lx, ly + 16, font(18, .medium), ink3)
    let rows: [(String, String, RGB, Int)] = [("Glasshouse", "9A", hex(0xB89EFF), 5), ("Low Orbit", "10A", hex(0x73A8FF), 3), ("Golden Mile", "7B", hex(0xFF9EC7), 1)]
    for (r, row) in rows.enumerated() {
        let yb = ly + 54 + Double(r) * 40 * pt * 0.62
        text(row.0, lx, yb, font(15 * pt, .semibold), ink1)
        text(row.1, lx + 250, yb, font(13 * pt, .semibold), row.2, align: 1)
        compact(o, n: row.3, x: lx + 268, mid: yb - 4.6 * pt, h: 10.5 * pt)
    }
}

let img = ctx.makeImage()!
try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print(out, W, H)
