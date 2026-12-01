// The wordmark, round 4 (docs/design/wordmark.md): Midflight. Nick, 2026-12-01, on a frame of the social cut's
// sign-off, the star just off the r's arm over "hop": "what do you think about using my first screenshot (or something
// similar to it) as the logo/wordmark? Not the star as a period, but midflight coming off the R." This sheet sets the
// moment still: his frame as it flew; A6, the star a little earlier in its climb, at the head of the r's arm, between
// "Star" and "hop"; and A7, the reading that failed, the star clear of the arm over the h. Beside plain A, each on the
// end card and small on dark and on light.
//
//   Tools/promo/identity/build.sh 4        -> docs/design/wordmark/round4/wordmarks.pdf and .png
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

enum Version: Int, CaseIterable { case plain, frame, launch, over
    var title: String {
        switch self {
        case .plain: "A. Plain, the logo today"
        case .frame: "Your frame, as it flew"
        case .launch: "A6. Midflight"
        case .over: "A7. Off the arm"
        }
    }
    var note: String {
        switch self {
        case .plain: "One hop beside the name, the line under it. For comparison."
        case .frame: "The social cut's sign-off at 20.15 s, held: A1's arm drawn, the star at its tip, and the motion's short gold trail behind it. Held still, the trail turns the star into a comet, the shooting-star glyph every star app has."
        case .launch: "A beat earlier in the same flight: the r's arm is still being drawn, and the star is at its head, mid-air between \u{201C}Star\u{201D} and \u{201C}hop\u{201D}. The arm is the path it has flown, so nothing trails it, and the h is plain. A Star Map star in the app's gold; on light and at 12 points, the gold dot alone."
        case .over: "Dropped. Your frame without the trail: A1's whole arm, and the star just past it in the air. Held still, the star sits over the h's top and reads as an accent, Starḣop, not as a star leaving the r. Without the trail nothing ties it to the r."
        }
    }
    var word: Word { words[self == .plain ? "plain" : self == .launch ? "hop.base" : "hop"]! }
    var star: Bool { self != .plain }
    var trail: Bool { self == .frame }
}

/// A1's arm's centreline in the word's units, r to h.
let armLine: [CGPoint] = {
    let data = try! Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json"))
    let json = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    return ((json["hop.line"] as! [String: Any])["pts"] as! [[Double]]).map { CGPoint(x: $0[0], y: $0[1]) }
}()
/// The full stop's radius in the word's units: the face's own full stop, 187 across, so the star is the face's dot.
let starR = 94.0
/// Where the star is, midflight: just off the arm's tip, rising, as A5's flight leaves the arm (STAR_U of the way to
/// where the full stop was).
let starU = Double(ProcessInfo.processInfo.environment["STAR_U"] ?? "0.16")!
func flightPoint(_ t: Double) -> CGPoint {
    let p0 = armLine.last!, p2 = CGPoint(x: 3741, y: 94)
    let c = CGPoint(x: p0.x + (p2.x - p0.x) * 0.55, y: 1450)
    let m = 1 - t
    return CGPoint(x: m * m * p0.x + 2 * m * t * c.x + t * t * p2.x, y: m * m * p0.y + 2 * m * t * c.y + t * t * p2.y)
}
/// How far up the r's arm A6's star has climbed: the arm is drawn to it.
let armFrac = Double(ProcessInfo.processInfo.environment["ARM_FRAC"] ?? "0.65")!
let launchHead = armLine[min(armLine.count - 1, Int(armFrac * Double(armLine.count - 1)))]
/// Your frame's star is on the arm's tip; A6's at the head of the arm drawn so far; A7's clear of the h, in the air.
func starAt(_ v: Version) -> CGPoint { v == .launch ? launchHead : flightPoint(v == .frame ? 0.03 : starU) }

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

// MARK: The lockup

