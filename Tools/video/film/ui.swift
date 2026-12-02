// What goes over the galaxy: the app's own pieces, the names on the stars, the captions, the logo. Drawn y-down in
// display light on the finished galaxy, in the app's own type (SF Pro, SF Mono, SF Symbols) and colours. Every name
// is the demo library's (Tools/storeshots/demo), every word the app's own.
//
// The film's one transition is the lens's: words and pieces come into focus and go out of it, as the sky does
// behind them. Nothing pops, bounces in or slides up from nowhere; where the app moves something (a rating set, a
// sheet raised, Up Next rising into Now) it moves as the app moves it, with the app's own springs.
import AppKit
import CoreText

/// One pixel of the 1080-wide frame, at whatever size this render is.
let p1 = Wd / 1080

// MARK: - Type

func sf(_ size: Double, _ weight: NSFont.Weight = .regular) -> CTFont { NSFont.systemFont(ofSize: size, weight: weight) as CTFont }
func sfMono(_ size: Double, _ weight: NSFont.Weight = .regular) -> CTFont { NSFont.monospacedSystemFont(ofSize: size, weight: weight) as CTFont }
func sfItalic(_ size: Double, _ weight: NSFont.Weight = .regular) -> CTFont {
    let f = NSFont.systemFont(ofSize: size, weight: weight)
    return (NSFont(descriptor: f.fontDescriptor.withSymbolicTraits(.italic), size: size) ?? f) as CTFont
}
func sfDigits(_ size: Double, _ weight: NSFont.Weight = .regular) -> CTFont { NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight) as CTFont }
let starhopFace: CTFont = {
    let url = URL(fileURLWithPath: "Tools/promo/face/fonts/Starhop-Semibold.otf")
    guard let d = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first
    else { fatalError("missing Tools/promo/face/fonts/Starhop-Semibold.otf") }
    return CTFontCreateWithFontDescriptor(d, 100, nil)
}()
func face(_ size: Double) -> CTFont { CTFontCreateCopyWithAttributes(starhopFace, size, nil, nil) }

func line(_ s: String, _ f: CTFont, _ c: RGB, _ a: Double = 1, tracking: Double = 0) -> CTLine {
    var attrs: [NSAttributedString.Key: Any] = [kCTFontAttributeName as NSAttributedString.Key: f,
                                                kCTForegroundColorAttributeName as NSAttributedString.Key: c.cg(a)]
    if tracking != 0 { attrs[kCTKernAttributeName as NSAttributedString.Key] = tracking }
    return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
}
func width(_ s: String, _ f: CTFont, tracking: Double = 0) -> Double { CTLineGetTypographicBounds(line(s, f, white, 1, tracking: tracking), nil, nil, nil) }

/// Text with its baseline at y; align 0 left, 0.5 centre, 1 right. Returns its width.
@discardableResult
func text(_ ctx: CGContext, _ s: String, _ x: Double, _ y: Double, _ f: CTFont, _ c: RGB, _ a: Double = 1, align: Double = 0,
          tracking: Double = 0) -> Double {
    let l = line(s, f, c, a, tracking: tracking)
    let w = CTLineGetTypographicBounds(l, nil, nil, nil)
    ctx.saveGState()
    ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    ctx.textPosition = CGPoint(x: x - w * align, y: y)
    CTLineDraw(l, ctx)
    ctx.restoreGState()
    return w
}
/// Words broken to a width, greedily, as the app's labels wrap.
func wrap(_ s: String, _ f: CTFont, _ maxW: Double) -> [String] {
    var out: [String] = [], cur = ""
    for w in s.split(separator: " ").map(String.init) {
        let next = cur.isEmpty ? w : cur + " " + w
        if width(next, f) > maxW && !cur.isEmpty { out.append(cur); cur = w } else { cur = next }
    }
    if !cur.isEmpty { out.append(cur) }
    return out
}

// MARK: - Images

func drawImage(_ ctx: CGContext, _ img: CGImage, in r: CGRect) {
    ctx.saveGState()
    ctx.translateBy(x: r.minX, y: r.maxY); ctx.scaleBy(x: 1, y: -1)
    ctx.interpolationQuality = .high
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: r.width, height: r.height))
    ctx.restoreGState()
}
func loadImage(_ path: String, max: Int? = nil) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
    if let max {
        return CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceThumbnailMaxPixelSize: max,
                                                           kCGImageSourceCreateThumbnailFromImageAlways: true] as CFDictionary)
    }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}

