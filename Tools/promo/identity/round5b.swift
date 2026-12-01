// The wordmark, round 5b (docs/design/wordmark.md): one stroke. Nick on round 5, 2026-12-01: "narrow [the r's arm] as
// it approaches the star's trail, such that it looks like the star's trail is not separate from the R, but actually
// both coming from and a part of the R's arm. Then ... a gradient from the R's white or black to the star's yellow as
// we approach it, such that the R itself is untouched, but there's not a perceptible transition point between the R
// and the star", and "Stardust is the way to go for sure stylistically btw, on both light and dark". The mark itself
// is drawn by comet.swift, which the film shares. Plain A first; under 10 points of cap height the comet is left off, and between 10 and 20 it's optically sized.
//
//   Tools/promo/identity/build.sh 5b       -> docs/design/wordmark/round5/mark.pdf and .png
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


// MARK: The mark (comet.swift)

let wordsJSON = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json"))) as! [String: Any]
let mark: CometMark = {
    func pt(_ a: Any?) -> CGPoint { let v = a as! [Double]; return CGPoint(x: v[0], y: v[1]) }
    let fade = wordsJSON["comet.fade"] as! [String: Any]
    return CometMark(base: words["hop.base"]!.path, arm: words["comet.arm"]!.path,
                     flight: ((wordsJSON["hop.flight"] as! [String: Any])["pts"] as! [[Double]]).map { CGPoint(x: $0[0], y: $0[1]) },
                     fadeFrom: pt(fade["from"]), fadeTo: pt(fade["to"]), neck: fade["w"] as! Double)
}()

