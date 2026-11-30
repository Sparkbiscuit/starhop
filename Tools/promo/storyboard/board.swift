// Blank storyboard templates for Nick to draw on (2026-11-29): the trailer (the whole 52 s of music v3) and the App
// Preview (bars 7 to 20 and a short ring-out, under 30 s). One panel per bar, two in the chill intro. Each panel has
// an empty frame, the bar and its time, the music's section and hits, and three ruled lines. Nothing is pre-filled:
// the board is Nick's. Letter landscape, light, thin grey lines, so a pencil reads on an iPad.
//
// The v2 boards (trailer-v2, social-v2, app-preview-v2) answer Nick's notes on the merged ones: the ads (16:9 trailer,
// 9:16 social cut) are previz of the 3D disc galaxy with pieces of the app floating in it as glass (frames.py); the App
// Preview is the demo store's own screens, full screen. Captions are big, in Starhop Semibold, on the picture, never on
// a band. The merged boards and the AD's first boards are in git history.
//
// v3 (trailer-v3, social-v3, app-preview-v3; Nick on v2, the second time: "the caption text on the weird black
// background is so strange... Put the text directly on the background or do some very subtle drop shadow thing"):
// no glow, plate or band behind any caption, only a faint soft drop shadow. The App Preview's screens float on the
// app's own nebula (Tools/promo/preview-sky.swift) instead of sitting on flat black under their caption.
//
//   python3 -I Tools/promo/storyboard/previz.py   the badge (and the merged boards' stills), into build/promo/previz/
//   python3 -I Tools/promo/storyboard/frames.py   the v2 stills, into build/promo/previz/v2/
//   Tools/promo/storyboard/build.sh               writes docs/marketing/store/storyboard/{trailer,app-preview}.pdf (blank)
//                                                 and {trailer,social,app-preview}-v2.pdf, with a PNG per page
import CoreGraphics
import CoreImage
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

// The social cut (build/music/v3/sketches/starhop-v3-social-25.m4a, 23.8 s): the song's bar 12, the drop 1.9 s in,
// bars 13 to 20, then the G minor button (the full take's bars 25 to 28) from 17.14 s.
let socialLength = 23.8
let socialSegments: [(label: String, from: Double, to: Double, section: Section)] =
    (12...20).map { b in ("\(b)", t(Double(b)) - t(12), t(Double(b + 1)) - t(12), section(b)) }
    + [("Button, then the ring-out", t(21) - t(12), socialLength, .ringOut)]

