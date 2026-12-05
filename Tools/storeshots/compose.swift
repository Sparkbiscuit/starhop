// Composes the store screenshots (docs/marketing/store/visual-system.md, The frame): each raw frame from
// build/storeshots/raw/<device>/ on the night sky, with its caption in Starhop Semibold, the gold hop line that
// runs through the whole set, and the Pro tag on frames whose caption ends " (Pro)".
//
//   compose [--config config.json] [--raw dir] [--out dir] [--device iphone|ipad|mac|duo]... [--mode sets|assets|all]
//
// Writes <out>/<device>/<name>.png at the canvas's exact pixel size (sRGB, no alpha), plus a contact sheet per
// device (<out>/<device>/contact.png, frames in a row; contact-search.png, the first three at the 230px a
// search result shows). Everything is seeded: the same inputs give the same files.
//
// Build: Tools/storeshots/compile.sh build/storeshots/bin/compose (run.sh does), which adds the wordmark's
// Tools/promo/identity/comet.swift.

import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Config

struct Config: Decodable {
    var ink1: String
    var nightNavy: String
    var starGold: String
    var surface3: String
    var devices: [String: Device]
}

struct Device: Decodable {
    var raw: String
    var canvas: [Int]
    var screen: ScreenSpec
    var captionArea: Double
    var captionSize: Double
    var captionWidth: Double
    var stars: Double
    var dip: Double
    var line: [Double]
    var shots: [Shot]
}

struct ScreenSpec: Decodable {
    var width: Double
    var top: Double
    var radius: Double
}

struct Shot: Decodable {
    var name: String
    /// The composed file's name when it isn't the raw's: the set's order is its files' order (asc.py uploads in
    /// filename order), and the raws keep the names other tools read.
    var file: String?
    var caption: String
    var starX: Double?
    var dip: Double?
}

// MARK: - Colour

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func hex(_ text: String, alpha: CGFloat = 1) -> CGColor {
    var value: UInt64 = 0
    Scanner(string: String(text.drop(while: { $0 == "#" }))).scanHexInt64(&value)
    return CGColor(
        colorSpace: srgb,
        components: [CGFloat((value >> 16) & 0xFF) / 255, CGFloat((value >> 8) & 0xFF) / 255, CGFloat(value & 0xFF) / 255, alpha]
    )!
}

func white(_ alpha: CGFloat) -> CGColor { CGColor(colorSpace: srgb, components: [1, 1, 1, alpha])! }

/// OKLCH to sRGB, clamped: the app's key colours are defined in it.
func oklch(_ l: Double, _ c: Double, _ hueDegrees: Double, alpha: CGFloat = 1) -> CGColor {
    let h = hueDegrees * Double.pi / 180
    let a = c * cos(h), b = c * sin(h)
    let l_ = pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
    let m_ = pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
    let s_ = pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
    let r = 4.0767416621 * l_ - 3.3077115913 * m_ + 0.2309699292 * s_
    let g = -1.2684380046 * l_ + 2.6097574011 * m_ - 0.3413193965 * s_
    let bl = -0.0041960863 * l_ - 0.7034186147 * m_ + 1.7076147010 * s_
    func encode(_ v: Double) -> CGFloat {
        let x = min(max(v, 0), 1)
        return CGFloat(x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055)
    }
    return CGColor(colorSpace: srgb, components: [encode(r), encode(g), encode(bl), alpha])!
}

/// The app's `keyColor`: hue (175 - (n - 1) * 30) mod 360; minor oklch(74% 0.15 h), major oklch(85% 0.115 h).
func keyColor(number n: Int, minor: Bool, alpha: CGFloat) -> CGColor {
    var hue = Double(175 - (n - 1) * 30).truncatingRemainder(dividingBy: 360)
    if hue < 0 { hue += 360 }
    return minor ? oklch(0.74, 0.15, hue, alpha: alpha) : oklch(0.85, 0.115, hue, alpha: alpha)
}

// MARK: - Random

struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

