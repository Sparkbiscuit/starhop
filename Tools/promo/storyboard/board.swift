// Blank storyboard templates for Nick to draw on (2026-11-29): the trailer (the whole 52 s of music v3) and the App
// Preview (bars 7 to 20 and a short ring-out, under 30 s). One panel per bar, two in the chill intro. Each panel has
// an empty frame, the bar and its time, the music's section and hits, and three ruled lines. Nothing is pre-filled:
// the board is Nick's. Letter landscape, light, thin grey lines, so a pencil reads on an iPad.
//
// The AD's version (ad-trailer, ad-app-preview) fills the same pages for Nick to compare: a frame per panel from the
// demo store's raw shots (cropped, zoomed, marked: a coral ring and arrow for a tap, a dashed box for a push, motion
// lines for a pan) or a few-line sketch where no shot exists, the caption set in Starhop Semibold, and what happens.
//
//   Tools/promo/storyboard/build.sh     writes docs/marketing/store/storyboard/{trailer,app-preview,ad-trailer,ad-app-preview}.pdf
//                                       and a PNG per page
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// --- The music: v3, the syncopated take (docs/marketing/store/video.md); the 808 master's bars and timings ------------

let bpm = 126.0
let bar = 4 * 60 / bpm          // 1.905 s
let songEnd = 52.0
func t(_ b: Double) -> Double { (b - 1) * bar }   // where bar b starts

enum Section: String { case chill = "Chill", build = "Build", drop = "Drop", ringOut = "Ring-out" }
func section(_ b: Int) -> Section { b <= 8 ? .chill : b <= 12 ? .build : .drop }
/// The hits: the turns at bars 9, 13 and 17 (13 is the drop), and the song's other re-cut points.
func hit(_ b: Int) -> String? {
    switch b {
    case 9: "Turn"
    case 13: "THE DROP"
    case 17: "Turn"
    case 21, 25: "Re-cut point"
    default: nil
    }
}

struct Panel {
    var bars: ClosedRange<Int>
    var start: Double, end: Double     // song time
    var label: String? = nil           // replaces the section, for the ring-out
    var previewStart: Double? = nil    // the App Preview's own clock
    var spare = false
    var fill: Fill? = nil              // the AD's version: the frame and the three lines filled in
}

func barPanel(_ b: Int) -> Panel { Panel(bars: b...b, start: t(Double(b)), end: min(t(Double(b + 1)), songEnd)) }

// The trailer: the chill intro two bars to a panel, then a panel a bar, bar 27 to the end as the last.
var trailer: [Panel] = stride(from: 1, through: 7, by: 2).map { Panel(bars: $0...($0 + 1), start: t(Double($0)), end: t(Double($0 + 2))) }
trailer += (9...26).map(barPanel)
trailer.append(Panel(bars: 27...28, start: t(27), end: songEnd, label: "Ring-out to the end"))
trailer.append(Panel(bars: 0...0, start: 0, end: 0, spare: true))

// The App Preview: bars 7 to 20 (11.4 to 38.1 s, 26.7 s), then about 1.5 s of ring-out on bar 21's downbeat.
let previewIn = t(7)
var preview: [Panel] = (7...20).map { b in
    var p = barPanel(b); p.previewStart = p.start - previewIn; return p
}
preview.append(Panel(bars: 21...21, start: t(21), end: t(21) + 1.5, label: "Ring-out, fade by 28.2 s", previewStart: t(21) - previewIn))
preview.append(Panel(bars: 0...0, start: 0, end: 0, spare: true))

// --- Drawing ----------------------------------------------------------------------------------------------------

let W = 792.0, H = 612.0          // US Letter, landscape, in points
let margin = 28.0, gutter = 16.0, perPage = 4
let panelW = (W - margin * 2 - gutter * Double(perPage - 1)) / Double(perPage)

func rgb(_ hex: UInt32, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, alpha: a)
}
let ink = rgb(0x2B2B2B), ink2 = rgb(0x6E6E6E), ink3 = rgb(0x9A9A9A), rule = rgb(0xC4C4C4), frameLine = rgb(0x8E8E8E)
func fill(_ s: Section) -> CGColor {
    switch s {
    case .chill: rgb(0xE4ECF5)
    case .build: rgb(0xF7E9D2)
    case .drop: rgb(0xF5D9DB)
    case .ringOut: rgb(0xE9E9E9)
    }
}
let dropRed = rgb(0xB23A48)

func font(_ size: Double, _ weight: Double = 0) -> CTFont {
    let base = CTFontCreateUIFontForLanguage(.system, size, nil)!
    guard weight != 0 else { return base }
    let traits = [kCTFontWeightTrait: weight] as CFDictionary
    let desc = CTFontDescriptorCreateWithAttributes([kCTFontTraitsAttribute: traits, kCTFontFamilyNameAttribute: CTFontCopyFamilyName(base)] as CFDictionary)
    return CTFontCreateWithFontDescriptor(desc, size, nil)
}

/// Text with its top at y, in the page's top-down coordinates. Returns its width.
@discardableResult
func text(_ ctx: CGContext, _ s: String, _ x: Double, _ y: Double, _ f: CTFont, _ c: CGColor, align: Double = 0) -> Double {
    let attr = NSAttributedString(string: s, attributes: [kCTFontAttributeName as NSAttributedString.Key: f, kCTForegroundColorAttributeName as NSAttributedString.Key: c])
    let line = CTLineCreateWithAttributedString(attr)
    let w = CTLineGetTypographicBounds(line, nil, nil, nil)
    ctx.saveGState()
    ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    ctx.textPosition = CGPoint(x: x - w * align, y: y + CTFontGetAscent(f))
    CTLineDraw(line, ctx)
    ctx.restoreGState()
    return w
}

func stroke(_ ctx: CGContext, _ path: CGPath, _ c: CGColor, _ w: Double, dash: [CGFloat] = []) {
    ctx.saveGState(); ctx.addPath(path); ctx.setStrokeColor(c); ctx.setLineWidth(w); ctx.setLineDash(phase: 0, lengths: dash)
    ctx.strokePath(); ctx.restoreGState()
}
func fillRect(_ ctx: CGContext, _ r: CGRect, _ c: CGColor, radius: Double = 0) {
    ctx.saveGState(); ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)); ctx.setFillColor(c); ctx.fillPath(); ctx.restoreGState()
}

func secs(_ v: Double) -> String { String(format: "%.1f", v) }

