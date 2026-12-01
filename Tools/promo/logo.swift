// The logo (docs/design/wordmark.md): One hop beside the wordmark, round 5b, signed off by Nick on 2026-12-01, for the
// promo pieces' stills. The word's outlines come from Tools/promo/identity/letters.py (build/identity/r2/words.json),
// the comet is drawn by Tools/promo/identity/comet.swift (run.sh compiles it in), and the icon is Xcode's render;
// `Tools/promo/identity/build.sh assets` makes the outlines and the icon. The lockup or the icon alone, never the
// word alone.
import SwiftUI

/// SVG path data (absolute M, L, H, V, Q, C, Z, as fontTools' SVGPathPen writes it) as a CGPath.
func outlinePath(_ d: String) -> CGPath {
    let p = CGMutablePath()
    var tokens: [String] = [], cur = ""
    for ch in d {
        if ch.isLetter { if !cur.isEmpty { tokens.append(cur); cur = "" }; tokens.append(String(ch)) }
        else if ch == " " || ch == "," { if !cur.isEmpty { tokens.append(cur); cur = "" } }
        else if ch == "-" && !cur.isEmpty && cur.last != "e" { tokens.append(cur); cur = "-" }
        else { cur.append(ch) }
    }
    if !cur.isEmpty { tokens.append(cur) }
    var i = 0, cmd = "M", last = CGPoint.zero
    func num() -> Double { defer { i += 1 }; return Double(tokens[i])! }
    while i < tokens.count {
        if let c = tokens[i].first, c.isLetter { cmd = tokens[i]; i += 1; if cmd == "Z" { p.closeSubpath(); continue } }
        switch cmd {
        case "M": last = CGPoint(x: num(), y: num()); p.move(to: last); cmd = "L"
        case "L": last = CGPoint(x: num(), y: num()); p.addLine(to: last)
        case "H": last = CGPoint(x: num(), y: last.y); p.addLine(to: last)
        case "V": last = CGPoint(x: last.x, y: num()); p.addLine(to: last)
        case "Q": let c = CGPoint(x: num(), y: num()); last = CGPoint(x: num(), y: num()); p.addQuadCurve(to: last, control: c)
        case "C": let c1 = CGPoint(x: num(), y: num()), c2 = CGPoint(x: num(), y: num()); last = CGPoint(x: num(), y: num())
            p.addCurve(to: last, control1: c1, control2: c2)
        default: i += 1
        }
    }
    return p
}

/// The wordmark in font units (y up, baseline 0, the S's origin at 0), and its advance.
let starhopMark: (mark: CometMark, width: Double)? = {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json")),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let mark = cometMark(words: json, outline: outlinePath),
          let width = (json["comet"] as? [String: Any])?["width"] as? Double
    else { print("missing the wordmark's outlines: run Tools/promo/identity/build.sh assets"); return nil }
    return (mark, width)
}()
let logoIcon = loadImage("build/identity/icon-1024.png")

/// The logo centred on c, without its line, as round 5b's sheet sets it: the icon 2.7 times the cap height, a quarter
/// of the icon between them less the face's side bearing, the caps centred on the icon. Under 10 of cap height the
/// comet is left off and the word keeps the mark's r. `day` is the light ground's colours. The stardust is sized
/// as the film sizes it: a point is a pixel of a 1080-wide piece.
func drawLogo(_ ctx: inout GraphicsContext, centre c: CGPoint, cap: Double, day: Bool = false) {
    guard let (mark, width) = starhopMark else { return }
    let k = cap / 700, ih = cap * 2.7, gap = ih * 0.24
    let x0 = c.x - (ih + gap + width * k) / 2
    if let icon = logoIcon { ctx.draw(Image(decorative: icon, scale: 1), in: CGRect(x: x0, y: c.y - ih / 2, width: ih, height: ih)) }
    let at = CGPoint(x: x0 + ih + gap - 10 * k, y: c.y + cap / 2)
    ctx.withCGContext { cg in
        cg.translateBy(x: at.x, y: at.y); cg.scaleBy(x: k, y: -k)
        drawCometMark(cg, mark, k: k, ink: day ? cometDay : cometNight, comet: cap >= 10)
    }
}