func seed(for text: String) -> UInt64 {
    var h: UInt64 = 1469598103934665603
    for byte in text.utf8 { h = (h ^ UInt64(byte)) &* 1099511628211 }
    return h
}

// MARK: - Type

/// The captions' face: Starhop Semibold, the face drawn for Starhop (Tools/promo/face). Nick, 2026-12-01: the
/// titles on the promotional materials should use "our font that we created". Set at 0.952 of the size asked for,
/// which evens its x-height with New York Bold's, so a caption fills the space it did (store.swift's CaptionFace).
let captionFaceScale: CGFloat = 0.952
func captionFace(_ size: CGFloat) -> CTFont {
    let url = URL(fileURLWithPath: "Tools/promo/face/fonts/Starhop-Semibold.otf")
    guard let d = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first else {
        fatalError("Starhop Semibold isn't built: run Tools/promo/face/build.sh --full")
    }
    return CTFontCreateWithFontDescriptor(d, size * captionFaceScale, nil)
}

func systemFont(_ size: CGFloat, weight: NSFont.Weight) -> CTFont {
    unsafeBitCast(NSFont.systemFont(ofSize: size, weight: weight), to: CTFont.self)
}

func describe(_ font: CTFont) -> String {
    "\(CTFontCopyFullName(font)) (family \(CTFontCopyFamilyName(font)), \(CTFontCopyPostScriptName(font)))"
}

func makeLine(_ text: String, font: CTFont, color: CGColor, kern: CGFloat) -> CTLine {
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        NSAttributedString.Key(kCTKernAttributeName as String): kern,
    ]
    return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
}

func width(of line: CTLine) -> CGFloat {
    CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
}

/// The caption's lines: a manual break (`\n`) is kept; otherwise one line if it fits, else the split of the
/// words that makes the two lines most nearly equal. The size shrinks, a little at a time, until both fit.
func layoutCaption(_ text: String, size: CGFloat, maxWidth: CGFloat, color: CGColor) -> (font: CTFont, lines: [CTLine], strings: [String]) {
    var size = size
    for _ in 0..<40 {
        let font = captionFace(size)
        let kern: CGFloat = 0
        func line(_ s: String) -> CTLine { makeLine(s, font: font, color: color, kern: kern) }
        var options: [[String]]
        if text.contains("\n") {
            options = [text.components(separatedBy: "\n")]
        } else {
            options = [[text]]
            let words = text.split(separator: " ").map(String.init)
            if words.count > 1 {
                for i in 1..<words.count {
                    options.append([words[..<i].joined(separator: " "), words[i...].joined(separator: " ")])
                }
            }
        }
        let scored = options.map { option -> (option: [String], widest: CGFloat) in
            (option, option.map { width(of: line($0)) }.max() ?? 0)
        }
        // One line if it fits; else the most balanced two.
        if let single = scored.first(where: { $0.option.count == 1 && $0.widest <= maxWidth }) {
            return (font, [line(single.option[0])], single.option)
        }
        if let best = scored.filter({ $0.option.count >= 2 }).min(by: { $0.widest < $1.widest }), best.widest <= maxWidth {
            return (font, best.option.map(line), best.option)
        }
        size *= 0.97
    }
    fatalError("caption \"\(text)\" doesn't fit in two lines")
}

// MARK: - Drawing

func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// The hop's eight-point star (Tools/icon/hop-glyph.svg's shape: four long points and four a little shorter), with
/// every notch at 45% of the long radius, so all eight points read at listing size (visual-system.md, The hop line;
/// the 26px star with its notches at 40% read as a tick).
func starPath(center: CGPoint, across: CGFloat) -> CGPath {
    let outer = across / 2
    let path = CGMutablePath()
    for i in 0..<16 {
        let angle = -Double.pi / 2 + Double(i) * Double.pi / 8
        let radius: CGFloat = i % 2 == 1 ? outer * 0.45 : (i % 4 == 0 ? outer : outer * 0.8)
        let point = CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius)
        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    path.closeSubpath()
    return path
}