func socialTimeline(_ ctx: CGContext, y: Double, showing: [Panel]) {
    let x0 = margin, w = W - margin * 2, h = 14.0, unit = w / socialLength
    for seg in socialSegments {
        let x = x0 + seg.from * unit, bw = (seg.to - seg.from) * unit
        fillRect(ctx, CGRect(x: x, y: y, width: bw - 0.6, height: h), fill(seg.section))
        text(ctx, seg.label, x + bw / 2, y + 2.5, font(6.5, 0.2), ink2, align: 0.5)
    }
    for (at, name, red) in [(t(13) - t(12), "THE DROP", true), (9.52, "Vocal hook", false), (15.24, "Fill", false), (17.14, "Button", false)] {
        let x = x0 + at * unit
        let tri = CGMutablePath(); tri.move(to: CGPoint(x: x, y: y - 1)); tri.addLine(to: CGPoint(x: x - 3, y: y - 6)); tri.addLine(to: CGPoint(x: x + 3, y: y - 6)); tri.closeSubpath()
        ctx.saveGState(); ctx.addPath(tri); ctx.setFillColor(red ? dropRed : ink2); ctx.fillPath(); ctx.restoreGState()
        text(ctx, name, x + 5, y - 11, font(6.5, 0.4), red ? dropRed : ink2)
    }
    text(ctx, "The song's bars 12 to 20, then its G minor button", x0, y + h + 2, font(6.5), ink2)
    text(ctx, "23.8 s", x0 + w, y + h + 2, font(6.5), ink2, align: 1)
    let real = showing.filter { !$0.spare }
    if let first = real.first, let last = real.last, let a = first.previewStart, let b = last.previewStart {
        let xa = x0 + a * unit, xb = min(x0 + w, x0 + (b + last.end - last.start) * unit)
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
    var socialClock = false           // the strip is the 23.8 s social cut, not the whole song
    var rows = 1                      // rows of four panels a page (two for 16:9 frames)
    var per: Int { perPage * rows }
}

func drawPage(_ ctx: CGContext, _ board: Board, page: Int, number: Int, pages: Int) {
    fillRect(ctx, CGRect(x: 0, y: 0, width: W, height: H), rgb(0xFFFFFF))
    text(ctx, board.title, margin, 20, font(13, 0.4), ink)
    text(ctx, "Page \(number) of \(pages)", W - margin, 22, font(8.5), ink2, align: 1)
    text(ctx, board.subtitle, margin, 37, font(8), ink2)
    let panels = Array(board.panels[(page * board.per)..<min(board.panels.count, (page + 1) * board.per)])
    if board.socialClock { socialTimeline(ctx, y: 86, showing: panels) } else {
        timeline(ctx, y: 86, showing: panels, cut: board.cut, social: board.social)
    }

    let top = 122.0, rowH = (H - 26 - top) / Double(board.rows)
    for (i, p) in panels.enumerated() {
        let x = margin + Double(i % perPage) * (panelW + gutter)
        let rowTop = top + Double(i / perPage) * rowH
        var y = rowTop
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
            if let h = hit(p.bars.lowerBound), !(board.socialClock && p.label != nil) {
                let isDrop = p.bars.lowerBound == 13
                text(ctx, (isDrop ? "\u{25BC} " : "\u{25B8} ") + h, x + nw + 16, y + 17.5, font(7.5, isDrop ? 0.5 : 0.3), isDrop ? dropRed : ink)
            }
            y += p.previewStart != nil ? 44 : 34
        }
        // The portrait frame, as wide as the panel allows.
        let landH = board.landscape ? panelW * 0.70 * 9 / 16 : 0
        let linesH = p.fill != nil || board.filled ? (board.rows > 1 ? 92.0 : 112.0) : 3 * 22.0
        let maxH = rowTop + rowH - y - linesH - 10 - (board.landscape ? landH + 16 : 0)
        let fh = min(maxH, panelW / board.frameAspect)
        let fw = fh * board.frameAspect
        let frame = CGRect(x: x + (panelW - fw) / 2, y: y, width: fw, height: fh)
        let r = board.phone ? fw * 0.09 : 4
        if let f = p.fill { drawFrame(ctx, frame, f, wide: board.frameAspect > 1, radius: r) }
        stroke(ctx, CGPath(roundedRect: frame, cornerWidth: r, cornerHeight: r, transform: nil), p.spare ? ink3 : frameLine, 0.8,
               dash: p.spare ? [3, 3] : [])
        if p.fill != nil { formatLabel(ctx, board.frameName, right: frame.maxX, below: frame.maxY) } else {
            text(ctx, board.frameName, frame.maxX - 6, frame.maxY - 13, font(6.5), ink3, align: 1)
        }
        y += fh + 10
        if board.landscape {
            let lw = panelW * 0.70
            let lr = CGRect(x: x + (panelW - lw) / 2, y: y, width: lw, height: landH)
            if let f = p.fill { drawFrame(ctx, lr, f, wide: true, radius: 4) }
            stroke(ctx, CGPath(roundedRect: lr, cornerWidth: 4, cornerHeight: 4, transform: nil), p.spare ? ink3 : frameLine, 0.7, dash: p.spare ? [3, 3] : [])
            if p.fill != nil { formatLabel(ctx, "16:9", right: lr.maxX, below: lr.maxY) } else {
                text(ctx, "16:9", lr.maxX - 5, lr.maxY - 12, font(6.5), ink3, align: 1)
            }
            y += landH + 16
        }
        if let f = p.fill {
            filledLines(ctx, f, x: x, y: y, most: board.rows > 1 ? 3 : 4)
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
    let counts = boards.map { ($0.panels.count + $0.per - 1) / $0.per }, pages = counts.reduce(0, +)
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
    case paint(CGRect, UInt32)                       // the screen's own background over a part of it (a keyboard put away)
}
enum Sketch { case lock, island, sting, signoff, endCard }   // sting: A5 landing; signoff: plain A and its line, no badge
enum Place {
    case screen                                      // the screen under the caption band, as video.md places it
    case bleed                                       // the crop fills the frame
    case float                                       // the crop alone on the night, its black screened away
    case scroll(Double)                              // the screen tilted down until this row (shot's pixels) meets the band
    // App Preview, a screen with no quiet area of its own: the status bar cropped off (rows above `from`), the rest at
    // `scale` of the frame's width on the bottom edge, on the screen's own flat background (`bg`). The caption takes
    // the clear top. A flat `bg` where the screen's edges are that colour (Song, Set, Booth); nil carries the screen's own
    // edges outward, softened, where its background isn't flat (One Song's blurred sky).
    case sink(from: Double, scale: Double, bg: UInt32?)
    // App Preview v3: the screen (status bar cropped off above `from`) at `width` of the frame, its top at `top` of the
    // frame's height, floating on the app's own Star Map, close and out of focus, so the key colours are the ground.
    // The caption is set straight on that sky: no band, no plate (Nick, twice).
    case onSky(from: Double, width: Double, top: Double)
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
    var capAt: Double? = nil                         // the caption's middle, a share of the frame's height (default by format)
    var capWidth: Double? = nil                      // the widest a caption line may run, a share of the frame's width
    var social = false                               // the apps cover the top tenth and the bottom fifth: caption and screen sit lower
    var onScreen: String
    var notes: String
    var edge = true                                  // the 12% hairline round a screen; off where nothing may trace a phone
}

let rawRoot = ProcessInfo.processInfo.environment["PROMO_RAW"] ?? "build/storeshots/raw"
/// The ads' stills of the galaxy (Tools/promo/storyboard/previz.py): "previz/<shot>-16x9.png" and "-9x16.png".
let previzRoot = "build/promo"
struct Shot { let image: CGImage; let w: Double; let h: Double }   // w, h: the original's pixels
var shots: [String: Shot] = [:]
/// A raw store frame, at most 1600 px and JPEG inside, so the PDF carries each shot once and small.
func shot(_ name: String) -> Shot? {
    if let s = shots[name] { return s }
    let root = name.hasPrefix("previz/") ? previzRoot : rawRoot
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: root).appending(path: name) as CFURL, nil),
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
let ciContext = CIContext(options: [.workingColorSpace: sRGB, .outputColorSpace: sRGB])
/// Round a sunk screen whose background isn't flat: the screen's own edges carried outward and blurred, so it sits on a
/// continuation of its own background with no seam. Drawn into the frame `r`; the screen lands at `d` over it.
func edgeExtension(_ s: Shot, crop: CGRect, frame r: CGRect, screen d: CGRect) -> CGImage? {
    let k = Double(s.image.width) / s.w
    guard let part = s.image.cropping(to: CGRect(x: crop.minX * k, y: crop.minY * k, width: crop.width * k, height: crop.height * k).integral)
    else { return nil }
    let px = 640 / r.width, out = CGRect(x: 0, y: 0, width: (r.width * px).rounded(), height: (r.height * px).rounded())
    let placed = CIImage(cgImage: part)
        .transformed(by: CGAffineTransform(scaleX: d.width * px / Double(part.width), y: d.height * px / Double(part.height)))
        .transformed(by: CGAffineTransform(translationX: (d.minX - r.minX) * px, y: (r.maxY - d.maxY) * px))
    let soft = placed.clampedToExtent().applyingGaussianBlur(sigma: 14).cropped(to: out)
    return ciContext.createCGImage(soft, from: out)
}
/// The App Preview's ground: the night with the Star Map's own nebula in a ring of key colours
/// (Tools/promo/preview-sky.swift, `Tools/promo/run.sh ap-sky build/promo/previz/v3`), drawn to cover `r`.
func skyWash(_ r: CGRect) -> CGImage? { shot("previz/v3/ap-sky.png")?.image }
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

/// Apple's "Download on the App Store" badge, black (docs/marketing/store/badges), rendered unaltered by previz.py.
let badge: CGImage? = {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: "build/promo/previz/badge-app-store-black.png") as CFURL, nil)
    else { print("missing the badge: run Tools/promo/storyboard/previz.py"); return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}()