/// An SF Symbol in one colour, rendered at twice its size so it stays crisp; the size it draws at is its own.
struct Symbol { let img: CGImage; let size: CGSize }
var symbolCache: [String: Symbol] = [:]
func symbol(_ name: String, _ pt: Double, _ weight: NSFont.Weight = .regular, _ c: RGB) -> Symbol? {
    let key = "\(name)|\(Int(pt * 10))|\(weight.rawValue)|\(c.r),\(c.g),\(c.b)"
    if let s = symbolCache[key] { return s }
    guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
    let conf = NSImage.SymbolConfiguration(pointSize: pt, weight: weight)
        .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1)]))
    guard let img = base.withSymbolConfiguration(conf) else { return nil }
    let sz = img.size, k = 2.0
    let pw = Int((sz.width * k).rounded(.up)), ph = Int((sz.height * k).rounded(.up))
    guard let cg = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    let ns = NSGraphicsContext(cgContext: cg, flipped: false)
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ns
    img.draw(in: NSRect(x: 0, y: 0, width: Double(pw), height: Double(ph)))
    NSGraphicsContext.restoreGraphicsState()
    guard let out = cg.makeImage() else { return nil }
    let s = Symbol(img: out, size: sz)
    symbolCache[key] = s
    return s
}
/// Draws a symbol centred at c, scaled by k.
func drawSymbol(_ ctx: CGContext, _ s: Symbol?, centre c: CGPoint, scale k: Double = 1, alpha: Double = 1) {
    guard let s, alpha > 0.002 else { return }
    let w = s.size.width * k, h = s.size.height * k
    ctx.saveGState(); ctx.setAlpha(alpha)
    drawImage(ctx, s.img, in: CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h))
    ctx.restoreGState()
}
/// An image centred at c at its size times k.
func drawSprite(_ ctx: CGContext, _ img: CGImage, centre c: CGPoint, size: CGSize, scale k: Double = 1, alpha: Double = 1) {
    guard alpha > 0.002, k > 0.001 else { return }
    let w = size.width * k, h = size.height * k
    ctx.saveGState(); ctx.setAlpha(alpha)
    drawImage(ctx, img, in: CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h))
    ctx.restoreGState()
}

// MARK: - The layer, and the lens

/// The display-light frame everything is drawn on. `ctx` is where drawing goes now: the frame, or a piece being
/// drawn on its own so it can be taken out of focus as one.
final class Layer {
    var ctx: CGContext
    let px: UnsafeMutablePointer<UInt8>
    init(_ px: UnsafeMutablePointer<UInt8>) {
        self.px = px
        ctx = CGContext(data: px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: Hd); ctx.scaleBy(x: 1, y: -1)
    }

