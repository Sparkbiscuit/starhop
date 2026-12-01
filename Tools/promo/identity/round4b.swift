// The wordmark, round 4, frame by frame (docs/design/wordmark.md). Nick on round 4, 2026-12-01: "If we had this frame
// but just a hair later (when the shooting star is slightly further along), what would it look like? Can you give me a
// comparison with the shooting star at different points in flight as compared to the plain A?" Each row holds the
// social cut's sign-off at one instant, drawn with the film's own flight (the star up A1's arm in 0.22 s, then over
// "hop", eased; its trail the last 0.14 s of its way), beside plain A, on the end card and small on dark and on light.
//
//   Tools/promo/identity/build.sh 4b       -> docs/design/wordmark/round4/frames.pdf and .png
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ hex: UInt32, _ a: Double = 1) -> CGColor {
    CGColor(colorSpace: sRGB, components: [Double((hex >> 16) & 255) / 255, Double((hex >> 8) & 255) / 255, Double(hex & 255) / 255, a])!
}
/// An image at most `maxPx` on its long side; `jpeg` re-encodes it (no alpha), so the PDF carries it once and small.
func loadImage(_ path: String, maxPx: Int = 4096, jpeg: Bool = false) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                               kCGImageSourceThumbnailMaxPixelSize: maxPx] as CFDictionary)
    else { print("missing \(path)"); return nil }
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, (jpeg ? UTType.jpeg : UTType.png).identifier as CFString, 1, nil) else { return img }
    CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
    CGImageDestinationFinalize(dest)
    guard let prov = CGDataProvider(data: data) else { return img }
    return (jpeg ? CGImage(jpegDataProviderSource: prov, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
                 : CGImage(pngDataProviderSource: prov, decode: nil, shouldInterpolate: true, intent: .defaultIntent)) ?? img
}
/// Draws an image into r in a y-down context.
func drawImage(_ ctx: CGContext?, _ img: CGImage, in r: CGRect, alpha: Double = 1) {
    guard let ctx else { return }
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: r.minX, y: r.maxY); ctx.scaleBy(x: 1, y: -1)
    ctx.interpolationQuality = .high
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: r.width, height: r.height))
    ctx.restoreGState()
}

// MARK: The face and the words

let faceDescriptor: CTFontDescriptor = {
    let url = URL(fileURLWithPath: "Tools/promo/face/fonts/Starhop-Semibold.otf")
    return (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as! [CTFontDescriptor])[0]
}()
let face1000 = CTFontCreateWithFontDescriptor(faceDescriptor, 1000, nil)   // font units
let capH = 700.0

/// A word in font units (y up, the baseline at 0, the first glyph's origin at 0).
struct Word { var path: CGPath; var width: Double }

/// The line under the name, set in the face with its own kerning.
func setLine(_ s: String, tracking: Double) -> Word {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.init(kCTFontAttributeName as String): face1000]))
    let path = CGMutablePath()
    var width = 0.0
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let n = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: n), pos = [CGPoint](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs); CTRunGetPositions(run, CFRange(location: 0, length: 0), &pos)
        var adv = [CGSize](repeating: .zero, count: n)
        CTFontGetAdvancesForGlyphs(face1000, .horizontal, glyphs, &adv, n)
        for i in 0..<n {
            let x = pos[i].x + Double(i) * tracking
            if let g = CTFontCreatePathForGlyph(face1000, glyphs[i], nil) { path.addPath(g, transform: CGAffineTransform(translationX: x, y: 0)) }
            width = x + adv[i].width
        }
    }
    return Word(path: path, width: width)
}