// --- The logo (docs/design/wordmark.md, Nick's pick 2026-11-29) --------------------------------------------------
// Plain A on every still: One hop beside "Starhop", the line under the name. A5, the shooting star, only in the
// trailer's and the social cut's sign-off, as it lands. Drawn as Tools/promo/identity/round3.swift draws them, from
// letters.py's outlines (build/identity/r2/words.json) and Xcode's render of the icon (build.sh makes both).

/// SVG path data (absolute M, L, H, V, Q, C, Z, as fontTools' SVGPathPen writes it) as a CGPath.
func logoPath(_ d: String) -> CGPath {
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

/// The name in font units (y up, baseline 0): plain A's, and A1's with the arm (A5's word).
struct LogoWord { let path: CGPath; let width: Double }
let logoJSON: [String: Any] = {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json")),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { print("missing the logo's outlines: run Tools/promo/identity/build.sh assets"); return [:] }
    return json
}()
func logoWord(_ name: String) -> LogoWord? {
    guard let w = logoJSON[name] as? [String: Any], let d = w["d"] as? String, let width = w["width"] as? Double else { return nil }
    return LogoWord(path: logoPath(d), width: width)
}
let plainWord = logoWord("plain"), armWord = logoWord("hop")
/// A5's full stop: its centre and radius in the word's units, and the word's width with it.
let logoStop: (cx: Double, cy: Double, r: Double, width: Double)? = {
    guard let p = logoJSON["period"] as? [String: Double], let cx = p["cx"], let cy = p["cy"], let r = p["r"], let w = p["width"] else { return nil }
    return (cx, cy, r, w)
}()
/// "Know what to play next" in the face, 6 units of tracking, as round 3 sets it under the name.
let logoLine: LogoWord? = {
    guard let base = starhopFace else { return nil }
    let f = CTFontCreateCopyWithAttributes(base, 1000, nil, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Know what to play next", attributes: [kCTFontAttributeName as NSAttributedString.Key: f]))
    let path = CGMutablePath()
    var width = 0.0
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let n = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: n), pos = [CGPoint](repeating: .zero, count: n), adv = [CGSize](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs); CTRunGetPositions(run, CFRange(location: 0, length: 0), &pos)
        CTFontGetAdvancesForGlyphs(f, .horizontal, glyphs, &adv, n)
        for i in 0..<n {
            let x = pos[i].x + Double(i) * 6
            if let g = CTFontCreatePathForGlyph(f, glyphs[i], nil) { path.addPath(g, transform: CGAffineTransform(translationX: x, y: 0)) }
            width = x + adv[i].width
        }
    }
    return LogoWord(path: path, width: width)
}()
/// One hop, Xcode's render, at 256 px and 8 bits (the render is 16): enough for the icon at a frame's real size
/// (224 px at most), and light in the PDFs.
let logoIcon: CGImage? = {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: "build/identity/icon-1024.png") as CFURL, nil),
          let t = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceThumbnailMaxPixelSize: 256,
                                                               kCGImageSourceCreateThumbnailFromImageAlways: true] as CFDictionary)
    else { print("missing One hop's render: run Tools/promo/identity/build.sh assets"); return nil }
    guard let c = CGContext(data: nil, width: t.width, height: t.height, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return t }
    c.interpolationQuality = .high
    c.draw(t, in: CGRect(x: 0, y: 0, width: t.width, height: t.height))
    return c.makeImage()
}()

/// Fills a font-unit path with its baseline-left at p on the y-down page, k points a unit.
func fillUnits(_ ctx: CGContext, _ path: CGPath, at p: CGPoint, k: Double, _ c: CGColor) {
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y); ctx.scaleBy(x: k, y: -k)
    ctx.addPath(path); ctx.setFillColor(c); ctx.fillPath(using: .winding)
    ctx.restoreGState()
}

