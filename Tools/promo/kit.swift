// The promo kit: Starhop's own sky, for marketing pictures (docs/marketing/store/promo.md).
//
// It compiles two of the app's files unchanged, so the pictures use the app's code, not an imitation of it:
//   App/Features/Network/StarMapNebula.swift                       the nebula renderer and its noise texture
//   Packages/StarhopCore/Sources/StarhopCore/Design/KeyPaletteTable.swift   the 48 key colours
// and ports the rest of the Star Map's drawing from App/Features/Network/StarMapRenderer.swift (the blooms, the
// white-hot cores, the four hairline spikes, the route's halo and taper) and App/Features/Map/StarField.swift (the
// far stars). Where this file and those differ, those win; keep the ports in step.
//
// Build and run: Tools/promo/run.sh <piece|all> [outdir]
import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Colour

extension Color {
    init(_ c: SRGBColor) { self.init(.sRGB, red: c.red, green: c.green, blue: c.blue) }
}

/// A Camelot key: 1 to 12, A (minor) or B (major).
struct Key: Hashable {
    var n: Int
    var b: Bool
    var srgb: SRGBColor { KeyPalette.color(camelotNumber: n, b: b, scheme: .dark) }
    var color: Color { Color(srgb) }
    init(_ n: Int, _ b: Bool) { self.n = ((n - 1) % 12 + 12) % 12 + 1; self.b = b }
    init(_ code: String) { self.init(Int(code.dropLast())!, code.hasSuffix("B")) }
}

enum Ink {
    static let night = Color(.sRGB, red: 6 / 255, green: 9 / 255, blue: 17 / 255)
    static let nightRGB = SRGBColor(hex: 0x060911)
    static let ink1 = Color(.sRGB, red: 0xE8 / 255.0, green: 0xEC / 255.0, blue: 0xF4 / 255.0)
    static let ink2 = Color(.sRGB, red: 0xA5 / 255.0, green: 0xAB / 255.0, blue: 0xB8 / 255.0)
    static let gold = Color(.sRGB, red: 247 / 255, green: 184 / 255, blue: 61 / 255)
    static let goldRGB = SRGBColor(hex: 0xF7B83D)
    /// The gold's light end, for a gold star's middle and a gold route's start.
    static let goldPale = Color(.sRGB, red: 1, green: 0.88, blue: 0.62)
}

// MARK: - Seeded randomness

struct Seeded {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(UInt64(1) << 53)
    }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
}

// MARK: - The far stars (StarField.swift)

/// One star per 4,000pt², radius 0.5 to 1.2pt, white at 10 to 35%, at half strength as the Star Map's sky draws
/// them. `boost` lifts them for big pictures seen small.
func drawFarStars(_ ctx: inout GraphicsContext, size: CGSize, seed: UInt64, boost: Double = 1, density: Double = 1) {
    var r = Seeded(seed)
    let count = Int(size.width * size.height / 4000 * density)
    for _ in 0..<count {
        let x = r.next() * size.width, y = r.next() * size.height
        let radius = 0.5 + 0.7 * r.next()
        let alpha = (0.10 + 0.25 * r.next()) * 0.5 * boost
        ctx.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                 with: .color(.white.opacity(min(1, alpha))))
    }
}

// MARK: - The nebula (StarMapNebula.swift, the app's own renderer)

struct Cloud {
    var x: Double, y: Double, sigma: Double
    var color: SRGBColor
    var peak: Double
}