/// The whole song as a strip of bars, the sections tinted, the hits ticked, and this page's bars outlined.
func timeline(_ ctx: CGContext, y: Double, showing: [Panel], cut: ClosedRange<Int>?, social: Bool = false) {
    let x0 = margin, w = W - margin * 2, h = 14.0
    let unit = w / (songEnd / bar)
    for b in 1...28 {
        let x = x0 + t(Double(b)) / bar * unit
        let bw = min(unit, (songEnd - t(Double(b))) / bar * unit)
        fillRect(ctx, CGRect(x: x, y: y, width: bw - 0.6, height: h), fill(section(b)))
        text(ctx, "\(b)", x + bw / 2, y + 2.5, font(6.5, 0.2), ink2, align: 0.5)
        if let h0 = hit(b) {
            let tri = CGMutablePath(); tri.move(to: CGPoint(x: x, y: y - 1)); tri.addLine(to: CGPoint(x: x - 3, y: y - 6)); tri.addLine(to: CGPoint(x: x + 3, y: y - 6)); tri.closeSubpath()
            ctx.saveGState(); ctx.addPath(tri); ctx.setFillColor(b == 13 ? dropRed : ink2); ctx.fillPath(); ctx.restoreGState()
            if b == 13 { text(ctx, h0, x + 5, y - 11, font(6.5, 0.4), dropRed) }
        }
    }
    // Section names under the strip.
    for (s, a, b) in [(Section.chill, 1, 8), (.build, 9, 12), (.drop, 13, 28)] {
        let xa = x0 + t(Double(a)) / bar * unit
        text(ctx, s.rawValue + (s == .drop ? ", then the ring-out" : ""), xa, y + h + 2, font(6.5), ink2)
        _ = b
    }
    text(ctx, "52.0 s", x0 + w, y + h + 2, font(6.5), ink2, align: 1)
    // The App Preview's cut.
    if let cut {
        let xa = x0 + t(Double(cut.lowerBound)) / bar * unit, xb = x0 + (t(21) + 1.5) / bar * unit
        // Above the hits' marks and the drop's word.
        let p = CGMutablePath(); p.move(to: CGPoint(x: xa, y: y - 16)); p.addLine(to: CGPoint(x: xa, y: y - 21)); p.addLine(to: CGPoint(x: xb, y: y - 21)); p.addLine(to: CGPoint(x: xb, y: y - 16))
        stroke(ctx, p, ink, 0.9)
        text(ctx, "App Preview: bars 7 to 20, then the ring-out", (xa + xb) / 2, y - 31, font(6.5, 0.4), ink, align: 0.5)
    }
    // The social cut (build/music/v3/sketches/starhop-v3-social.m4a): bar 12 to the end, so the drop comes 1.9 s in.
    if social {
        let xa = x0 + t(12) / bar * unit, xb = x0 + w
        let p = CGMutablePath(); p.move(to: CGPoint(x: xa, y: y - 16)); p.addLine(to: CGPoint(x: xa, y: y - 21)); p.addLine(to: CGPoint(x: xb, y: y - 21)); p.addLine(to: CGPoint(x: xb, y: y - 16))
        stroke(ctx, p, ink, 0.9)
        text(ctx, "Social cut, 9:16: bar 12 to the end, 31.4 s, the drop 1.9 s in", (xa + xb) / 2, y - 31, font(6.5, 0.4), ink, align: 0.5)
    }
    // This page's panels.
    let real = showing.filter { !$0.spare }
    if let first = real.first, let last = real.last {
        let xa = x0 + first.start / bar * unit, xb = x0 + last.end / bar * unit
        stroke(ctx, CGPath(rect: CGRect(x: xa, y: y - 0.5, width: xb - xa, height: h + 1), transform: nil), ink, 1.2)
    }
}

struct Board {
    var file: String
    var title: String
    var subtitle: String
    var panels: [Panel]
    var frameAspect: Double          // width over height
    var frameName: String
    var landscape: Bool               // a small 16:9 frame under the portrait one
    var phone: Bool                   // the frame is the phone's screen (its corners), not a video canvas
    var filled = false
    var cut: ClosedRange<Int>?
    var social = false                // the timeline shows the social cut
    var clock = "Song"                // the second time row's name, where panels run on their own clock
}

func drawPage(_ ctx: CGContext, _ board: Board, page: Int, number: Int, pages: Int) {
    fillRect(ctx, CGRect(x: 0, y: 0, width: W, height: H), rgb(0xFFFFFF))
    text(ctx, board.title, margin, 20, font(13, 0.4), ink)
    text(ctx, "Page \(number) of \(pages)", W - margin, 22, font(8.5), ink2, align: 1)
    text(ctx, board.subtitle, margin, 37, font(8), ink2)
    let panels = Array(board.panels[(page * perPage)..<min(board.panels.count, (page + 1) * perPage)])
    timeline(ctx, y: 86, showing: panels, cut: board.cut, social: board.social)

    let top = 122.0
    for (i, p) in panels.enumerated() {
        let x = margin + Double(i) * (panelW + gutter)
        var y = top
        if p.spare {
            text(ctx, "Spare", x, y, font(11, 0.4), ink3)
            y += board.cut != nil ? 44 : 34   // level with the others' frames
        } else {
            let bars = p.bars.count == 1 ? "Bar \(p.bars.lowerBound)" : "Bars \(p.bars.lowerBound) to \(p.bars.upperBound)"
            text(ctx, bars, x, y, font(11, 0.4), ink)
            if let ps = p.previewStart {
                text(ctx, "\(secs(ps)) to \(secs(ps + p.end - p.start)) s", x + panelW, y + 1.5, font(8.5, 0.3), ink, align: 1)
                text(ctx, "\(board.clock) \(secs(p.start)) to \(secs(p.end)) s", x, y + 31, font(7), ink2)
            } else {
                text(ctx, "\(secs(p.start)) to \(secs(p.end)) s", x + panelW, y + 1.5, font(8.5, 0.3), ink, align: 1)
            }
            // The section, and the hit on this panel's first bar.
            let s: Section = p.label != nil ? .ringOut : section(p.bars.lowerBound)
            let name = p.label ?? s.rawValue
            let nf = font(7.5, 0.3)
            let nw = CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: name, attributes: [kCTFontAttributeName as NSAttributedString.Key: nf])), nil, nil, nil)
            fillRect(ctx, CGRect(x: x, y: y + 16, width: nw + 10, height: 12), fill(s), radius: 3)
            text(ctx, name, x + 5, y + 17.5, nf, ink)
            if let h = hit(p.bars.lowerBound) {
                let isDrop = p.bars.lowerBound == 13
                text(ctx, (isDrop ? "\u{25BC} " : "\u{25B8} ") + h, x + nw + 16, y + 17.5, font(7.5, isDrop ? 0.5 : 0.3), isDrop ? dropRed : ink)
            }
            y += p.previewStart != nil ? 44 : 34
        }
        // The portrait frame, as wide as the panel allows.
        let landH = board.landscape ? panelW * 0.70 * 9 / 16 : 0
        let linesH = p.fill != nil || board.filled ? 112.0 : 3 * 22.0
        let maxH = H - 26 - y - linesH - 10 - (board.landscape ? landH + 16 : 0)
        let fh = min(maxH, panelW / board.frameAspect)
        let fw = fh * board.frameAspect
        let frame = CGRect(x: x + (panelW - fw) / 2, y: y, width: fw, height: fh)
        let r = board.phone ? fw * 0.09 : 4
        if let f = p.fill { drawFrame(ctx, frame, f, wide: false, radius: r) }
        stroke(ctx, CGPath(roundedRect: frame, cornerWidth: r, cornerHeight: r, transform: nil), p.spare ? ink3 : frameLine, 0.8,
               dash: p.spare ? [3, 3] : [])
        if p.fill != nil { formatLabel(ctx, board.frameName, right: frame.maxX - 5, bottom: frame.maxY - 4) } else {
            text(ctx, board.frameName, frame.maxX - 6, frame.maxY - 13, font(6.5), ink3, align: 1)
        }
        y += fh + 10
        if board.landscape {
            let lw = panelW * 0.70
            let lr = CGRect(x: x + (panelW - lw) / 2, y: y, width: lw, height: landH)
            if let f = p.fill { drawFrame(ctx, lr, f, wide: true, radius: 4) }
            stroke(ctx, CGPath(roundedRect: lr, cornerWidth: 4, cornerHeight: 4, transform: nil), p.spare ? ink3 : frameLine, 0.7, dash: p.spare ? [3, 3] : [])
            if p.fill != nil { formatLabel(ctx, "16:9", right: lr.maxX - 4, bottom: lr.maxY - 3) } else {
                text(ctx, "16:9", lr.maxX - 5, lr.maxY - 12, font(6.5), ink3, align: 1)
            }
            y += landH + 16
        }
        if let f = p.fill {
            filledLines(ctx, f, x: x, y: y)
            continue
        }
        if board.filled { continue }
        // Three ruled lines.
        for name in ["Caption", "On screen", "Notes"] {
            text(ctx, name, x, y + 6, font(7), ink2)
            let p = CGMutablePath(); p.move(to: CGPoint(x: x, y: y + 18)); p.addLine(to: CGPoint(x: x + panelW, y: y + 18))
            stroke(ctx, p, rule, 0.6)
            y += 22
        }
    }
    text(ctx, "Music v3, the syncopated take: G minor, 126 BPM, one bar 1.905 s. Hits: the turns at bars 9, 13 and 17; the drop at 13 (22.9 s); re-cut points at 21 and 25.",
         margin, H - 20, font(6.5), ink3)
}