func bezier(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, _ t: CGFloat) -> CGPoint {
    let u = 1 - t
    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
    return CGPoint(x: a * p0.x + b * p1.x + c * p2.x + d * p3.x, y: a * p0.y + b * p1.y + c * p2.y + d * p3.y)
}

func loadImage(_ url: URL) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
}

func writePNG(_ image: CGImage, to url: URL) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("can't write \(url.path)")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("can't finish \(url.path)") }
}

/// A bitmap context with a top-left origin and no alpha (App Store Connect rejects transparency).
func makeContext(_ w: Int, _ h: Int) -> CGContext {
    let ctx = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: 1, y: -1)
    ctx.setShouldSmoothFonts(false)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    return ctx
}

func draw(_ image: CGImage, in rect: CGRect, on ctx: CGContext) {
    ctx.saveGState()
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
    ctx.restoreGState()
}

// MARK: - One frame

struct Palette {
    let ink1: CGColor, night: CGColor, gold: CGColor, surface3: CGColor
}

struct FrameParts {
    var proTag = false
}

func compose(device: Device, deviceName: String, index: Int, raw: CGImage, palette: Palette) -> CGImage {
    let shot = device.shots[index]
    let W = device.canvas[0], H = device.canvas[1]
    let w = CGFloat(W), h = CGFloat(H)
    let k = w / 1320
    let ctx = makeContext(W, H)

    // The sky.
    ctx.setFillColor(palette.night)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

    // The caption, and whether it carries the Pro tag.
    var text = shot.caption
    let isPro = text.hasSuffix(" (Pro)")
    if isPro { text = String(text.dropLast(" (Pro)".count)) }
    let layout = layoutCaption(text, size: CGFloat(device.captionSize) * w, maxWidth: CGFloat(device.captionWidth) * w, color: palette.ink1)
    let fontSize = CTFontGetSize(layout.font)
    let lineHeight = fontSize * 1.04   // the face's own leading (store.swift's CaptionFace)
    let blockHeight = lineHeight * CGFloat(layout.lines.count)
    let areaHeight = CGFloat(device.captionArea) * h
    let blockTop = (areaHeight - blockHeight) / 2

    // The Pro tag: "Pro" in the system face on a surface3 capsule with a hairline.
    let tagFont = systemFont(40 * k, weight: .semibold)
    let tagLine = makeLine("Pro", font: tagFont, color: palette.ink1, kern: 0)
    let tagTextWidth = width(of: tagLine)
    var ascent: CGFloat = 0, descent: CGFloat = 0
    _ = CTLineGetTypographicBounds(tagLine, &ascent, &descent, nil)
    let tagSize = CGSize(width: tagTextWidth + 60 * k, height: ascent + descent + 28 * k)
    let tagGap = 28 * k
    let shift: CGFloat = isPro ? tagSize.height : 0

    // The stars: seeded dots in key colours, fewer and fainter behind the caption.
    var rng = SplitMix64(state: seed(for: deviceName + "/sky"))
    let starCount = Int((device.stars * Double(W * H) / Double(1320 * 2868)).rounded())
    let captionBottom = areaHeight + shift
    for _ in 0..<starCount {
        let x = CGFloat.random(in: 0..<w, using: &rng), y = CGFloat.random(in: 0..<h, using: &rng)
        let size = (2 + 5 * pow(CGFloat.random(in: 0...1, using: &rng), 2.5)) * k
        var opacity = CGFloat.random(in: 0.18...0.55, using: &rng)
        let n = Int.random(in: 1...12, using: &rng)
        let minor = Bool.random(using: &rng)
        if y < captionBottom {
            if Bool.random(using: &rng) { continue }
            opacity *= 0.5
        }
        ctx.setFillColor(keyColor(number: n, minor: minor, alpha: opacity))
        ctx.fillEllipse(in: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size))
    }

    // The screen's rectangle.
    let sw = CGFloat(device.screen.width) * w
    let sh = sw * CGFloat(raw.height) / CGFloat(raw.width)
    let sx = (w - sw) / 2
    let sy = CGFloat(device.screen.top) * h + shift
    let screenRect = CGRect(x: sx, y: sy, width: sw, height: sh)

    // The hop line: from this frame's entry height at its left edge, up to the arch under the caption, and
    // down to its exit height at the right edge (two cubics with level tangents at the edges and the apex, so
    // the line leaves one frame and enters the next at the same height, level). Frame 1 starts at its star,
    // the last frame ends at its star.
    let count = device.shots.count
    let yIn = CGFloat(device.line[index]) * h, yOut = CGFloat(device.line[index + 1]) * h
    let starFraction = CGFloat(shot.starX ?? 0.5)
    // 'dip' is how far above the screen's top edge the arch peaks (a fraction of the canvas height), so the
    // arch is the same size on every frame, whether or not the Pro tag has moved the screen down.
    let apex = CGPoint(x: starFraction * w, y: sy - CGFloat(shot.dip ?? device.dip) * h)
    let reach = 0.28 * w, hold = 0.30 * w
    let left = [CGPoint(x: 0, y: yIn), CGPoint(x: hold, y: yIn), CGPoint(x: apex.x - reach, y: apex.y), apex]
    let right = [apex, CGPoint(x: apex.x + reach, y: apex.y), CGPoint(x: w - hold, y: yOut), CGPoint(x: w, y: yOut)]
    ctx.setStrokeColor(palette.gold)
    ctx.setLineWidth(6 * k)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let path = CGMutablePath()
    func add(_ curve: [CGPoint], moveFirst: Bool) {
        for step in 0...120 {
            let p = bezier(curve[0], curve[1], curve[2], curve[3], CGFloat(step) / 120)
            if step == 0 && moveFirst { path.move(to: p) } else { path.addLine(to: p) }
        }
    }
    if index == 0 {
        add(right, moveFirst: true)
    } else if index == count - 1 {
        add(left, moveFirst: true)
    } else {
        add(left, moveFirst: true)
        add(right, moveFirst: false)
    }
    ctx.addPath(path)
    ctx.strokePath()
    // A gap in the line round the star, as the icon's hop line has round its stars (Tools/icon/hop.svg): without it
    // the line runs through the star's side points and the star reads as a tick (gate of 2026-11-28).
    let star = starPath(center: apex, across: 44 * k)
    ctx.setStrokeColor(palette.night)
    ctx.setLineWidth(9 * k)
    ctx.setLineJoin(.round)
    ctx.addPath(star)
    ctx.strokePath()
    ctx.setFillColor(palette.gold)
    ctx.addPath(star)
    ctx.fillPath()

    // The caption, centred.
    ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    for (i, line) in layout.lines.enumerated() {
        var a: CGFloat = 0, d: CGFloat = 0
        let lineWidth = CGFloat(CTLineGetTypographicBounds(line, &a, &d, nil))
        let top = blockTop + CGFloat(i) * lineHeight
        let baseline = top + (lineHeight - (a + d)) / 2 + a
        ctx.textPosition = CGPoint(x: (w - lineWidth) / 2, y: baseline)
        CTLineDraw(line, ctx)
    }
    if isPro {
        let rect = CGRect(x: (w - tagSize.width) / 2, y: blockTop + blockHeight + tagGap, width: tagSize.width, height: tagSize.height)
        let capsule = roundedRect(rect, radius: rect.height / 2)
        ctx.addPath(capsule)
        ctx.setFillColor(palette.surface3)
        ctx.fillPath()
        ctx.addPath(roundedRect(rect.insetBy(dx: k, dy: k), radius: rect.height / 2 - k))
        ctx.setStrokeColor(white(0.12))
        ctx.setLineWidth(2 * k)
        ctx.strokePath()
        ctx.textPosition = CGPoint(x: rect.minX + (rect.width - tagTextWidth) / 2, y: rect.minY + 14 * k + ascent)
        CTLineDraw(tagLine, ctx)
    }

    // The screen: the real frame, its device's corner radius, a hairline, running off the bottom.
    let radius = CGFloat(device.screen.radius) * sw
    ctx.saveGState()
    ctx.addPath(roundedRect(screenRect, radius: radius))
    ctx.clip()
    draw(raw, in: screenRect, on: ctx)
    ctx.restoreGState()
    ctx.addPath(roundedRect(screenRect, radius: radius))
    ctx.setStrokeColor(white(0.12))
    ctx.setLineWidth(2 * k)
    ctx.strokePath()

    return ctx.makeImage()!
}

