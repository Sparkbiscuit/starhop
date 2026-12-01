// The wordmark, round 3 (docs/design/wordmark.md): A5, the shooting star. Nick on round 2: he likes A1 but isn't sold,
// and asked for A1's r to turn into a shooting star's trail with the star itself as a full stop after the word, "our
// own stars, not some classic four-pointed BS", and careful not to look AI-made. The star is drawn as the Star Map
// draws a star (StarMapRenderer.drawStars: a white-hot middle in its colour, and a soft bloom) in the app's gold. Plain
// A and A1 sit beside it; the readings that failed are shown small; the sign-off flies the star in four stills.
//
//   Tools/promo/identity/build.sh 3        -> docs/design/wordmark/round3/wordmarks.pdf and .png
//
//   Tools/promo/identity/build.sh 2        -> docs/design/wordmark/round2/wordmarks.pdf and .png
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


// MARK: The versions

enum Version: Int, CaseIterable { case plain, hop, star
    var title: String {
        switch self {
        case .plain: "A. Plain, round 1"
        case .hop: "A1. The hop, round 2"
        case .star: "A5. The shooting star"
        }
    }
    var note: String {
        switch self {
        case .plain: "The fallback. One hop beside the name, the line under it."
        case .hop: "The r's arm is the icon's gold arc, landing on the h. Nick likes it but isn't sold."
        case .star: "A1, and the star it launched lands as the full stop. The star is a Star Map star in the app's gold: a white-hot middle and a soft bloom on the night; on light, and at 12 points, just the gold full stop. The arm is the trail; the path over \u{201C}hop\u{201D} is left to the eye, and the motion flies it."
        }
    }
    var word: Word { words[self == .plain ? "plain" : "hop"]! }
    var period: Bool { self == .star }
}

/// The full stop: its centre and radius in the word's units, and the word's width with it.
let period: (cx: Double, cy: Double, r: Double, width: Double) = {
    let data = try! Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json"))
    let json = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    let p = json["period"] as! [String: Double]
    return (p["cx"]!, p["cy"]!, p["r"]!, p["width"]!)
}()
/// A1's arm's centreline in the word's units, r to h: the sign-off's star climbs it.
let armLine: [CGPoint] = {
    let data = try! Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json"))
    let json = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    return ((json["hop.line"] as! [String: Any])["pts"] as! [[Double]]).map { CGPoint(x: $0[0], y: $0[1]) }
}()

struct Ink { var word: CGColor; var line: CGColor; var gold: CGColor }
let onDark = Ink(word: rgb(0xFFFFFF), line: rgb(0xFFFFFF, 0.78), gold: rgb(0xF3B53F))
let onLight = Ink(word: rgb(0x0E1220), line: rgb(0x0E1220, 0.7), gold: rgb(0xB7771A))

let iconPath = "build/identity/icon-1024.png", bareIconPath = "build/identity/icon-nohop-1024.png"
let icons = [96, 192, 384].compactMap { n in loadImage(iconPath, maxPx: n).map { (n, $0) } }
let bareIcons = [192, 384].compactMap { n in loadImage(bareIconPath, maxPx: n).map { (n, $0) } }
/// The smallest render that still covers `points` at 2×, so the PDF stays light.
func pick(_ set: [(Int, CGImage)], _ points: Double) -> CGImage? { (set.first { Double($0.0) >= points * 2 } ?? set.last)?.1 }

/// Fills a font-unit path with its baseline-left at p (y-down page), `k` points per unit.
func fillUnits(_ ctx: CGContext?, _ path: CGPath, at p: CGPoint, k: Double, _ c: CGColor) {
    guard let ctx else { return }
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y); ctx.scaleBy(x: k, y: -k)
    ctx.addPath(path); ctx.setFillColor(c); ctx.fillPath(using: .winding)
    ctx.restoreGState()
}


// MARK: The star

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

// MARK: The sign-off's motion

/// Where the sign-off is. A still is the finished card.
struct Beat {
    var hop = 1.0       // the icon's gold drawn along its path
    var light = 1.0     // the icon's gold star lit
    var name = 1.0      // the name settled in
    var arm = 1.0       // A1's arm drawn r to h, the star at its head while it climbs
    var fly = 1.0       // the star's flight from the h to the full stop, 0 to 1 (1: landed)
    var rest = 1.0      // the line and the badge
    static let still = Beat()
}