/// SVG path data (absolute M, L, H, V, Q, C, Z, as fontTools' SVGPathPen writes it) as a CGPath.
func svgPath(_ d: String) -> CGPath {
    let p = CGMutablePath()
    var tokens: [String] = []
    var cur = ""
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

let words: [String: Word] = {
    let data = try! Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json"))
    let json = try! JSONSerialization.jsonObject(with: data) as! [String: [String: Any]]
    return json.compactMapValues { w in (w["d"] as? String).map { Word(path: svgPath($0), width: w["width"] as! Double) } }
}()
let tagline = setLine("Know what to play next", tracking: 6)


// MARK: The flight, as the film flew it (Tools/video/film/main.swift at d09497a~1, signOff)

let armLine: [CGPoint] = {
    let data = try! Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json"))
    let json = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    return ((json["hop.line"] as! [String: Any])["pts"] as! [[Double]]).map { CGPoint(x: $0[0], y: $0[1]) }
}()
let starR = 94.0
func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double { clamp((t - a) / (b - a)) }
func easeOut(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }
/// Seconds from the star leaving the r's stem: up the arm by 0.22, landing as the full stop at 0.952 (two beats).
let climb1 = 0.22, landT = 2 * 60.0 / 126.0
func pos(_ tt: Double) -> CGPoint {
    if tt < climb1 {
        let a = easeOut(ramp(tt, 0, climb1)) * Double(armLine.count - 1)
        let i = min(armLine.count - 2, Int(a)), f = a - Double(i)
        return CGPoint(x: armLine[i].x + (armLine[i + 1].x - armLine[i].x) * f, y: armLine[i].y + (armLine[i + 1].y - armLine[i].y) * f)
    }
    let last = armLine.last!, end = CGPoint(x: 3741, y: 94)
    let ctrl = CGPoint(x: (last.x + end.x) / 2 + 120, y: 1380)
    let v = ramp(tt, climb1, landT)
    let u = v < 1 ? 1 - pow(1 - v, 1.6) * (1 - 0.15 * v) : 1
    let s = 1 - u
    return CGPoint(x: s * s * last.x + 2 * s * u * ctrl.x + u * u * end.x, y: s * s * last.y + 2 * s * u * ctrl.y + u * u * end.y)
}

/// A row: plain A, or the sign-off held at `t` seconds after the star leaves the stem (20.0 s in the cut).
struct Mark { var t: Double?; var title: String; var note: String }
let marks: [Mark] = [
    Mark(t: nil, title: "A. Plain", note: "The logo today, for comparison."),
    Mark(t: 0.15, title: "20.15 s, your frame", note: "Still on the arm, just short of the h; the trail lies along the arm."),
    Mark(t: 0.19, title: "20.19 s", note: "At the arm's tip, where it meets the h."),
    Mark(t: 0.23, title: "20.23 s", note: "Just off the tip. The arm is whole; the trail still runs back down it."),
    Mark(t: 0.27, title: "20.27 s", note: "Clear of the h, rising."),
    Mark(t: 0.31, title: "20.31 s", note: "Over the h's shoulder; the trail now curves off the arm's end."),
    Mark(t: 0.36, title: "20.36 s", note: "Over the o, the trail off the h."),
    Mark(t: 0.43, title: "20.43 s", note: "Near the top of its arc, over \u{201C}op\u{201D}; the trail no longer touches a letter."),
]

struct Ink { var word: CGColor; var line: CGColor; var gold: CGColor }
let onDark = Ink(word: rgb(0xFFFFFF), line: rgb(0xFFFFFF, 0.78), gold: rgb(0xF3B53F))
let onLight = Ink(word: rgb(0x0E1220), line: rgb(0x0E1220, 0.7), gold: rgb(0xB7771A))

let iconPath = "build/identity/icon-1024.png"
let icons = [96, 192, 384].compactMap { n in loadImage(iconPath, maxPx: n).map { (n, $0) } }
func pick(_ set: [(Int, CGImage)], _ points: Double) -> CGImage? { (set.first { Double($0.0) >= points * 2 } ?? set.last)?.1 }

/// Fills a font-unit path with its baseline-left at p (y-down page), `k` points per unit.
func fillUnits(_ ctx: CGContext?, _ path: CGPath, at p: CGPoint, k: Double, _ c: CGColor) {
    guard let ctx else { return }
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y); ctx.scaleBy(x: k, y: -k)
    ctx.addPath(path); ctx.setFillColor(c); ctx.fillPath(using: .winding)
    ctx.restoreGState()
}

// MARK: The star (A5's)

let starGold = 0xF7B83D as UInt32, starGlow = 0xFFDB8E as UInt32, goldText = 0x8D5E04 as UInt32