// MARK: - Contact sheets

func contactSheet(_ images: [CGImage], thumbWidth: CGFloat, gap: CGFloat = 14) -> CGImage {
    let thumbHeight = (thumbWidth * CGFloat(images[0].height) / CGFloat(images[0].width)).rounded()
    let W = Int(CGFloat(images.count) * thumbWidth + CGFloat(images.count + 1) * gap)
    let H = Int(thumbHeight + 2 * gap)
    let ctx = makeContext(W, H)
    ctx.setFillColor(hex("#1B2030"))
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    for (i, image) in images.enumerated() {
        draw(image, in: CGRect(x: gap + CGFloat(i) * (thumbWidth + gap), y: gap, width: thumbWidth, height: thumbHeight), on: ctx)
    }
    return ctx.makeImage()!
}

// MARK: - Assets: the product page art, the Open Graph card and the website's frames

/// The image scaled to exactly w x h on an opaque ground (no alpha).
func scaled(_ image: CGImage, to w: Int, _ h: Int, ground: CGColor) -> CGImage {
    let ctx = makeContext(w, h)
    ctx.setFillColor(ground)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    draw(image, in: CGRect(x: 0, y: 0, width: w, height: h), on: ctx)
    return ctx.makeImage()!
}

/// The Open Graph card: the sky banner at 1200 x 630 with a nightNavy band at 82% over the left third, the app
/// icon at 120px and "Starhop" in SF Pro Display Bold 64px, ink1, left-aligned on it. No other words.
// MARK: - Plain A, the logo (docs/design/wordmark.md)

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
    func num() -> CGFloat { defer { i += 1 }; return CGFloat(Double(tokens[i])!) }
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