/// The star's flight in the word's units: off the arm where it lands on the h, up over "op", down into the full stop.
func flightPoint(_ t: Double) -> CGPoint {
    let p0 = armLine.last!, p2 = CGPoint(x: period.cx, y: period.cy)
    let c = CGPoint(x: p0.x + (p2.x - p0.x) * 0.55, y: 1450)
    let m = 1 - t
    return CGPoint(x: m * m * p0.x + 2 * m * t * c.x + t * t * p2.x, y: m * m * p0.y + 2 * m * t * c.y + t * t * p2.y)
}


/// The icon's gold arc, in a 1024 icon (One hop: M 11 40 Q 16 22 44 14 on its 64 grid, as rendered).
func hopPoint(_ t: Double, _ r: CGRect) -> CGPoint {
    let p0 = CGPoint(x: 186, y: 632), c = CGPoint(x: 262, y: 356), p1 = CGPoint(x: 712, y: 236)
    let m = 1 - t
    let x = m * m * p0.x + 2 * m * t * c.x + t * t * p1.x, y = m * m * p0.y + 2 * m * t * c.y + t * t * p1.y
    return CGPoint(x: r.minX + x / 1024 * r.width, y: r.minY + y / 1024 * r.height)
}

/// One hop in r, its gold drawn `b.hop` of the way and its star `b.light` lit.
func drawIcon(_ ctx: CGContext?, in r: CGRect, _ b: Beat) {
    guard let ctx else { return }
    if b.hop >= 1 && b.light >= 1 { if let i = pick(icons, r.width) { drawImage(ctx, i, in: r) }; return }
    if let bare = pick(bareIcons, r.width) { drawImage(ctx, bare, in: r) }
    guard let full = pick(icons, r.width), b.hop > 0 else { return }
    // The gold so far: the full icon through a stroke along the arc, to the head.
    ctx.saveGState()
    let path = CGMutablePath()
    let n = 40
    for i in 0...n { let p = hopPoint(b.hop * Double(i) / Double(n), r); i == 0 ? path.move(to: p) : path.addLine(to: p) }
    ctx.addPath(path); ctx.setLineWidth(r.width * 0.1); ctx.setLineCap(.round); ctx.replacePathWithStrokedPath(); ctx.clip()
    drawImage(ctx, full, in: r)
    ctx.restoreGState()
    // The star where it lands, coming up.
    if b.light > 0 {
        ctx.saveGState()
        let end = hopPoint(1, r), rr = r.width * 0.16
        ctx.addEllipse(in: CGRect(x: end.x - rr, y: end.y - rr, width: rr * 2, height: rr * 2)); ctx.clip()
        drawImage(ctx, full, in: r, alpha: b.light)
        ctx.restoreGState()
    }
    // The head: a little of the star's light travelling with it.
    if b.hop < 1 {
        let h = hopPoint(b.hop, r), rr = r.width * 0.07
        let g = CGGradient(colorsSpace: sRGB, colors: [rgb(0xFFE6A8, 0.85), rgb(0xF3B53F, 0.0)] as CFArray, locations: [0, 1])!
        ctx.saveGState(); ctx.setBlendMode(.screen)
        ctx.drawRadialGradient(g, startCenter: h, startRadius: 0, endCenter: h, endRadius: rr, options: [])
        ctx.restoreGState()
    }
}

// MARK: The lockup