/// A star as the Star Map draws one (StarMapRenderer.drawStars), centred on c with a core of radius r points: on the
/// night a bloom 4.5 times the core across (its opacity 0.26 at the middle, falling to 40%, 12% and nothing), then
/// the core, white-hot to 30%, its glow at 70% and the gold at the rim. Too small for a white-hot middle (under 6
/// points across, the Star Map's smallest star), it's the gold alone, with no bloom. On light it's the full stop in
/// GoldText, no light.
func drawStar(_ ctx: CGContext, _ c: CGPoint, r: Double, dark: Bool, alpha: Double = 1, bloom: Double = 1) {
    ctx.saveGState()
    defer { ctx.restoreGState() }
    let core = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
    guard dark else { ctx.setFillColor(rgb(goldText, alpha)); ctx.fillEllipse(in: core); return }
    if r >= 3 && bloom > 0 {
        let peak = 0.26 * alpha * bloom, br = r * 4.5
        let g = CGGradient(colorsSpace: sRGB, colors: [rgb(starGold, peak), rgb(starGold, peak * 0.4), rgb(starGold, peak * 0.12), rgb(starGold, 0)] as CFArray,
                           locations: [0, 0.25, 0.5, 1])!
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: br, options: [])
    }
    if r < 3 { ctx.setFillColor(rgb(starGold, alpha)); ctx.fillEllipse(in: core); return }
    ctx.addEllipse(in: core); ctx.clip()
    let g = CGGradient(colorsSpace: sRGB, colors: [rgb(0xFFFFFF, 0.95 * alpha), rgb(0xFFFFFF, 0.95 * alpha), rgb(starGlow, alpha), rgb(starGold, alpha)] as CFArray,
                       locations: [0, 0.3, 0.7, 1])!
    ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [.drawsAfterEndLocation])
}

// MARK: The lockup

/// A's lockup, centred on `c`, `cap` the name's cap height in points: plain A, or the sign-off held at m.t.
@discardableResult
func lockup(_ ctx: CGContext?, _ m: Mark, centre c: CGPoint, cap: Double, ink: Ink, line: Bool, dark: Bool) -> CGRect {
    let k = cap / capH
    let word = words["plain"]!
    let lineK = k * 0.36, lineW = tagline.width * lineK
    let ih = cap * 2.7, gap = ih * 0.24
    let textW = max(word.width * k, line ? lineW : 0), total = ih + gap + textW
    let x0 = c.x - total / 2
    if let ctx, let i = pick(icons, ih) { drawImage(ctx, i, in: CGRect(x: x0, y: c.y - ih / 2, width: ih, height: ih)) }
    let block = line ? cap + cap * 0.62 + capH * lineK : cap
    let base = c.y - block / 2 + cap
    let at = CGPoint(x: x0 + ih + gap - 10 * k, y: base)
    func page(_ p: CGPoint) -> CGPoint { CGPoint(x: at.x + p.x * k, y: at.y - p.y * k) }
    if let ctx {
        if let t = m.t {
            fillUnits(ctx, words["hop.base"]!.path, at: at, k: k, ink.word)
            // The arm, drawn on behind the star as it climbs, as the film strokes it.
            let armP = easeOut(ramp(t, 0, climb1)), n = Double(armLine.count - 1) * armP
            let path = CGMutablePath()
            path.move(to: armLine[0])
            for i in 1...max(1, Int(n)) where i < armLine.count { path.addLine(to: armLine[i]) }
            ctx.saveGState()
            ctx.translateBy(x: at.x, y: at.y); ctx.scaleBy(x: k, y: -k)
            ctx.addPath(path); ctx.setLineWidth(240); ctx.setLineCap(.round); ctx.replacePathWithStrokedPath(); ctx.clip()
            ctx.addPath(words["hop.arm"]!.path); ctx.setFillColor(ink.word); ctx.fillPath()
            ctx.restoreGState()
            // The trail: the last 0.14 s of the star's way, fading and thinning behind it.
            let r = starR * k
            let pts = stride(from: 0.0, through: 0.14, by: 0.01).map { page(pos(max(0, t - $0))) }
            for i in 1..<pts.count {
                let f = 1 - Double(i) / Double(pts.count)
                ctx.setStrokeColor(dark ? rgb(starGold, 0.55 * f) : rgb(goldText, 0.55 * f))
                ctx.setLineWidth(r * 1.5 * f + r * 0.1); ctx.setLineCap(.round)
                ctx.move(to: pts[i - 1]); ctx.addLine(to: pts[i]); ctx.strokePath()
            }
            let grow = 0.55 + 0.45 * easeOut(ramp(t, 0, climb1 + 0.1))
            drawStar(ctx, page(pos(t)), r: r * grow, dark: dark)
        } else {
            fillUnits(ctx, word.path, at: at, k: k, ink.word)
        }
    }
    if line, let ctx {
        fillUnits(ctx, tagline.path, at: CGPoint(x: x0 + ih + gap - 10 * lineK, y: base + cap * 0.62 + capH * lineK), k: lineK, ink.line)
    }
    return CGRect(x: x0, y: c.y - ih / 2, width: total, height: ih)
}