/// The wordmark (docs/design/wordmark.md, round 5b, signed off 2026-12-01) in font units (y up, baseline 0), from
/// Tools/promo/identity/letters.py's outlines of Starhop's face (`Tools/promo/identity/build.sh assets` writes them).
/// Tools/promo/identity/comet.swift draws it; this file is compiled with it, as main.swift.
func starhopMark() -> CometMark? {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json")),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    return cometMark(words: json, outline: outlinePath)
}

/// A line in Starhop's face at 1000 units, as glyph outlines (y up), `tracking` units between letters.
func faceLine(_ text: String, tracking: CGFloat) -> (path: CGPath, width: CGFloat)? {
    let url = URL(fileURLWithPath: "Tools/promo/face/fonts/Starhop-Semibold.otf")
    guard let d = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first else { return nil }
    let font = CTFontCreateWithFontDescriptor(d, 1000, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
    let path = CGMutablePath()
    var width: CGFloat = 0
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let n = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: n), pos = [CGPoint](repeating: .zero, count: n), adv = [CGSize](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs); CTRunGetPositions(run, CFRange(location: 0, length: 0), &pos)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &adv, n)
        for i in 0..<n {
            let x = pos[i].x + CGFloat(i) * tracking
            if let g = CTFontCreatePathForGlyph(font, glyphs[i], nil) { path.addPath(g, transform: CGAffineTransform(translationX: x, y: 0)) }
            width = x + adv[i].width
        }
    }
    return (path, width)
}

/// Fills a font-unit path with its baseline-left at p on a top-left context, k pixels a unit.
func fillUnits(_ path: CGPath, at p: CGPoint, k: CGFloat, _ color: CGColor, on ctx: CGContext) {
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y); ctx.scaleBy(x: k, y: -k)
    ctx.addPath(path); ctx.setFillColor(color); ctx.fillPath(using: .winding)
    ctx.restoreGState()
}

