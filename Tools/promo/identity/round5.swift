// The wordmark, round 5 (docs/design/wordmark.md). Nick on round 4's frames, 2026-12-01: "The arc of the shooting
// star does not align with the r it supposedly shoots off ... it originates inside the stalk of the h and jumps upwards
// at an awkward angle that doesn't track the r's arm whatsoever", and "The star/trail look kind of plain/low-quality
// compared to the rest of the logo". Then: keep the r ("I actually liked the shape of the R"), fix the comet's path.
// So the r keeps A1's arm, landing on the h, and the comet flies that arm's own arc on through the h and out over "op"
// (letters.py hop_flight), his red line; the star and its trail are drawn three ways. Plain A first; at small sizes
// the comet is left off and the r stays A1's.
//
//   Tools/promo/identity/build.sh 5        -> docs/design/wordmark/round5/comet.pdf and .png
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


// MARK: The comet's way (letters.py hop_flight: A1's arm's own centreline, carried on through the h and out over "op")

let flightJSON = (try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json"))) as! [String: Any])["hop.flight"] as! [String: Any]
let flight: [CGPoint] = (flightJSON["pts"] as! [[Double]]).map { CGPoint(x: $0[0], y: $0[1]) }
/// The h's stem's left side: the way is hidden behind the word from here to the h's right side.
let hLeft = 1946.0
func index(atX x: Double) -> Int { flight.firstIndex { $0.x >= x } ?? flight.count - 1 }

enum Style { case flat, lit, dust }
/// A row: plain A, or the comet held with its star over `starX` (font units), drawn in `style`.
struct Mark { var style: Style?; var starX: Double = 2760; var title: String; var note: String }
let marks: [Mark] = [
    Mark(style: nil, title: "A. Plain", note: "The logo today, for comparison."),
    Mark(style: .flat, title: "B. Flat", note: "Crisp gold vector: one tapering shape with a smooth fade, the star a solid disc. Over the o, where your red line takes it. The one-colour version, and what the light tiles use."),
    Mark(style: .lit, starX: 2480, title: "C. Lit, early", note: "Just clear of the h, over the o\u{2019}s near side."),
    Mark(style: .lit, title: "C. Lit", note: "A white-hot core running up the trail into the star, and a soft light round the star, as the Star Map draws its stars. On the night only; on light it is B."),
    Mark(style: .dust, title: "D. Stardust", note: "The trail in grain, the way the icon draws its hop, ending in the icon's warm glow. On the night only; on light it is B."),
]

/// A ribbon along pts, `width(u)` units across at share u of its length (0 at the tail).
func ribbon(_ pts: [CGPoint], width: (Double) -> Double) -> CGPath {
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
/// Fills `path` with an axial gradient from the trail's tail to its head.
func fillAlong(_ ctx: CGContext, _ path: CGPath, from a: CGPoint, to b: CGPoint, _ colors: [CGColor], _ locs: [CGFloat]) {
    ctx.saveGState(); ctx.addPath(path); ctx.clip()
    ctx.drawLinearGradient(CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: locs)!, start: a, end: b,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}
/// A seeded generator, so the stardust falls the same way every time.
struct Seeded { var s: UInt64; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) } }

let starGold = 0xF7B83D as UInt32, starGlow = 0xFFDB8E as UInt32, goldText = 0x8D5E04 as UInt32
let headR = 60.0   // the star's radius in font units: about a sixth of the cap height across, a little under the stem