/// Renders clouds with the app's `NebulaRenderer` (Gaussian blobs added, broken by the shared fBm noise into
/// wisps and lanes) and draws the field additively, as `StarMapRenderer.drawNebulae` does. `pixelsPerPoint` sets
/// the field's resolution (the renderer caps a side at 2048px and the image is scaled up, which suits clouds).
func drawNebula(_ ctx: inout GraphicsContext, clouds: [Cloud], in rect: CGRect, noisePeriod: Double,
                opacity: Double = 1, quiet: (center: CGPoint, radius: Double)? = nil) {
    var blobs = clouds.map {
        NebulaRecipe.Blob(x: $0.x, y: $0.y, sigma: $0.sigma, red: $0.color.red, green: $0.color.green, blue: $0.color.blue, peak: $0.peak)
    }
    var recipe = NebulaRecipe(minX: rect.minX, minY: rect.minY, width: rect.width, height: rect.height,
                              scale: 4, noisePeriod: noisePeriod, blobs: blobs, quietRadius: nil)
    if let quiet {
        // The renderer's quiet hub sits at the layout's origin: move the layout so the quiet point is the origin.
        blobs = blobs.map { var b = $0; b.x -= quiet.center.x; b.y -= quiet.center.y; return b }
        recipe = NebulaRecipe(minX: rect.minX - quiet.center.x, minY: rect.minY - quiet.center.y, width: rect.width, height: rect.height,
                              scale: 4, noisePeriod: noisePeriod, blobs: blobs, quietRadius: quiet.radius)
    }
    guard let field = NebulaRenderer.render(recipe) else { return }
    var c = ctx
    c.blendMode = .plusLighter
    c.opacity = opacity
    c.draw(Image(decorative: field.image, scale: 1), in: rect)
}

/// A cloud bank round a set of points: a big soft blob at each, smaller satellites scattered round it, so the
/// field has structure (cores, wisps, lanes) rather than even haze. Seeded.
func cloudsAround(_ points: [(CGPoint, Key)], sigma: Double, peak: Double, satellites: Int = 3, spread: Double = 1.2, seed: UInt64) -> [Cloud] {
    var r = Seeded(seed)
    var out: [Cloud] = []
    for (p, key) in points {
        out.append(Cloud(x: p.x, y: p.y, sigma: sigma, color: key.srgb, peak: peak))
        for _ in 0..<satellites {
            let a = r.range(0, 2 * .pi), d = r.range(0.4, spread) * sigma * 1.6
            out.append(Cloud(x: p.x + cos(a) * d, y: p.y + sin(a) * d, sigma: sigma * r.range(0.35, 0.7),
                             color: key.srgb, peak: peak * r.range(0.5, 0.9)))
        }
    }
    return out
}

// MARK: - Stars (StarMapRenderer.drawStars)

enum Magnitude {
    case first, second, third, fourth
    var core: Double { switch self { case .first: 15; case .second: 12; case .third: 10; case .fourth: 8 } }
    var bloom: Double { switch self { case .first: 68; case .second: 52; case .third: 42; case .fourth: 34 } }
    var bloomPeak: Double { switch self { case .first: 0.26; case .second: 0.22; case .third: 0.19; case .fourth: 0.16 } }
}

/// One star as the Star Map draws it, `scale` times its size: the bloom (a radial falloff in the key's colour),
/// the core (white-hot to 30%, the key's colour from 70%), and on a first-magnitude star, four hairline spikes.
func drawStar(_ ctx: inout GraphicsContext, at p: CGPoint, color: Color, magnitude m: Magnitude, scale: Double = 1,
              spikes: Bool? = nil, glow: Double = 1, alpha: Double = 1) {
    let radius = m.bloom / 2 * scale
    let peak = m.bloomPeak * glow * alpha
    ctx.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)),
             with: .radialGradient(Gradient(stops: [
                .init(color: color.opacity(min(1, peak)), location: 0),
                .init(color: color.opacity(min(1, peak * 0.4)), location: 0.25),
                .init(color: color.opacity(min(1, peak * 0.12)), location: 0.5),
                .init(color: color.opacity(0), location: 1),
             ]), center: p, startRadius: 0, endRadius: radius))
    let r = m.core / 2 * scale
    ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
             with: .radialGradient(Gradient(stops: [
                .init(color: .white.opacity(0.95 * alpha), location: 0),
                .init(color: .white.opacity(0.95 * alpha), location: 0.3),
                .init(color: color.opacity(alpha), location: 0.7),
                .init(color: color.opacity(alpha), location: 1),
             ]), center: p, startRadius: 0, endRadius: r))
    if spikes ?? (m == .first) {
        drawSpikes(&ctx, at: p, core: r, color: color, alpha: alpha, width: 1.2 * scale)
    }
}

