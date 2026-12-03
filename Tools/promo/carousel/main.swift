// Carousel #1, "Will these two mix? The key wheel in 6 slides" (marketing's series, Instagram and TikTok photo mode),
// 1080 x 1350. Every picture is the app's own: the Star Map's Keys view (the sky banner's render of the demo library,
// Tools/storeshots/capture.sh --device banner) and Try Next on a song page (the store's raw frame). A slide lights the
// keys its words name by dimming the rest of the wheel; nothing is drawn behind a caption (a faint shadow at most).
// The facts follow StarhopCore's MixCheckFactors: same key 1.0, one step or the other letter 0.9; tempo full to 2%,
// half at 6%. "The key wheel", never the trademarked name.
//
// The wheel: the candidate's Mac Debug build, headless, with the demo library in its container's tmp/StarhopDemo
// (lib.sh's ss_install_demo), `open -g -n -W Starhop.app --args -StarhopScratch YES -StarhopDemoStore YES
// -StarhopNoTips YES -StarhopSkyBanner car-wheel.png -StarhopSkyBannerSize 3200x3200 -StarhopSkyBannerScale 4.6
// -StarhopSkyBannerView keys -StarhopSkyBannerInsets 0.08,0.08,0.08,0.08`; its centre and rings measured on it.
//
// Carousel #2, "DJ basics: what the letters and numbers mean" (SET=basics): the same kit, with the second image a song
// page (the store's raw 03-song, Glasshouse: 9A, E minor, 124 BPM) in place of Try Next.
//
//   swiftc -O -o build/promo/carousel Tools/promo/carousel/main.swift
//   WHEEL_CX=1600 WHEEL_CY=1600 WHEEL_RA=442 WHEEL_RB=1206 build/promo/carousel build/storeshots/raw/banner/car-wheel.png \
//     build/storeshots/pages/raw/phonemax/13-trynext.png docs/design/wordmark/final/starhop-wordmark-night-64pt@3x.png \
//     build/identity/icon-1024.png build/video/episodes/carousel-1
import AppKit
import CoreImage
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 6 else { fatalError("usage: carousel <wheel.png> <trynext.png> <wordmark.png> <icon.png> <out dir>") }
let W = 1080, H = 1350
let Wd = Double(W), Hd = Double(H)
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func load(_ path: String) -> CGImage {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("missing \(path)") }
    return img
}
let wheel = load(args[1]), tryNext = load(args[2]), wordmark = load(args[3]), icon = load(args[4])
let outDir = args[5]

// The caption face, as the store frames and App Previews set it.
let faceURL = URL(fileURLWithPath: "Tools/promo/face/fonts/Starhop-Semibold.otf")
guard let descs = CTFontManagerCreateFontDescriptorsFromURL(faceURL as CFURL) as? [CTFontDescriptor], let faceDesc = descs.first
else { fatalError("Starhop Semibold isn't built") }
func face(_ size: Double) -> CTFont { CTFontCreateWithFontDescriptor(faceDesc, size, nil) }

let night = CGColor(srgbRed: 6 / 255, green: 9 / 255, blue: 17 / 255, alpha: 1)
let ink1 = CGColor(srgbRed: 232 / 255, green: 236 / 255, blue: 244 / 255, alpha: 1)

func canvas() -> CGContext {
    let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: sRGB,
                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    // y-down.
    c.translateBy(x: 0, y: Hd); c.scaleBy(x: 1, y: -1)
    c.setFillColor(night); c.fill(CGRect(x: 0, y: 0, width: Wd, height: Hd))
    return c
}
/// Draws img's `src` rect (its pixels, y-down) into `dst` (y-down), right way up.
func draw(_ c: CGContext, _ img: CGImage, src: CGRect, dst: CGRect, alpha: Double = 1) {
    guard let cut = img.cropping(to: src) else { return }
    c.saveGState(); c.setAlpha(alpha)
    c.translateBy(x: dst.minX, y: dst.maxY); c.scaleBy(x: 1, y: -1)
    c.interpolationQuality = .high
    c.draw(cut, in: CGRect(x: 0, y: 0, width: dst.width, height: dst.height))
    c.restoreGState()
}

// MARK: - Type