// MARK: The end card

let galaxy = loadImage("build/promo/previz/v2/bg/endcard-16x9.png", maxPx: 1440, jpeg: true)
let galaxySmall = loadImage("build/promo/previz/v2/bg/endcard-16x9.png", maxPx: 720, jpeg: true)
let badge = loadImage("build/promo/previz/badge-app-store-black.png")

/// The trailer's end card at 1920 × 1080, drawn into `r`: the galaxy, the lockup, Apple's badge at 9% of the frame's
/// height with a quarter of its height clear round it, and the line under it, as the storyboards set it.
/// `zoom` above 1 shows a closer view, centred on the group.
func endCard(_ ctx: CGContext, _ v: Mark, in r: CGRect, zoom: Double = 1) {
    ctx.saveGState()
    ctx.addRect(r); ctx.clip()
    let view = CGRect(x: 960 - 960 / zoom, y: 1080 * 0.47 - 540 / zoom, width: 1920 / zoom, height: 1080 / zoom)
    ctx.translateBy(x: r.minX, y: r.minY); ctx.scaleBy(x: r.width / view.width, y: r.height / view.height)
    ctx.translateBy(x: -view.minX, y: -view.minY)
    ctx.setFillColor(rgb(0x060911)); ctx.fill(CGRect(x: 0, y: 0, width: 1920, height: 1080))
    if let g = r.width * zoom > 400 ? galaxy : galaxySmall { drawImage(ctx, g, in: CGRect(x: 0, y: 0, width: 1920, height: 1080)) }
    let cap = 64.0
    // The lockup, the badge and the line under it as one group, centred a little above the middle.
    let bh = 97.0, bw = bh * 119.66407 / 40, air = bh * 0.8
    let size = lockup(nil, v, centre: .zero, cap: cap, ink: onDark, line: true, dark: true)
    let group = size.height + air + bh * 1.55 + 22
    let lockTop = 1080 * 0.47 - group / 2
    let centre = CGPoint(x: 960, y: lockTop + size.height / 2)
    let box = lockup(ctx, v, centre: centre, cap: cap, ink: onDark, line: true, dark: true)
    if let badge {
        let top = box.maxY + air
        drawImage(ctx, badge, in: CGRect(x: 960 - bw / 2, y: top, width: bw, height: bh), alpha: 1)
        let f = CTFontCreateUIFontForLanguage(.system, 29, nil)!
        let s = NSAttributedString(string: "Free to start, on iPhone, iPad and Mac",
                                   attributes: [.init(kCTFontAttributeName as String): f])
        let l = CTLineCreateWithAttributedString(s), lw = CTLineGetTypographicBounds(l, nil, nil, nil)
        drawLine(ctx, l, at: CGPoint(x: 960 - lw / 2, y: top + bh * 1.55), rgb(0xFFFFFF, 0.6))
    }
    ctx.restoreGState()
}

/// A CoreText line drawn as glyph outlines with its baseline-left at p (y-down), so the PDF embeds no font.
func drawLine(_ ctx: CGContext, _ line: CTLine, at p: CGPoint, _ color: CGColor) {
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y); ctx.scaleBy(x: 1, y: -1)
    ctx.setFillColor(color)
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let attrs = CTRunGetAttributes(run) as NSDictionary
        let font = attrs[kCTFontAttributeName as String] as! CTFont
        let n = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: n), pos = [CGPoint](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs); CTRunGetPositions(run, CFRange(location: 0, length: 0), &pos)
        for i in 0..<n {
            if let g = CTFontCreatePathForGlyph(font, glyphs[i], nil) {
                var t = CGAffineTransform(translationX: pos[i].x, y: pos[i].y); ctx.addPath(g.copy(using: &t) ?? g)
            }
        }
        ctx.fillPath()
    }
    ctx.restoreGState()
}

// MARK: The sheet

