// Rating mark options after the tally (2026-12-01). Nick: the tally "doesn't read as much of anything except weird
// little vertical lines". Draws each option where the film shows it: the Jot sheet's input, Booth's how line, and the
// app's transition rows. Run:
// swift docs/design/rating-mark/options.swift build/video/sprites docs/design/rating-mark/options.png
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
enum Opt: CaseIterable { case stars, pips, count }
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
func pip(_ c: CGPoint, _ d: Double, lit: Bool, line: Double = 0) {
    ctx.saveGState()
    if lit { ctx.setFillColor(starGold.cg()); ctx.fillEllipse(in: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d)) }
    else { ctx.setStrokeColor(ink3.cg()); ctx.setLineWidth(line); let e = d - line
        ctx.strokeEllipse(in: CGRect(x: c.x - e / 2, y: c.y - e / 2, width: e, height: e)) }
    ctx.restoreGState()
}

/// The compact mark, as lists and Booth show a saved rating, `h` its height; returns its width.
@discardableResult func compact(_ o: Opt, n: Int, x: Double, mid: Double, h: Double, numeral: CTFont? = nil) -> Double {
    switch o {
    case .stars:
        let pitch = h * 1.12
        for k in 0..<n { star(CGPoint(x: x + h / 2 + Double(k) * pitch, y: mid), h, lit: true) }
        return h + Double(n - 1) * pitch
    case .pips:
        let d = h * 0.62, pitch = d * 1.55, line = max(1.5, d * 0.16)
        for k in 0..<5 { pip(CGPoint(x: x + d / 2 + Double(k) * pitch, y: mid), d, lit: k < n, line: line) }
        return d + 4 * pitch
    case .count:
        star(CGPoint(x: x + h / 2, y: mid), h, lit: true)
        let f = numeral ?? font(h * 1.1, .semibold)
        let asc = CTFontGetCapHeight(f)
        return h + h * 0.3 + text("\(n)", x + h + h * 0.3, mid + asc / 2, f, ink1)
    }
}

let names: [Opt: (String, String)] = [
    .stars: ("A. Stars", "Five stars, set in gold. Lists and Booth show the stars it earned."),
    .pips: ("B. Pips", "Five dots, lit from the left. Unset ones are rings."),
    .count: ("C. One star and the number", "Five stars to set it. Lists and Booth show one star and the count.")]

text("The rating: three options", 60, 92, font(44, .bold), white)
text("Each as the video shows it: the Jot sheet, Booth's line, and the app's saved transitions.", 60, 128, font(24), ink2)

for (i, o) in Opt.allCases.enumerated() {
    let top = 150.0 + Double(i * bandH)
    ctx.setStrokeColor(white.cg(0.12)); ctx.setLineWidth(1); ctx.move(to: CGPoint(x: 60, y: top + 10)); ctx.addLine(to: CGPoint(x: 1020, y: top + 10)); ctx.strokePath()
    text(names[o]!.0, 60, top + 62, font(34, .semibold), white)
    text(names[o]!.1, 60, top + 98, font(22), ink2)

    // The Jot sheet, as the film draws it (0.8 of the frame's width), from the Into row down, four points set.
    let k = 0.8 * 1080 / 1206, cropTop = 500.0
    let sx = (1080 - 1206 * k) / 2, sy = top + 128
    let shown = CGRect(x: sx, y: sy, width: 1206 * k, height: (973 - cropTop) * k)
    ctx.saveGState()
    let clip = CGPath(roundedRect: shown, cornerWidth: 112 * k, cornerHeight: 112 * k, transform: nil)
    ctx.addPath(clip); ctx.clip()
    ctx.setFillColor(navy.cg()); ctx.fill(shown)
    // draw the sprite flipped back for the y-down context
    ctx.saveGState(); ctx.translateBy(x: sx, y: sy - cropTop * k + 973 * k); ctx.scaleBy(x: 1, y: -1)
    ctx.draw(sheet, in: CGRect(x: 0, y: 0, width: 1206 * k, height: 973 * k)); ctx.restoreGState()
    let slotY = sy + (762 - cropTop) * k
    for s in 0..<5 {
        let c = CGPoint(x: sx + (86.5 + Double(s) * 132) * k, y: slotY)
        switch o {
        case .stars, .count: star(c, 27 * 3 * k, lit: s < 4, line: 1.6 * 3 * k)
        case .pips: pip(c, 17 * 3 * k, lit: s < 4, line: 1.6 * 3 * k)
        }
    }
    ctx.restoreGState()
    ctx.addPath(clip); ctx.setStrokeColor(white.cg(0.13)); ctx.setLineWidth(1.5); ctx.strokePath()

    // Booth's how line, at the film's size (Booth's points at 1.75 px).
    let kB = 1.75, by = shown.maxY + 78
    text("Up Next", 60, by - 40, font(18, .medium), ink3)
    let hw = text("Blend, 32 bars", 60, by, font(20 * kB), ink1)
    compact(o, n: 4, x: 60 + hw + 14 * kB, mid: by - 7 * kB, h: 15 * kB, numeral: font(19 * kB, .medium))

    // The app's saved transitions (a song page), at 2.4 px a point.
    let pt = 2.4, lx = 560.0, ly = shown.maxY + 22
    text("Saved transitions", lx, ly + 16, font(18, .medium), ink3)
    let rows: [(String, String, RGB, Int)] = [("Glasshouse", "9A", hex(0xB89EFF), 5), ("Low Orbit", "10A", hex(0x73A8FF), 3), ("Golden Mile", "7B", hex(0xFF9EC7), 1)]
    for (r, row) in rows.enumerated() {
        let yb = ly + 54 + Double(r) * 40 * pt * 0.62
        text(row.0, lx, yb, font(15 * pt, .semibold), ink1)
        text(row.1, lx + 250, yb, font(13 * pt, .semibold), row.2, align: 1)
        compact(o, n: row.3, x: lx + 268, mid: yb - 4.6 * pt, h: 10.5 * pt, numeral: font(12 * pt, .semibold))
    }
}

let img = ctx.makeImage()!
try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print(out, W, H)