/// A5's star, as the Star Map draws one in StarGold: the bloom 4.5 times the core across (0.26 at the middle), then
/// the core, white-hot to 30%, its glow at 70%, the gold at the rim. Always the whole star here: a board's frame is
/// the real frame made small.
func logoStar(_ ctx: CGContext, _ c: CGPoint, r: Double) {
    ctx.saveGState(); defer { ctx.restoreGState() }
    let peak = 0.26, br = r * 4.5
    let bloom = CGGradient(colorsSpace: sRGB, colors: [rgb(0xF7B83D, peak), rgb(0xF7B83D, peak * 0.4), rgb(0xF7B83D, peak * 0.12), rgb(0xF7B83D, 0)] as CFArray,
                           locations: [0, 0.25, 0.5, 1])!
    ctx.drawRadialGradient(bloom, startCenter: c, startRadius: 0, endCenter: c, endRadius: br, options: [])
    ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)); ctx.clip()
    let core = CGGradient(colorsSpace: sRGB, colors: [rgb(0xFFFFFF, 0.95), rgb(0xFFFFFF, 0.95), rgb(0xFFDB8E), rgb(0xF7B83D)] as CFArray,
                          locations: [0, 0.3, 0.7, 1])!
    ctx.drawRadialGradient(core, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [.drawsAfterEndLocation])
}

/// Plain A's lockup centred on c, `cap` the name's cap height; `line` adds "Know what to play next" under the name.
/// `sting` draws A5 as it lands instead: A1's arm and the star as the full stop, no line. Returns the icon's box (a nil
/// context only measures).
@discardableResult
func logo(_ ctx: CGContext?, centre c: CGPoint, cap: Double, line: Bool, sting: Bool = false) -> CGRect {
    let k = cap / 700, ih = cap * 2.7, gap = ih * 0.24, lineK = k * 0.36
    let word = sting ? armWord : plainWord
    let nameW = (sting ? logoStop?.width ?? 0 : word?.width ?? 0) * k
    let textW = max(nameW, line ? (logoLine?.width ?? 0) * lineK : 0), total = ih + gap + textW
    let x0 = c.x - total / 2
    let box = CGRect(x: x0, y: c.y - ih / 2, width: total, height: ih)
    guard let ctx else { return box }
    if let icon = logoIcon { drawImage(ctx, icon, in: CGRect(x: x0, y: box.minY, width: ih, height: ih)) }
    // The name and the line as one block, centred on the icon; the face's side bearing pulled in.
    let block = line ? cap + cap * 0.62 + 700 * lineK : cap
    let base = c.y - block / 2 + cap
    let at = CGPoint(x: x0 + ih + gap - 10 * k, y: base)
    if let word { fillUnits(ctx, word.path, at: at, k: k, white) }
    if sting, let s = logoStop { logoStar(ctx, CGPoint(x: at.x + s.cx * k, y: at.y - s.cy * k), r: s.r * k) }
    if line, let l = logoLine {
        fillUnits(ctx, l.path, at: CGPoint(x: x0 + ih + gap - 10 * lineK, y: base + cap * 0.62 + 700 * lineK), k: lineK, rgb(0xFFFFFF, 0.78))
    }
    return box
}

/// lock and island are drawn into a phone screen's rect; the sting, the sign-off and the end card onto the whole frame.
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
    case .sting, .signoff, .endCard:
        // Tall frames keep the card above the apps' bottom bars (video.md: above 1400 of 1920); wide ones sit it a
        // little above the middle, as round 3's end card does. The App Preview's sign-off is over the Star Map
        // screen itself, so its lockup takes the clear sky between the top bar and the map (0.12 to 0.26 of the
        // height), where no song's name is.
        let tall = h > w
        let s = w > h ? h * 0.95 : min(w, h * 0.5625), cx = r.midX
        let midY = r.minY + h * (k == .signoff ? 0.19 : tall ? 0.4 : 0.47)
        if k == .sting {
            // A5 as it lands (wordmark.md, round 3): bigger than the card's lockup and alone, so the cut to the
            // card reads as a new card, not as the arm and the star taken away.
            logo(ctx, centre: CGPoint(x: cx, y: midY), cap: s * (tall ? 0.07 : 0.082), line: false, sting: true)
            break
        }
        // Plain A with its line; on the end card, Apple's badge under it and the price line, as one group.
        let cap = s * 0.0624
        let bh = k == .endCard && badge != nil ? (tall ? h * 0.045 : h * 0.09) : 0
        let air = bh * 0.8, under = bh > 0 ? air + bh * 1.5 + bh * 0.36 : 0
        let size = logo(nil, centre: .zero, cap: cap, line: true)
        let box = logo(ctx, centre: CGPoint(x: cx, y: midY - (size.height + under) / 2 + size.height / 2), cap: cap, line: true)
        if bh > 0, let b = badge {
            // Apple's artwork as it is: flat, still, no glow, subordinate to the lockup. 9% of a 16:9 frame's
            // height (97 px at 1080), 4.5% of a 9:16 frame's (86 px at 1920); clear space a quarter of its height.
            let bw = bh * 119.66407 / 40, top = box.maxY + air
            drawImage(ctx, b, in: CGRect(x: cx - bw / 2, y: top, width: bw, height: bh))
            text(ctx, "Free to start, on iPhone, iPad and Mac", cx, top + bh * 1.5, font(bh * 0.3), rgb(0xFFFFFF, 0.6), align: 0.5)
        }
    }
}