/// The share card (site/og.png): the og sky, and the logo on its clear left side, straight on the sky with no band
/// behind it (Nick: no plates or bands behind words). The lockup as round 5b's sheet sets it (docs/design/wordmark.md):
/// One hop beside the wordmark, "Know what to play next" under it, the icon 2.7 times the cap height, a quarter of the
/// icon between them, the line at 36% of the name's size. Nil without the mark's outlines.
func openGraphCard(sky: CGImage, icon: CGImage, palette: Palette) -> CGImage? {
    guard let mark = starhopMark(), let line = faceLine("Know what to play next", tracking: 6) else { return nil }
    let W = 1200, H = 630
    let ctx = makeContext(W, H)
    ctx.setFillColor(palette.night)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    draw(sky, in: CGRect(x: 0, y: 0, width: W, height: H), on: ctx)
    // The chart starts at about x 470; the lockup ends by 420.
    let cap: CGFloat = 40, k = cap / 700, lineK = k * 0.36
    let ih = cap * 2.7, gap = ih * 0.24, left: CGFloat = 64, cy = CGFloat(H) / 2
    draw(icon, in: CGRect(x: left, y: cy - ih / 2, width: ih, height: ih), on: ctx)
    let block = cap + cap * 0.62 + 700 * lineK
    let base = cy - block / 2 + cap
    ctx.saveGState()
    ctx.translateBy(x: left + ih + gap - 10 * k, y: base); ctx.scaleBy(x: k, y: -k)
    // The card is seen at about half its pixels, so the stardust is sized as if at 2x.
    drawCometMark(ctx, mark, k: Double(k) / 2, ink: cometNight)
    ctx.restoreGState()
    fillUnits(line.path, at: CGPoint(x: left + ih + gap - 10 * lineK, y: base + cap * 0.62 + 700 * lineK), k: lineK,
              palette.ink1.copy(alpha: 0.78)!, on: ctx)
    return ctx.makeImage()!
}

func composeAssets(rawDir: String, outDir: String, palette: Palette) -> Bool {
    var ok = true
    func raw(_ path: String) -> CGImage? {
        let image = loadImage(URL(fileURLWithPath: "\(rawDir)/\(path)"))
        if image == nil { print("skip: no raw frame \(rawDir)/\(path)"); ok = false }
        return image
    }
    func write(_ image: CGImage, _ path: String) {
        writePNG(image, to: URL(fileURLWithPath: "\(outDir)/\(path)"))
        print("\(outDir)/\(path)")
    }
    // The product page's art: the banner as the app drew it, on an opaque ground, at its own size.
    let banners: [(raw: String, out: String, w: Int, h: Int)] = [
        ("header", "header/header-5244x2950.png", 5244, 2950),
        ("header-wide", "header/header-3840x1646.png", 3840, 1646),
        ("search", "search-results/search-results-1920x1280.png", 1920, 1280),
        ("header-keys", "header/header-keys-5244x2950.png", 5244, 2950),
        ("header-keys-wide", "header/header-keys-3840x1646.png", 3840, 1646),
        // 1.1.1's product page header: the Keys wheel with "Friday at Kiln" lit round it, no text.
        ("header-keys-set", "header/header-keys-set-3840x1646.png", 3840, 1646),
    ]
    for banner in banners {
        if let image = raw("banner/\(banner.raw).png") {
            write(scaled(image, to: banner.w, banner.h, ground: palette.night), banner.out)
        }
    }
    // The Open Graph card.
    if let sky = raw("banner/og.png"), let icon = loadImage(URL(fileURLWithPath: "site/icon-288.png")) {
        if let card = openGraphCard(sky: sky, icon: icon, palette: palette) { write(card, "og/og.png") }
        else { print("skip og: no wordmark outlines; run Tools/promo/identity/build.sh assets"); ok = false }
    }
    // The website's frames (site/index.html): the sky in plain Links, and the raw screens with no caption.
    if let image = raw("banner/site-sky-wide.png") { write(scaled(image, to: 2400, 1250, ground: palette.night), "site/sky-wide.png") }
    if let image = raw("banner/site-sky-narrow.png") { write(scaled(image, to: 1200, 1300, ground: palette.night), "site/sky-narrow.png") }
    if let image = raw("mac/site-links.png") { write(scaled(image, to: 2200, 1375, ground: palette.night), "site/screen-mac.png") }
    if let image = raw("phone/05-onesong.png") { write(scaled(image, to: 600, 1305, ground: palette.night), "site/screen-phone.png") }
    if let image = raw("phone/08-keys.png") { write(scaled(image, to: 600, 1305, ground: palette.night), "site/screen-keys.png") }
    if let image = raw("phone/site-booth.png") { write(scaled(image, to: 1300, 598, ground: palette.night), "site/booth.png") }
    return ok
}