/// The comet in font units (y up), `k` points per unit, drawn before the word so the h hides the way through it.
func drawComet(_ ctx: CGContext, _ m: Mark, k: Double, dark: Bool, gold: CGColor) {
    guard let style = m.style else { return }
    let i0 = index(atX: hLeft), i1 = index(atX: m.starX)
    let pts = Array(flight[i0...i1]), tail = pts.first!, head = pts.last!
    let R = headR
    func taper(_ u: Double, w0: Double = 6, to w1: Double = 2 * R) -> Double { w0 + (w1 - w0) * pow(u, 1.6) }
    let disc = CGRect(x: head.x - R, y: head.y - R, width: 2 * R, height: 2 * R)
    if !dark || style == .flat {
        // B: one shape, the trail fading in from a quarter at the h to full at the star, the disc solid.
        let c = dark ? rgb(starGold) : gold
        fillAlong(ctx, ribbon(pts) { taper($0) }, from: tail, to: head, [c.copy(alpha: 0.22)!, c], [0, 1])
        ctx.setFillColor(c); ctx.fillEllipse(in: disc)
        return
    }
    switch style {
    case .lit:
        let halo = CGGradient(colorsSpace: sRGB, colors: [rgb(starGold, 0.32), rgb(starGold, 0.14), rgb(starGold, 0.045), rgb(starGold, 0)] as CFArray,
                              locations: [0, 0.3, 0.62, 1])!
        ctx.drawRadialGradient(halo, startCenter: head, startRadius: 0, endCenter: head, endRadius: R * 3.4, options: [])
        fillAlong(ctx, ribbon(pts) { taper($0, w0: 4, to: 1.8 * R) }, from: tail, to: head, [rgb(starGold, 0.05), rgb(starGold, 0.55), rgb(starGold, 0.95)], [0, 0.6, 1])
        fillAlong(ctx, ribbon(pts) { taper($0, w0: 2, to: 0.75 * R) }, from: tail, to: head, [rgb(0xFFF3DA, 0), rgb(0xFFF3DA, 0.5), rgb(0xFFF8EA, 0.95)], [0.15, 0.7, 1])
        ctx.saveGState(); ctx.addEllipse(in: disc); ctx.clip()
        let core = CGGradient(colorsSpace: sRGB, colors: [rgb(0xFFFFFF), rgb(0xFFFFFF), rgb(starGlow), rgb(starGold)] as CFArray, locations: [0, 0.32, 0.72, 1])!
        ctx.drawRadialGradient(core, startCenter: head, startRadius: 0, endCenter: head, endRadius: R, options: [.drawsAfterEndLocation])
        ctx.restoreGState()
    case .dust:
        // The icon's hop: a pale gold band of grain, densest at its spine, the grain a point or so across whatever
        // the size; a faint body under it; the head in the icon's warm glow.
        fillAlong(ctx, ribbon(pts) { taper($0, w0: 4, to: 1.7 * R) }, from: tail, to: head, [rgb(0xFFD98A, 0), rgb(0xFFD98A, 0.3)], [0, 1])
        var s = [0.0]
        for i in 1..<pts.count { s.append(s[i - 1] + hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)) }
        let area = s.last! * R * 0.9 * k * k * 2   // the band's area in square points
        var g = Seeded(s: 7)
        let n = Int(min(16000, area * 2.4))
        for _ in 0..<n {
            let u = pow(g.next(), 0.6)
            let at = u * s.last!
            let j = min(pts.count - 2, s.firstIndex { $0 >= at } ?? pts.count - 2)
            let a = pts[max(j - 1, 0)], b = pts[j + 1], p = pts[j]
            let d = max(hypot(b.x - a.x, b.y - a.y), 1e-6), nx = -(b.y - a.y) / d, ny = (b.x - a.x) / d
            // A Gaussian across the band (Box-Muller), its spread the band's half width.
            let gs = sqrt(-2 * log(max(g.next(), 1e-9))) * cos(2 * .pi * g.next())
            let half = taper(u, w0: 4, to: 1.7 * R) / 2
            let off = max(-1.6, min(1.6, gs * 0.55)) * half
            let rp = (0.25 + 0.4 * g.next()) / k
            let warm = g.next()
            let col = warm < 0.55 ? 0xFFE6B0 as UInt32 : (warm < 0.9 ? 0xFFD27A : 0xFFFFFF)
            ctx.setFillColor(rgb(col, (0.25 + 0.75 * u) * (0.45 + 0.55 * g.next())))
            ctx.fillEllipse(in: CGRect(x: p.x + nx * off - rp, y: p.y + ny * off - rp, width: rp * 2, height: rp * 2))
        }
        let glow = CGGradient(colorsSpace: sRGB, colors: [rgb(0xFFB347, 0.5), rgb(0xFFB347, 0.2), rgb(0xFFB347, 0.06), rgb(0xFFB347, 0)] as CFArray,
                              locations: [0, 0.28, 0.6, 1])!
        ctx.drawRadialGradient(glow, startCenter: head, startRadius: 0, endCenter: head, endRadius: R * 3.0, options: [])
        ctx.saveGState(); ctx.addEllipse(in: disc.insetBy(dx: R * 0.12, dy: R * 0.12)); ctx.clip()
        let core = CGGradient(colorsSpace: sRGB, colors: [rgb(0xFFFFFF), rgb(0xFFF1CC), rgb(0xFFD98A)] as CFArray, locations: [0, 0.4, 1])!
        ctx.drawRadialGradient(core, startCenter: head, startRadius: 0, endCenter: head, endRadius: R * 0.88, options: [.drawsAfterEndLocation])
        ctx.restoreGState()
    case .flat: break
    }
}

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