/// Four hairline spikes, 2.2 times the core's diameter long, white fading through the key's colour to clear.
func drawSpikes(_ ctx: inout GraphicsContext, at p: CGPoint, core r: Double, color: Color, alpha: Double, width: Double, reach: Double = 2.2) {
    let length = reach * 2 * r
    for (dx, dy) in [(0.0, -1.0), (1.0, 0.0), (0.0, 1.0), (-1.0, 0.0)] {
        let tip = CGPoint(x: p.x + dx * length, y: p.y + dy * length)
        let half = width / 2
        var path = Path()
        path.move(to: CGPoint(x: p.x - dy * half, y: p.y + dx * half))
        path.addLine(to: tip)
        path.addLine(to: CGPoint(x: p.x + dy * half, y: p.y - dx * half))
        path.closeSubpath()
        ctx.fill(path, with: .linearGradient(Gradient(stops: [
            .init(color: .white.opacity(0.7 * alpha), location: 0),
            .init(color: .white.opacity(0.7 * alpha), location: r / length),
            .init(color: color.opacity(0.45 * alpha), location: 0.55),
            .init(color: color.opacity(0), location: 1),
        ]), startPoint: p, endPoint: tip))
    }
}

// MARK: - Lines and routes (StarMapRenderer.drawLines, drawRoute, taper)

struct Curve {
    var start: CGPoint, control: CGPoint, end: CGPoint
    func point(_ t: Double) -> CGPoint {
        let u = 1 - t
        return CGPoint(x: u * u * start.x + 2 * u * t * control.x + t * t * end.x, y: u * u * start.y + 2 * u * t * control.y + t * t * end.y)
    }
    func tangent(_ t: Double) -> CGVector {
        let dx = 2 * (1 - t) * (control.x - start.x) + 2 * t * (end.x - control.x)
        let dy = 2 * (1 - t) * (control.y - start.y) + 2 * t * (end.y - control.y)
        let l = max(hypot(dx, dy), 1e-9)
        return CGVector(dx: dx / l, dy: dy / l)
    }
    var path: Path { var p = Path(); p.move(to: start); p.addQuadCurve(to: end, control: control); return p }
}

/// A line between two star centres as Constellations draws it: bending `bend` of its length to its right
/// (the app's `NetworkLayout.lineBend` is 0.12), trimmed 3pt (times `scale`) off each core's rim.
func curve(from a: CGPoint, to b: CGPoint, ra: Double, rb: Double, bend: Double = 0.12, scale: Double = 1) -> Curve? {
    let dx = b.x - a.x, dy = b.y - a.y
    let length = hypot(dx, dy)
    let gap = 3 * scale
    guard length > ra + rb + 2 * gap + 2 else { return nil }
    let control = CGPoint(x: (a.x + b.x) / 2 - dy * bend, y: (a.y + b.y) / 2 + dx * bend)
    func toward(_ p: CGPoint, from q: CGPoint, by d: Double) -> CGPoint {
        let vx = p.x - q.x, vy = p.y - q.y, l = max(hypot(vx, vy), 1e-6)
        return CGPoint(x: q.x + vx / l * d, y: q.y + vy / l * d)
    }
    return Curve(start: toward(control, from: a, by: ra + gap), control: control, end: toward(control, from: b, by: rb + gap))
}