func label(_ ctx: CGContext, _ s: String, _ x: Double, _ y: Double, size: Double, weight: Double = 0, color: CGColor, width: Double? = nil) {
    let f = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: "SF Pro Text",
        kCTFontTraitsAttribute: [kCTFontWeightTrait: weight]] as CFDictionary), size, nil)
    let s = NSAttributedString(string: s, attributes: [.init(kCTFontAttributeName as String): f, .init(kCTForegroundColorAttributeName as String): color])
    if let width {
        let fs = CTFramesetterCreateWithAttributedString(s)
        let path = CGPath(rect: CGRect(x: 0, y: 0, width: width, height: 400), transform: nil)
        let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0), path, nil)
        var yy = y
        for l in CTFrameGetLines(frame) as! [CTLine] { drawLine(ctx, l, at: CGPoint(x: x, y: yy), color); yy += size * 1.35 }
    } else {
        drawLine(ctx, CTLineCreateWithAttributedString(s), at: CGPoint(x: x, y: y), color)
    }
}

let pageW = 1640.0, rowH = 300.0, headH = 190.0, left = 60.0, gutter = 30.0
let cardW = 640.0, cardH = 250.0, tileW = (pageW - left * 2 - cardW - gutter * 2) / 2
let pageH = headH + rowH * Double(marks.count) + 40

func drawSheet(_ ctx: CGContext) {
    ctx.setFillColor(rgb(0xFFFFFF)); ctx.fill(CGRect(x: 0, y: 0, width: pageW, height: pageH))
    label(ctx, "Starhop: the wordmark, round 4, frame by frame", left, 64, size: 30, weight: 0.3, color: rgb(0x1C1C1E))
    label(ctx, "The social cut's sign-off held at seven instants, from your frame on, each drawn with the film's own flight: the star climbs A1's arm in 0.22 s, drawing it, then arcs over \u{201C}hop\u{201D}, its trail the last 0.14 s of its way. Plain A first. Each row: the end card up close, then the lockup at 30 and 12 points of cap height on the night and on light.",
          left, 100, size: 14, color: rgb(0x6E6E73), width: pageW - left * 2)
    for (n, m) in marks.enumerated() {
        let y = headH + Double(n) * rowH
        label(ctx, m.title, left, y + 16, size: 17, weight: 0.3, color: rgb(0x1C1C1E))
        label(ctx, m.note, left + 230, y + 16, size: 13, color: rgb(0x6E6E73), width: pageW - left * 2 - 230)
        let top = y + 36
        // The end card, closer: the lockup at about the size the social cut shows it on a phone.
        ctx.saveGState()
        let r = CGRect(x: left, y: top, width: cardW, height: cardH)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: 10, cornerHeight: 10, transform: nil)); ctx.clip()
        endCard(ctx, m, in: CGRect(x: left, y: top + cardH * 0.12, width: cardW, height: cardW * 1080 / 1920), zoom: 2.2)
        ctx.restoreGState()
        for j in 0..<2 {
            let light = j == 1
            let tile = CGRect(x: left + cardW + gutter + Double(j) * (tileW + gutter), y: top, width: tileW, height: cardH)
            let path = CGPath(roundedRect: tile, cornerWidth: 10, cornerHeight: 10, transform: nil)
            ctx.addPath(path); ctx.setFillColor(light ? rgb(0xF5F5F7) : rgb(0x060911)); ctx.fillPath()
            if light { ctx.addPath(path); ctx.setStrokeColor(rgb(0xD2D2D7)); ctx.setLineWidth(1); ctx.strokePath() }
            let ink = light ? onLight : onDark
            lockup(ctx, m, centre: CGPoint(x: tile.midX, y: tile.minY + cardH * 0.4), cap: 30, ink: ink, line: true, dark: !light)
            lockup(ctx, m, centre: CGPoint(x: tile.midX, y: tile.minY + cardH * 0.82), cap: 12, ink: ink, line: false, dark: !light)
        }
    }
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/design/wordmark/round4"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
var media = CGRect(x: 0, y: 0, width: pageW, height: pageH)
let pdf = CGContext(URL(fileURLWithPath: "\(outDir)/frames.pdf") as CFURL, mediaBox: &media, nil)!
pdf.beginPDFPage(nil)
pdf.translateBy(x: 0, y: pageH); pdf.scaleBy(x: 1, y: -1)
drawSheet(pdf)
pdf.endPDFPage(); pdf.closePDF()
let scale = 1.5
let bm = CGContext(data: nil, width: Int(pageW * scale), height: Int(pageH * scale), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
bm.translateBy(x: 0, y: pageH * scale); bm.scaleBy(x: scale, y: -scale)
drawSheet(bm)
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(outDir)/frames.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, bm.makeImage()!, nil); CGImageDestinationFinalize(dest)
print("\(outDir)/frames.pdf\n\(outDir)/frames.png")
