// What goes over the galaxy: pieces of the app as glass, names on the stars, the captions, the logo. Drawn y-down in
// display light on the finished galaxy, in the app's own type (SF Pro, SF Mono, SF Symbols) and colours. Every
// name is the demo library's (Tools/storeshots/demo), every word on a panel the app's own.
import AppKit
import CoreText

// MARK: - Type

func sf(_ size: Double, _ weight: NSFont.Weight = .regular) -> CTFont { NSFont.systemFont(ofSize: size, weight: weight) as CTFont }
func sfMono(_ size: Double, _ weight: NSFont.Weight = .regular) -> CTFont { NSFont.monospacedSystemFont(ofSize: size, weight: weight) as CTFont }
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
/// Small capitals as the app sets its section heads: "TRY NEXT", "UP NEXT", "NOW".
@discardableResult
func caps(_ ctx: CGContext, _ s: String, _ x: Double, _ y: Double, size: Double, _ c: RGB = ink2, _ a: Double = 1, align: Double = 0) -> Double {
    text(ctx, s.uppercased(), x, y, sf(size, .semibold), c, a, align: align, tracking: size * 0.08)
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
var coverCache: [String: CGImage] = [:]
func cover(_ title: String) -> CGImage? {
    let slug = song(title).slug
    if let c = coverCache[slug] { return c }
    let img = loadImage("\(scene.covers)/\(slug).png", max: Int(160 * u))
    coverCache[slug] = img
    return img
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
    guard let s else { return }
    let w = s.size.width * k, h = s.size.height * k
    ctx.saveGState(); ctx.setAlpha(alpha)
    drawImage(ctx, s.img, in: CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h))
    ctx.restoreGState()
}

// MARK: - The layer and its glass

/// The display-light frame the panels are drawn on, and a frosted copy of the galaxy for their glass.
final class Layer {
    let ctx: CGContext
    let px: UnsafeMutablePointer<UInt8>
    var frosted: CGImage? = nil
    /// Maps a panel's own coordinates onto the frame while it moves, so its glass frosts what's really behind it.
    var panel = CGAffineTransform.identity
    init(_ px: UnsafeMutablePointer<UInt8>) {
        self.px = px
        ctx = CGContext(data: px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: Hd); ctx.scaleBy(x: 1, y: -1)
    }
    /// A frosted copy of what's on the frame now (the galaxy, before any panel): three box passes, about a 13-unit blur.
    func frost() {
        let n = W * H * 4
        var a = [UInt8](repeating: 0, count: n), b = [UInt8](repeating: 0, count: n)
        a.withUnsafeMutableBufferPointer { $0.baseAddress!.update(from: px, count: n) }
        let radius = Int(15 * u)
        func boxH(_ s: [UInt8], _ d: inout [UInt8]) {
            for y in 0..<H {
                var acc = [Int](repeating: 0, count: 3)
                let row = y * W * 4
                for x in -radius...radius { let xx = min(W - 1, max(0, x)); for c in 0..<3 { acc[c] += Int(s[row + xx * 4 + c]) } }
                let span = 2 * radius + 1
                for x in 0..<W {
                    for c in 0..<3 { d[row + x * 4 + c] = UInt8(acc[c] / span) }
                    d[row + x * 4 + 3] = 255
                    let out = max(0, x - radius), inn = min(W - 1, x + radius + 1)
                    for c in 0..<3 { acc[c] += Int(s[row + inn * 4 + c]) - Int(s[row + out * 4 + c]) }
                }
            }
        }
        func boxV(_ s: [UInt8], _ d: inout [UInt8]) {
            for x in 0..<W {
                var acc = [Int](repeating: 0, count: 3)
                for y in -radius...radius { let yy = min(H - 1, max(0, y)); for c in 0..<3 { acc[c] += Int(s[(yy * W + x) * 4 + c]) } }
                let span = 2 * radius + 1
                for y in 0..<H {
                    for c in 0..<3 { d[(y * W + x) * 4 + c] = UInt8(acc[c] / span) }
                    d[(y * W + x) * 4 + 3] = 255
                    let out = max(0, y - radius), inn = min(H - 1, y + radius + 1)
                    for c in 0..<3 { acc[c] += Int(s[(inn * W + x) * 4 + c]) - Int(s[(out * W + x) * 4 + c]) }
                }
            }
        }
        for _ in 0..<2 { boxH(a, &b); boxV(b, &a) }
        let data = Data(a) as CFData
        frosted = CGImage(width: W, height: H, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: W * 4, space: sRGB,
                          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                          provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Draws `body` as one piece: faded by alpha, scaled by k about its centre, moved by dy.
    func piece(alpha: Double, scale k: Double = 1, centre: CGPoint, dy: Double = 0, _ body: () -> Void) {
        if alpha <= 0.002 { return }
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        let t = CGAffineTransform(translationX: centre.x, y: centre.y + dy).scaledBy(x: k, y: k).translatedBy(x: -centre.x, y: -centre.y)
        ctx.concatenate(t)
        let before = panel
        panel = t.concatenating(panel)
        body()
        panel = before
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    /// Liquid Glass, as the boards drew it: what's behind, blurred and darkened, a sheen, a rim brighter at the top.
    func glass(_ r: CGRect, radius: Double, tint: Double = 0.5, lift: Bool = true) {
        let path = CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
        if lift {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -10 * u), blur: 26 * u, color: CGColor(gray: 0, alpha: 0.55))
            ctx.addPath(path); ctx.setFillColor(CGColor(gray: 0, alpha: 1)); ctx.fillPath()
            ctx.restoreGState()
        }
        ctx.saveGState()
        ctx.addPath(path); ctx.clip()
        if let f = frosted {
            ctx.saveGState()
            ctx.concatenate(panel.inverted())
            drawImage(ctx, f, in: CGRect(x: 0, y: 0, width: Wd, height: Hd))
            ctx.restoreGState()
        }
        ctx.setFillColor(hex(0x0B1020).cg(tint)); ctx.fill(r)
        let sheen = CGGradient(colorsSpace: sRGB, colors: [white.cg(0.15), white.cg(0.04), white.cg(0.06)] as CFArray, locations: [0, 0.4, 1])!
        ctx.drawLinearGradient(sheen, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: [])
        ctx.restoreGState()
        // The rim: brighter at the top left.
        ctx.saveGState()
        ctx.addPath(path); ctx.setLineWidth(1.2 * u); ctx.replacePathWithStrokedPath(); ctx.clip()
        let rim = CGGradient(colorsSpace: sRGB, colors: [white.cg(0.6), white.cg(0.12), white.cg(0.26)] as CFArray, locations: [0, 0.5, 1])!
        ctx.drawLinearGradient(rim, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.minX + r.width * 0.3, y: r.maxY), options: [])
        ctx.restoreGState()
    }
    func fill(_ r: CGRect, radius: Double, _ c: RGB, _ a: Double) {
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setFillColor(c.cg(a)); ctx.fillPath()
    }
    func coverArt(_ title: String, _ r: CGRect, radius: Double) {
        guard let img = cover(title) else { return }
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)); ctx.clip()
        drawImage(ctx, img, in: r)
        ctx.restoreGState()
    }
}