/// A's lockup, centred on `c`; `cap` is the name's cap height in points. Returns the box it took (a nil context only
/// measures).
@discardableResult
func lockup(_ ctx: CGContext?, _ v: Version, centre c: CGPoint, cap: Double, ink: Ink, line: Bool, dark: Bool, beat b: Beat = .still) -> CGRect {
    let k = cap / capH                                   // points per font unit for the name
    let word = v.word
    let nameW = (v.period ? period.width : word.width) * k
    let lineK = k * 0.36, lineW = tagline.width * lineK  // the line: 36% of the name's size
    let ih = cap * 2.7, gap = ih * 0.24
    let textW = max(nameW, line ? lineW : 0), total = ih + gap + textW
    let x0 = c.x - total / 2
    drawIcon(ctx, in: CGRect(x: x0, y: c.y - ih / 2, width: ih, height: ih), b)
    // The name and the line as one block, centred on the icon.
    let block = line ? cap + cap * 0.62 + capH * lineK : cap
    let base = c.y - block / 2 + cap
    let at = CGPoint(x: x0 + ih + gap - 10 * k, y: base)
    func page(_ p: CGPoint) -> CGPoint { CGPoint(x: at.x + p.x * k, y: at.y - p.y * k) }
    if let ctx, b.name > 0 {
        let e = 1 - pow(1 - b.name, 3)                     // ease out
        ctx.saveGState(); ctx.setAlpha(e)
        if v != .plain && b.arm < 1 {
            fillUnits(ctx, words["hop.base"]!.path, at: at, k: k, ink.word)
            let arm = words["hop.arm"]!.path, box = arm.boundingBoxOfPath
            let head = armLine[min(armLine.count - 1, Int(b.arm * Double(armLine.count - 1)))]
            ctx.saveGState()
            ctx.translateBy(x: at.x, y: at.y); ctx.scaleBy(x: k, y: -k)
            ctx.clip(to: CGRect(x: box.minX - 10, y: box.minY - 10, width: head.x - box.minX + 10, height: box.height + 20))
            ctx.addPath(arm); ctx.setFillColor(ink.word); ctx.fillPath()
            ctx.restoreGState()
        } else {
            fillUnits(ctx, word.path, at: at, k: k, ink.word)
        }
        ctx.restoreGState()
    }
    if let ctx, v.period {
        let r = period.r * k
        if b.arm < 1 {
            // Climbing the arm: the star at its head.
            let head = armLine[min(armLine.count - 1, Int(b.arm * Double(armLine.count - 1)))]
            drawStar(ctx, page(head), r: r, dark: dark)
        } else if b.fly < 1 {
            drawStar(ctx, page(flightPoint(b.fly)), r: r, dark: dark)
        } else {
            drawStar(ctx, page(CGPoint(x: period.cx, y: period.cy)), r: r, dark: dark)
        }
    }
    if line, let ctx, b.rest > 0 {
        ctx.saveGState(); ctx.setAlpha(b.rest)
        fillUnits(ctx, tagline.path, at: CGPoint(x: x0 + ih + gap - 10 * lineK, y: base + cap * 0.62 + capH * lineK), k: lineK, ink.line)
        ctx.restoreGState()
    }
    return CGRect(x: x0, y: c.y - ih / 2, width: total, height: ih)
}

/// A reading that failed, drawn as A1's lockup would be with its own word and the star full stop.
func tried(_ ctx: CGContext, _ name: String, centre c: CGPoint, cap: Double) {
    let k = cap / capH, ih = cap * 2.7, gap = ih * 0.24
    let total = ih + gap + period.width * k, x0 = c.x - total / 2
    drawIcon(ctx, in: CGRect(x: x0, y: c.y - ih / 2, width: ih, height: ih), .still)
    let at = CGPoint(x: x0 + ih + gap - 10 * k, y: c.y + cap / 2)
    fillUnits(ctx, words[name]!.path, at: at, k: k, onDark.word)
    drawStar(ctx, CGPoint(x: at.x + period.cx * k, y: at.y - period.cy * k), r: period.r * k, dark: true)
}

// MARK: The end card

let galaxy = loadImage("build/promo/previz/v2/bg/endcard-16x9.png", maxPx: 1440, jpeg: true)
let galaxySmall = loadImage("build/promo/previz/v2/bg/endcard-16x9.png", maxPx: 720, jpeg: true)
let badge = loadImage("build/promo/previz/badge-app-store-black.png")