/// One PDF (and a PNG a page) from one board, or several in a row: the first board names the file.
func render(_ boards: Board..., to dir: URL) {
    let file = boards[0].file
    let counts = boards.map { ($0.panels.count + perPage - 1) / perPage }, pages = counts.reduce(0, +)
    var box = CGRect(x: 0, y: 0, width: W, height: H)
    let pdfURL = dir.appending(path: file + ".pdf")
    guard let pdf = CGContext(pdfURL as CFURL, mediaBox: &box, [kCGPDFContextTitle: boards[0].title, kCGPDFContextCreator: "Starhop"] as CFDictionary) else { fatalError("pdf") }
    var number = 0
    for (board, count) in zip(boards, counts) { for page in 0..<count {
        number += 1
        pdf.beginPDFPage(nil)
        pdf.translateBy(x: 0, y: H); pdf.scaleBy(x: 1, y: -1)
        drawPage(pdf, board, page: page, number: number, pages: pages)
        pdf.endPDFPage()
        // The page as a PNG at twice its size.
        let s = 2.0
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let bm = CGContext(data: nil, width: Int(W * s), height: Int(H * s), bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        bm.translateBy(x: 0, y: H * s); bm.scaleBy(x: s, y: -s)
        drawPage(bm, board, page: page, number: number, pages: pages)
        let png = dir.appending(path: String(format: "%@-%02d.png", file, number))
        let dest = CGImageDestinationCreateWithURL(png as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, bm.makeImage()!, nil)
        CGImageDestinationFinalize(dest)
        print(png.path)
    } }
    pdf.closePDF()
    print(pdfURL.path)
}

// --- The AD's version: the same boards filled in, from the demo store's raw shots or a sketch ----------------------

enum Mark {
    case tap(Double, Double)                         // a tap, in the shot's pixels
    case tapAt(Double, Double)                       // a tap, in the sketched screen's own 0...1
    case zoom(CGRect)                                // where the camera pushes to, in the shot's pixels
    case pullOut(Double)                             // the camera pulls back from a box this far inside the frame
    case circle(Double, Double)                      // a star picked, in the shot's pixels
    case pan(Double, Double)                         // a camera move's direction
    case probe([(Double, Double)])                   // the way being looked for, in the shot's pixels
    case bloom([(Double, Double)])                   // stars lighting, in the shot's pixels
    case hop((Double, Double), (Double, Double), Double)  // the gold hop from star to star and its lift, in the shot's pixels
}
enum Sketch { case lock, island, wordmark, endCard }
enum Place {
    case screen                                      // the screen under the caption band, as video.md places it
    case bleed                                       // the crop fills the frame
    case float                                       // the crop alone on the night, its black screened away
    case scroll(Double)                              // the screen tilted down until this row (shot's pixels) meets the band
}

struct Fill {
    var shot: String? = nil                          // under the store's raw shots, e.g. "phone/01-sky.png"
    var crop: CGRect? = nil                          // in the shot's pixels
    var place = Place.screen
    var screenW = 0.84                               // of the frame's width
    var corner = 0.1                                 // of the screen's width
    var dim = 0.0
    var spot: (Double, Double, Double)? = nil        // a vignette: clear round this point (shot's pixels), radius in frame widths
    var sketch: Sketch? = nil
    var marks: [Mark] = []
    var caption = ""                                 // on the frame
    var newCaption = false                           // false: it carries on from the panel before
    var social = false                               // the apps cover the top tenth and the bottom fifth: caption and screen sit lower
    var onScreen: String
    var notes: String
}

let rawRoot = ProcessInfo.processInfo.environment["PROMO_RAW"] ?? "build/storeshots/raw"
struct Shot { let image: CGImage; let w: Double; let h: Double }   // w, h: the original's pixels
var shots: [String: Shot] = [:]
/// A raw store frame, at most 1600 px and JPEG inside, so the PDF carries each shot once and small.
func shot(_ name: String) -> Shot? {
    if let s = shots[name] { return s }
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: rawRoot).appending(path: name) as CFURL, nil),
          let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
          let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int,
          let small = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                   kCGImageSourceThumbnailMaxPixelSize: min(1600, max(w, h))] as CFDictionary)
    else { print("missing \(name)"); return nil }
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(dest, small, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
    CGImageDestinationFinalize(dest)
    guard let prov = CGDataProvider(data: data),
          let jpg = CGImage(jpegDataProviderSource: prov, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
    let s = Shot(image: jpg, w: Double(w), h: Double(h))
    shots[name] = s
    return s
}
let starhopFace: CTFont? = {
    let url = URL(fileURLWithPath: "Tools/promo/face/fonts/Starhop-Semibold.otf")
    guard let d = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first else { return nil }
    return CTFontCreateWithFontDescriptor(d, 10, nil)
}()
func face(_ size: Double) -> CTFont { starhopFace.map { CTFontCreateCopyWithAttributes($0, size, nil, nil) } ?? font(size, 0.4) }

let gold = rgb(0xF3B53F), mark = rgb(0xFF5F57), white = rgb(0xFFFFFF)
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func drawImage(_ ctx: CGContext, _ img: CGImage, in r: CGRect) {
    ctx.saveGState()
    ctx.translateBy(x: r.minX, y: r.maxY); ctx.scaleBy(x: 1, y: -1)
    ctx.interpolationQuality = .high
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: r.width, height: r.height))
    ctx.restoreGState()
}
/// The shot, drawn whole under a clip so its crop (the original's pixels) fills dst.
func drawShot(_ ctx: CGContext, _ s: Shot, crop: CGRect, in dst: CGRect) {
    let sx = dst.width / crop.width, sy = dst.height / crop.height
    ctx.saveGState()
    ctx.clip(to: dst)
    drawImage(ctx, s.image, in: CGRect(x: dst.minX - crop.minX * sx, y: dst.minY - crop.minY * sy, width: s.w * sx, height: s.h * sy))
    ctx.restoreGState()
}