    /// Draws `body` as one piece: faded by alpha, scaled by k about its centre, moved by dy.
    func piece(alpha: Double, scale k: Double = 1, centre: CGPoint, dy: Double = 0, _ body: () -> Void) {
        if alpha <= 0.002 { return }
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.concatenate(CGAffineTransform(translationX: centre.x, y: centre.y + dy).scaledBy(x: k, y: k).translatedBy(x: -centre.x, y: -centre.y))
        body()
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    /// Draws `body` (which keeps inside `rect`) as one piece through the lens: out of focus by `blur` pixels (about a
    /// gaussian's sigma), faded, scaled about `centre`.
    func focus(alpha: Double, blur: Double, scale k: Double = 1, centre: CGPoint, rect: CGRect, _ body: () -> Void) {
        if alpha <= 0.002 { return }
        if blur < 0.3 { piece(alpha: alpha, scale: k, centre: centre, body); return }
        guard let (img, r) = offscreen(blur: blur, rect: rect, body) else { return }
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.concatenate(CGAffineTransform(translationX: centre.x, y: centre.y).scaledBy(x: k, y: k).translatedBy(x: -centre.x, y: -centre.y))
        drawImage(ctx, img, in: r)
        ctx.restoreGState()
    }

    /// Draws `body` as a pane the camera flies through: out of focus by `blur`, then summed over the frame's shutter,
    /// one sample per scale about `centre` (where the flight is heading), each at 1/n, so it streaks outward as it
    /// rushes past the lens: a zoom blur that is the motion itself, not an effect laid on it.
    func focusZoom(alpha: Double, blur: Double, scales: [Double], centre: CGPoint, rect: CGRect, _ body: () -> Void) {
        if alpha <= 0.002 || scales.isEmpty { return }
        guard let (img, r) = offscreen(blur: blur, rect: rect, body) else { return }
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setBlendMode(.plusLighter)
        for k in scales {
            ctx.saveGState()
            ctx.setAlpha(1 / Double(scales.count))
            ctx.concatenate(CGAffineTransform(translationX: centre.x, y: centre.y).scaledBy(x: k, y: k).translatedBy(x: -centre.x, y: -centre.y))
            drawImage(ctx, img, in: r)
            ctx.restoreGState()
        }
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    /// `body` drawn on its own and taken out of focus by `blur` pixels: the picture and where it goes.
    private func offscreen(blur: Double, rect: CGRect, _ body: () -> Void) -> (CGImage, CGRect)? {
        let m = (blur * 3.2 + 4).rounded(.up)
        let r = rect.insetBy(dx: -m, dy: -m).integral
        let w = Int(r.width), h = Int(r.height)
        guard w > 0, h > 0, let off = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: sRGB,
                                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        off.translateBy(x: 0, y: Double(h)); off.scaleBy(x: 1, y: -1)
        off.translateBy(x: -r.minX, y: -r.minY)
        let frame = ctx
        ctx = off
        body()
        ctx = frame
        // The shared blur (kit.swift), on the piece's premultiplied pixels, so its edges darken nothing.
        if blur >= 0.3 {
            let n = w * h * 4, bytes = off.data!.assumingMemoryBound(to: UInt8.self)
            let fl = UnsafeMutablePointer<Float>.allocate(capacity: n)
            defer { fl.deallocate() }
            for i in 0..<n { fl[i] = Float(bytes[i]) }
            blurRGBA(fl, w: w, h: h, sigma: blur)
            for i in 0..<n { bytes[i] = UInt8(max(0, min(255, fl[i] + 0.5))) }
        }
        guard let img = off.makeImage() else { return nil }
        return (img, r)
    }
}

/// A piece's way into focus and out of it, `t` seconds after it was asked in and `out` seconds after it was asked
/// out (negative: not yet): its alpha, blur in pixels, and scale.
struct Lens { var alpha, blur, scale: Double }
func lens(_ t: Double, out: Double = -1, blur b: Double = 22, inTime: Double = 0.5, outTime: Double = 0.4, grow: Double = 0.03) -> Lens {
    if t <= 0 { return Lens(alpha: 0, blur: b, scale: 1 + grow) }
    let i = Bezier(0.2, 0, 0, 1)(t / inTime)
    var l = Lens(alpha: clamp(t / (inTime * 0.6)), blur: b * (1 - i), scale: 1 + grow * (1 - i))
    l.alpha = Bezier(0.3, 0, 0.2, 1)(l.alpha)
    if out > 0 {
        let o = Bezier(0.5, 0, 0.75, 0)(out / outTime)
        l.alpha *= 1 - o; l.blur += b * 0.8 * o
    }
    return l
}

// MARK: - Names on the stars

enum Side { case right, left, below, above }
extension Layer {
    /// A star's name as the Star Map writes it: plain words beside the star, a faint shadow under them. `key` adds the
    /// key's code after the name in the key's colour, as Booth sets keys: the code alone, no box.
    func nameplate(_ cam: Cam, _ i: Int, alpha: Double, size: Double = 30, side: Side = .right, key showKey: Bool = false,
                   ink: Double = 0.94) {
        guard alpha > 0.002, let q = cam.project(P(i)) else { return }
        let s = size * p1, f = sf(s, .medium), kf = sfMono(s * 0.8, .semibold)
        let nm = name(i), k = scene.songs[i].key
        let tw = width(nm, f), kw = showKey ? width(k, kf) + s * 0.42 : 0
        let wl = tw + kw, gap = 24 * p1
        var x0 = 0.0, y = 0.0
        switch side {
        case .right: x0 = q.x + gap; y = q.y + s * 0.36
        case .left: x0 = q.x - gap - wl; y = q.y + s * 0.36
        case .above: x0 = q.x - wl / 2; y = q.y - gap - s * 0.2
        case .below: x0 = q.x - wl / 2; y = q.y + gap + s * 0.72
        }
        // A name that would run off the frame fades as it nears the edge instead of being cut.
        let edge = clamp(min(x0 - 0.04 * Wd, 0.93 * Wd - (x0 + wl)) / (40 * p1) + 1)
        let a = alpha * edge
        if a <= 0.002 { return }
        ctx.saveGState()
        ctx.setAlpha(a)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setShadow(offset: CGSize(width: 0, height: -2 * p1), blur: 10 * p1, color: CGColor(gray: 0, alpha: 0.7))
        text(ctx, nm, x0, y, f, ink1, ink)
        if showKey { text(ctx, k, x0 + tw + s * 0.42, y, kf, keyColour(k)) }
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }
    /// The selection ring round a star, as Booth and the map draw Now's: a thin ring in boothInk, drawn on from the top.
    func ring(_ cam: Cam, _ i: Int, radius r: Double, drawn: Double, alpha: Double = 1, width w: Double = 3) {
        guard alpha > 0.002, drawn > 0.001, let p = cam.pt(P(i)) else { return }
        ctx.saveGState()
        ctx.setStrokeColor(white.cg(0.9 * alpha)); ctx.setLineWidth(w * p1); ctx.setLineCap(.round)
        ctx.setShadow(offset: .zero, blur: 6 * p1, color: CGColor(gray: 0, alpha: 0.6 * alpha))
        ctx.addArc(center: p, radius: r, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * clamp(drawn), clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()
    }
}

// MARK: - The caption

/// A caption in one line or two: broken at the comma where there is one, else balanced. Never one word alone.
func captionLines(_ s: String, _ f: CTFont, _ maxW: Double) -> [String] {
    if width(s, f) <= maxW { return [s] }
    let words = s.split(separator: " ").map(String.init)
    var best: [String]? = nil, bestW = Double.infinity
    for i in 1..<words.count {
        let a = words[..<i].joined(separator: " "), b = words[i...].joined(separator: " ")
        let m = max(width(a, f), width(b, f))
        let score = m - (a.hasSuffix(",") ? 1e6 : 0)
        if m <= maxW && score < bestW && i > 1 && i < words.count - 1 { best = [a, b]; bestW = score }
    }
    return best ?? [s]
}
/// One size for every caption, the size the widest one-line caption fits at.
let captionSize = 0.074 * 1080
/// A caption's words come into focus one after another, a 32nd note apart at the music's 126 BPM (about 60 ms): fast
/// enough to read as one line arriving, slow enough to feel played in. The App Previews' captions do the same.
let captionStagger = 60.0 / 126.0 / 8
/// A pane the camera flies through on the drop: the scale of each sample over the frame's shutter, how much of it is
/// left, its blur, and where the flight is heading (main.swift, `through`).
struct Through { var scales: [Double]; var alpha, blur: Double; var centre: CGPoint }
extension Layer {
    /// Big, in the face, straight on the picture: no band, no plate, a faint soft drop shadow (Nick, twice). 9:16:
    /// under the apps' top bar, centred at a fifth of the height. Its words come into focus from `t0`, one after
    /// another, each rising a little as it sharpens; it goes out of focus as one at `t1`, or, given `through`, the
    /// camera flies through it.
    func caption(_ s: String, _ t: Double, _ t0: Double, _ t1: Double, through: Through? = nil) {
        guard t > t0 else { return }
        let size = captionSize * p1, f = face(size), lh = size * 1.08
        let ls = captionLines(s, f, Wd * 0.86)
        let cy = Hd * 0.2
        let rect = CGRect(x: 0, y: cy - lh * 1.4, width: Wd, height: lh * 2.8)
        let asc = CTFontGetAscent(f), desc = CTFontGetDescent(f)
        let y0 = cy - Double(ls.count) * lh / 2 + (lh - (asc + desc)) / 2 + asc
        // Each word where the whole line would set it, so the line reads exactly as it would drawn at once.
        var words: [(s: String, x: Double, y: Double)] = []
        for (k, ln) in ls.enumerated() {
            let x0 = Wd / 2 - width(ln, f) / 2
            var lead = ""
            for w in ln.split(separator: " ").map(String.init) {
                words.append((w, x0 + (lead.isEmpty ? 0 : width(lead + " ", f)), y0 + Double(k) * lh))
                lead = lead.isEmpty ? w : lead + " " + w
            }
        }
        let shadow = { (c: CGContext) in
            c.setShadow(offset: CGSize(width: 0, height: -size * 0.03), blur: size * 0.14, color: CGColor(gray: 0, alpha: 0.4))
        }
        if let z = through, z.scales.contains(where: { $0 > 1.0001 }) {
            focusZoom(alpha: z.alpha, blur: z.blur, scales: z.scales, centre: z.centre, rect: rect) {
                shadow(ctx)
                for w in words { text(ctx, w.s, w.x, w.y, f, white) }
            }
            return
        }
        for (k, w) in words.enumerated() {
            let tw = t0 + Double(k) * captionStagger
            let l = lens(t - tw, out: t - t1, blur: 22 * p1, inTime: 0.5, outTime: 0.4, grow: 0)
            guard l.alpha > 0.002 else { continue }
            // Up into place a sixth of the type's size, on the lens's own ease, as it comes into focus.
            let dy = size / 6 * (1 - Bezier(0.2, 0, 0, 1)(clamp((t - tw) / 0.5)))
            let ww = width(w.s, f)
            let r = CGRect(x: w.x - size * 0.2, y: w.y + dy - asc - size * 0.2, width: ww + size * 0.4, height: asc + desc + size * 0.5)
            focus(alpha: l.alpha, blur: l.blur, centre: CGPoint(x: w.x + ww / 2, y: w.y), rect: r) {
                shadow(ctx)
                text(ctx, w.s, w.x, w.y + dy, f, white)
            }
        }
    }
}

// MARK: - Jot a Transition, the app's own sheet (Tools/video/sprites.py)

let spriteDir = arg("--sprites") ?? "build/video/sprites"
func sprite(_ n: String) -> CGImage {
    guard let i = loadImage("\(spriteDir)/\(n).png") else { fatalError("no \(n).png in \(spriteDir): run Tools/video/sprites.py") }
    return i
}
let jotGeo: [String: Any] = {
    guard let d = try? Data(contentsOf: URL(fileURLWithPath: "\(spriteDir)/jot.json")),
          let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { fatalError("no jot.json: run Tools/video/sprites.py") }
    return j
}()
let jotSheetImg = sprite("jot-sheet"), saveWordImg = sprite("save-word")
/// The capture is the phone's 3 pixels a point; on the film the sheet is 0.8 of the frame's width.
let sheetK = 0.8 * Wd / 1206
let sheetSize = CGSize(width: 1206 * sheetK, height: Double(jotSheetImg.height) * sheetK)

extension Layer {
    /// The sheet with its top at `top`. `points` are when each point of the rating was set (a point of its star lit);
    /// `saved` when Save was pressed (its word replaced by a checkmark).
    func jotSheet(_ t: Double, top: Double, alpha: Double, points: [Double], saved: Double) {
        guard alpha > 0.002 else { return }
        let x = (Wd - sheetSize.width) / 2
        let r = CGRect(x: x, y: top, width: sheetSize.width, height: sheetSize.height)
        let rad = 112 * sheetK
        let path = CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil)
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        // Lifted off the sky: a long soft shadow under it, then the sheet, then its hairline edge.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -24 * p1), blur: 70 * p1, color: CGColor(gray: 0, alpha: 0.75))
        ctx.addPath(path); ctx.setFillColor(hex(0x06091A).cg()); ctx.fillPath()
        ctx.restoreGState()
        drawImage(ctx, jotSheetImg, in: r)
        ctx.addPath(path); ctx.setStrokeColor(white.cg(0.13)); ctx.setLineWidth(1.5 * p1); ctx.strokePath()
        // The rating, as one star (docs/design/rating-mark.md): each point set lights from the star's middle out to its
        // tip, and the star gives the app's small bounce as it takes it.
        let row = (jotGeo["flames"] as! [[Double]])
        let d = 50 * 3 * sheetK
        let sc0 = CGPoint(x: x + (row[0][0] - 42) * sheetK + d / 2, y: top + row[0][1] * sheetK)
        let lit = (0..<5).map { k -> Double in k < points.count ? Bezier(0.3, 0, 0.2, 1)(clamp((t - points[k]) / 0.26)) : 0 }
        let last = points.last(where: { $0 <= t }).map { t - $0 } ?? 1
        let pop = 1 + 0.06 * sin(.pi * clamp(last / 0.24))
        ctx.saveGState()
        ctx.translateBy(x: sc0.x, y: sc0.y); ctx.scaleBy(x: pop, y: pop); ctx.translateBy(x: -sc0.x, y: -sc0.y)
        ratingStar(ctx, centre: sc0, d: d, lit: lit)
        ctx.restoreGState()
        // Save: pressed (the app's 0.97), its word replaced by a checkmark.
        let sc = jotGeo["save"] as! [Double], ss = jotGeo["saveSprite"] as! [Double]
        let sp = CGPoint(x: x + sc[0] * sheetK, y: top + sc[1] * sheetK)
        let dt = t - saved
        let o = Bezier(0.4, 0, 1, 1)(dt / 0.15)
        drawSprite(ctx, saveWordImg, centre: sp, size: CGSize(width: ss[0] * sheetK, height: ss[1] * sheetK),
                   scale: (1 - 0.03 * sin(.pi * clamp(dt / 0.2))) * (1 - 0.35 * o), alpha: 1 - o)
        if dt > 0.05 {
            drawSymbol(ctx, symbol("checkmark", 19 * 3 * sheetK, .bold, starGold), centre: sp,
                       scale: 0.45 + 0.55 * spring(dt - 0.05, response: 0.34, damping: 0.6), alpha: clamp((dt - 0.05) / 0.1))
        }
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }
}

// MARK: - Booth's type (docs/design/booth.md, iPhone)

/// Booth's points on the film: its type at 1.75 pixels a point of the 1080 frame, a little under the phone's own.
let kB = 1.75 * p1
let boothInk = hex(0xFFFFFF), boothInk2 = hex(0xC9CED8)
/// A song's star as Booth draws it: a dot in its key colour, `pt` across; hollow when predicted; Now's ringed at 1.9x.
func boothStar(_ ctx: CGContext, _ c: CGPoint, _ col: RGB, pt: Double, ring: Double = 0, hollow: Bool = false, alpha: Double = 1) {
    guard alpha > 0.002 else { return }
    let r = pt * kB / 2
    ctx.saveGState()
    if hollow {
        ctx.setStrokeColor(col.cg(alpha)); ctx.setLineWidth(1.5 * kB)
        ctx.strokeEllipse(in: CGRect(x: c.x - r + 0.75 * kB, y: c.y - r + 0.75 * kB, width: 2 * r - 1.5 * kB, height: 2 * r - 1.5 * kB))
    } else {
        ctx.setFillColor(col.cg(alpha)); ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }
    if ring > 0.001 {
        let R = r * 1.9
        ctx.setStrokeColor(boothInk.cg(alpha)); ctx.setLineWidth(1.5 * kB); ctx.setLineCap(.round)
        ctx.addArc(center: c, radius: R, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * clamp(ring), clockwise: false)
        ctx.strokePath()
    }
    ctx.restoreGState()
}

/// The rating as one star (docs/design/rating-mark.md): its five points lit one per point of the rating, clockwise from
/// the top, and a 5 the whole star. The star is always whole: unlit points are a dim ink3, and hairline seams cut between
/// the points so each one counts on its own. `lit[k]` lights point k from the star's middle out to its tip. `d` is the
/// star's width across; it sits centred in its own box, not on its centre of rotation.
func ratingStar(_ ctx: CGContext, centre c: CGPoint, d: Double, lit: [Double], alpha: Double = 1) {
    guard alpha > 0.002 else { return }
    let R = d / 2 / 0.951, j = R * 0.2, Rg = R - j / 2, rg = Rg * 0.5
    let o = CGPoint(x: c.x, y: c.y + (R - R * 0.809) / 2)
    func ray(_ a: Double, _ r: Double) -> CGPoint { CGPoint(x: o.x + r * cos(a), y: o.y + r * sin(a)) }
    // Five points a little fuller than a regular star's (the inner radius half the outer), softly rounded.
    let p = CGMutablePath()
    for i in 0..<10 {
        let pt = ray(-.pi / 2 + Double(i) * .pi / 5, i % 2 == 0 ? Rg : rg)
        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    p.closeSubpath()
    let shape = p.union(p.copy(strokingWithWidth: j, lineCap: .round, lineJoin: .round, miterLimit: 10))
    let seamAngle = { (k: Int) -> Double in -.pi / 2 + (Double(k) - 0.5) * 2 * .pi / 5 }
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.addPath(shape); ctx.clip()
    for k in 0..<5 {
        let a0 = seamAngle(k), a1 = a0 + 2 * .pi / 5
        let w = CGMutablePath()
        w.move(to: o); w.addLine(to: ray(a0, 2 * R)); w.addLine(to: ray((a0 + a1) / 2, 2 * R)); w.addLine(to: ray(a1, 2 * R))
        w.closeSubpath()
        ctx.addPath(w); ctx.setFillColor(ink3.cg(0.38)); ctx.fillPath()
        let l = k < lit.count ? clamp(lit[k]) : 0
        if l > 0.001 {
            ctx.saveGState()
            ctx.addPath(w); ctx.clip()
            let r = l * R * 1.05
            ctx.setFillColor(starGold.cg()); ctx.fillEllipse(in: CGRect(x: o.x - r, y: o.y - r, width: 2 * r, height: 2 * r))
            ctx.restoreGState()
        }
    }
    // The seams are cut, not drawn, so the sheet or the sky shows through them.
    ctx.setBlendMode(.clear)
    ctx.setStrokeColor(CGColor(gray: 0, alpha: 1)); ctx.setLineWidth(max(1.6 * p1, d * 0.035))
    for k in 0..<5 { ctx.move(to: o); ctx.addLine(to: ray(seamAngle(k), 2 * R)) }
    ctx.strokePath()
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

// MARK: - The logo (docs/design/wordmark.md): plain A, and A5's sign-off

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
let logoJSON: [String: Any] = {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: "build/identity/r2/words.json")),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { fatalError("missing the logo's outlines: run Tools/promo/identity/build.sh assets") }
    return json
}()
func logoWord(_ name: String) -> CGPath {
    guard let w = logoJSON[name] as? [String: Any], let d = w["d"] as? String else { fatalError("no \(name) in words.json") }
    return logoPath(d)
}
let plainWord = logoWord("plain"), hopBase = logoWord("hop.base")
let plainWidth = 3605.0
/// The wordmark (round 5b): the word with the r's stem alone, the r's narrowing arm, the comet's way and the arm's fade.
let logoMark: CometMark = {
    guard let fade = logoJSON["comet.fade"] as? [String: Any], let flight = logoJSON["hop.flight"] as? [String: Any]
    else { fatalError("no comet in words.json: run Tools/promo/identity/build.sh assets") }
    func pt(_ a: Any?) -> CGPoint { let v = a as! [Double]; return CGPoint(x: v[0], y: v[1]) }
    return CometMark(base: hopBase, arm: logoWord("comet.arm"), flight: (flight["pts"] as! [[Double]]).map { CGPoint(x: $0[0], y: $0[1]) },
                     fadeFrom: pt(fade["from"]), fadeTo: pt(fade["to"]), neck: fade["w"] as! Double)
}()
let stop: (cx: Double, cy: Double, r: Double, width: Double) = {
    let p = logoJSON["period"] as! [String: Double]
    return (p["cx"]!, p["cy"]!, p["r"]!, p["width"]!)
}()
/// "Know what to play next" in the face, 6 units of tracking, as round 3 sets it under the name.
let logoLine: (path: CGPath, width: Double) = {
    let f = CTFontCreateCopyWithAttributes(starhopFace, 1000, nil, nil)
    let l = CTLineCreateWithAttributedString(NSAttributedString(string: "Know what to play next", attributes: [kCTFontAttributeName as NSAttributedString.Key: f]))
    let path = CGMutablePath()
    var w = 0.0
    for run in CTLineGetGlyphRuns(l) as! [CTRun] {
        let n = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: n), pos = [CGPoint](repeating: .zero, count: n), adv = [CGSize](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs); CTRunGetPositions(run, CFRange(location: 0, length: 0), &pos)
        CTFontGetAdvancesForGlyphs(f, .horizontal, glyphs, &adv, n)
        for i in 0..<n {
            let x = pos[i].x + Double(i) * 6
            if let g = CTFontCreatePathForGlyph(f, glyphs[i], nil) { path.addPath(g, transform: CGAffineTransform(translationX: x, y: 0)) }
            w = x + adv[i].width
        }
    }
    return (path, w)
}()
let logoIcon: CGImage = {
    guard let i = loadImage("build/identity/icon-1024.png", max: 512) else { fatalError("missing One hop's render: run Tools/promo/identity/build.sh assets") }
    guard let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return i }
    c.interpolationQuality = .high
    c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
    return c.makeImage()!
}()

