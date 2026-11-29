// Blank storyboard templates for Nick to draw on (2026-11-29): the trailer (the whole 52 s of music v3) and the App
// Preview (bars 7 to 20 and a short ring-out, under 30 s). One panel per bar, two in the chill intro. Each panel has
// an empty frame, the bar and its time, the music's section and hits, and three ruled lines. Nothing is pre-filled:
// the board is Nick's. Letter landscape, light, thin grey lines, so a pencil reads on an iPad.
//
//   Tools/promo/storyboard/build.sh     writes docs/marketing/store/storyboard/{trailer,app-preview}.pdf and a PNG per page
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// --- The music: v3, the 808 master (docs/marketing/store/video.md) -------------------------------------------------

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
func timeline(_ ctx: CGContext, y: Double, showing: [Panel], cut: ClosedRange<Int>?) {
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
    var cut: ClosedRange<Int>?
}

func drawPage(_ ctx: CGContext, _ board: Board, page: Int, pages: Int) {
    fillRect(ctx, CGRect(x: 0, y: 0, width: W, height: H), rgb(0xFFFFFF))
    text(ctx, board.title, margin, 20, font(13, 0.4), ink)
    text(ctx, "Page \(page + 1) of \(pages)", W - margin, 22, font(8.5), ink2, align: 1)
    text(ctx, board.subtitle, margin, 37, font(8), ink2)
    let panels = Array(board.panels[(page * perPage)..<min(board.panels.count, (page + 1) * perPage)])
    timeline(ctx, y: 86, showing: panels, cut: board.cut)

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
                text(ctx, "Song \(secs(p.start)) to \(secs(p.end)) s", x, y + 31, font(7), ink2)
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
        let linesH = 3 * 22.0
        let maxH = H - 26 - y - linesH - 10 - (board.landscape ? landH + 16 : 0)
        let fh = min(maxH, panelW / board.frameAspect)
        let fw = fh * board.frameAspect
        let frame = CGRect(x: x + (panelW - fw) / 2, y: y, width: fw, height: fh)
        let r = board.phone ? fw * 0.09 : 4
        stroke(ctx, CGPath(roundedRect: frame, cornerWidth: r, cornerHeight: r, transform: nil), p.spare ? ink3 : frameLine, 0.8,
               dash: p.spare ? [3, 3] : [])
        text(ctx, board.frameName, frame.maxX - 6, frame.maxY - 13, font(6.5), ink3, align: 1)
        y += fh + 10
        if board.landscape {
            let lw = panelW * 0.70
            let lr = CGRect(x: x + (panelW - lw) / 2, y: y, width: lw, height: landH)
            stroke(ctx, CGPath(roundedRect: lr, cornerWidth: 4, cornerHeight: 4, transform: nil), p.spare ? ink3 : frameLine, 0.7, dash: p.spare ? [3, 3] : [])
            text(ctx, "16:9", lr.maxX - 5, lr.maxY - 12, font(6.5), ink3, align: 1)
            y += landH + 16
        }
        // Three ruled lines.
        for name in ["Caption", "On screen", "Notes"] {
            text(ctx, name, x, y + 6, font(7), ink2)
            let p = CGMutablePath(); p.move(to: CGPoint(x: x, y: y + 18)); p.addLine(to: CGPoint(x: x + panelW, y: y + 18))
            stroke(ctx, p, rule, 0.6)
            y += 22
        }
    }
    text(ctx, "Music v3, the 808 master: G minor, 126 BPM, one bar 1.905 s. Hits: the turns at bars 9, 13 and 17; the drop at 13 (22.9 s); re-cut points at 21 and 25.",
         margin, H - 20, font(6.5), ink3)
}

func render(_ board: Board, to dir: URL) {
    let pages = (board.panels.count + perPage - 1) / perPage
    var box = CGRect(x: 0, y: 0, width: W, height: H)
    let pdfURL = dir.appending(path: board.file + ".pdf")
    guard let pdf = CGContext(pdfURL as CFURL, mediaBox: &box, [kCGPDFContextTitle: board.title, kCGPDFContextCreator: "Starhop"] as CFDictionary) else { fatalError("pdf") }
    for page in 0..<pages {
        pdf.beginPDFPage(nil)
        pdf.translateBy(x: 0, y: H); pdf.scaleBy(x: 1, y: -1)
        drawPage(pdf, board, page: page, pages: pages)
        pdf.endPDFPage()
        // The page as a PNG at twice its size.
        let s = 2.0
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let bm = CGContext(data: nil, width: Int(W * s), height: Int(H * s), bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        bm.translateBy(x: 0, y: H * s); bm.scaleBy(x: s, y: -s)
        drawPage(bm, board, page: page, pages: pages)
        let png = dir.appending(path: String(format: "%@-%02d.png", board.file, page + 1))
        let dest = CGImageDestinationCreateWithURL(png as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, bm.makeImage()!, nil)
        CGImageDestinationFinalize(dest)
        print(png.path)
    }
    pdf.closePDF()
    print(pdfURL.path)
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/marketing/store/storyboard")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
render(Board(file: "trailer", title: "Starhop trailer: storyboard",
             subtitle: "The whole song, 52 s. Each panel: 9:16 (1080 × 1920, TikTok, Reels, Shorts) and, under it, 16:9 (1920 × 1080, the site and YouTube). Draw only what changes.",
             panels: trailer, frameAspect: 1080.0 / 1920, frameName: "9:16", landscape: true, phone: false, cut: nil), to: out)
render(Board(file: "app-preview", title: "Starhop App Preview: storyboard",
             subtitle: "Bars 7 to 20 of the song (11.4 to 38.1 s), then 1.5 s of ring-out: 28.2 s, under the App Store's 30. iPhone, 886 × 1920. Panel times are the preview's own.",
             panels: preview, frameAspect: 886.0 / 1920, frameName: "886 × 1920", landscape: false, phone: true, cut: 7...20), to: out)