/// A mask that fades to nothing at its edges, so a floated shot has no rectangle round it.
let softEdge: CGImage = {
    let n = 128
    let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(),
                      bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 1), CGColor(gray: 0, alpha: 1)] as CFArray,
                       locations: [0, 0.55, 1])!
    let m = Double(n) / 2
    c.drawRadialGradient(g, startCenter: CGPoint(x: m, y: m), startRadius: 0, endCenter: CGPoint(x: m, y: m), endRadius: m * 1.02, options: [])
    return c.makeImage()!
}()

func radial(_ ctx: CGContext, _ c: CGPoint, _ radius: Double, _ hex: UInt32, _ a: Double) {
    let g = CGGradient(colorsSpace: sRGB, colors: [rgb(hex, a), rgb(hex, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
}

/// The night with a little nebula, as the store frames have it.
func night(_ ctx: CGContext, _ r: CGRect) {
    fillRect(ctx, r, rgb(0x060912))
    radial(ctx, CGPoint(x: r.minX + r.width * 0.15, y: r.minY + r.height * 0.22), r.width * 0.9, 0x2B6F86, 0.32)
    radial(ctx, CGPoint(x: r.maxX - r.width * 0.1, y: r.maxY - r.height * 0.25), r.width * 0.9, 0x6E3486, 0.26)
    radial(ctx, CGPoint(x: r.midX, y: r.midY), r.width * 0.7, 0x1F3A78, 0.22)
}

func widthOf(_ t: String, _ f: CTFont) -> Double {
    CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: t, attributes: [kCTFontAttributeName as NSAttributedString.Key: f])), nil, nil, nil)
}
func lines(_ s: String, _ f: CTFont, _ width: Double) -> [String] {
    var out: [String] = [], cur = ""
    for word in s.split(separator: " ") {
        let next = cur.isEmpty ? String(word) : cur + " " + word
        if widthOf(next, f) > width && !cur.isEmpty { out.append(cur); cur = String(word) } else { cur = next }
    }
    if !cur.isEmpty { out.append(cur) }
    return out
}
/// A caption in one line, or two: broken at the comma where there is one, else balanced. Never one word alone.
func captionLines(_ s: String, _ f: CTFont, _ width: Double) -> [String] {
    if widthOf(s, f) <= width { return [s] }
    let words = s.split(separator: " ").map(String.init)
    var best: [String]? = nil, bestW = Double.infinity
    for i in 1..<words.count {
        let a = words[..<i].joined(separator: " "), b = words[i...].joined(separator: " ")
        let m = max(widthOf(a, f), widthOf(b, f))
        let score = m - (a.hasSuffix(",") ? 1e6 : 0)
        if m <= width && score < bestW { best = [a, b]; bestW = score }
    }
    return best ?? lines(s, f, width)
}

func arrow(_ ctx: CGContext, from a: CGPoint, to b: CGPoint, _ c: CGColor, _ w: Double) {
    let p = CGMutablePath(); p.move(to: a); p.addLine(to: b)
    stroke(ctx, p, c, w)
    let ang = atan2(b.y - a.y, b.x - a.x), l = w * 4
    let h = CGMutablePath()
    h.move(to: CGPoint(x: b.x - l * cos(ang - 0.45), y: b.y - l * sin(ang - 0.45))); h.addLine(to: b)
    h.addLine(to: CGPoint(x: b.x - l * cos(ang + 0.45), y: b.y - l * sin(ang + 0.45)))
    stroke(ctx, h, c, w)
}

func star(_ ctx: CGContext, _ p: CGPoint, _ r: Double, _ hex: UInt32) {
    radial(ctx, p, r * 4, hex, 0.55)
    fillRect(ctx, CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2), white, radius: r)
}

func hopArc(_ ctx: CGContext, _ a: CGPoint, _ b: CGPoint, lift: Double, w: Double) {
    let p = CGMutablePath(); p.move(to: a)
    p.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2, y: min(a.y, b.y) - lift))
    ctx.saveGState(); ctx.setShadow(offset: .zero, blur: w * 4, color: rgb(0xF3B53F, 0.8)); stroke(ctx, p, gold, w); ctx.restoreGState()
    star(ctx, a, w * 1.3, 0x7FD6A0); star(ctx, b, w * 1.3, 0xF59AC8)
}