func drawFrame(_ ctx: CGContext, _ r: CGRect, _ f: Fill, wide: Bool, radius: Double) {
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)); ctx.clip()
    night(ctx, r)
    let top = r.minY + r.height * (wide ? 0.24 : f.social ? 0.235 : 0.156)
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
            if f.edge { stroke(ctx, screenEdge(d), rgb(0xFFFFFF, 0.22), 0.4) }
            area = d
        } else {
            if let name = f.shot, let s = shot(name) {
                let k = max(r.width / s.w, r.height / s.h)
                drawShot(ctx, s, crop: CGRect(x: 0, y: 0, width: s.w, height: s.h),
                         in: CGRect(x: r.midX - s.w * k / 2, y: r.midY - s.h * k / 2, width: s.w * k, height: s.h * k))
                if f.dim > 0 { fillRect(ctx, r, rgb(0x000000, f.dim)) }
            }
            drawSketch(ctx, r, k)
        }
    } else if let name = f.shot, let s = shot(name) {
        var crop = f.crop ?? CGRect(x: 0, y: 0, width: s.w, height: s.h)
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
        case .sink(let from, let scale, let bg):
            crop = CGRect(x: crop.minX, y: max(crop.minY, from), width: crop.width, height: crop.maxY - max(crop.minY, from))
            let sw = r.width * scale, sh = sw * crop.height / crop.width
            d = CGRect(x: r.midX - sw / 2, y: r.maxY - sh, width: sw, height: sh)
            if let bg { fillRect(ctx, r, rgb(bg)) } else if let ext = edgeExtension(s, crop: crop, frame: r, screen: d) { drawImage(ctx, ext, in: r) }
            drawShot(ctx, s, crop: crop, in: d)
        case .onSky(let from, let width, let top):
            crop = CGRect(x: crop.minX, y: max(crop.minY, from), width: crop.width, height: crop.maxY - max(crop.minY, from))
            if let wash = skyWash(r) { drawImage(ctx, wash, in: r) }
            let sw = r.width * width, sh = sw * crop.height / crop.width
            d = CGRect(x: r.midX - sw / 2, y: r.minY + r.height * top, width: sw, height: sh)
            let edge = CGPath(roundedRect: d, cornerWidth: sw * 0.07, cornerHeight: sw * 0.07, transform: nil)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -r.width * 0.012), blur: r.width * 0.06, color: rgb(0x000000, 0.55))
            ctx.addPath(edge); ctx.setFillColor(rgb(0x000000)); ctx.fillPath()
            ctx.restoreGState()
            ctx.saveGState(); ctx.addPath(edge); ctx.clip(); drawShot(ctx, s, crop: crop, in: d); ctx.restoreGState()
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
            if f.edge { stroke(ctx, screenEdge(d), rgb(0xFFFFFF, 0.22), 0.4) }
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
    }
    if f.dim > 0 && f.sketch == nil { fillRect(ctx, r, rgb(0x000000, f.dim)) }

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
        case .paint(let z, let hex):
            let a = map(z.minX, z.minY), b = map(z.maxX, z.maxY)
            fillRect(ctx, CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y), rgb(hex))
        }
    }
    // The caption, big, in the face, set straight on the picture: no band, no plate, no glow behind it (Nick, twice:
    // "directly on the background or ... some very subtle drop shadow"). The only help is that shadow, soft, low and
    // faint. 16:9: the lower fifth. 9:16: under the apps' top bar, clear of their bottom fifth. App Preview: on the sky
    // above the screen (capAt).
    if !f.caption.isEmpty {
        let size = r.width * (wide ? 0.05 : f.social ? 0.084 : 0.072)
        let cf = face(size), lh = size * 1.06
        let ls = captionLines(f.caption, cf, r.width * (f.capWidth ?? (wide ? 0.8 : 0.86)))
        let at = f.capAt ?? (wide ? 0.85 : 0.2)
        let c = CGPoint(x: r.midX, y: r.minY + r.height * at)
        let bh = Double(ls.count) * lh
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.04), blur: size * 0.14, color: rgb(0x000000, 0.4))
        var y = c.y - bh / 2 + (lh - size) / 2
        for l in ls {
            text(ctx, l, r.midX, y, cf, white, align: 0.5)
            y += lh
        }
        ctx.restoreGState()
    }
    ctx.restoreGState()
}

/// A filled frame's format, in grey on the page just under the frame's right corner, so nothing sits on the picture.
func formatLabel(_ ctx: CGContext, _ s: String, right: Double, below: Double) {
    text(ctx, s, right, below + 1.6, font(6.2, 0.3), ink3, align: 1)
}

func filledLines(_ ctx: CGContext, _ f: Fill, x: Double, y: Double, most: Int = 4) {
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
    for (label, s, n) in [("On screen", f.onScreen, most), ("Notes", f.notes, most)] {
        y += 3
        text(ctx, label, x, y, font(6.3, 0.3), ink2); y += 9
        let ls = lines(s, body, panelW)
        if ls.count > n { print("too long (\(ls.count) lines): \(s)") }
        for l in ls.prefix(n) { text(ctx, l, x, y, body, ink); y += lh }
    }
}

// --- The v2 boards (2026-11-29): sell the app to someone scrolling who has never heard of it ------------------------
// Nick on the merged boards: no black bars, the picture fills the frame; far more of the app; the drop has to show
// what Starhop is for; clear to a non-captive audience in a second. So: one idea a beat, a hook in the first second,
// the drop is a DJ transition being saved, and pieces of the real interface float in the galaxy as glass
// (frames.py). Every name is the demo library's; every word on a panel is the app's.

let sky = "phone/01-sky.png", route = "phone/02-route.png", song = "phone/03-song.png", booth = "phone/04-booth.png"
let oneSong = "phone/05-onesong.png", set = "phone/06-set.png", jot = "phone/07-jot-down.png"
let routeStars = [(238.0, 1402.0), (430.0, 1284.0), (624.0, 1248.0), (814.0, 1232.0), (966.0, 1154.0)]  // Velvet Static to Tidewater
let pathFromHere = (308.0, 832.0), mixedIn = (600.0, 2166.0), jotSave = (1051.0, 301.0), jotFlame4 = (480.0, 949.0)
let mixesInto = (251.0, 2208.0)