// MARK: - Main

var configPath = "Tools/storeshots/config.json"
var rawDir = "build/storeshots/raw"
var outDir = "build/storeshots/out"
var only: [String] = []
var mode = "all"   // sets, assets or all
var arguments = Array(CommandLine.arguments.dropFirst())
while !arguments.isEmpty {
    let flag = arguments.removeFirst()
    guard let value = arguments.first else { fatalError("\(flag) needs a value") }
    arguments.removeFirst()
    switch flag {
    case "--config": configPath = value
    case "--raw": rawDir = value
    case "--out": outDir = value
    case "--device": only.append(value)
    case "--mode": mode = value
    default: fatalError("unknown option \(flag)")
    }
}

guard let configData = FileManager.default.contents(atPath: configPath),
      let config = try? JSONDecoder().decode(Config.self, from: configData)
else { fatalError("can't read \(configPath)") }
let palette = Palette(ink1: hex(config.ink1), night: hex(config.nightNavy), gold: hex(config.starGold), surface3: hex(config.surface3))

// The face must really be Starhop Semibold, not a fallback.
let check = captionFace(104)
print("caption face: \(describe(check))")
guard (CTFontCopyFamilyName(check) as String).hasPrefix("Starhop") else {
    fatalError("the caption face resolved to something other than Starhop Semibold")
}
print("tag face: \(describe(systemFont(40, weight: .semibold)))")

var failed = false
if mode == "assets" || mode == "all" {
    if !composeAssets(rawDir: rawDir, outDir: outDir, palette: palette) { failed = true }
}
for name in config.devices.keys.sorted() where (mode == "sets" || mode == "all") && (only.isEmpty || only.contains(name)) {
    let device = config.devices[name]!
    precondition(device.line.count == device.shots.count + 1, "\(name): 'line' needs one more height than there are shots")
    var made: [CGImage] = []
    for (index, shot) in device.shots.enumerated() {
        let rawURL = URL(fileURLWithPath: "\(rawDir)/\(device.raw)/\(shot.name).png")
        guard let raw = loadImage(rawURL) else {
            print("skip \(name)/\(shot.name): no raw frame at \(rawURL.path)")
            failed = true
            continue
        }
        let image = compose(device: device, deviceName: name, index: index, raw: raw, palette: palette)
        precondition(image.width == device.canvas[0] && image.height == device.canvas[1])
        let url = URL(fileURLWithPath: "\(outDir)/\(name)/\(shot.file ?? shot.name).png")
        writePNG(image, to: url)
        made.append(image)
        print(url.path)
    }
    if made.count == device.shots.count {
        writePNG(contactSheet(made, thumbWidth: 260), to: URL(fileURLWithPath: "\(outDir)/\(name)/contact.png"))
        writePNG(contactSheet(Array(made.prefix(3)), thumbWidth: 230), to: URL(fileURLWithPath: "\(outDir)/\(name)/contact-search.png"))
        // The frames butted edge to edge, to follow the hop line across the joins.
        writePNG(contactSheet(made, thumbWidth: 260, gap: 0), to: URL(fileURLWithPath: "\(outDir)/\(name)/contact-joined.png"))
        print("\(outDir)/\(name)/contact.png")
    } else {
        print("\(name): \(made.count) of \(device.shots.count) frames; no contact sheet")
    }
}
exit(failed ? 1 : 0)