/// lock and island are drawn into a phone screen's rect; wordmark and endCard onto the whole frame.
func drawSketch(_ ctx: CGContext, _ r: CGRect, _ k: Sketch) {
    let w = r.width, h = r.height
    switch k {
    case .lock, .island:
        let g = CGGradient(colorsSpace: sRGB, colors: [rgb(0x172B55), rgb(0x070A14)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: [])
        radial(ctx, CGPoint(x: r.minX + w * 0.2, y: r.minY + h * 0.35), w * 0.9, 0x6E3486, 0.22)
        if k == .lock {
            text(ctx, "Sunday 29 November", r.midX, r.minY + w * 0.17, font(w * 0.05, 0.3), rgb(0xFFFFFF, 0.8), align: 0.5)
            text(ctx, "9:41", r.midX, r.minY + w * 0.21, font(w * 0.24, 0.35), rgb(0xFFFFFF, 0.92), align: 0.5)
            let card = CGRect(x: r.minX + w * 0.04, y: r.minY + h * 0.56, width: w * 0.92, height: w * 0.42)
            fillRect(ctx, card, rgb(0x000000, 0.62), radius: w * 0.08)
            let x0 = card.minX + w * 0.1, y1 = card.minY + w * 0.13, y2 = card.minY + w * 0.29
            let line = CGMutablePath(); line.move(to: CGPoint(x: x0, y: y1)); line.addLine(to: CGPoint(x: x0, y: y2))
            stroke(ctx, line, rgb(0x9AD9A8), w * 0.012)
            stroke(ctx, CGPath(ellipseIn: CGRect(x: x0 - w * 0.032, y: y1 - w * 0.032, width: w * 0.064, height: w * 0.064), transform: nil), rgb(0x7FD6A0), w * 0.011)
            star(ctx, CGPoint(x: x0, y: y1), w * 0.013, 0x7FD6A0)
            star(ctx, CGPoint(x: x0, y: y2), w * 0.018, 0xF59AC8)
            text(ctx, "Low Orbit", x0 + w * 0.08, y1 - w * 0.04, font(w * 0.064, 0.4), white)
            text(ctx, "10A  125", card.maxX - w * 0.06, y1 - w * 0.032, font(w * 0.05, 0.3), rgb(0x8CC8FF), align: 1)
            text(ctx, "Kalimba Rain", x0 + w * 0.08, y2 - w * 0.04, font(w * 0.064, 0.4), white)
            text(ctx, "5A  123", card.maxX - w * 0.06, y2 - w * 0.032, font(w * 0.05, 0.3), rgb(0xF59AC8), align: 1)
        } else {
            let pill = CGRect(x: r.minX + w * 0.03, y: r.minY + w * 0.03, width: w * 0.94, height: w * 0.5)
            fillRect(ctx, pill, rgb(0x000000), radius: w * 0.16)
            let y1 = pill.minY + w * 0.12, y2 = pill.minY + w * 0.245, y3 = pill.minY + w * 0.39
            let x0 = pill.minX + w * 0.1
            stroke(ctx, CGPath(ellipseIn: CGRect(x: x0 - w * 0.03, y: y1 - w * 0.03, width: w * 0.06, height: w * 0.06), transform: nil), rgb(0x7FD6A0), w * 0.01)
            star(ctx, CGPoint(x: x0, y: y1), w * 0.012, 0x7FD6A0)
            text(ctx, "Low Orbit", x0 + w * 0.07, y1 - w * 0.04, font(w * 0.064, 0.4), white)
            text(ctx, "10A  125", pill.maxX - w * 0.08, y1 - w * 0.032, font(w * 0.05, 0.3), rgb(0x8CC8FF), align: 1)
            star(ctx, CGPoint(x: x0, y: y2), w * 0.014, 0xF59AC8)
            text(ctx, "Up Next  Kalimba Rain", x0 + w * 0.07, y2 - w * 0.032, font(w * 0.05, 0.3), rgb(0xFFFFFF, 0.78))
            let back = CGRect(x: pill.minX + w * 0.06, y: y3 - w * 0.055, width: w * 0.3, height: w * 0.11)
            let mixed = CGRect(x: pill.maxX - w * 0.48, y: y3 - w * 0.055, width: w * 0.42, height: w * 0.11)
            fillRect(ctx, back, rgb(0x2A2F3A), radius: w * 0.055)
            fillRect(ctx, mixed, rgb(0xF6B93B), radius: w * 0.055)
            text(ctx, "Back", back.midX, y3 - w * 0.032, font(w * 0.05, 0.4), rgb(0xFFFFFF, 0.85), align: 0.5)
            text(ctx, "Mixed In", mixed.midX, y3 - w * 0.032, font(w * 0.05, 0.5), rgb(0x1A1A1A), align: 0.5)
        }
    case .wordmark, .endCard:
        let s = w > h ? h * 0.95 : min(w, h * 0.5625), cx = r.midX, cy = r.midY - s * 0.06
        hopArc(ctx, CGPoint(x: cx - s * 0.25, y: cy - s * 0.12), CGPoint(x: cx + s * 0.19, y: cy - s * 0.17), lift: s * 0.11, w: max(0.8, s * 0.008))
        text(ctx, "Starhop", cx, cy - s * 0.09, face(s * 0.17), white, align: 0.5)
        if k == .endCard {
            text(ctx, "On the App Store", cx, cy + s * 0.13, font(s * 0.052, 0.3), rgb(0xFFFFFF, 0.85), align: 0.5)
            text(ctx, "iPhone, iPad and Mac", cx, cy + s * 0.21, font(s * 0.042), rgb(0xFFFFFF, 0.55), align: 0.5)
        }
    }
}

func drawFrame(_ ctx: CGContext, _ r: CGRect, _ f: Fill, wide: Bool, radius: Double) {
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)); ctx.clip()
    night(ctx, r)
    let band = r.height * (wide ? 0.22 : 0.156), top = r.minY + r.height * (wide ? 0.24 : f.social ? 0.235 : 0.156)
    let lw = max(0.7, r.width * 0.008)
    var map: (Double, Double) -> CGPoint = { x, y in CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
    var area = r
    func screenRect(_ aspect: Double) -> CGRect {
        let sw = min(wide ? r.height * 0.92 * aspect : r.width * f.screenW, r.width * f.screenW)
        return CGRect(x: r.midX - sw / 2, y: top, width: sw, height: sw / aspect)
    }
    func screenEdge(_ d: CGRect) -> CGPath { CGPath(roundedRect: d, cornerWidth: d.width * f.corner, cornerHeight: d.width * f.corner, transform: nil) }

    if let k = f.sketch {
        if k == .lock || k == .island {
            let d = screenRect(1206.0 / 2622)
            ctx.saveGState(); ctx.addPath(screenEdge(d)); ctx.clip(); drawSketch(ctx, d, k); ctx.restoreGState()
            stroke(ctx, screenEdge(d), rgb(0xFFFFFF, 0.22), 0.4)
            area = d
        } else {
            drawSketch(ctx, r, k)
        }
    } else if let name = f.shot, let s = shot(name) {
        let crop = f.crop ?? CGRect(x: 0, y: 0, width: s.w, height: s.h)
        var d: CGRect
        switch f.place {
        case .bleed:
            let k = max(r.width / crop.width, r.height / crop.height)
            d = CGRect(x: r.midX - crop.width * k / 2, y: r.midY - crop.height * k / 2, width: crop.width * k, height: crop.height * k)
            drawShot(ctx, s, crop: crop, in: d)
        case .float:
            let sw = min(r.width * f.screenW, r.height * 0.8 * crop.width / crop.height), sh = sw * crop.height / crop.width
            let y0 = f.caption.isEmpty ? r.midY - sh / 2 : top + (r.maxY - top - sh) / 2
            d = CGRect(x: r.midX - sw / 2, y: y0, width: sw, height: sh)
            ctx.saveGState(); ctx.clip(to: d, mask: softEdge); ctx.setBlendMode(.screen); drawShot(ctx, s, crop: crop, in: d); ctx.restoreGState()
        case .screen, .scroll:
            d = screenRect(crop.width / crop.height)
            var tilted = false
            if case .scroll(let row) = f.place {
                let shift = min((row - crop.minY) * d.height / crop.height, max(0, d.maxY - r.maxY))
                d = d.offsetBy(dx: 0, dy: -shift)
                tilted = shift > 0
            }
            ctx.saveGState()
            if tilted { ctx.clip(to: CGRect(x: r.minX, y: top, width: r.width, height: r.maxY - top)) }
            ctx.saveGState(); ctx.addPath(screenEdge(d)); ctx.clip(); drawShot(ctx, s, crop: crop, in: d); ctx.restoreGState()
            stroke(ctx, screenEdge(d), rgb(0xFFFFFF, 0.22), 0.4)
            ctx.restoreGState()
            if tilted {
                // The screen slides under the band: a short fade, not a cut line.
                let g = CGGradient(colorsSpace: sRGB, colors: [rgb(0x080B16, 1), rgb(0x080B16, 0)] as CFArray, locations: [0, 1])!
                ctx.saveGState(); ctx.clip(to: d)
                ctx.drawLinearGradient(g, start: CGPoint(x: r.midX, y: top), end: CGPoint(x: r.midX, y: top + r.height * 0.05), options: [])
                ctx.restoreGState()
            }
        }
        let dd = d
        map = { ix, iy in CGPoint(x: dd.minX + (ix - crop.minX) / crop.width * dd.width, y: dd.minY + (iy - crop.minY) / crop.height * dd.height) }
        area = d
        if let sp = f.spot {
            let c = map(sp.0, sp.1)
            let g = CGGradient(colorsSpace: sRGB, colors: [rgb(0x000000, 0), rgb(0x000000, 0.12), rgb(0x000000, 0.86)] as CFArray, locations: [0, 0.4, 1])!
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r.width * sp.2, options: [.drawsAfterEndLocation])
        }
        if case .bleed = f.place, !f.caption.isEmpty {
            let g = CGGradient(colorsSpace: sRGB, colors: [rgb(0x000000, 0.75), rgb(0x000000, 0)] as CFArray, locations: [0, 1])!
            ctx.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.minY + (f.social && !wide ? r.height * 0.1 : 0)),
                                   end: CGPoint(x: r.midX, y: r.minY + (f.social && !wide ? r.height * 0.34 : band * 1.6)), options: [.drawsBeforeStartLocation])
        }
    }
    if f.dim > 0 { fillRect(ctx, r, rgb(0x000000, f.dim)) }

    func tapMark(_ p: CGPoint) {
        let rr = r.width * 0.04
        stroke(ctx, CGPath(ellipseIn: CGRect(x: p.x - rr, y: p.y - rr, width: rr * 2, height: rr * 2), transform: nil), mark, lw * 1.3)
        arrow(ctx, from: CGPoint(x: p.x + r.width * 0.16, y: p.y + r.width * 0.15), to: CGPoint(x: p.x + r.width * 0.05, y: p.y + r.width * 0.045), mark, lw * 1.3)
    }
    for m in f.marks {
        switch m {
        case .tap(let ix, let iy):
            tapMark(map(ix, iy))
        case .tapAt(let ax, let ay):
            tapMark(CGPoint(x: area.minX + ax * area.width, y: area.minY + ay * area.height))
        case .circle(let ix, let iy):
            let p = map(ix, iy), rr = r.width * 0.07
            stroke(ctx, CGPath(ellipseIn: CGRect(x: p.x - rr, y: p.y - rr, width: rr * 2, height: rr * 2), transform: nil), mark, lw * 1.2, dash: [3, 2])
        case .zoom(let z):
            let a = map(z.minX, z.minY), b = map(z.maxX, z.maxY)
            let box = CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y).intersection(r.insetBy(dx: lw * 2, dy: lw * 2))
            if !box.isNull { stroke(ctx, CGPath(rect: box, transform: nil), mark, lw * 1.2, dash: [4, 2.5]) }
        case .pullOut(let inset):
            let box = r.insetBy(dx: r.width * inset, dy: r.height * inset)
            stroke(ctx, CGPath(rect: box, transform: nil), mark, lw * 1.2, dash: [4, 2.5])
            for (bx, by, fx, fy) in [(box.minX, box.minY, r.minX, r.minY), (box.maxX, box.minY, r.maxX, r.minY),
                                     (box.minX, box.maxY, r.minX, r.maxY), (box.maxX, box.maxY, r.maxX, r.maxY)] {
                arrow(ctx, from: CGPoint(x: bx, y: by), to: CGPoint(x: bx + (fx - bx) * 0.6, y: by + (fy - by) * 0.6), mark, lw * 1.1)
            }
        case .pan(let dx, let dy):
            let n = hypot(dx, dy), ux = dx / n, uy = dy / n
            for k in -1...1 {
                let o = Double(k) * r.width * 0.06
                let c = CGPoint(x: r.midX - uy * o, y: r.minY + r.height * 0.86 + ux * o)
                let a = CGPoint(x: c.x - ux * r.width * 0.16, y: c.y - uy * r.width * 0.16)
                let b = CGPoint(x: c.x + ux * r.width * 0.16, y: c.y + uy * r.width * 0.16)
                if k == 0 { arrow(ctx, from: a, to: b, mark, lw * 1.2) } else {
                    let p = CGMutablePath(); p.move(to: a); p.addLine(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)); stroke(ctx, p, mark, lw)
                }
            }
        case .probe(let pts):
            let p = CGMutablePath()
            for (i, q) in pts.enumerated() { i == 0 ? p.move(to: map(q.0, q.1)) : p.addLine(to: map(q.0, q.1)) }
            stroke(ctx, p, rgb(0xFFFFFF, 0.85), lw, dash: [2.5, 2])
        case .bloom(let pts):
            for q in pts {
                let p = map(q.0, q.1)
                radial(ctx, p, area.width * 0.09, 0xCFEFFF, 0.75)
                fillRect(ctx, CGRect(x: p.x - lw, y: p.y - lw, width: lw * 2, height: lw * 2), white, radius: lw)
            }
        case .hop(let a, let b, let lift):
            let pa = map(a.0, a.1), pb = map(b.0, b.1)
            hopArc(ctx, pa, pb, lift: map(0, lift).y - map(0, 0).y, w: lw * 1.4)
        }
    }
    // The caption, set in the face, in the top band.
    if !f.caption.isEmpty {
        let size = wide ? r.width * 0.042 : r.width * 0.075
        let cf = face(size)
        let ls = captionLines(f.caption, cf, r.width * 0.86)
        var y = r.minY + (f.social && !wide ? r.height * 0.165 : band / 2) - Double(ls.count) * size * 1.05 / 2
        for l in ls {
            text(ctx, l, r.midX, y, cf, white, align: 0.5)
            y += size * 1.05
        }
    }
    if f.social && !wide {
        // Where TikTok, Reels and Shorts put their own bars.
        for y in [r.minY + r.height * 0.1, r.minY + r.height * 0.8] {
            let p = CGMutablePath(); p.move(to: CGPoint(x: r.minX, y: y)); p.addLine(to: CGPoint(x: r.maxX, y: y))
            stroke(ctx, p, rgb(0xFFFFFF, 0.45), 0.5, dash: [2, 2])
        }
    }
    ctx.restoreGState()
}