func lineWidth(_ s: String, _ f: CTFont) -> Double {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: f]))
    return CTLineGetTypographicBounds(line, nil, nil, nil)
}
/// Breaks at words into lines no wider than `maxW`, balanced: the fewest lines, then the most even.
func lines(_ s: String, _ f: CTFont, maxW: Double) -> [String] {
    let words = s.split(separator: " ").map(String.init)
    func greedy(_ limit: Double) -> [String] {
        var out: [String] = [], cur = ""
        for w in words {
            let t = cur.isEmpty ? w : cur + " " + w
            if lineWidth(t, f) <= limit || cur.isEmpty { cur = t } else { out.append(cur); cur = w }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
    let base = greedy(maxW)
    var best = base, lo = maxW * 0.5
    // Narrow the measure while the line count holds, so the lines even out.
    var limit = maxW
    while limit > lo {
        limit -= 4
        let t = greedy(limit)
        if t.count != base.count { break }
        best = t
    }
    lo = 0
    return best
}
/// A caption centred on `cx`, its first baseline at `y`, straight on the picture with a faint shadow; a run in
/// `accent` words is set in that colour. Returns the last baseline.
@discardableResult
func caption(_ c: CGContext, _ s: String, size: Double, cx: Double = Wd / 2, y: Double, maxW: Double = Wd * 0.84,
             colour: CGColor = ink1, lineHeight: Double = 1.12) -> Double {
    let f = face(size)
    var by = y
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -size * 0.04), blur: size * 0.16, color: CGColor(gray: 0, alpha: 0.45))
    for l in lines(s, f, maxW: maxW) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: l, attributes: [.font: f, .foregroundColor: colour]))
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        c.saveGState()
        c.translateBy(x: cx - w / 2, y: by); c.scaleBy(x: 1, y: -1)
        c.textPosition = .zero
        CTLineDraw(line, c)
        c.restoreGState()
        by += size * lineHeight
    }
    c.restoreGState()
    return by - size * lineHeight
}

// MARK: - The wheel

/// The banner's wheel: its centre and the radii of its two rings of key codes, in the banner's pixels, measured on
/// the render (A codes inside, B codes outside). Angles: 12 at the top, 3 at the right, 30° a step, clockwise.
struct Wheel { let cx, cy, rA, rB: Double }
let geo = Wheel(
    cx: Double(ProcessInfo.processInfo.environment["WHEEL_CX"].flatMap(Double.init) ?? Double(wheel.width) / 2),
    cy: Double(ProcessInfo.processInfo.environment["WHEEL_CY"].flatMap(Double.init) ?? Double(wheel.height) / 2),
    rA: Double(ProcessInfo.processInfo.environment["WHEEL_RA"].flatMap(Double.init) ?? 400),
    rB: Double(ProcessInfo.processInfo.environment["WHEEL_RB"].flatMap(Double.init) ?? 1100))
func angle(_ n: Int) -> Double { (-90 + 30 * Double(n % 12)) * .pi / 180 }
/// A key's sector: inner (A) from a little inside the A codes to halfway out, outer (B) from there to past the B codes.
struct Key { let n: Int; let b: Bool }
func band(_ k: Key) -> (Double, Double) {
    let mid = (geo.rA + geo.rB) / 2 - (geo.rB - geo.rA) * 0.05
    return k.b ? (mid, geo.rB * 1.09) : (geo.rA * 0.55, mid)
}

/// The mask of lit sectors, in the destination's pixels: white where lit, soft at the edges.
func sectorMask(_ keys: [Key], src: CGRect, dst: CGRect, soft: Double) -> CGImage {
    let m = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W, space: CGColorSpaceCreateDeviceGray(),
                      bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    m.translateBy(x: 0, y: Hd); m.scaleBy(x: 1, y: -1)
    m.setFillColor(gray: 0, alpha: 1); m.fill(CGRect(x: 0, y: 0, width: Wd, height: Hd))
    let k = dst.width / src.width
    func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: dst.minX + (x - src.minX) * k, y: dst.minY + (y - src.minY) * k) }
    let centre = p(geo.cx, geo.cy)
    m.setFillColor(gray: 1, alpha: 1)
    for key in keys {
        let (r0, r1) = band(key)
        let a = angle(key.n), half = 15.0 * .pi / 180
        let path = CGMutablePath()
        path.addArc(center: centre, radius: r1 * k, startAngle: a - half, endAngle: a + half, clockwise: false)
        path.addArc(center: centre, radius: r0 * k, startAngle: a + half, endAngle: a - half, clockwise: true)
        path.closeSubpath()
        m.addPath(path); m.fillPath()
    }
    let sharp = m.makeImage()!
    let ci = CIImage(cgImage: sharp).clampedToExtent().applyingGaussianBlur(sigma: soft).cropped(to: CGRect(x: 0, y: 0, width: Wd, height: Hd))
    let ctx = CIContext(options: [.workingColorSpace: CGColorSpaceCreateDeviceGray()])
    let out = ctx.createCGImage(ci, from: CGRect(x: 0, y: 0, width: Wd, height: Hd), format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())!
    return out
}

