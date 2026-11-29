// The promoted in-app purchase images and the retention message's image (docs/marketing/store/store-features.md).
// Run: swift docs/marketing/store/iap/iap.swift <outdir>
// Writes yearly.png, lifetime.png, monthly.png (1024 x 1024), and the retention message's image at the two sizes
// App Store Connect takes, retention-3840.png (3840 x 2160) and retention-5244.png (5244 x 2950): RGB, no alpha.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: Colour

func oklch(_ L: Double, _ C: Double, _ hDeg: Double) -> Color {
    let h = hDeg * .pi / 180, a = C * cos(h), b = C * sin(h)
    let l_ = L + 0.3963377774 * a + 0.2158037573 * b
    let m_ = L - 0.1055613458 * a - 0.0638541728 * b
    let s_ = L - 0.0894841775 * a - 1.2914855480 * b
    let l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_
    func g(_ x: Double) -> Double { let x = max(0, min(1, x)); return x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055 }
    return Color(.sRGB,
                 red: g(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
                 green: g(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                 blue: g(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
}

/// The app's key colour: hue (175 - (n - 1) x 30) mod 360; minor oklch(74% .15 h), major oklch(85% .115 h).
func keyColor(_ n: Int, minor: Bool) -> Color {
    var h = (175 - Double(n - 1) * 30).truncatingRemainder(dividingBy: 360)
    if h < 0 { h += 360 }
    return minor ? oklch(0.74, 0.15, h) : oklch(0.85, 0.115, h)
}

let night = Color(.sRGB, red: 6 / 255, green: 9 / 255, blue: 17 / 255)
let gold = Color(.sRGB, red: 247 / 255, green: 184 / 255, blue: 61 / 255)

// MARK: Drawing helpers

struct Seeded {
    var state: UInt64
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
}

/// The far stars: round dots in key colours at 18% to 40%, seeded so every render matches.
func field(_ ctx: inout GraphicsContext, size: CGSize, count: Int, seed: UInt64) {
    var r = Seeded(state: seed)
    let unit = min(size.width, size.height) / 1024
    for _ in 0..<count {
        let p = CGPoint(x: r.next() * size.width, y: r.next() * size.height)
        let d = (2 + r.next() * 4) * unit
        let n = Int(r.next() * 12) + 1
        let c = keyColor(n, minor: r.next() < 0.5).opacity(0.18 + r.next() * 0.22)
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(c))
    }
}

/// The store's star: filled, eight points, the inner points at 45% of the outer radius.
func eightPoint(center c: CGPoint, radius R: CGFloat) -> Path {
    var p = Path()
    for i in 0..<16 {
        let a = -Double.pi / 2 + Double(i) * .pi / 8
        let r = i.isMultiple(of: 2) ? R : R * 0.45
        let pt = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    p.closeSubpath()
    return p
}

/// A star of the map: a dot in its key colour with a faint halo, and a night ring so a line under it reads as
/// threaded through it.
func bead(_ ctx: inout GraphicsContext, at p: CGPoint, radius r: CGFloat, color: Color, gap: CGFloat) {
    let halo = r * 1.9
    ctx.fill(Path(ellipseIn: CGRect(x: p.x - halo, y: p.y - halo, width: halo * 2, height: halo * 2)), with: .color(color.opacity(0.16)))
    let g = r + gap
    ctx.fill(Path(ellipseIn: CGRect(x: p.x - g, y: p.y - g, width: g * 2, height: g * 2)), with: .color(night))
    ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color))
}

// MARK: The pictures

/// Pro Yearly: one turn of the wheel. Twelve stars, one per Camelot position (12 at the top, like a clock),
/// each in its minor key's colour; the hop line once round through all twelve; the gold star at the centre.
struct Yearly: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(night))
            field(&ctx, size: size, count: 90, seed: 11)
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let R = size.width * 0.35
            let line = size.width * 0.032
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)),
                       with: .color(gold), style: StrokeStyle(lineWidth: line, lineCap: .round))
            for n in 1...12 {
                let a = -Double.pi / 2 + Double(n) * .pi / 6
                bead(&ctx, at: CGPoint(x: c.x + R * cos(a), y: c.y + R * sin(a)), radius: size.width * 0.03,
                     color: keyColor(n, minor: true), gap: size.width * 0.009)
            }
            ctx.fill(eightPoint(center: c, radius: size.width * 0.11), with: .color(gold))
        }
    }
}