/// A frame's format, on a small dark pill so it reads over a shot.
func formatLabel(_ ctx: CGContext, _ s: String, right: Double, bottom: Double) {
    let f = font(6.2, 0.3), w = widthOf(s, f)
    fillRect(ctx, CGRect(x: right - w - 6, y: bottom - 10, width: w + 6, height: 8.5), rgb(0x000000, 0.55), radius: 2.5)
    text(ctx, s, right - 3, bottom - 9.6, f, rgb(0xFFFFFF, 0.8), align: 1)
}

func filledLines(_ ctx: CGContext, _ f: Fill, x: Double, y: Double) {
    var y = y
    let body = font(6.6), lh = 8.3
    text(ctx, "Caption", x, y, font(6.3, 0.3), ink2); y += 9
    if f.caption.isEmpty {
        text(ctx, "None", x, y, font(7), ink3); y += 12
    } else if f.newCaption {
        for l in lines(f.caption, face(9.5), panelW).prefix(2) { text(ctx, l, x, y, face(9.5), ink); y += 11 }
        y += 1
    } else {
        text(ctx, "Holds: \u{201C}\(f.caption)\u{201D}", x, y, font(6.6), ink2); y += 12
    }
    for (label, s, n) in [("On screen", f.onScreen, 4), ("Notes", f.notes, 4)] {
        y += 3
        text(ctx, label, x, y, font(6.3, 0.3), ink2); y += 9
        let ls = lines(s, body, panelW)
        if ls.count > n { print("too long (\(ls.count) lines): \(s)") }
        for l in ls.prefix(n) { text(ctx, l, x, y, body, ink); y += lh }
    }
}