/// The wheel's `src` rect drawn into `dst`, dimmed to `dim` except the lit keys; `fadeR` feathers the picture's edge
/// into the night so no rectangle shows.
func drawWheel(_ c: CGContext, src: CGRect, dst: CGRect, lit: [Key], dim: Double = 0.26) {
    draw(c, wheel, src: src, dst: dst)
    if !lit.isEmpty {
        let mask = sectorMask(lit, src: src, dst: dst, soft: dst.width / src.width * 34)
        // Dim everything, then put the lit sectors back at full.
        c.saveGState(); c.setFillColor(night.copy(alpha: 1 - dim)!); c.fill(dst); c.restoreGState()
        c.saveGState()
        // The mask is y-up in CG's clip: flip into the image's space.
        c.translateBy(x: 0, y: Hd); c.scaleBy(x: 1, y: -1)
        c.clip(to: CGRect(x: 0, y: 0, width: Wd, height: Hd), mask: mask)
        c.translateBy(x: 0, y: Hd); c.scaleBy(x: 1, y: -1)
        draw(c, wheel, src: src, dst: dst)
        c.restoreGState()
    }
}
/// The edges of a picture fade into the night: `top`, `bottom` in pixels of the canvas.
func feather(_ c: CGContext, top: Double, height: Double, up: Bool) {
    let g = CGGradient(colorsSpace: sRGB, colors: [night, night.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
    let a = CGPoint(x: 0, y: up ? top : top + height), b = CGPoint(x: 0, y: up ? top + height : top)
    c.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation])
}

