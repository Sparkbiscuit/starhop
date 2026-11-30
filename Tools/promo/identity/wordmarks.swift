// The identity exploration, round 1 (docs/design/wordmark.md): four ways to sign Starhop off, each on the trailer's
// end card over the galaxy at the App Store badge's scale, and small on dark and on light. Everything is drawn from
// Starhop's own face (Tools/promo/face/fonts/Starhop-Semibold.otf) and the One hop icon as Xcode renders it.
//
//   Tools/promo/identity/build.sh        -> docs/design/wordmark/round1/wordmarks.pdf and .png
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
func drawImage(_ ctx: CGContext?, _ img: CGImage, in r: CGRect) {
    guard let ctx else { return }
    ctx.saveGState()
    ctx.translateBy(x: r.minX, y: r.maxY); ctx.scaleBy(x: 1, y: -1)
    ctx.interpolationQuality = .high
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: r.width, height: r.height))
    ctx.restoreGState()
}

// MARK: The face

let faceDescriptor: CTFontDescriptor = {
    let url = URL(fileURLWithPath: "Tools/promo/face/fonts/Starhop-Semibold.otf")
    return (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as! [CTFontDescriptor])[0]
}()
let face1000 = CTFontCreateWithFontDescriptor(faceDescriptor, 1000, nil)   // font units
let capH = 700.0, xH = 520.0, ascH = 740.0

/// A word set in the face, in font units (y up, the baseline at 0, the first glyph's origin at 0).
struct Word {
    var path = CGMutablePath()
    var width = 0.0
    var boxes: [CGRect] = []      // each glyph's ink, placed
    var origins: [Double] = []
}
/// `tracking` is added between every pair; `kern` adds to a pair by its two letters ("rh").
func setWord(_ s: String, tracking: Double = 0, kern: [String: Double] = [:]) -> Word {
    var chars = Array(s.utf16), glyphs = [CGGlyph](repeating: 0, count: chars.count)
    CTFontGetGlyphsForCharacters(face1000, &chars, &glyphs, chars.count)
    var adv = [CGSize](repeating: .zero, count: glyphs.count)
    CTFontGetAdvancesForGlyphs(face1000, .horizontal, glyphs, &adv, glyphs.count)
    // The font's own kerning, from a CTLine, then the wordmark's.
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.init(kCTFontAttributeName as String): face1000]))
    var pos = [CGPoint](repeating: .zero, count: glyphs.count)
    if let run = (CTLineGetGlyphRuns(line) as! [CTRun]).first, CTRunGetGlyphCount(run) == glyphs.count {
        CTRunGetPositions(run, CFRange(location: 0, length: 0), &pos)
    } else {
        var x = 0.0; for i in glyphs.indices { pos[i] = CGPoint(x: x, y: 0); x += adv[i].width }
    }
    var w = Word(), shift = 0.0
    let letters = Array(s)
    for (i, g) in glyphs.enumerated() {
        if i > 0 { shift += tracking + (kern[String([letters[i - 1], letters[i]])] ?? 0) }
        let x = pos[i].x + shift
        if let p = CTFontCreatePathForGlyph(face1000, g, nil) {
            w.path.addPath(p, transform: CGAffineTransform(translationX: x, y: 0))
            w.boxes.append(p.boundingBoxOfPath.offsetBy(dx: x, dy: 0))
        } else { w.boxes.append(.zero) }
        w.origins.append(x)
        if i == glyphs.count - 1 { w.width = x + adv[i].width }
    }
    return w
}

/// Where a glyph's ink runs along a row (font units): the leftmost and rightmost filled x at height y.
func inkSpan(_ path: CGPath, box: CGRect, y: Double) -> (Double, Double)? {
    var lo: Double?, hi: Double?
    var x = box.minX
    while x <= box.maxX { if path.contains(CGPoint(x: x, y: y)) { lo = lo ?? x; hi = x }; x += 2 }
    guard let l = lo, let h = hi else { return nil }
    return (l, h)
}

// The wordmark's spacing: a touch tighter than the face's text setting (it's set big), and the r's arm lets the h in.
let markTracking = -10.0
let markKern: [String: Double] = ["rh": -24, "ta": -6]
let mark = setWord("Starhop", tracking: markTracking, kern: markKern)
let lower = setWord("starhop", tracking: markTracking, kern: markKern)
let tagline = setWord("Know what to play next", tracking: 6)

// MARK: The four directions

enum Direction: Int, CaseIterable { case iconBeside, iconAbove, word, lower
    var title: String {
        switch self {
        case .iconBeside: "A. Icon and name"
        case .iconAbove: "B. Icon over name"
        case .word: "C. The word"
        case .lower: "D. The word, lowercase"
        }
    }
    var note: String {
        switch self {
        case .iconBeside: "One hop beside the name, the line under it, as Apple signs off an app. The icon carries the colour; the type stays white and plain."
        case .iconAbove: "The icon centred over the name: the App Store's own order, icon first. Quietest on the end card; reads at any width."
        case .word: "Type only. Starhop in its own face, spaced by hand for this size: a little tighter, the h let in under the r's arm. Nothing added."
        case .lower: "Type only, all lowercase: less a name on a box, more a sign. The s and the t's slanted flag lead; the same hand spacing as C."
        }
    }
}