/// The trailer's end card at 1920 × 1080, drawn into `r`: the galaxy, the lockup, Apple's badge at 9% of the frame's
/// height with a quarter of its height clear round it, and the line under it, as the storyboards set it.
/// `zoom` above 1 shows a closer view, centred on the group.
func endCard(_ ctx: CGContext, _ v: Version?, in r: CGRect, beat b: Beat = .still, zoom: Double = 1, tried name: String? = nil) {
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
    let size = lockup(nil, v ?? .star, centre: .zero, cap: cap, ink: onDark, line: true, dark: true)
    let group = size.height + air + bh * 1.55 + 22
    let lockTop = 1080 * 0.47 - group / 2
    let centre = CGPoint(x: 960, y: lockTop + size.height / 2)
    if let name { tried(ctx, name, centre: centre, cap: cap); ctx.restoreGState(); return }
    let box = lockup(ctx, v!, centre: centre, cap: cap, ink: onDark, line: true, dark: true, beat: b)
    if let badge, b.rest > 0 {
        let top = box.maxY + air
        drawImage(ctx, badge, in: CGRect(x: 960 - bw / 2, y: top, width: bw, height: bh), alpha: b.rest)
        let f = CTFontCreateUIFontForLanguage(.system, 29, nil)!
        let s = NSAttributedString(string: "Free to start, on iPhone, iPad and Mac",
                                   attributes: [.init(kCTFontAttributeName as String): f])
        let l = CTLineCreateWithAttributedString(s), lw = CTLineGetTypographicBounds(l, nil, nil, nil)
        drawLine(ctx, l, at: CGPoint(x: 960 - lw / 2, y: top + bh * 1.55), rgb(0xFFFFFF, 0.6 * b.rest))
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

let pageW = 1640.0, rowH = 520.0, headH = 262.0, left = 60.0
let cardW = 720.0, cardH = cardW * 1080 / 1920, gutter = 40.0, tileW = (pageW - left * 2 - cardW - gutter * 2) / 2
let frameW = (pageW - left * 2 - gutter) / 2, frameH = frameW * 1080 / 1920, frameZoom = 2.0
let triedH = 80 + frameH + 96
let motionH = 80 + (frameH + 96) * 2
let pageH = headH + rowH * Double(Version.allCases.count) + triedH + motionH + 90

/// The sign-off in four stills, with A5.
let motion: [(String, Beat, String)] = [
    ("1  ·  0.0 s", Beat(name: 1, arm: 0.02, fly: 0, rest: 0),
     "Cut to the end card. One hop is lit; the name is in, its r a bare stem, and a star kindles at the stem."),
    ("2  ·  0.1 to 0.4 s", Beat(name: 1, arm: 0.6, fly: 0, rest: 0),
     "The star climbs out of the r, and its trail is the r's arm, drawn in the face's own pen as it goes."),
    ("3  ·  0.4 to 0.8 s", Beat(name: 1, arm: 1, fly: 0.45, rest: 0),
     "The arm lands on the h; the star carries on alone, over \u{201C}hop\u{201D}, nothing drawn behind it."),
    ("4  ·  0.8 s, the beat", .still,
     "It lands as the full stop on the beat, and settles. The line, then the badge, 0.15 s apart. Hold 2 s or more."),
]

/// The readings that failed.
let failed: [(String, String, String)] = [
    ("over", "One trail, r to full stop",
     "The arm runs on over \u{201C}hop\u{201D} and down into the full stop. It's round 1's handle again: a stroke laid over the word, crossing the h. Fails the template test."),
    ("trail", "The arm as a fading trail",
     "The arm leaves the r and thins to nothing short of the h. It reads as a horn, not a trail, and the eye can't join it to a star at the far end. Fails."),
]

func drawSheet(_ ctx: CGContext) {
    ctx.setFillColor(rgb(0xFFFFFF)); ctx.fill(CGRect(x: 0, y: 0, width: pageW, height: pageH))
    label(ctx, "Starhop: the wordmark, round 3", left, 64, size: 30, weight: 0.3, color: rgb(0x1C1C1E))
    label(ctx, "A5, the shooting star: A1's r launches a star, and it lands as the full stop. Plain A and A1 beside it, the two readings that failed, and the sign-off flying it. Each on the trailer's end card with Apple's badge at its real scale, then small on dark and on light at 30 and 12 points.",
          left, 100, size: 14, color: rgb(0x6E6E73), width: pageW - left * 2)
    label(ctx, "From the research (research.md): the icon carries the brand.  One detail, from the brand's own idea.  Colour lives in the mark.  Motion is open ground.",
          left, 158, size: 14, weight: 0.23, color: rgb(0x1C1C1E), width: pageW - left * 2)
    label(ctx, "The full stop is only in the drawn mark. The App Store name, the app and every alt text stay \u{201C}Starhop\u{201D}, so VoiceOver and Siri say just the name.",
          left, 184, size: 14, color: rgb(0x6E6E73), width: pageW - left * 2)
    label(ctx, "The art director's verdict: on the night and in motion, A5 holds, and the star is ours. Small and on light it's just a gold full stop after a word, a common template move. Keep it as the trailer's sign-off, not the logo; the logo stays A1, or plain A.",
          left, 210, size: 14, weight: 0.23, color: rgb(0x8D5E04), width: pageW - left * 2)
    for v in Version.allCases {
        let y = headH + Double(v.rawValue) * rowH
        label(ctx, v.title, left, y + 18, size: 19, weight: 0.3, color: rgb(0x1C1C1E))
        label(ctx, v.note, left + 260, y + 18, size: 13, color: rgb(0x6E6E73), width: pageW - left * 2 - 260)
        let top = y + 66
        endCard(ctx, v, in: CGRect(x: left, y: top, width: cardW, height: cardH))
        // Small: the name at 30 points of cap height with its line, and at 12 without, on the night, then on white.
        for (j, light) in [false, true].enumerated() {
            let tile = CGRect(x: left + cardW + gutter + Double(j) * (tileW + gutter), y: top, width: tileW, height: cardH)
            let path = CGPath(roundedRect: tile, cornerWidth: 14, cornerHeight: 14, transform: nil)
            ctx.addPath(path); ctx.setFillColor(light ? rgb(0xF5F5F7) : rgb(0x060911)); ctx.fillPath()
            if light { ctx.addPath(path); ctx.setStrokeColor(rgb(0xD2D2D7)); ctx.setLineWidth(1); ctx.strokePath() }
            let ink = light ? onLight : onDark
            lockup(ctx, v, centre: CGPoint(x: tile.midX, y: tile.minY + cardH * 0.36), cap: 30, ink: ink, line: true, dark: !light)
            lockup(ctx, v, centre: CGPoint(x: tile.midX, y: tile.minY + cardH * 0.80), cap: 12, ink: ink, line: false, dark: !light)
        }
    }
    var y = headH + rowH * Double(Version.allCases.count)
    label(ctx, "Tried and dropped", left, y + 18, size: 19, weight: 0.3, color: rgb(0x1C1C1E))
    label(ctx, "The other two readings, each with the same star full stop, closer views of the end card.",
          left + 260, y + 18, size: 13, color: rgb(0x6E6E73), width: pageW - left * 2 - 260)
    for (i, (name, t, note)) in failed.enumerated() {
        let x = left + Double(i) * (frameW + gutter), top = y + 70
        endCard(ctx, nil, in: CGRect(x: x, y: top, width: frameW, height: frameH), zoom: frameZoom, tried: name)
        label(ctx, t, x, top + frameH + 26, size: 13, weight: 0.3, color: rgb(0x1C1C1E))
        label(ctx, note, x, top + frameH + 48, size: 12, color: rgb(0x6E6E73), width: frameW)
    }
    y += triedH
    label(ctx, "The sign-off, moving", left, y + 18, size: 19, weight: 0.3, color: rgb(0x1C1C1E))
    label(ctx, "A5 for the trailer and the social cuts, in closer views of the end card: the star climbs out of the r, drawing its arm, flies over \u{201C}hop\u{201D} and lands as the full stop on the beat. Motion is where the shooting star lives; the still mark only has to hold its two ends.",
          left + 260, y + 18, size: 13, color: rgb(0x6E6E73), width: pageW - left * 2 - 260)
    for (i, (t, b, note)) in motion.enumerated() {
        let x = left + Double(i % 2) * (frameW + gutter), top = y + 70 + Double(i / 2) * (frameH + 96)
        endCard(ctx, .star, in: CGRect(x: x, y: top, width: frameW, height: frameH), beat: b, zoom: frameZoom)
        label(ctx, t, x, top + frameH + 26, size: 13, weight: 0.3, color: rgb(0x1C1C1E))
        label(ctx, note, x, top + frameH + 48, size: 12, color: rgb(0x6E6E73), width: frameW)
    }
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/design/wordmark/round3"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
// The PDF, vector except the icon, the galaxy and the badge.
var media = CGRect(x: 0, y: 0, width: pageW, height: pageH)
let pdf = CGContext(URL(fileURLWithPath: "\(outDir)/wordmarks.pdf") as CFURL, mediaBox: &media, nil)!
pdf.beginPDFPage(nil)
pdf.translateBy(x: 0, y: pageH); pdf.scaleBy(x: 1, y: -1)
drawSheet(pdf)
pdf.endPDFPage(); pdf.closePDF()
// The same sheet as a PNG at 1.5×.
let scale = 1.5
let bm = CGContext(data: nil, width: Int(pageW * scale), height: Int(pageH * scale), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
bm.translateBy(x: 0, y: pageH * scale); bm.scaleBy(x: scale, y: -scale)
drawSheet(bm)
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(outDir)/wordmarks.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, bm.makeImage()!, nil); CGImageDestinationFinalize(dest)
print("\(outDir)/wordmarks.pdf\n\(outDir)/wordmarks.png")