// MARK: - The app's small pieces

func song(forKey k: String) -> String {
    // The key's colour, as the Star Map's chips have it (the A ring on dark, the B ring lighter).
    let a: [Int: UInt32] = [1: 0x0BC7A6, 2: 0x68C36D, 3: 0xA8B532, 4: 0xD6A20A, 5: 0xF28E42, 6: 0xFB817A, 7: 0xF37FB0,
                            8: 0xDA87DE, 9: 0xB296FF, 10: 0x81A8FF, 11: 0x22B8FB, 12: 0x0DC1D0]
    let n = Int(k.dropLast()) ?? 1
    var c = hex(a[n] ?? 0xFFFFFF)
    if k.hasSuffix("B") { c = mix(c, white, 0.35) }
    return String(format: "#%02X%02X%02X", Int(c.r * 255), Int(c.g * 255), Int(c.b * 255))
}
func keyColour(_ k: String) -> RGB { hex(song(forKey: k)) }

extension Layer {
    /// A key chip: the key's colour, tinted behind, its code in the key's colour.
    @discardableResult
    func chip(_ x: Double, _ cy: Double, _ key: String, size: Double, mono: Bool = false) -> Double {
        let f = mono ? sfMono(size, .semibold) : sf(size, .semibold)
        let tw = width(key, f)
        let w = tw + size * 0.85, h = size * 1.5
        fill(CGRect(x: x, y: cy - h / 2, width: w, height: h), radius: h * 0.26, keyColour(key), 0.2)
        text(ctx, key, x + w / 2, cy + size * 0.36, f, mix(keyColour(key), white, 0.25), align: 0.5)
        return w
    }
    /// A grey pill, as the mix chips are: "Relative", "≈+0.8%".
    @discardableResult
    func pill(_ x: Double, _ cy: Double, _ label: String, size: Double, _ c: RGB = white, fillAlpha: Double = 0.1) -> Double {
        let f = sf(size, .semibold), w = width(label, f) + size * 1.1, h = size * 1.6
        if fillAlpha > 0 { fill(CGRect(x: x, y: cy - h / 2, width: w, height: h), radius: h * 0.3, c, fillAlpha) }
        text(ctx, label, x + w / 2, cy + size * 0.36, f, c, 0.92, align: 0.5)
        return w
    }
    /// The flames, as FlameRating draws them: the set ones `flame.fill` in StarGold, the rest `flame` in ink3. `pop`
    /// gives each set flame its landing (0 to 1, the scale overshooting as it fills).
    func flames(_ x: Double, _ cy: Double, of n: Int, set: [Double], pt: Double, gap: Double) {
        for k in 0..<n {
            let c = CGPoint(x: x + Double(k) * gap + pt * 0.5, y: cy)
            let s = k < set.count ? set[k] : 0
            if s <= 0 {
                drawSymbol(ctx, symbol("flame", pt, .regular, ink3), centre: c)
            } else {
                let pop = s < 1 ? easeOutBack(s, 2.2) : 1
                if s < 1 { drawSymbol(ctx, symbol("flame", pt, .regular, ink3), centre: c, alpha: 1 - clamp(s * 3)) }
                let k2 = lerp(0.4, 1, pop)
                drawSymbol(ctx, symbol("flame.fill", pt, .regular, starGold), centre: c, scale: k2, alpha: clamp(s * 4))
            }
        }
    }
    /// The ⊗ that clears a Jot field.
    func clearMark(_ c: CGPoint, size: Double) {
        let r = size * 0.55
        ctx.setFillColor(ink3.cg()); ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        drawSymbol(ctx, symbol("xmark", size * 0.46, .bold, hex(0x0E1420)), centre: c)
    }
}