// --- The story ----------------------------------------------------------------------------------------------------
// Demo store only: every name on screen is the demo library's. Stars in phone/01-sky.png and 02-route.png, in pixels.

let sky = "phone/01-sky.png", route = "phone/02-route.png", booth = "phone/04-booth.png", set = "phone/06-set.png"
let velvet = (460.0, 1566.0), tidewater = (902.0, 1436.0), calor = (604.0, 1476.0), dovetail = (410.0, 1396.0)
let routeStars = [(238.0, 1402.0), (430.0, 1284.0), (624.0, 1248.0), (814.0, 1232.0), (966.0, 1154.0)]  // Velvet Static to Tidewater
let pathFromHere = (308.0, 832.0), mixedIn = (600.0, 2166.0)

let cOpen = "Your transitions, mapped", cPath = "Find the way to any request", cBooth = "Know your next mix, mid-set"
let cPlan = "Plan the set, check every mix", cEvery = "On iPhone, iPad and Mac"

func skyOpen() -> Fill {
    Fill(shot: sky, crop: CGRect(x: 230, y: 900, width: 680, height: 1209), place: .bleed, dim: 0.15, spot: (570, 1500, 0.8),
         marks: [.zoom(CGRect(x: 380, y: 1180, width: 380, height: 676))],
         onScreen: "Black, then the night sky fades up: stars, the lines between them, a soft cloud. A slow push in.",
         notes: "Fades up across bar 1. No words for two bars: the pads set the night before anything is asked of the viewer.")
}
func skyMapped(first: Bool = false) -> Fill {
    Fill(shot: sky, caption: cOpen, newCaption: true,
         onScreen: "The push lands on the Star Map. Every song is a star; every mix you've played is a line.",
         notes: first ? "The poster frame: the store shows it before it plays, muted. The sky and four words must read at a glance."
                      : "A one-beat dissolve ending on bar 3. The caption fades in with it and stays four bars.")
}
func skyDrift() -> Fill {
    Fill(shot: sky, marks: [.pan(1, -0.25)], caption: cOpen,
         onScreen: "A slow drift across the constellations; each cloud is tinted by its songs' keys.",
         notes: "No cut: one eased move over bars 5 and 6, so the intro breathes. The nebula does the talking.")
}
func cardRises(_ preview: Bool) -> Fill {
    Fill(shot: route, marks: [.tap(routeStars[0].0, routeStars[0].1)], caption: preview ? cOpen : "",
         onScreen: "A tap on Velvet Static. Its card rises: key, tempo, and Path From Here, the one gold line on screen.",
         notes: preview ? "Tap on bar 8's downbeat. The gold line sets up what the drop pays off."
                        : "The caption clears and the tap lands on bar 7. The gold line sets up what the drop pays off.")
}
func pathTapped() -> Fill {
    Fill(shot: route, marks: [.tap(pathFromHere.0, pathFromHere.1)], caption: cPath, newCaption: true,
         onScreen: "Path From Here. The question every request raises: how do I get there from this song?",
         notes: "Hard cut on the turn at bar 9. From here one cut a bar, on the downbeat, to ride the build.")
}
func pickFar() -> Fill {
    Fill(shot: sky, marks: [.circle(velvet.0, velvet.1), .circle(tidewater.0, tidewater.1), .tap(tidewater.0, tidewater.1)], caption: cPath,
         onScreen: "Pick Tidewater, on the far side of the sky. Both stars ring; the gap between them is the problem.",
         notes: "Cut on bar 10. The two rings make the distance readable with no words.")
}
func probing() -> Fill {
    Fill(shot: sky, marks: [.probe([velvet, calor, tidewater]), .probe([velvet, dovetail, (560.0, 1330.0), tidewater])], caption: cPath,
         onScreen: "Starhop feels for a way: faint dashed lines try hop after hop from star to star.",
         notes: "The lines draw on the eighth notes, riding the riser. Nothing lands yet.")
}
func hold() -> Fill {
    Fill(shot: sky, crop: CGRect(x: 190, y: 1086, width: 540, height: 960), place: .bleed, spot: (velvet.0, velvet.1, 0.62),
         onScreen: "Close on Velvet Static. The rest of the sky falls away into the dark. Hold.",
         notes: "The bar before the drop holds back: the caption clears, and only the push and the riser move.")
}
func drop() -> Fill {
    Fill(shot: route, marks: [.bloom(routeStars), .hop(routeStars[0], routeStars[4], 330)],
         onScreen: "The route lights hop by hop, Velvet Static to Tidewater, each star blooming as the line reaches it. The gold hop lands.",
         notes: "THE DROP. Hard cut on bar 13's downbeat. No caption: this is the moment, and it reads without one.")
}
func alongRoute() -> Fill {
    Fill(shot: route, marks: [.zoom(CGRect(x: 180, y: 1100, width: 520, height: 400))],
         onScreen: "Push along the route; each hop's line brightens as the camera passes it.",
         notes: "One continuous move across the bar, carried by the kick.")
}
func boothNow() -> Fill {
    Fill(shot: booth, caption: cBooth, newCaption: true,
         onScreen: "Booth: Now is Low Orbit, Up Next is Kalimba Rain, out at 3:12 and in at 0:32, with the note for the mix.",
         notes: "Hard cut. The route was the plan; Booth is the night it's played.")
}
func boothMixed() -> Fill {
    Fill(shot: booth, place: .scroll(560), marks: [.tap(mixedIn.0, mixedIn.1)], caption: cBooth,
         onScreen: "Tilt down to Mixed In. A thumb on it: Kalimba Rain becomes Now, and the next pick slides up.",
         notes: "The tap on beat 1, the change on beat 3. The app doing its job, in one press.")
}
func lockScreen() -> Fill {
    Fill(sketch: .lock, caption: cBooth,
         onScreen: "The phone locks. Booth carries on in the Live Activity: Now, Up Next, and the hop line between their stars.",
         notes: "The turn at 17: cut to the Lock Screen. Drawn: the Live Activity has no demo-store shot yet.")
}
func island() -> Fill {
    Fill(sketch: .island, marks: [.tapAt(0.73, 0.193)], caption: cBooth,
         onScreen: "The Dynamic Island, open: Mixed In, without unlocking.",
         notes: "Push into the island on the downbeat. Drawn, like bar 17.")
}
func setPage() -> Fill {
    Fill(shot: set, caption: cPlan, newCaption: true,
         onScreen: "Friday at Kiln: the set's energy curve over its songs, every transition between them checked.",
         notes: "Hard cut. The second half of the drop turns from the night to the plan for the next one.")
}
func setClose() -> Fill {
    Fill(shot: set, marks: [.zoom(CGRect(x: 40, y: 760, width: 1130, height: 560))], caption: cPlan,
         onScreen: "Close on the rows: each pair scored in flames, with the key and tempo change.",
         notes: "Push in across the bar and land on the flames at the next downbeat.")
}
func pullBack(preview: Bool) -> Fill {
    Fill(shot: sky, crop: CGRect(x: 0, y: 600, width: 1206, height: 1420), place: .float, screenW: 0.72, marks: [.pullOut(0.1)],
         onScreen: "The camera rises off the screen: the constellations float free and shrink into the nebula.",
         notes: preview ? "Pull back across the last bar so the preview ends where it began, on the sky."
                        : "The phrase at 25 turns down: one long move to the end, no more cuts.")
}