let cHook = "What do you play next?", cWhy = "See what fits, and why", cSave = "Save it in seconds"
let cNever = "Never lose a mix that worked", cMapped = "Your transitions, mapped", cPath = "Find the way to any request"
let cBooth = "Your next mix, mid-set", cPlan = "Plan the set, check every mix", cEvery = "On iPhone, iPad and Mac, in sync"
let cNext = "Know what to play next", cLeads = "See where every song leads"

func pv(_ name: String, tall: Bool = false) -> String { "previz/v2/\(name)-\(tall ? "9x16" : "16x9").png" }
func space(_ name: String, tall: Bool = false, dim: Double = 0, sketch: Sketch? = nil, marks: [Mark] = [], caption: String = "",
           new: Bool = false, at: Double? = nil, _ onScreen: String, _ notes: String) -> Fill {
    Fill(shot: pv(name, tall: tall), place: .bleed, dim: dim, sketch: sketch, marks: marks, caption: caption, newCaption: new,
         capAt: at, social: tall, onScreen: onScreen, notes: notes)
}

// The trailer, 16:9, the whole song: the question, the answer, the save on the drop, then what the map does with it.
var trailerV2 = trailer.filter { !$0.spare }
let trailerV2Fills: [Fill] = [
    space("hook", caption: cHook, new: true, "Close on one star in the galaxy. Its song card floats beside it: Velvet Static, 12A, 127 BPM, Now.",
          "The hook, on frame one: a DJ's question, the app's answer to come. A slow push."),
    space("trynext", caption: cWhy, new: true, "Try Next: three songs that follow well, each with how well. Dashed lines reach their stars.",
          "The panel is the song page's own. The best one shows its reasons: tempo, key, energy."),
    space("pick", caption: cWhy, "Dovetail picked: two cards, Now and Next, and the mix check on the dashed line between them.",
          "The chill's last turn: two songs, one question left. Will it work?"),
    space("mix", "Low along the line: the blend runs from Velvet Static towards Dovetail as the camera glides.",
          "The mix itself, played. One eased move over both bars."),
    space("jot-type", caption: cSave, new: true, "Jot a Transition floats in: \u{201C}Velvet Static > Dove\u{201D} typed.",
          "The turn at 9. One line of typing fills both songs."),
    space("jot-picked", caption: cSave, "Both songs filled: Relative, \u{2248}+0.8%. The flames wait.", "Cut on the downbeat."),
    space("jot-flames", caption: cSave, "Flames fill, one per beat: three.", "Riding the build."),
    space("jot-save", caption: cSave, "Five flames, the note typed. Save glows gold.", "The last bar before the drop: Save is the button the drop presses."),
    space("saved", caption: cNever, new: true, "Saved. The gold hop snaps from Velvet Static to Dovetail; the card lands with its flames.",
          "THE DROP. The product in one frame: a mix that worked, kept. It reads with the sound off."),
    space("line", caption: cNever, "The camera pulls back from the gold line; stars around it take their names.", "One move across the bar."),
    space("map", caption: cMapped, new: true, "The whole map: every song a star, every mix you've played a line, names on the stars.",
          "Your library, mapped. The key-wheel colours wash across the disc."),
    space("map-top", caption: cMapped, "Higher, turning: the gold line small in a galaxy of them.", "Still rising, on the kick."),
    space("request", caption: cPath, new: true, at: 0.3, "Request: \u{201C}Tidewater\u{201D} typed. Velvet Static is Now; Tidewater rings across the map.",
          "The turn at 17. The problem every DJ knows: get there from here."),
    space("route", caption: cPath, at: 0.3, "The path lights hop by hop, keys stepping down: 12A, 11A, 10A, 9A, 8A. Path to Tidewater, 4 hops.",
          "The hops land on the beat. The keys on the labels are the reason it works."),
    space("booth", caption: cBooth, new: true, "Booth: Now Last Tram Home, big. Up Next Low Orbit, out 4:48, in 0:16, three flames, the note.",
          "What you need mid-set, readable at arm's length."),
    space("mixed", caption: cBooth, "Mixed In pressed: Low Orbit is Now, Glasshouse is next, 2 hops to go.",
          "The press on beat 1; the gold moves on beat 3."),
    space("set", caption: cPlan, new: true, "A set lifts out of the disc: Friday at Kiln, five songs, named and keyed.", "The re-cut point at 21."),
    space("set-check", caption: cPlan, "Every mix checked: gold hops between them, each with its key step, tempo and flames.",
          "One hop a beat."),
    space("orbit", caption: cEvery, new: true, "A slow orbit of the whole galaxy, the gold path traced across it.",
          "No devices: the words carry it. Sync ships in 1.0."),
    space("top", marks: [.pullOut(0.1)], "The camera rises off the disc.", "One long move from here to the end."),
    space("top", dim: 0.3, "The galaxy settles and dims a little, making room.", "The phrase at 25 turns down."),
    space("wordmark", sketch: .sting, "The sign-off, A5: One hop lit, the name in, its r a bare stem. A star climbs out of the r drawing the arm, flies over \u{201C}hop\u{201D} and lands as the full stop.",
          "Cut in on bar 26's downbeat; the star climbs on beat 2 and lands on beat 4. The arm and the star live only here."),
    space("endcard", sketch: .endCard, "The end card, plain A: One hop, Starhop and Know what to play next. The App Store badge under it.",
          "The cut on bar 27's downbeat, the ring-out's first beat. Holds 2.5 s; the card fades at 52 s. The badge never moves or glows."),
]
for i in trailerV2.indices { trailerV2[i].fill = trailerV2Fills[i] }