// MARK: - Names on the stars

enum Side { case right, left, below, above }
extension Layer {
    /// A star's name as the Star Map writes it, a key chip beside it when the key is the point, a soft shadow under it.
    @discardableResult
    func label(_ cam: Cam, _ i: Int, side: Side, size: Double = 15, chip showChip: Bool = true, alpha: Double = 1,
               under: String? = nil, nameAlpha: Double = 0.94, gap extra: Double = 0) -> CGRect? {
        guard alpha > 0.002, let p = cam.pt(P(i)) else { return nil }
        let s = size * u, f = sf(s, .semibold)
        let nm = name(i), key = scene.songs[i].key
        let tw = width(nm, f)
        let cs = s * 0.74
        let cw = showChip ? width(key, sf(cs, .semibold)) + cs * 0.85 + 7 * u : 0
        let Wl = tw + cw, gap = 13 * u
        var x0 = 0.0, y = 0.0
        switch side {
        case .right: x0 = p.x + gap; y = p.y + s * 0.35
        case .left: x0 = p.x - gap - Wl; y = p.y + s * 0.35
        case .above: x0 = p.x - Wl / 2; y = p.y - 15 * u - extra - (under != nil ? s * 1.2 : 0)
        case .below: x0 = p.x - Wl / 2; y = p.y + 15 * u + extra + s * 0.78
        }
        // A name that would run off the frame fades as it nears the edge instead of being cut.
        let edge = clamp(min(x0 - 0.025 * Wd, 0.975 * Wd - (x0 + Wl)) / (24 * u) + 1)
        if alpha * edge <= 0.002 { return nil }
        ctx.saveGState()
        ctx.setAlpha(alpha * edge)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setShadow(offset: CGSize(width: 0, height: -1.2 * u), blur: 7 * u, color: CGColor(gray: 0, alpha: 0.85))
        text(ctx, nm, x0, y, f, ink1, nameAlpha)
        if showChip { chip(x0 + tw + 7 * u, y - s * 0.34, key, size: cs) }
        if let under { caps(ctx, under, x0, y + s * 1.2, size: 10.5 * u, starGold) }
        ctx.endTransparencyLayer()
        ctx.restoreGState()
        return CGRect(x: x0, y: y - s, width: Wl, height: s * 1.4)
    }
    /// A ring round a star: picked, or asked for.
    func ring(_ cam: Cam, _ i: Int, radius: Double, alpha: Double, width w: Double = 1.6) {
        guard let p = cam.pt(P(i)), alpha > 0.002 else { return }
        ctx.setStrokeColor(white.cg(0.88 * alpha)); ctx.setLineWidth(w * u)
        ctx.strokeEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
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
        if m <= maxW && score < bestW { best = [a, b]; bestW = score }
    }
    return best ?? [s]
}
extension Layer {
    /// Big, in the face, straight on the picture: no band, no plate, a faint soft drop shadow (Nick, twice). 9:16:
    /// under the apps' top bar, centred at a fifth of the height.
    func caption(_ s: String, alpha: Double, dy: Double = 0) {
        guard alpha > 0.002 else { return }
        let size = Wd * 0.084, f = face(size), lh = size * 1.06
        let ls = captionLines(s, f, Wd * 0.86)
        let cy = Hd * 0.2 + dy
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.04), blur: size * 0.16, color: CGColor(gray: 0, alpha: 0.45))
        let asc = CTFontGetAscent(f), desc = CTFontGetDescent(f)
        var y = cy - Double(ls.count) * lh / 2 + (lh - (asc + desc)) / 2 + asc
        for l in ls { text(ctx, l, Wd / 2, y, f, white, align: 0.5); y += lh }
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }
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
let plainWord = logoWord("plain"), hopBase = logoWord("hop.base"), hopArm = logoWord("hop.arm")
let plainWidth = 3605.0
/// A1's arm's centreline, from the r's stem to the h: the sign-off's star climbs it.
let armLine: [CGPoint] = ((logoJSON["hop.line"] as? [String: Any])?["pts"] as? [[Double]] ?? []).map { CGPoint(x: $0[0], y: $0[1]) }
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