/// Direction as a taper: half the width at the start, the full width at the end (16 samples).
func taper(_ c: Curve, width: Double) -> Path {
    var left: [CGPoint] = [], right: [CGPoint] = []
    for k in 0...16 {
        let t = Double(k) / 16, p = c.point(t), d = c.tangent(t), half = width * (0.5 + 0.5 * t) / 2
        left.append(CGPoint(x: p.x - d.dy * half, y: p.y + d.dx * half))
        right.append(CGPoint(x: p.x + d.dy * half, y: p.y - d.dx * half))
    }
    var path = Path()
    path.move(to: left[0])
    for p in left.dropFirst() { path.addLine(to: p) }
    for p in right.reversed() { path.addLine(to: p) }
    path.closeSubpath()
    return path
}

/// A saved line: the taper in a gradient from key to key, at the line's opacity, with the arrival dot.
func drawLine(_ ctx: inout GraphicsContext, _ c: Curve, from: Color, to: Color, width: Double = 1.6, alpha: Double = 0.55, scale: Double = 1, dot: Bool = true) {
    ctx.fill(taper(c, width: width * scale), with: .linearGradient(Gradient(colors: [from.opacity(alpha), to.opacity(alpha)]), startPoint: c.start, endPoint: c.end))
    if dot {
        let d = 1.8 * scale
        ctx.fill(Path(ellipseIn: CGRect(x: c.end.x - d, y: c.end.y - d, width: d * 2, height: d * 2)), with: .color(to.opacity(alpha)))
    }
}

/// A route's hop as Find a Path lights it: three widening strokes of light added under the taper (14, 9 and 5pt
/// at 5%, 8% and 12%), then the 3.2pt taper at 95%, then the arrival dot. `haloBoost` lifts the halo for a
/// picture seen small.
func drawRouteHop(_ ctx: inout GraphicsContext, _ c: Curve, from: Color, to: Color, scale: Double = 1, haloBoost: Double = 1, core: Double = 3.2, arrival: Bool = true) {
    var glow = ctx
    glow.blendMode = .plusLighter
    for (w, a) in [(14.0, 0.05), (9.0, 0.08), (5.0, 0.12)] {
        glow.stroke(c.path, with: .linearGradient(Gradient(colors: [from.opacity(a * haloBoost), to.opacity(a * haloBoost)]), startPoint: c.start, endPoint: c.end),
                    style: StrokeStyle(lineWidth: w * scale, lineCap: .round))
    }
    ctx.fill(taper(c, width: core * scale), with: .linearGradient(Gradient(colors: [from.opacity(0.95), to.opacity(0.95)]), startPoint: c.start, endPoint: c.end))
    guard arrival else { return }
    let d = 3.0 * scale
    ctx.fill(Path(ellipseIn: CGRect(x: c.end.x - d, y: c.end.y - d, width: d * 2, height: d * 2)), with: .color(to))
}

/// A soft vignette to night at the edges, as the sky banner draws one.
func drawVignette(_ ctx: inout GraphicsContext, size: CGSize, strength: Double = 0.35, from: Double = 0.55) {
    let half = hypot(size.width, size.height) / 2
    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
        Gradient(stops: [.init(color: .clear, location: from), .init(color: Ink.night.opacity(strength), location: 1)]),
        center: CGPoint(x: size.width / 2, y: size.height / 2), startRadius: 0, endRadius: half))
}

// MARK: - Output

/// Renders `view` at `points` × `scale` and writes a flat RGB PNG (no alpha: App Store Connect refuses it).
@MainActor
func writePNG<V: View>(_ view: V, points: CGSize, scale: Double, to url: URL) {
    let r = ImageRenderer(content: view.frame(width: points.width, height: points.height))
    r.scale = scale
    guard let img = r.cgImage else { fatalError("render failed: \(url.lastPathComponent)") }
    let w = img.width, h = img.height
    guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError() }
    ctx.setFillColor(CGColor(srgbRed: 6 / 255, green: 9 / 255, blue: 17 / 255, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print("\(url.path) \(w)x\(h)")
}

func loadImage(_ path: String) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}