/// Fills a font-unit path with its baseline-left at p on the y-down frame, k pixels a unit.
func fillUnits(_ ctx: CGContext, _ path: CGPath, at p: CGPoint, k: Double, _ c: RGB, _ a: Double = 1) {
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y); ctx.scaleBy(x: k, y: -k)
    ctx.addPath(path); ctx.setFillColor(c.cg(a)); ctx.fillPath(using: .winding)
    ctx.restoreGState()
}

/// A5's star, as the Star Map draws one in StarGold: the bloom 4.5 times the core across, then the core, white-hot to
/// 30%, its glow at 70%, the gold at the rim. `flare` swells the bloom as it lands.
func logoStar(_ ctx: CGContext, _ c: CGPoint, r: Double, flare: Double = 0, alpha: Double = 1) {
    ctx.saveGState(); defer { ctx.restoreGState() }
    ctx.setAlpha(alpha)
    let peak = 0.26 + 0.3 * flare, br = r * (4.5 + 3 * flare)
    let g = starGold
    let bloom = CGGradient(colorsSpace: sRGB, colors: [g.cg(peak), g.cg(peak * 0.4), g.cg(peak * 0.12), g.cg(0)] as CFArray, locations: [0, 0.25, 0.5, 1])!
    ctx.drawRadialGradient(bloom, startCenter: c, startRadius: 0, endCenter: c, endRadius: br, options: [])
    ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)); ctx.clip()
    let core = CGGradient(colorsSpace: sRGB, colors: [white.cg(0.95), white.cg(0.95), hex(0xFFDB8E).cg(), g.cg()] as CFArray,
                          locations: [0, 0.3, 0.7, 1])!
    ctx.drawRadialGradient(core, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [.drawsAfterEndLocation])
}