var adTrailer = trailer.filter { !$0.spare }
let trailerFills: [Fill] = [
    skyOpen(), skyMapped(), skyDrift(), cardRises(false),
    pathTapped(), pickFar(), probing(), hold(),
    drop(), alongRoute(), boothNow(), boothMixed(),
    lockScreen(), island(), setPage(), setClose(),
    Fill(shot: "ipad/01-sky.png", corner: 0.05, caption: cEvery, newCaption: true,
         onScreen: "The same sky on iPad, the song's page beside it.", notes: "Hard cut on the re-cut point at 21. One device a bar."),
    Fill(shot: "mac-snapshot/04-set.png", crop: CGRect(x: 500, y: 0, width: 1160, height: 1800), screenW: 0.92, corner: 0.03, caption: cEvery,
         onScreen: "The set on the Mac, close on its window.", notes: "Cut on the downbeat. Shoot it with screencapture, so the window has its glass."),
    Fill(shot: "ipad/04-booth.png", corner: 0.05, caption: cEvery,
         onScreen: "Booth on iPad, big enough to read from the decks.", notes: "Cut on the downbeat."),
    Fill(shot: sky, onScreen: "Back to the phone: the whole Star Map.", notes: "The last cut of the drop. The caption clears for the ending."),
    pullBack(preview: false),
    Fill(sketch: .wordmark, onScreen: "Starhop, set in its own face, the gold hop landing over it.", notes: "The wordmark lands on bar 26's downbeat, the hop arcing in over one beat."),
    Fill(sketch: .endCard, onScreen: "End card: Starhop, On the App Store, iPhone, iPad and Mac.", notes: "Holds through the ring-out and fades to black on the tail at 52 s."),
]
for i in adTrailer.indices { adTrailer[i].fill = trailerFills[i] }

var adPreview = preview.filter { !$0.spare }
let previewFills: [Fill] = [
    skyMapped(first: true), cardRises(true),
    pathTapped(), pickFar(), probing(), hold(),
    drop(), alongRoute(), boothNow(), boothMixed(),
    lockScreen(), setPage(), setClose(), pullBack(preview: true),
    Fill(sketch: .wordmark, onScreen: "Starhop over the sky, the gold hop landing over it.", notes: "Lands on bar 21's downbeat; the ring-out fades by 28.2 s, inside Apple's 30."),
]
for i in adPreview.indices { adPreview[i].fill = previewFills[i] }

// The social cut: bar 12 to the end (starhop-v3-social.m4a, 31.4 s), so the drop lands 1.9 s in, before the scroll.
// Its first four bars on their own page, on the social clock; from bar 16 it is the trailer as drawn.
let socialIn = t(12)
var adSocial: [Panel] = (12...15).map { b in var p = barPanel(b); p.previewStart = p.start - socialIn; return p }
var socialOpen = hold()
socialOpen.caption = cPath; socialOpen.newCaption = true
socialOpen.onScreen = "Open close on Velvet Static, the question already on screen. The rest of the sky in the dark."
socialOpen.notes = "Frame one carries what bars 9 to 11 set up in the trailer. The drop is 1.9 s away."
var socialDrop = drop()
socialDrop.notes = "THE DROP, 1.9 s in: a hard cut on the downbeat, the caption clears. The whole reason to start at bar 12."
var socialRoute = alongRoute()
socialRoute.notes = "Dashed lines: the apps' bars, top tenth and bottom fifth. Captions and screens sit between them."
var socialBooth = boothNow()
socialBooth.notes = "From here the trailer as drawn, bar for bar, to the end card at 31.4 s."
for (i, f) in [socialOpen, socialDrop, socialRoute, socialBooth].enumerated() {
    var f = f; f.social = true; adSocial[i].fill = f
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/marketing/store/storyboard")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
render(Board(file: "trailer", title: "Starhop trailer: storyboard",
             subtitle: "The whole song, 52 s. Each panel: 9:16 (1080 × 1920, TikTok, Reels, Shorts) and, under it, 16:9 (1920 × 1080, the site and YouTube). Draw only what changes.",
             panels: trailer, frameAspect: 1080.0 / 1920, frameName: "9:16", landscape: true, phone: false, cut: nil), to: out)
render(Board(file: "app-preview", title: "Starhop App Preview: storyboard",
             subtitle: "Bars 7 to 20 of the song (11.4 to 38.1 s), then 1.5 s of ring-out: 28.2 s, under the App Store's 30. iPhone, 886 × 1920. Panel times are the preview's own.",
             panels: preview, frameAspect: 886.0 / 1920, frameName: "886 × 1920", landscape: false, phone: true, cut: 7...20), to: out)
render(Board(file: "ad-trailer", title: "Starhop trailer: the AD's version",
             subtitle: "Night, then a question, then the answer: the sky introduces your mixes, the build asks for a far song, and the drop lights the way and plays it.",
             panels: adTrailer, frameAspect: 1080.0 / 1920, frameName: "9:16", landscape: true, phone: false, filled: true, cut: nil, social: true),
       Board(file: "ad-trailer", title: "Starhop trailer: the social cut",
             subtitle: "Bar 12 to the end, 31.4 s: the drop lands 1.9 s in, before anyone scrolls. Its first four bars; from bar 16, the trailer as drawn. Times are the cut's own.",
             panels: adSocial, frameAspect: 1080.0 / 1920, frameName: "9:16", landscape: false, phone: false, filled: true, cut: nil, social: true,
             clock: "Song"), to: out)
render(Board(file: "ad-app-preview", title: "Starhop App Preview: the AD's version",
             subtitle: "Muted in the store, so the captions carry it: your mixes as a sky, a request across it, the route lit on the drop, then Booth and the set.",
             panels: adPreview, frameAspect: 886.0 / 1920, frameName: "886 × 1920", landscape: false, phone: true, filled: true, cut: 7...20), to: out)