func save(_ c: CGContext, _ name: String) {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    // No alpha (the night is opaque).
    let img = c.makeImage()!
    let flat = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: sRGB,
                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    flat.draw(img, in: CGRect(x: 0, y: 0, width: Wd, height: Hd))
    CGImageDestinationAddImage(dest, flat.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print(url.path)
}

// MARK: - The slides

let capSize = 66.0, capTop = 150.0
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

// The whole wheel, its ring of codes just inside the slide's sides, under the caption.
let wholeR = geo.rB * 1.16
let wholeSrc = CGRect(x: geo.cx - wholeR, y: geo.cy - wholeR, width: wholeR * 2, height: wholeR * 2)
let wholeDst = CGRect(x: Wd / 2 - 505, y: 320, width: 1010, height: 1010)
// Close on the 8 sector (lower left): centred `r` out along 8's angle, `w` of the render's pixels wide, so the app's own
// key codes read at a phone's size.
let closeDst = CGRect(x: 0, y: 300, width: Wd, height: Hd - 300)
func corner(r: Double, w: Double, n: Int = 8) -> CGRect {
    let a = angle(n)
    let cx = geo.cx + cos(a) * r, cy = geo.cy + sin(a) * r
    let h = w * closeDst.height / closeDst.width
    return CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
}
let innerClose = corner(r: geo.rA * 1.2, w: geo.rB * 0.98)
let bothClose = corner(r: (geo.rA + geo.rB) / 2 * 0.96, w: geo.rB * 1.12)
/// A close-up's edges go to the night: a soft spotlight round the lit keys, so a name near the frame's edge fades
/// out whole rather than being cut by it, then the top under the caption.
func closeFeather(_ c: CGContext) {
    let centre = CGPoint(x: Wd / 2, y: closeDst.midY + 20)
    let g = CGGradient(colorsSpace: sRGB, colors: [night.copy(alpha: 0)!, night.copy(alpha: 0.55)!, night] as CFArray,
                       locations: [0, 0.6, 1])!
    c.saveGState(); c.clip(to: closeDst)
    c.drawRadialGradient(g, startCenter: centre, startRadius: Wd * 0.34, endCenter: centre, endRadius: Wd * 0.66,
                         options: [.drawsAfterEndLocation])
    c.restoreGState()
    // The sides, where the round light is weakest: 180 pt to the night.
    let side = CGGradient(colorsSpace: sRGB, colors: [night, night.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(side, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 180, y: 0), options: [])
    c.drawLinearGradient(side, start: CGPoint(x: Wd, y: 0), end: CGPoint(x: Wd - 180, y: 0), options: [])
    feather(c, top: 300, height: 150, up: true)
}

/// The lockup: the icon and the night wordmark, centred, its top at `top`. Returns the icon's height.
@discardableResult
func lockup(_ c: CGContext, top ly: Double, ih: Double = 150) -> Double {
    let ww = ih * Double(wordmark.width) / Double(wordmark.height) * 0.62
    let wh = ww * Double(wordmark.height) / Double(wordmark.width), gap = ih * 34 / 150
    let total = ih + gap + ww, x0 = Wd / 2 - total / 2
    draw(c, icon, src: CGRect(x: 0, y: 0, width: icon.width, height: icon.height), dst: CGRect(x: x0, y: ly, width: ih, height: ih))
    draw(c, wordmark, src: CGRect(x: 0, y: 0, width: wordmark.width, height: wordmark.height),
         dst: CGRect(x: x0 + ih + gap, y: ly + ih / 2 - wh / 2, width: ww, height: wh))
    return ih
}
let ink2 = CGColor(srgbRed: 165 / 255, green: 171 / 255, blue: 184 / 255, alpha: 1)

if ProcessInfo.processInfo.environment["SET"] == "basics" {
    // Glasshouse's song page (the 6.9" iPhone's raw frame, 1320 wide, 3 px a point): its stat strip's four columns
    // and the rows round it, in the frame's pixels. Measured on 03-song.
    let song = tryNext
    let stripTop = 1560.0, stripBottom = 1800.0
    let col = [(0.0, 355.0), (355.0, 660.0), (660.0, 965.0), (965.0, 1320.0)]   // key, BPM, energy, length
    /// The song page's `src` drawn into `dst`, with every stat column but `keep` dimmed to the night.
    func page(_ c: CGContext, src: CGRect, dst: CGRect, keep: Set<Int>) {
        draw(c, song, src: src, dst: dst)
        let k = dst.width / src.width
        for (i, (x0, x1)) in col.enumerated() where !keep.contains(i) {
            let r = CGRect(x: dst.minX + (x0 - src.minX) * k, y: dst.minY + (stripTop - src.minY) * k,
                           width: (x1 - x0) * k, height: (stripBottom - stripTop) * k).intersection(dst)
            c.saveGState(); c.setFillColor(night.copy(alpha: 0.78)!); c.fill(r); c.restoreGState()
        }
    }
    do { // 1: the song, its key and BPM picked out.
        let c = canvas()
        // From the title to under the stat strip's labels, stopping above "All estimates…".
        let src = CGRect(x: 60, y: 1100, width: 1200, height: 700)
        let dst = CGRect(x: 0, y: 440, width: Wd, height: 700 * Wd / 1200)
        page(c, src: src, dst: dst, keep: [0, 1])
        feather(c, top: dst.minY, height: 40, up: true); feather(c, top: dst.maxY - 60, height: 60, up: false)
        caption(c, "What do 9A and 124 mean? DJ basics, for beginners.", size: capSize, y: capTop)
        save(c, "1-what.png")
    }
    do { // 2: BPM, close.
        let c = canvas()
        // The key and BPM columns only, so nothing is cut at the edge.
        let src = CGRect(x: 20, y: 1560, width: 660, height: 230)
        let dst = CGRect(x: 0, y: 600, width: Wd, height: 230 * Wd / 660)
        page(c, src: src, dst: dst, keep: [1])
        feather(c, top: dst.minY, height: 30, up: true); feather(c, top: dst.maxY - 30, height: 30, up: false)
        caption(c, "124 is the BPM: beats per minute. How fast the song is.", size: capSize, y: capTop)
        save(c, "2-bpm.png")
    }
    /// The close-ups' sides and foot to the night, wider than #1's: a name near an edge fades out whole.
    func edges(_ c: CGContext) {
        // Top and foot fade a name evenly, so they can be deep; a side fade would slice a name, so the framing keeps
        // the sides clear (BASICS_R, BASICS_W) and the sides only soften the picture's own edge.
        let g = CGGradient(colorsSpace: sRGB, colors: [night, night, night.copy(alpha: 0)!] as CFArray, locations: [0, 0.4, 1])!
        c.drawLinearGradient(g, start: CGPoint(x: 0, y: Hd), end: CGPoint(x: 0, y: Hd - 280), options: [])
        c.drawLinearGradient(g, start: CGPoint(x: 0, y: 300), end: CGPoint(x: 0, y: 560), options: [])
        let side = CGGradient(colorsSpace: sRGB, colors: [night, night.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
        c.drawLinearGradient(side, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 90, y: 0), options: [])
        c.drawLinearGradient(side, start: CGPoint(x: Wd, y: 0), end: CGPoint(x: Wd - 90, y: 0), options: [])
    }
    let env = ProcessInfo.processInfo.environment
    let nineBoth = corner(r: (geo.rA + geo.rB) / 2 * (Double(env["BASICS_R"] ?? "") ?? 0.9), w: geo.rB * (Double(env["BASICS_W"] ?? "") ?? 1.3), n: 9)
    do { // 3
        let c = canvas()
        drawWheel(c, src: nineBoth, dst: closeDst, lit: [Key(n: 9, b: false)])
        closeFeather(c); edges(c)
        caption(c, "9A is the key, as a spot on the key wheel.", size: capSize, y: capTop)
        save(c, "3-key.png")
    }
    do { // 4
        let c = canvas()
        drawWheel(c, src: wholeSrc, dst: wholeDst, lit: [])
        feather(c, top: 320, height: 90, up: true)
        caption(c, "The number is where it sits, 1 to 12, like hours on a clock.", size: capSize, y: capTop)
        save(c, "4-number.png")
    }
    do { // 5
        let c = canvas()
        drawWheel(c, src: nineBoth, dst: closeDst, lit: [Key(n: 9, b: false), Key(n: 9, b: true)])
        closeFeather(c); edges(c)
        caption(c, "The letter: A is minor, usually darker. B is major, usually brighter.", size: capSize, y: capTop)
        save(c, "5-letter.png")
    }
    do { // 6: next door, and the lockup.
        let c = canvas()
        let src = corner(r: (geo.rA + geo.rB) / 2 * 0.9, w: geo.rB * 1.3, n: 9)
        let dst = CGRect(x: 90, y: 330, width: Wd - 180, height: (Wd - 180) * src.height / src.width * 0.72)
        let s2 = CGRect(x: src.minX, y: src.minY + src.height * 0.14, width: src.width, height: src.height * 0.72)
        drawWheel(c, src: s2, dst: dst, lit: [Key(n: 8, b: false), Key(n: 9, b: false), Key(n: 10, b: false), Key(n: 9, b: true)])
        // Round its edges to the night, as the close-ups are.
        let g = CGGradient(colorsSpace: sRGB, colors: [night.copy(alpha: 0)!, night] as CFArray, locations: [0, 1])!
        let ctr = CGPoint(x: dst.midX, y: dst.midY)
        c.saveGState(); c.clip(to: dst.insetBy(dx: -2, dy: -2))
        c.drawRadialGradient(g, startCenter: ctr, startRadius: dst.width * 0.30, endCenter: ctr, endRadius: dst.width * 0.56, options: [.drawsAfterEndLocation])
        c.restoreGState()
        caption(c, "Next door on the wheel usually mixes: 9A into 8A, 10A or 9B.", size: capSize, y: capTop)
        let ly = 1010.0, ih = lockup(c, top: ly, ih: 130)
        // The Mac is listed everywhere (Nick, 2026-12-02: "report it as being on mac already").
        caption(c, "Every song's key and BPM. Free on iPhone, iPad and Mac.", size: 40, y: ly + ih + 80, colour: ink2)
        save(c, "6-next-door.png")
    }
    exit(0)
}

do { // 1
    let c = canvas()
    drawWheel(c, src: wholeSrc, dst: wholeDst, lit: [])
    feather(c, top: 320, height: 90, up: true)
    caption(c, "Will these two mix? Start with the key wheel.", size: capSize, y: capTop)
    save(c, "1-key-wheel.png")
}
do { // 2
    let c = canvas()
    drawWheel(c, src: innerClose, dst: closeDst, lit: [Key(n: 8, b: false)])
    closeFeather(c)
    caption(c, "Same number, same letter: same key. Always safe.", size: capSize, y: capTop)
    save(c, "2-same-key.png")
}
do { // 3
    let c = canvas()
    drawWheel(c, src: innerClose, dst: closeDst, lit: [Key(n: 7, b: false), Key(n: 8, b: false), Key(n: 9, b: false)])
    closeFeather(c)
    caption(c, "One step around the wheel: 8A into 7A or 9A. The classic move.", size: capSize, y: capTop)
    save(c, "3-one-step.png")
}
do { // 4
    let c = canvas()
    drawWheel(c, src: bothClose, dst: closeDst, lit: [Key(n: 8, b: false), Key(n: 8, b: true)])
    closeFeather(c)
    caption(c, "Same number, other letter: 8A into 8B. Minor to major, same notes.", size: capSize, y: capTop)
    save(c, "4-other-letter.png")
}

// Try Next on Slowmo Summer (9B, 114), the store's raw frame: its pixels per point and the rows' bands.
let tn = tryNext
let tnK = Double(tn.width) / 440  // the 6.9" iPhone is 440 pt wide
func tnRows(_ y0: Double, _ y1: Double, top: Double, c: CGContext) -> Double {
    let src = CGRect(x: 0, y: y0 * tnK, width: Double(tn.width), height: (y1 - y0) * tnK)
    let k = Wd / src.width
    let dst = CGRect(x: 0, y: top, width: Wd, height: src.height * k)
    draw(c, tn, src: src, dst: dst)
    return dst.maxY
}
do { // 5: two rows, a tempo that's smooth and one that needs a trick.
    let c = canvas()
    let rowsY0 = Double(ProcessInfo.processInfo.environment["TN_ROWS0"].flatMap(Double.init) ?? 558)
    let rowsY1 = Double(ProcessInfo.processInfo.environment["TN_ROWS1"].flatMap(Double.init) ?? 756)
    let rowsH = (rowsY1 - rowsY0) * tnK * Wd / Double(tn.width), top5 = 400 + (Hd - 400 - rowsH) / 2 - 40
    let bottom = tnRows(rowsY0, rowsY1, top: top5, c: c)
    feather(c, top: top5, height: 34, up: true); feather(c, top: bottom - 34, height: 34, up: false)
    caption(c, "Tempo matters as much as key. Within about 2% is smooth; past 6% you'll hear it.", size: capSize, y: capTop)
    save(c, "5-tempo.png")
}
do { // 6: Try Next with its header, and the lockup.
    let c = canvas()
    let y0 = Double(ProcessInfo.processInfo.environment["TN_HEAD0"].flatMap(Double.init) ?? 524)
    let y1 = Double(ProcessInfo.processInfo.environment["TN_HEAD1"].flatMap(Double.init) ?? 664)
    let bottom = tnRows(y0, y1, top: 470, c: c)
    feather(c, top: 470, height: 34, up: true); feather(c, top: bottom - 34, height: 34, up: false)
    caption(c, "Starhop's Try Next checks both and says why.", size: capSize, y: capTop)
    let ly = 1020.0, ih = lockup(c, top: ly)
    // FREE_LINE and SLIDE6 make another version of the line; the default lists the Mac, as everything now does.
    let free = ProcessInfo.processInfo.environment["FREE_LINE"] ?? "Free on iPhone, iPad and Mac."
    caption(c, free, size: 44, y: ly + ih + 92, colour: CGColor(srgbRed: 165 / 255, green: 171 / 255, blue: 184 / 255, alpha: 1))
    save(c, ProcessInfo.processInfo.environment["SLIDE6"] ?? "6-try-next.png")
}