struct LockupGeometry { let k: Double; let ih: Double; let x0: Double; let icon: CGRect; let name: CGPoint; let lineAt: CGPoint; let lineK: Double }
/// Plain A's lockup centred on c, `cap` the name's cap height; with its line under the name, or A5's word (`sting`).
func lockup(centre c: CGPoint, cap: Double, line: Bool, sting: Bool = false) -> LockupGeometry {
    let k = cap / 700, ih = cap * 2.7, gap = ih * 0.24, lineK = k * 0.36
    let nameW = (sting ? stop.width : plainWidth) * k
    let textW = max(nameW, line ? logoLine.width * lineK : 0), total = ih + gap + textW
    let x0 = c.x - total / 2
    let block = line ? cap + cap * 0.62 + 700 * lineK : cap
    let base = c.y - block / 2 + cap
    return LockupGeometry(k: k, ih: ih, x0: x0, icon: CGRect(x: x0, y: c.y - ih / 2, width: ih, height: ih),
                          name: CGPoint(x: x0 + ih + gap - 10 * k, y: base),
                          lineAt: CGPoint(x: x0 + ih + gap - 10 * lineK, y: base + cap * 0.62 + 700 * lineK), lineK: lineK)
}
func drawPlainA(_ ctx: CGContext, centre c: CGPoint, cap: Double, line: Bool) -> CGRect {
    let g = lockup(centre: c, cap: cap, line: line)
    drawImage(ctx, logoIcon, in: g.icon)
    fillUnits(ctx, plainWord, at: g.name, k: g.k, white)
    if line { fillUnits(ctx, logoLine.path, at: g.lineAt, k: g.lineK, white, 0.78) }
    return g.icon
}
