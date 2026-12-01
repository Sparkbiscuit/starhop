// The rating star at every value (docs/design/rating-mark.md): the input's size and a list's, as drawn by default, with
// Differentiate Without Color on, and on a Mac row selected in the accent colour. A mock, not app code; the film's
// ratingStar (Tools/video/film/ui.swift) is the same drawing. Run: swift docs/design/rating-mark/star.swift <out.png>
import AppKit
import CoreText

struct RGB { var r, g, b: Double; func cg(_ a: Double = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) } }
func hex(_ v: Int) -> RGB { RGB(r: Double((v >> 16) & 255) / 255, g: Double((v >> 8) & 255) / 255, b: Double(v & 255) / 255) }
let starGold = hex(0xF7B83D), ink2 = hex(0xA5ABB8), ink3 = hex(0x6F7581), white = hex(0xFFFFFF), sheet = hex(0x0B101E), accent = hex(0x2F6FE4)

let pt = 3.0   // pixels a point
let W = 1500, H = 880
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
ctx.translateBy(x: 0, y: Double(H)); ctx.scaleBy(x: 1, y: -1)
ctx.setFillColor(sheet.cg()); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
@discardableResult func text(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ c: RGB, _ w: NSFont.Weight = .regular) -> Double {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: w), .foregroundColor: NSColor(cgColor: c.cg())!]))
    ctx.saveGState(); ctx.translateBy(x: x, y: y); ctx.scaleBy(x: 1, y: -1); ctx.textPosition = .zero; CTLineDraw(line, ctx); ctx.restoreGState()
    return CTLineGetTypographicBounds(line, nil, nil, nil)
}

enum Mode { case normal, noColour, selected }
/// `d` across, `n` points lit clockwise from the top. Unlit points: ink3 at 38%; with Increase Contrast or Differentiate
/// Without Color, an ink3 outline instead (a shape, not only a lightness); on a selected Mac row, lit white and unlit white at 35%.
func ratingStar(_ c: CGPoint, _ d: Double, n: Int, mode: Mode) {
    let R = d / 2 / 0.951, j = R * 0.2, Rg = R - j / 2, rg = Rg * 0.5
    let o = CGPoint(x: c.x, y: c.y + (R - R * 0.809) / 2)
    func ray(_ a: Double, _ r: Double) -> CGPoint { CGPoint(x: o.x + r * cos(a), y: o.y + r * sin(a)) }
    let p = CGMutablePath()
    for i in 0..<10 { let q = ray(-.pi / 2 + Double(i) * .pi / 5, i % 2 == 0 ? Rg : rg); if i == 0 { p.move(to: q) } else { p.addLine(to: q) } }
    p.closeSubpath()
    let shape = p.union(p.copy(strokingWithWidth: j, lineCap: .round, lineJoin: .round, miterLimit: 10))
    let seamA = { (k: Int) -> Double in -.pi / 2 + (Double(k) - 0.5) * 2 * .pi / 5 }
    let seam = max(0.75 * pt, d * 0.035)
    let lit = mode == .selected ? white.cg() : starGold.cg()
    let dim = mode == .selected ? white.cg(0.35) : ink3.cg(0.38)
    ctx.saveGState(); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.saveGState(); ctx.addPath(shape); ctx.clip()
    for k in 0..<5 {
        let a0 = seamA(k), a1 = a0 + 2 * .pi / 5
        let w = CGMutablePath(); w.move(to: o); w.addLine(to: ray(a0, 2 * R)); w.addLine(to: ray((a0 + a1) / 2, 2 * R)); w.addLine(to: ray(a1, 2 * R)); w.closeSubpath()
        if k < n { ctx.addPath(w); ctx.setFillColor(lit); ctx.fillPath() }
        else if mode != .noColour { ctx.addPath(w); ctx.setFillColor(dim); ctx.fillPath() }
        else {
            // The point's own outline, inside its edge: the star's edge and the seams' sides, closed.
            let region = shape.intersection(w)
            ctx.saveGState(); ctx.addPath(region); ctx.clip()
            ctx.addPath(region); ctx.setStrokeColor(ink3.cg()); ctx.setLineWidth(2 * max(0.9 * pt, d * 0.045) + seam); ctx.strokePath()
            ctx.restoreGState()
        }
    }
    ctx.setBlendMode(.clear); ctx.setStrokeColor(CGColor(gray: 0, alpha: 1)); ctx.setLineWidth(seam)
    for k in 0..<5 { ctx.move(to: o); ctx.addLine(to: ray(seamA(k), 2 * R)) }
    ctx.strokePath()
    ctx.restoreGState()
    ctx.endTransparencyLayer(); ctx.restoreGState()
}

text("The rating star, 0 to 5", 50, 70, 34, white, .semibold)
text("Lit clockwise from the top; a 5 is the whole star. Seams are cut, so the ground shows through.", 50, 108, 20, ink2)
let rows: [(String, Mode, Double)] = [
    ("Input, 50 pt", .normal, 50), ("Lists, 14 pt", .normal, 14),
    ("Increase Contrast or|Differentiate Without Color", .noColour, 50), ("", .noColour, 14),
    ("A selected Mac row", .selected, 14)]
var y = 150.0
for (label, mode, d) in rows {
    let rh = d * pt + 40
    if mode == .selected {
        ctx.setFillColor(accent.cg()); ctx.fill(CGRect(x: 300, y: y + 4, width: 1150, height: rh - 8))
    }
    let lines = label.split(separator: "|").map(String.init)
    for (i, l) in lines.enumerated() { text(l, 50, y + rh / 2 + 7 + (Double(i) - Double(lines.count - 1) / 2) * 26, 19, ink2, .medium) }
    for n in 0...5 {
        let cx = 360 + Double(n) * 190 + d * pt / 2
        ratingStar(CGPoint(x: cx, y: y + rh / 2), d * pt, n: n, mode: mode)
        if d > 20 { text("\(n)", cx - 5, y + rh - 2, 17, ink3) }
    }
    y += rh + (d > 20 ? 30 : 10)
}
let img = ctx.makeImage()!
try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print(CommandLine.arguments[1], W, Int(y))