/// Pro Lifetime: the spiral that keeps going. From the gold star, the hop line spirals out through the 12 minors,
/// then the 12 majors, and leaves the canvas at the lower right.
struct Lifetime: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(night))
            field(&ctx, size: size, count: 90, seed: 23)
            let u = size.width / 1024
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let step = Double.pi / 6                       // a star every 30 degrees
            let last = 23 * step                           // the 24th star
            let r0 = 150 * u, rLast = 440 * u
            let b = (rLast - r0) / last
            let theta0 = (20.0 - 690.0) * .pi / 180        // so the 24th star sits at 20 degrees, right of centre
            func point(_ t: Double) -> CGPoint {
                let r = r0 + b * t, a = theta0 + t
                return CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
            }
            var path = Path()
            path.move(to: point(0))
            var t = 0.0
            while t < last { t += 0.02; path.addLine(to: point(min(t, last))) }
            // Off the canvas: the spiral's tangent, bending out past the lower-right corner.
            let end = point(last)
            let tangent = CGVector(dx: b * cos(theta0 + last) - (r0 + b * last) * sin(theta0 + last),
                                   dy: b * sin(theta0 + last) + (r0 + b * last) * cos(theta0 + last))
            let len = (tangent.dx * tangent.dx + tangent.dy * tangent.dy).squareRoot()
            let c1 = CGPoint(x: end.x + tangent.dx / len * 160 * u, y: end.y + tangent.dy / len * 160 * u)
            path.addCurve(to: CGPoint(x: size.width + 120 * u, y: size.height + 60 * u),
                          control1: c1, control2: CGPoint(x: size.width + 10 * u, y: size.height - 180 * u))
            ctx.stroke(path, with: .color(gold), style: StrokeStyle(lineWidth: size.width * 0.026, lineCap: .round, lineJoin: .round))
            for k in 0..<24 {
                let minor = k < 12
                let n = (k % 12) + 1
                bead(&ctx, at: point(Double(k) * step), radius: (minor ? 15 : 19) * u,
                     color: keyColor(n, minor: minor), gap: 8 * u)
            }
            ctx.fill(eightPoint(center: c, radius: size.width * 0.11), with: .color(gold))
        }
    }
}

/// Pro Monthly: one hop. Two stars in neighbouring key colours and one gold arc; the second star gold.
struct Monthly: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(night))
            field(&ctx, size: size, count: 90, seed: 37)
            let u = size.width / 1024
            let a = CGPoint(x: 250 * u, y: 640 * u), z = CGPoint(x: 774 * u, y: 640 * u)
            var arc = Path()
            arc.move(to: a)
            arc.addCurve(to: z, control1: CGPoint(x: 330 * u, y: 300 * u), control2: CGPoint(x: 694 * u, y: 300 * u))
            ctx.stroke(arc, with: .color(gold), style: StrokeStyle(lineWidth: size.width * 0.032, lineCap: .round))
            bead(&ctx, at: a, radius: 44 * u, color: keyColor(8, minor: true), gap: 12 * u)
            ctx.stroke(eightPoint(center: z, radius: 112 * u), with: .color(night), style: StrokeStyle(lineWidth: 24 * u, lineJoin: .round))
            ctx.fill(eightPoint(center: z, radius: 112 * u), with: .color(gold))
        }
    }
}

/// The retention image: your map, waiting. Seven stars in key colours joined by hop lines in their key colours
/// (the Star Map's language), centred; nothing gold.
struct Retention: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(night))
            field(&ctx, size: size, count: Int(90 * max(size.width, size.height) / min(size.width, size.height)), seed: 51)
            let s = min(size.width, size.height) / 1024 * 1.35
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            // A small constellation (Tidewater's corner of the demo map), in a 600 x 420 box round the centre.
            let stars: [(CGFloat, CGFloat, Int, Bool)] = [
                (-280, 60, 8, true), (-150, -110, 9, true), (-10, -40, 10, true), (120, -170, 11, true),
                (250, -60, 12, true), (90, 140, 10, false), (-120, 170, 9, false),
            ]
            let hops = [(0, 1), (1, 2), (2, 3), (3, 4), (2, 5), (0, 6), (6, 5)]
            func p(_ i: Int) -> CGPoint { CGPoint(x: c.x + stars[i].0 * s, y: c.y + stars[i].1 * s) }
            for (i, j) in hops {
                var l = Path()
                let a = p(i), b = p(j)
                let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 - 26 * s)
                l.move(to: a); l.addQuadCurve(to: b, control: mid)
                ctx.stroke(l, with: .linearGradient(Gradient(colors: [keyColor(stars[i].2, minor: stars[i].3).opacity(0.75),
                                                                     keyColor(stars[j].2, minor: stars[j].3).opacity(0.75)]),
                                                    startPoint: a, endPoint: b),
                           style: StrokeStyle(lineWidth: 7 * s, lineCap: .round))
            }
            for i in stars.indices {
                bead(&ctx, at: p(i), radius: 17 * s, color: keyColor(stars[i].2, minor: stars[i].3), gap: 6 * s)
            }
        }
    }
}

// MARK: Rendering, flattened to RGB with no alpha

@MainActor
func write<V: View>(_ view: V, _ w: Int, _ h: Int, _ url: URL) {
    let r = ImageRenderer(content: view.frame(width: CGFloat(w), height: CGFloat(h)))
    r.scale = 1
    guard let img = r.cgImage,
          let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError("render failed") }
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print(url.path)
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
MainActor.assumeIsolated {
    write(Yearly(), 1024, 1024, out.appendingPathComponent("yearly.png"))
    write(Lifetime(), 1024, 1024, out.appendingPathComponent("lifetime.png"))
    write(Monthly(), 1024, 1024, out.appendingPathComponent("monthly.png"))
    write(Retention(), 3840, 2160, out.appendingPathComponent("retention-3840.png"))
    write(Retention(), 5244, 2950, out.appendingPathComponent("retention-5244.png"))
}