struct Ink { var word: CGColor; var line: CGColor; var gold: CGColor }
let onDark = Ink(word: rgb(0xFFFFFF), line: rgb(0xFFFFFF, 0.78), gold: rgb(0xF3B53F))
let onLight = Ink(word: rgb(0x0E1220), line: rgb(0x0E1220, 0.7), gold: rgb(0xB7771A))

let icons = [96, 192, 512].compactMap { n in loadImage("build/identity/icon-1024.png", maxPx: n).map { (n, $0) } }
/// The smallest render that still covers `points` at 2×, so the PDF stays light.
func iconFor(_ points: Double) -> CGImage? { (icons.first { Double($0.0) >= points * 2 } ?? icons.last)?.1 }

/// Fills a font-unit path with its baseline-left at p (y-down page), `k` points per unit.
func fillUnits(_ ctx: CGContext?, _ path: CGPath, at p: CGPoint, k: Double, _ c: CGColor) {
    guard let ctx else { return }
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y); ctx.scaleBy(x: k, y: -k)
    ctx.addPath(path); ctx.setFillColor(c); ctx.fillPath(using: .winding)
    ctx.restoreGState()
}

/// One lockup, centred on `c`; `cap` is the name's cap height in points. Returns the box it took (a nil context
/// only measures).
@discardableResult
func lockup(_ ctx: CGContext?, _ d: Direction, centre c: CGPoint, cap: Double, ink: Ink, line: Bool) -> CGRect {
    let k = cap / capH                                   // points per font unit for the name
    let nameW = mark.width * k
    let lineK = k * 0.36, lineW = tagline.width * lineK  // the line: 36% of the name's size
    switch d {
    case .iconBeside:
        let ih = cap * 2.7, gap = ih * 0.24
        let textW = max(nameW, line ? lineW : 0), total = ih + gap + textW
        let x0 = c.x - total / 2
        if let icon = iconFor(ih) { drawImage(ctx, icon, in: CGRect(x: x0, y: c.y - ih / 2, width: ih, height: ih)) }
        // The name and the line as one block, centred on the icon.
        let block = line ? cap + cap * 0.62 + capH * lineK : cap
        let base = c.y - block / 2 + cap
        fillUnits(ctx, mark.path, at: CGPoint(x: x0 + ih + gap - 10 * k, y: base), k: k, ink.word)
        if line { fillUnits(ctx, tagline.path, at: CGPoint(x: x0 + ih + gap - 10 * lineK, y: base + cap * 0.62 + capH * lineK), k: lineK, ink.line) }
        return CGRect(x: x0, y: c.y - ih / 2, width: total, height: ih)
    case .iconAbove:
        let ih = cap * 2.6, gap = cap * 0.75
        let block = ih + gap + cap + (line ? cap * 0.62 + capH * lineK : 0)
        let top = c.y - block / 2
        if let icon = iconFor(ih) { drawImage(ctx, icon, in: CGRect(x: c.x - ih / 2, y: top, width: ih, height: ih)) }
        let base = top + ih + gap + cap
        fillUnits(ctx, mark.path, at: CGPoint(x: c.x - nameW / 2, y: base), k: k, ink.word)
        if line { fillUnits(ctx, tagline.path, at: CGPoint(x: c.x - lineW / 2, y: base + cap * 0.62 + capH * lineK), k: lineK, ink.line) }
        return CGRect(x: c.x - max(ih, nameW) / 2, y: top, width: max(ih, nameW), height: block)
    case .word, .lower:
        let word = d == .lower ? lower : mark
        let k2 = k * 1.45, cap2 = cap * 1.45, w2 = word.width * k2   // alone, the word is the mark: set it bigger
        let lK = k2 * 0.3, lW = tagline.width * lK
        let rise = (ascH - capH) * k2
        let block = rise + cap2 + (line ? cap2 * 0.5 + capH * lK : 0)
        let base = c.y - block / 2 + rise + cap2
        fillUnits(ctx, word.path, at: CGPoint(x: c.x - w2 / 2, y: base), k: k2, ink.word)
        if line { fillUnits(ctx, tagline.path, at: CGPoint(x: c.x - lW / 2, y: base + cap2 * 0.5 + capH * lK), k: lK, ink.line) }
        return CGRect(x: c.x - w2 / 2, y: c.y - block / 2, width: w2, height: block)
    }
}

// MARK: The end card

let galaxy = loadImage("build/promo/previz/v2/bg/endcard-16x9.png", maxPx: 1440, jpeg: true)
let badge = loadImage("build/promo/previz/badge-app-store-black.png")