// The social cut, 9:16, 23.8 s on its own clock: the hook on the Jot card, the save on the drop at 1.9 s.
func cutPanel(_ bars: ClosedRange<Int>) -> Panel {
    let start = t(Double(bars.lowerBound))
    return Panel(bars: bars, start: start, end: t(Double(bars.upperBound + 1)), previewStart: start - t(12))
}
var socialV2 = [cutPanel(12...12), cutPanel(13...13), cutPanel(14...15), cutPanel(16...16), cutPanel(17...17),
                cutPanel(18...18), cutPanel(19...19), cutPanel(20...20),
                Panel(bars: 25...25, start: t(25), end: t(26), label: "The G minor button", previewStart: t(21) - t(12)),
                Panel(bars: 26...28, start: t(26), end: t(25) + socialLength - (t(21) - t(12)), label: "The end card",
                      previewStart: t(22) - t(12))]
let socialV2Fills: [Fill] = [
    space("jot-flames", tall: true, caption: cNever, new: true,
          "Frame one: Jot a Transition, Velvet Static into Dovetail, the flames filling one a beat.",
          "The hook before anyone scrolls. The fifth flame and Save land on the bar's last beat."),
    space("saved", tall: true, caption: cNever, "Saved: the gold hop snaps between their stars, the card lands with five flames.",
          "THE DROP at 1.9 s, on the save."),
    space("map", tall: true, caption: cMapped, new: true, "The camera pulls back off the gold line into the whole map, names on the stars.",
          "One move over two bars."),
    space("trynext", tall: true, caption: cNext, new: true, "Try Next: what follows Velvet Static, and how well.", "Hard cut."),
    space("request", tall: true, caption: cPath, new: true, "Request: \u{201C}Tidewater\u{201D}, far across the map.",
          "The vocal hook at 9.52 s; the caption lands with it."),
    space("route", tall: true, caption: cPath, "The path lights, keys stepping down. Path to Tidewater, 4 hops.", "Hops on the beat."),
    space("booth", tall: true, caption: cBooth, new: true, "Booth: Now and Up Next, big, with the cue points and the note.", "Hard cut."),
    space("mixed", tall: true, caption: cBooth, "Mixed In: the gold moves on.", "The fill at 15.24 s: the press on its hits."),
    space("wordmark", tall: true, sketch: .sting, "The sign-off, A5, as the trailer's: the star climbs out of the r, flies over \u{201C}hop\u{201D} and lands as the full stop.",
          "Cut in on the button at 17.14 s; it lands on beat 4. Above the apps' bottom bars."),
    space("endcard", tall: true, sketch: .endCard, "The end card, plain A: One hop, Starhop and its line, the App Store badge, above the apps' bottom bars.",
          "The cut on the next downbeat, 19.05 s; the card holds as the ring-out fades and fades out at 23.8 s."),
]
for i in socialV2.indices { socialV2[i].fill = socialV2Fills[i] }