/// A's lockup, centred on `c`, `cap` the name's cap height in points: plain A, or A1's word with the comet. Under
/// 20 points of cap height the comet is left off and the word keeps A1's r.
@discardableResult
func lockup(_ ctx: CGContext?, _ m: Mark, centre c: CGPoint, cap: Double, ink: Ink, line: Bool, dark: Bool) -> CGRect {
    let k = cap / capH
    let word = words[m.style == nil ? "plain" : "hop"]!
    let lineK = k * 0.36, lineW = tagline.width * lineK
    let ih = cap * 2.7, gap = ih * 0.24
    let textW = max(word.width * k, line ? lineW : 0), total = ih + gap + textW
    let x0 = c.x - total / 2
    if let ctx, let i = pick(icons, ih) { drawImage(ctx, i, in: CGRect(x: x0, y: c.y - ih / 2, width: ih, height: ih)) }
    let block = line ? cap + cap * 0.62 + capH * lineK : cap
    let base = c.y - block / 2 + cap
    let at = CGPoint(x: x0 + ih + gap - 10 * k, y: base)
    if let ctx {
        if m.style != nil && cap >= 20 {
            ctx.saveGState()
            ctx.translateBy(x: at.x, y: at.y); ctx.scaleBy(x: k, y: -k)
            drawComet(ctx, m, k: k, dark: dark, gold: ink.gold)
            ctx.restoreGState()
        }
        fillUnits(ctx, word.path, at: at, k: k, ink.word)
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
    label(ctx, "Starhop: the wordmark, round 5, the comet\u{2019}s way", left, 64, size: 30, weight: 0.3, color: rgb(0x1C1C1E))
    label(ctx, "The r keeps A1\u{2019}s arm, landing on the h, as in the frames you marked. The comet now flies that arm\u{2019}s own arc on through the top of the h and out over \u{201C}op\u{201D}, your red line, so its trail leaves the h where the arm goes in. The star and its trail, three ways. Plain A first. Each row: the end card up close, then the lockup at 30 and 12 points of cap height on the night and on light. At 12 points the comet is left off and the r stays A1\u{2019}s, never plain A\u{2019}s.",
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

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/design/wordmark/round5"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
var media = CGRect(x: 0, y: 0, width: pageW, height: pageH)
let pdf = CGContext(URL(fileURLWithPath: "\(outDir)/comet.pdf") as CFURL, mediaBox: &media, nil)!
pdf.beginPDFPage(nil)
pdf.translateBy(x: 0, y: pageH); pdf.scaleBy(x: 1, y: -1)
drawSheet(pdf)
pdf.endPDFPage(); pdf.closePDF()
let scale = 1.5
let bm = CGContext(data: nil, width: Int(pageW * scale), height: Int(pageH * scale), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
bm.translateBy(x: 0, y: pageH * scale); bm.scaleBy(x: scale, y: -scale)
drawSheet(bm)
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(outDir)/comet.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, bm.makeImage()!, nil); CGImageDestinationFinalize(dest)
print("\(outDir)/comet.pdf\n\(outDir)/comet.png")