/// A's lockup, centred on `c`; `cap` is the name's cap height in points. Returns the box it took (a nil context only
/// measures).
@discardableResult
func lockup(_ ctx: CGContext?, _ v: Version, centre c: CGPoint, cap: Double, ink: Ink, line: Bool, dark: Bool) -> CGRect {
    let k = cap / capH
    let word = v.word
    let nameW = word.width * k
    let lineK = k * 0.36, lineW = tagline.width * lineK
    let ih = cap * 2.7, gap = ih * 0.24
    let textW = max(nameW, line ? lineW : 0), total = ih + gap + textW
    let x0 = c.x - total / 2
    if let ctx, let i = pick(icons, ih) { drawImage(ctx, i, in: CGRect(x: x0, y: c.y - ih / 2, width: ih, height: ih)) }
    let block = line ? cap + cap * 0.62 + capH * lineK : cap
    let base = c.y - block / 2 + cap
    let at = CGPoint(x: x0 + ih + gap - 10 * k, y: base)
    func page(_ p: CGPoint) -> CGPoint { CGPoint(x: at.x + p.x * k, y: at.y - p.y * k) }
    if let ctx {
        fillUnits(ctx, word.path, at: at, k: k, ink.word)
        if v == .launch {
            // The r's arm, drawn as far as the star has climbed.
            let arm = words["hop.arm"]!.path, box = arm.boundingBoxOfPath
            ctx.saveGState()
            ctx.translateBy(x: at.x, y: at.y); ctx.scaleBy(x: k, y: -k)
            ctx.clip(to: CGRect(x: box.minX - 10, y: box.minY - 10, width: launchHead.x - box.minX + 10, height: box.height + 20))
            ctx.addPath(arm); ctx.setFillColor(ink.word); ctx.fillPath()
            ctx.restoreGState()
        }
        if v.trail {
            // The motion's trail, as the film draws it: 0.14 s of the star's way, back along the arm, thinning.
            let n = armLine.count, tail = Array(armLine[Int(Double(n) * 0.62)...]) + [starAt(v)]
            for i in 1..<tail.count {
                let f = Double(i) / Double(tail.count)
                ctx.setStrokeColor(rgb(starGold, 0.55 * f)); ctx.setLineWidth(starR * k * 1.5 * f + 0.5); ctx.setLineCap(.round)
                ctx.move(to: page(tail[i - 1])); ctx.addLine(to: page(tail[i])); ctx.strokePath()
            }
        }
        if v.star { drawStar(ctx, page(starAt(v)), r: starR * k, dark: dark) }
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
func endCard(_ ctx: CGContext, _ v: Version, in r: CGRect, zoom: Double = 1) {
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

let pageW = 1640.0, rowH = 520.0, headH = 300.0, left = 60.0
let cardW = 720.0, cardH = cardW * 1080 / 1920, gutter = 40.0, tileW = (pageW - left * 2 - cardW - gutter * 2) / 2
let frameW = (pageW - left * 2 - gutter) / 2, frameH = frameW * 1080 / 1920
let closeH = 80 + frameH + 40
let pageH = headH + rowH * Double(Version.allCases.count) + closeH + 60

let verdict = "The art director's verdict: your frame, held still, doesn't survive: the trail makes it a comet, and without the trail (A7) the star sits over the h as an accent. A6 is the same flight a beat earlier, and it's the first star mark that holds as a still: a star leaving \u{201C}Star\u{201D}, mid-air before \u{201C}hop\u{201D}, our star, nothing symmetric. Use it on the night at end-card size and up; at 12 points and on light it shrinks to a dot on the r's arm, so plain A stays for those."

func drawSheet(_ ctx: CGContext) {
    ctx.setFillColor(rgb(0xFFFFFF)); ctx.fill(CGRect(x: 0, y: 0, width: pageW, height: pageH))
    label(ctx, "Starhop: the wordmark, round 4, Midflight", left, 64, size: 30, weight: 0.3, color: rgb(0x1C1C1E))
    label(ctx, "Nick, on a frame of the social cut's sign-off: \u{201C}Not the star as a period, but midflight coming off the R.\u{201D} The moment set still, three ways, beside plain A. Each on the trailer's end card with Apple's badge at its real scale, then small on dark and on light at 30 and 12 points.",
          left, 100, size: 14, color: rgb(0x6E6E73), width: pageW - left * 2)
    label(ctx, "The star stays a mark, never a character: the App Store name, the app and every alt text stay \u{201C}Starhop\u{201D}.",
          left, 158, size: 14, color: rgb(0x6E6E73), width: pageW - left * 2)
    label(ctx, verdict, left, 184, size: 14, weight: 0.23, color: rgb(0x8D5E04), width: pageW - left * 2)
    for v in Version.allCases {
        let y = headH + Double(v.rawValue) * rowH
        label(ctx, v.title, left, y + 18, size: 19, weight: 0.3, color: rgb(0x1C1C1E))
        label(ctx, v.note, left + 260, y + 18, size: 13, color: rgb(0x6E6E73), width: pageW - left * 2 - 260)
        let top = y + 66
        endCard(ctx, v, in: CGRect(x: left, y: top, width: cardW, height: cardH))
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
    let y = headH + rowH * Double(Version.allCases.count)
    label(ctx, "Closer: A6 beside A", left, y + 18, size: 19, weight: 0.3, color: rgb(0x1C1C1E))
    label(ctx, "The end card at twice the size, where the star's light and the arm's line can be judged.",
          left + 260, y + 18, size: 13, color: rgb(0x6E6E73), width: pageW - left * 2 - 260)
    for (i, v) in [Version.launch, .plain].enumerated() {
        endCard(ctx, v, in: CGRect(x: left + Double(i) * (frameW + gutter), y: y + 70, width: frameW, height: frameH), zoom: 2)
    }
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/design/wordmark/round4"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
var media = CGRect(x: 0, y: 0, width: pageW, height: pageH)
let pdf = CGContext(URL(fileURLWithPath: "\(outDir)/wordmarks.pdf") as CFURL, mediaBox: &media, nil)!
pdf.beginPDFPage(nil)
pdf.translateBy(x: 0, y: pageH); pdf.scaleBy(x: 1, y: -1)
drawSheet(pdf)
pdf.endPDFPage(); pdf.closePDF()
let scale = 1.5
let bm = CGContext(data: nil, width: Int(pageW * scale), height: Int(pageH * scale), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
bm.translateBy(x: 0, y: pageH * scale); bm.scaleBy(x: scale, y: -scale)
drawSheet(bm)
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(outDir)/wordmarks.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, bm.makeImage()!, nil); CGImageDestinationFinalize(dest)
print("\(outDir)/wordmarks.pdf\n\(outDir)/wordmarks.png")