/// A row: plain A, or the mark with its star over `starX` (font units).
struct Mark { var comet: Bool; var starX: Double = 2760; var title: String; var note: String }
let marks: [Mark] = [
    Mark(comet: false, title: "A. Plain", note: "The logo today, for comparison."),
    Mark(comet: true, title: "B. One stroke", note: "The star over the o, where your red line takes it."),
    Mark(comet: true, starX: 2480, title: "B. One stroke, early", note: "The same a moment earlier, the star just clear of the h: a shorter trail, more of it solid."),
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

// MARK: The lockup

/// A's lockup, centred on `c`, `cap` the name's cap height in points: plain A, or the mark. Under 10 points of cap
/// height the comet is left off and the word keeps the mark's r.
@discardableResult
func lockup(_ ctx: CGContext?, _ m: Mark, centre c: CGPoint, cap: Double, ink: Ink, line: Bool, dark: Bool) -> CGRect {
    let k = cap / capH
    let word = words[m.comet ? "comet" : "plain"]!
    let lineK = k * 0.36, lineW = tagline.width * lineK
    let ih = cap * 2.7, gap = ih * 0.24
    let textW = max(word.width * k, line ? lineW : 0), total = ih + gap + textW
    let x0 = c.x - total / 2
    if let ctx, let i = pick(icons, ih) { drawImage(ctx, i, in: CGRect(x: x0, y: c.y - ih / 2, width: ih, height: ih)) }
    let block = line ? cap + cap * 0.62 + capH * lineK : cap
    let base = c.y - block / 2 + cap
    let at = CGPoint(x: x0 + ih + gap - 10 * k, y: base)
    if let ctx {
        if m.comet {
            ctx.saveGState()
            ctx.translateBy(x: at.x, y: at.y); ctx.scaleBy(x: k, y: -k)
            drawCometMark(ctx, mark, k: k, ink: dark ? cometNight : cometDay, starX: m.starX, comet: cap >= 10)
            ctx.restoreGState()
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

let pageW = 1640.0, rowH = 300.0, headH = 450.0, left = 60.0, gutter = 30.0
let cardW = 640.0, cardH = 250.0, tileW = (pageW - left * 2 - cardW - gutter * 2) / 2
let closeTop = 150.0, closeH = 260.0, closeW = (pageW - left * 2 - gutter) / 2
let pageH = headH + rowH * Double(marks.count) + 40

func drawSheet(_ ctx: CGContext) {
    ctx.setFillColor(rgb(0xFFFFFF)); ctx.fill(CGRect(x: 0, y: 0, width: pageW, height: pageH))
    label(ctx, "Starhop: the wordmark, round 5b, one stroke", left, 64, size: 30, weight: 0.3, color: rgb(0x1C1C1E))
    label(ctx, "The r\u{2019}s arm now thins as it reaches the h, and its ink turns to the star\u{2019}s gold on the way. It passes behind the h, and the trail leaves the h\u{2019}s far side at the width and colour it went in with, then loosens into stardust as it grows into the star, on the night and on light. The r\u{2019}s stem and the start of its arm are untouched. Up close first, then plain A and the mark at two points in flight: the end card, then the lockup at 30 and 12 points. At 12 points the star is drawn a little bigger, its middle solid, so it still reads.",
          left, 100, size: 14, color: rgb(0x6E6E73), width: pageW - left * 2)
    // Up close, on the night and on light, the word at 90 points of cap height.
    for j in 0..<2 {
        let light = j == 1
        let r = CGRect(x: left + Double(j) * (closeW + gutter), y: closeTop, width: closeW, height: closeH)
        let path = CGPath(roundedRect: r, cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.addPath(path); ctx.setFillColor(light ? rgb(0xF5F5F7) : rgb(0x060911)); ctx.fillPath()
        if light { ctx.addPath(path); ctx.setStrokeColor(rgb(0xD2D2D7)); ctx.setLineWidth(1); ctx.strokePath() }
        let cap = 90.0, k = cap / capH
        let at = CGPoint(x: r.midX - mark.base.boundingBoxOfPath.midX * k, y: r.minY + closeH * 0.5 + cap * 0.62)
        ctx.saveGState(); ctx.translateBy(x: at.x, y: at.y); ctx.scaleBy(x: k, y: -k)
        drawCometMark(ctx, mark, k: k, ink: light ? cometDay : cometNight)
        ctx.restoreGState()
    }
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

// MARK: The final files (--export dir): the signed-off mark, for the app, the site and the promo tools

/// The mark as PDF (vector) and PNG (@3x), on a clear ground. The comet's grain is sized for the size it's drawn at,
/// so the comet's files come at the caps they're used at; the word alone is plain outlines and scales freely.
func exportKit(_ dir: String) {
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let left = -10.0, right = 3615.0, bottom = -220.0
    var rows: [String] = []
    for (cap, comet) in [(12.0, true), (20.0, true), (32.0, true), (64.0, true), (20.0, false)] {
        for night in [true, false] {
            let k = cap / capH, top = comet ? 990.0 : 750.0
            let w = (right - left) * k, h = (top - bottom) * k
            let name = "starhop-wordmark\(comet ? "" : "-word")-\(night ? "night" : "day")\(comet ? "-\(Int(cap))pt" : "")"
            func draw(_ c: CGContext) {
                c.translateBy(x: -left * k, y: -bottom * k); c.scaleBy(x: k, y: k)
                drawCometMark(c, mark, k: k, ink: night ? cometNight : cometDay, comet: comet)
            }
            var box = CGRect(x: 0, y: 0, width: w, height: h)
            let pdf = CGContext(URL(fileURLWithPath: "\(dir)/\(name).pdf") as CFURL, mediaBox: &box, nil)!
            pdf.beginPDFPage(nil); draw(pdf); pdf.endPDFPage(); pdf.closePDF()
            let sc = 3.0
            let bm = CGContext(data: nil, width: Int((w * sc).rounded(.up)), height: Int((h * sc).rounded(.up)), bitsPerComponent: 8, bytesPerRow: 0,
                               space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            bm.scaleBy(x: sc, y: sc); draw(bm)
            let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(dir)/\(name)@3x.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(dest, bm.makeImage()!, nil); CGImageDestinationFinalize(dest)
            rows.append(String(format: "| `%@` | %.1f × %.1f pt | %.0f pt | %.1f pt |", name, w, h, cap, -bottom * k))
        }
    }
    print(rows.joined(separator: "\n"))
}
if let i = CommandLine.arguments.firstIndex(of: "--export"), i + 1 < CommandLine.arguments.count {
    exportKit(CommandLine.arguments[i + 1]); exit(0)
}

/// The site's header word (site/img/starhop@2x.png and @3x): the mark on the night at 12px of cap height, beside the
/// 32px icon. The box starts 10 units right of the origin (the face's side bearing, so the page's gap is the
/// lockup's) and is centred on the cap height's middle, as the header centres the caps on the icon, with room above
/// for the star's light.
func exportSite(_ dir: String) {
    let cap = 12.0, k = cap / capH, left = 10.0, right = 3590.0, top = 990.0, bottom = capH - top
    let w = (right - left) * k, h = (top - bottom) * k
    for sc in [2.0, 3.0] {
        let bm = CGContext(data: nil, width: Int((w * sc).rounded(.up)), height: Int((h * sc).rounded(.up)), bitsPerComponent: 8, bytesPerRow: 0,
                           space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        bm.scaleBy(x: sc, y: sc); bm.translateBy(x: -left * k, y: -bottom * k); bm.scaleBy(x: k, y: k)
        drawCometMark(bm, mark, k: k, ink: cometNight)
        let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(dir)/starhop@\(Int(sc))x.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, bm.makeImage()!, nil); CGImageDestinationFinalize(dest)
    }
    print(String(format: "site word %.1f x %.1f px", w, h))
}
if let i = CommandLine.arguments.firstIndex(of: "--site"), i + 1 < CommandLine.arguments.count {
    exportSite(CommandLine.arguments[i + 1]); exit(0)
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/design/wordmark/round5"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
var media = CGRect(x: 0, y: 0, width: pageW, height: pageH)
let pdf = CGContext(URL(fileURLWithPath: "\(outDir)/mark.pdf") as CFURL, mediaBox: &media, nil)!
pdf.beginPDFPage(nil)
pdf.translateBy(x: 0, y: pageH); pdf.scaleBy(x: 1, y: -1)
drawSheet(pdf)
pdf.endPDFPage(); pdf.closePDF()
let scale = 1.5
let bm = CGContext(data: nil, width: Int(pageW * scale), height: Int(pageH * scale), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
bm.translateBy(x: 0, y: pageH * scale); bm.scaleBy(x: scale, y: -scale)
drawSheet(bm)
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(outDir)/mark.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, bm.makeImage()!, nil); CGImageDestinationFinalize(dest)
print("\(outDir)/mark.pdf\n\(outDir)/mark.png")