/// The trailer's end card at 1920 × 1080, drawn into `r`: the galaxy, the lockup, Apple's badge at 9% of the frame's
/// height with a quarter of its height clear round it, and the line under it, as the storyboards set it.
func endCard(_ ctx: CGContext, _ d: Direction, in r: CGRect) {
    ctx.saveGState()
    ctx.addRect(r); ctx.clip()
    ctx.translateBy(x: r.minX, y: r.minY); ctx.scaleBy(x: r.width / 1920, y: r.height / 1080)
    ctx.setFillColor(rgb(0x060911)); ctx.fill(CGRect(x: 0, y: 0, width: 1920, height: 1080))
    if let galaxy { drawImage(ctx, galaxy, in: CGRect(x: 0, y: 0, width: 1920, height: 1080)) }
    let cap: Double = [Direction.iconBeside: 64, .iconAbove: 66, .word: 84, .lower: 84][d]!
    // The lockup, the badge and the line under it as one group, centred a little above the middle.
    let bh = 97.0, bw = bh * 119.66407 / 40, air = bh * 0.8
    let size = lockup(nil, d, centre: .zero, cap: cap, ink: onDark, line: true)
    let group = size.height + air + bh * 1.55 + 22
    let lockTop = 1080 * 0.47 - group / 2
    let box = lockup(ctx, d, centre: CGPoint(x: 960, y: lockTop + size.height / 2), cap: cap, ink: onDark, line: true)
    if let badge {
        let top = box.maxY + air
        drawImage(ctx, badge, in: CGRect(x: 960 - bw / 2, y: top, width: bw, height: bh))
        let f = CTFontCreateUIFontForLanguage(.system, 29, nil)!
        let s = NSAttributedString(string: "Free to start, on iPhone, iPad and Mac",
                                   attributes: [.init(kCTFontAttributeName as String): f, .init(kCTForegroundColorAttributeName as String): rgb(0xFFFFFF, 0.6)])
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

let pageW = 1640.0, rowH = 520.0, headH = 150.0
let pageH = headH + rowH * 4 + 40
let cardW = 720.0, cardH = cardW * 1080 / 1920, tileW = 380.0, gutter = 40.0, left = 60.0

func drawSheet(_ ctx: CGContext) {
    ctx.setFillColor(rgb(0xFFFFFF)); ctx.fill(CGRect(x: 0, y: 0, width: pageW, height: pageH))
    label(ctx, "Starhop: the wordmark, round 1", left, 64, size: 30, weight: 0.3, color: rgb(0x1C1C1E))
    label(ctx, "Four ways to sign off, all from Starhop's own face and the One hop icon. Each on the trailer's end card over the galaxy, with Apple's badge at its real scale; then small, on dark and on light, at 2× and at 1×.",
          left, 100, size: 14, color: rgb(0x6E6E73), width: pageW - left * 2)
    for d in Direction.allCases {
        let y = headH + Double(d.rawValue) * rowH
        label(ctx, d.title, left, y + 18, size: 19, weight: 0.3, color: rgb(0x1C1C1E))
        label(ctx, d.note, left + 260, y + 18, size: 13, color: rgb(0x6E6E73), width: pageW - left * 2 - 260)
        let top = y + 52
        endCard(ctx, d, in: CGRect(x: left, y: top, width: cardW, height: cardH))
        // Small: the name at 28 and 14 points of cap height on the night, then on white.
        for (j, light) in [false, true].enumerated() {
            let tile = CGRect(x: left + cardW + gutter + Double(j) * (tileW + gutter), y: top, width: tileW, height: cardH)
            let path = CGPath(roundedRect: tile, cornerWidth: 14, cornerHeight: 14, transform: nil)
            ctx.addPath(path); ctx.setFillColor(light ? rgb(0xF5F5F7) : rgb(0x060911)); ctx.fillPath()
            if light { ctx.addPath(path); ctx.setStrokeColor(rgb(0xD2D2D7)); ctx.setLineWidth(1); ctx.strokePath() }
            let ink = light ? onLight : onDark
            let small: Double = d == .word || d == .lower ? 0.72 : 1
            lockup(ctx, d, centre: CGPoint(x: tile.midX, y: tile.minY + cardH * 0.36), cap: 30 * small, ink: ink, line: false)
            lockup(ctx, d, centre: CGPoint(x: tile.midX, y: tile.minY + cardH * 0.78), cap: 12 * small, ink: ink, line: false)
        }
    }
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/design/wordmark/round1"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
// The PDF, vector except the icon, the galaxy and the badge.
var media = CGRect(x: 0, y: 0, width: pageW, height: pageH)
let pdf = CGContext(URL(fileURLWithPath: "\(outDir)/wordmarks.pdf") as CFURL, mediaBox: &media, nil)!
pdf.beginPDFPage(nil)
pdf.translateBy(x: 0, y: pageH); pdf.scaleBy(x: 1, y: -1)
drawSheet(pdf)
pdf.endPDFPage(); pdf.closePDF()
// The same sheet as a PNG at 2×.
let scale = 2.0
let bm = CGContext(data: nil, width: Int(pageW * scale), height: Int(pageH * scale), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
bm.translateBy(x: 0, y: pageH * scale); bm.scaleBy(x: scale, y: -scale)
drawSheet(bm)
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(outDir)/wordmarks.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, bm.makeImage()!, nil); CGImageDestinationFinalize(dest)
print("\(outDir)/wordmarks.pdf\n\(outDir)/wordmarks.png")