// The App Preview: the app itself, each caption where no app text is (the lead, 2026-11-29: no bands, clear space). Pro marked.
func app(_ shot: String, crop: CGRect? = nil, place: Place = .bleed, at: Double, width: Double? = nil, marks: [Mark] = [],
         caption: String = "", new: Bool = false, dim: Double = 0, sketch: Sketch? = nil, _ onScreen: String, _ notes: String) -> Fill {
    Fill(shot: shot, crop: crop, place: place, dim: dim, sketch: sketch, marks: marks, caption: caption, newCaption: new, capAt: at,
         capWidth: width, onScreen: onScreen, notes: notes, edge: false)
}
// v3 (Nick, twice: no plates, text straight on the picture): every screen floats on the app's own Star Map, out of
// focus, at 82% of the frame with even margins, and the caption sits on that sky above it. The status bar is cropped
// off; Booth has none, so its home-indicator strip goes instead, for the same height. The Star Map itself goes full
// bleed, its caption in the sky over the galaxy.
let floated = Place.onSky(from: 150, width: 0.82, top: 0.185)
let boothCrop = CGRect(x: 0, y: 0, width: 1206, height: 2472)
let capSky = 0.094
var previewV2 = preview.filter { !$0.spare }
let previewV2Fills: [Fill] = [
    app(jot, place: floated, at: capSky, caption: cNever, new: true,
        "Jot a Transition, filled: Velvet Static into Dovetail, Relative, four flames, the note. The keyboard is down.",
        "The poster frame: what Starhop is for, in one screen. The caption on the sky above the sheet."),
    app(jot, place: floated, at: capSky, marks: [.tap(jotFlame4.0, jotFlame4.1)], caption: cNever, "The flames: four.",
        "The tap on the downbeat."),
    app(jot, place: floated, at: capSky, marks: [.tap(jotSave.0, jotSave.1)], caption: cNever, "Save. The sheet answers Saved.",
        "The Saved state, Save turned to a checkmark, still needs its capture: one tap on the shots simulator."),
    app(song, place: floated, at: capSky, caption: cNext, new: true, "Glasshouse's page: key, tempo, energy, length.", "Hard cut into the build."),
    app(song, place: floated, at: capSky, marks: [.zoom(CGRect(x: 40, y: 2040, width: 1130, height: 560))], caption: cNext,
        "Scroll to Mixes Into: the mixes that worked from here, with flames, and Try Next under them.", "One move across the bar."),
    app(song, place: floated, at: capSky, marks: [.tap(mixesInto.0, mixesInto.1)], caption: cNext, "A tap on Low Orbit.",
        "The tap on beat 3; the drop answers it."),
    app(sky, at: 0.18, caption: cMapped, new: true, "The Star Map: every song a star, every mix a line.", "THE DROP. Hard cut on bar 13."),
    app(oneSong, place: floated, at: capSky, caption: cLeads, new: true, "One Song: Glasshouse in the middle, what leads in above, what it leads into below.",
        "Hard cut."),
    app(route, place: floated, at: capSky, marks: [.tap(pathFromHere.0, pathFromHere.1)], caption: cPath + " (Pro)", new: true,
        "Velvet Static's card, and Path From Here.", "Pro, marked, as App Review asks."),
    app(route, place: floated, at: capSky, marks: [.bloom(routeStars)], caption: cPath + " (Pro)", "The path lights to Tidewater, star by star.",
        "The hops on the beat."),
    app(booth, crop: boothCrop, place: .onSky(from: 0, width: 0.82, top: 0.185), at: capSky, caption: cBooth + " (Pro)", new: true, "Booth: Now Low Orbit, Up Next with the cue points, the note, Mixed In.",
        "The turn at 17."),
    app(booth, crop: boothCrop, place: .onSky(from: 0, width: 0.82, top: 0.185), at: capSky, marks: [.tap(mixedIn.0, mixedIn.1)], caption: cBooth + " (Pro)", "Mixed In.", "The press on beat 1."),
    app(set, place: floated, at: capSky, caption: cPlan, new: true, "Friday at Kiln: the energy curve, every mix scored.", "Hard cut."),
    app(set, place: floated, at: capSky, marks: [.zoom(CGRect(x: 40, y: 760, width: 1130, height: 560))], caption: cPlan,
        "Close on the rows: key step, tempo, flames, how.", "Push in across the bar."),
    app(sky, at: 0.5, marks: [.pullOut(0.1)], dim: 0.55, sketch: .signoff, "The sky pulls back; plain A in the clear sky above the map: One hop, Starhop and its line.",
        "The ring-out; the whole frame fades by 28.2 s. No badge: the preview plays in the App Store. No A5: the store's frames end still."),
]
for i in previewV2.indices { previewV2[i].fill = previewV2Fills[i] }

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/marketing/store/storyboard")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
render(Board(file: "trailer", title: "Starhop trailer: storyboard",
             subtitle: "The whole song, 52 s. Each panel: 9:16 (1080 × 1920, TikTok, Reels, Shorts) and, under it, 16:9 (1920 × 1080, the site and YouTube). Draw only what changes.",
             panels: trailer, frameAspect: 1080.0 / 1920, frameName: "9:16", landscape: true, phone: false, cut: nil), to: out)
render(Board(file: "app-preview", title: "Starhop App Preview: storyboard",
             subtitle: "Bars 7 to 20 of the song (11.4 to 38.1 s), then 1.5 s of ring-out: 28.2 s, under the App Store's 30. iPhone, 886 × 1920. Panel times are the preview's own.",
             panels: preview, frameAspect: 886.0 / 1920, frameName: "886 × 1920", landscape: false, phone: true, cut: 7...20), to: out)
render(Board(file: "trailer-v3", title: "Starhop trailer, 16:9: v3",
             subtitle: "52 s, 1920 × 1080. The galaxy, with pieces of the app floating in it as glass. The drop is a mix being saved. Captions straight on the picture. Previz; Eevee after approval.",
             panels: trailerV2, frameAspect: 16.0 / 9, frameName: "16:9", landscape: false, phone: false, filled: true, cut: nil,
             rows: 2), to: out)
render(Board(file: "social-v3", title: "Starhop social cut, 9:16: v3",
             subtitle: "23.8 s, 1080 × 1920: the hook on frame one, the save on the drop at 1.9 s, the sign-off at 17.1 s. Words under the apps' top bar; their bottom fifth and right edge stay clear.",
             panels: socialV2, frameAspect: 1080.0 / 1920, frameName: "9:16", landscape: false, phone: false, filled: true, cut: nil,
             social: false, socialClock: true), to: out)
render(Board(file: "app-preview-v3", title: "Starhop App Preview: v3",
             subtitle: "28.2 s, 886 × 1920. The app itself, each screen on its own Star Map, each caption straight on that sky. Save, then know what's next, then the drop on the map. Pro marked. No badge.",
             panels: previewV2, frameAspect: 886.0 / 1920, frameName: "886 × 1920", landscape: false, phone: false, filled: true, cut: 7...20), to: out)

// FRAMES=<dir>: every v3 frame alone at its real size (ap-, tr-, so-NN.png), for checking captions against the picture.
if let dir = ProcessInfo.processInfo.environment["FRAMES"] {
    for (tag, panels, fw, fh) in [("ap", previewV2, 886.0, 1920.0), ("tr", trailerV2, 1920.0, 1080.0), ("so", socialV2, 1080.0, 1920.0)] {
    for (i, p) in panels.enumerated() {
        guard let f = p.fill else { continue }
        let bm = CGContext(data: nil, width: Int(fw), height: Int(fh), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        bm.translateBy(x: 0, y: fh); bm.scaleBy(x: 1, y: -1)
        drawFrame(bm, CGRect(x: 0, y: 0, width: fw, height: fh), f, wide: fw > fh, radius: 0)
        let url = URL(fileURLWithPath: dir).appending(path: String(format: "%@-%02d.png", tag, i + 1))
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, bm.makeImage()!, nil)
        CGImageDestinationFinalize(dest)
    }
    }
}
