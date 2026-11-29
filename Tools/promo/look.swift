// The trailer's nebula look board (four 1920 × 1080 style frames) and the in-app nebula mocks (real screens with
// the app's nebula added where it would go). docs/marketing/store/promo.md has the reasons.
import SwiftUI

// MARK: - The look board

enum Look: String, CaseIterable { case deep, hop, wheel, drop }

/// Soft out-of-focus stars in the foreground, for depth in a moving shot: a disc of light in a key colour, no
/// ring, no streak.
func drawBokeh(_ ctx: inout GraphicsContext, at p: CGPoint, radius: Double, color: Color, alpha: Double) {
    var c = ctx
    c.blendMode = .plusLighter
    c.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)), with: .radialGradient(
        Gradient(stops: [.init(color: color.opacity(alpha), location: 0), .init(color: color.opacity(alpha * 0.8), location: 0.6), .init(color: color.opacity(0), location: 1)]),
        center: p, startRadius: 0, endRadius: radius))
}

struct LookFrame: View {
    var look: Look
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height, full = CGRect(origin: .zero, size: size)
            ctx.fill(Path(full), with: .color(Ink.night))
            switch look {
            case .deep:
                // A deep field: three cloud layers at three scales (far haze, the bank, near wisps softened as if
                // out of focus), two layers of far stars, and a small constellation in the middle distance.
                drawFarStars(&ctx, size: size, seed: 1, boost: 1.4, density: 1.6)
                drawNebula(&ctx, clouds: skyClouds([(0.2, 0.3, "10A", 1), (0.75, 0.6, "9A", 1), (0.5, 0.1, "11A", 0.8)], unit: size, sigma: w * 0.22, peak: 0.07, seed: 1),
                           in: full, noisePeriod: w * 0.5)
                drawNebula(&ctx, clouds: skyClouds([(0.38, 0.48, "11A", 1), (0.55, 0.40, "12A", 1), (0.66, 0.56, "1A", 0.9), (0.30, 0.62, "9A", 0.8)], unit: size, sigma: w * 0.08, peak: 0.16, seed: 2),
                           in: full, noisePeriod: w * 0.16)
                drawFarStars(&ctx, size: size, seed: 2, boost: 2.6, density: 0.25)
                let pts: [(Double, Double, String, Magnitude)] = [(0.38, 0.46, "11A", .second), (0.50, 0.36, "12A", .first), (0.62, 0.47, "1A", .third),
                                                                  (0.56, 0.62, "12B", .fourth), (0.42, 0.64, "10A", .third)]
                func P(_ i: Int) -> CGPoint { CGPoint(x: pts[i].0 * w, y: pts[i].1 * h) }
                for (i, j) in [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)] {
                    if let cv = curve(from: P(i), to: P(j), ra: 12, rb: 12, scale: 2.2) { drawLine(&ctx, cv, from: Key(pts[i].2).color, to: Key(pts[j].2).color, alpha: 0.6, scale: 2.2) }
                }
                for (i, s) in pts.enumerated() { drawStar(&ctx, at: P(i), color: Key(s.2).color, magnitude: s.3, scale: 2.2, glow: 1.4) }
                var near = ctx
                near.addFilter(.blur(radius: 10))
                drawNebula(&near, clouds: skyClouds([(0.05, 0.85, "8A", 1), (0.95, 0.12, "1A", 1), (0.9, 0.9, "10A", 0.8)], unit: size, sigma: w * 0.07, peak: 0.16, seed: 3),
                           in: full, noisePeriod: w * 0.12)
                drawBokeh(&ctx, at: CGPoint(x: w * 0.08, y: h * 0.2), radius: 46, color: Key("11A").color, alpha: 0.10)
                drawBokeh(&ctx, at: CGPoint(x: w * 0.9, y: h * 0.78), radius: 64, color: Key("9A").color, alpha: 0.08)
            case .hop:
                // The hop up close: two stars large, the route between them through a lane of cloud in their colours,
                // the camera tracking along the line.
                drawFarStars(&ctx, size: size, seed: 4, boost: 1.8, density: 1.2)
                let a = CGPoint(x: w * 0.24, y: h * 0.66), b = CGPoint(x: w * 0.78, y: h * 0.36)
                var lane: [Cloud] = []
                for k in 0...8 {
                    let t = Double(k) / 8
                    let p = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t + sin(t * .pi) * h * 0.08)
                    lane += cloudsAround([(p, t < 0.5 ? Key("8A") : Key("9A"))], sigma: w * 0.05, peak: 0.16, satellites: 2, spread: 1.6, seed: UInt64(10 + k))
                }
                drawNebula(&ctx, clouds: lane, in: full, noisePeriod: w * 0.14)
                drawNebula(&ctx, clouds: skyClouds([(0.1, 0.2, "10A", 0.8), (0.92, 0.85, "7A", 0.7)], unit: size, sigma: w * 0.15, peak: 0.07, seed: 5), in: full, noisePeriod: w * 0.4)
                if let cv = curve(from: a, to: b, ra: 34, rb: 34, bend: -0.12, scale: 4.5) {
                    drawRouteHop(&ctx, cv, from: Key("8A").color, to: Key("9A").color, scale: 4.5, haloBoost: 1.3, core: 2.6)
                }
                drawStar(&ctx, at: a, color: Key("8A").color, magnitude: .first, scale: 4.5, glow: 1.3)
                drawStar(&ctx, at: b, color: Key("9A").color, magnitude: .first, scale: 4.5, glow: 1.3)
                drawBokeh(&ctx, at: CGPoint(x: w * 0.92, y: h * 0.82), radius: 90, color: Key("8A").color, alpha: 0.07)
                drawBokeh(&ctx, at: CGPoint(x: w * 0.06, y: h * 0.14), radius: 60, color: Key("10A").color, alpha: 0.08)
            case .wheel:
                // The Wheel seen at an angle, as an orbiting camera would: the clouds and lines lie in its plane,
                // the stars stay round (they're lights, not discs).
                drawFarStars(&ctx, size: size, seed: 6, boost: 1.6)
                let R = h * 0.62
                var t = CGAffineTransform(translationX: w * 0.5, y: h * 0.54)
                t = t.rotated(by: -0.18).scaledBy(x: 1, y: 0.40)
                var clouds: [Cloud] = []
                var r = Seeded(6)
                for n in 1...12 { for bb in [false, true] {
                    let rad = bb ? R * 0.8 : R * 0.56, an = wheelAngle(n)
                    clouds.append(Cloud(x: cos(an) * rad, y: sin(an) * rad, sigma: R * 0.15, color: Key(n, bb).srgb, peak: (bb ? 0.26 : 0.21) * r.range(0.75, 1.15)))
                } }
                var plane = ctx
                plane.concatenate(t)
                drawNebula(&plane, clouds: clouds, in: CGRect(x: -R * 1.2, y: -R * 1.2, width: R * 2.4, height: R * 2.4), noisePeriod: R * 0.6, quiet: (.zero, R * 0.34))
                func Q(_ n: Int, _ bb: Bool) -> CGPoint { let rad = bb ? R * 0.8 : R * 0.56; return CGPoint(x: cos(wheelAngle(n)) * rad, y: sin(wheelAngle(n)) * rad).applying(t) }
                for n in 1...12 {
                    if let cv = curve(from: Q(n, false), to: Q(n, true), ra: 10, rb: 10, scale: 1.6) { drawLine(&ctx, cv, from: Key(n, false).color, to: Key(n, true).color, alpha: 0.45, scale: 1.6, dot: false) }
                    if let cv = curve(from: Q(n, true), to: Q(n + 1, true), ra: 10, rb: 10, bend: -0.1, scale: 1.6) { drawLine(&ctx, cv, from: Key(n, true).color, to: Key(n + 1, true).color, alpha: 0.5, scale: 1.6, dot: false) }
                }
                // Depth: the near side of the wheel (lower on screen) a magnitude brighter and larger.
                for n in 1...12 { for bb in [false, true] {
                    let p = Q(n, bb), near = (p.y - h * 0.54) / (R * 0.4)
                    drawStar(&ctx, at: p, color: Key(n, bb).color, magnitude: bb ? .second : .third, scale: 2.2 + 0.7 * near, glow: 1.4)
                } }
            case .drop:
                // The drop: Mixed In as a moment. One gold star, the cloud behind it lit warm, the cool sky round
                // it, the lines it can go to reaching out faintly.
                drawFarStars(&ctx, size: size, seed: 8, boost: 1.6)
                let c = CGPoint(x: w * 0.56, y: h * 0.48)
                drawNebula(&ctx, clouds: skyClouds([(0.1, 0.3, "10A", 1), (0.9, 0.2, "11A", 1), (0.2, 0.85, "9A", 0.8), (0.88, 0.8, "1A", 0.8)], unit: size, sigma: w * 0.12, peak: 0.10, seed: 8),
                           in: full, noisePeriod: w * 0.3)
                drawNebula(&ctx, clouds: cloudsAround([(c, Key("4A")), (CGPoint(x: c.x - w * 0.05, y: c.y + h * 0.05), Key("5A"))], sigma: w * 0.06, peak: 0.17, satellites: 6, spread: 1.8, seed: 9),
                           in: full, noisePeriod: w * 0.07)
                let outs: [(Double, Double, String)] = [(0.30, 0.30, "3A"), (0.34, 0.74, "4B"), (0.80, 0.24, "5B"), (0.84, 0.70, "6A"), (0.62, 0.86, "5A"), (0.46, 0.12, "3B")]
                for o in outs {
                    let p = CGPoint(x: o.0 * w, y: o.1 * h)
                    if let cv = curve(from: c, to: p, ra: 40, rb: 14, scale: 1.8) { drawLine(&ctx, cv, from: Ink.gold, to: Key(o.2).color, alpha: 0.45, scale: 1.8) }
                    drawStar(&ctx, at: p, color: Key(o.2).color, magnitude: .third, scale: 1.8, glow: 1.2)
                }
                drawStar(&ctx, at: c, color: Ink.gold, magnitude: .first, scale: 4.2, glow: 2.4)
            }
            drawVignette(&ctx, size: size, strength: 0.55)
        }
    }
}

/// The four frames on one sheet, each labelled, for Nick.
struct LookBoard: View {
    var dir: URL
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            let names = ["A  Deep field: slow push in", "B  The hop: track along the line", "C  The Wheel: orbit", "D  The drop: push in on the mix"]
            let cw = (size.width - 24) / 2, ch = cw * 9 / 16
            for (i, look) in Look.allCases.enumerated() {
                let x = Double(i % 2) * (cw + 24), y = Double(i / 2) * (ch + 90)
                if let img = loadImage(dir.appending(path: "look-\(look.rawValue).png").path) {
                    ctx.draw(Image(decorative: img, scale: 1), in: CGRect(x: x, y: y, width: cw, height: ch))
                }
                ctx.draw(Text(names[i]).font(.system(size: 30, weight: .semibold)).foregroundColor(Ink.ink1), at: CGPoint(x: x + 8, y: y + ch + 40), anchor: .leading)
            }
        }
    }
}

// MARK: - The in-app nebula mocks

/// Clouds taken from a screen's own colour: where the screen shows a saturated light (a star, a lit line), a cloud
/// of that colour sits behind it, which is the Star Map's own rule (clouds round the constellations, in their keys).
func cloudsFromScreen(_ img: CGImage, in rect: CGRect, region: CGRect, cell: Int = 36, sigma: Double, peak: Double, minSat: Double = 0.3, minLight: Double = 0.05, limit: Int = 400) -> [Cloud] {
    let gw = img.width / cell, gh = img.height / cell
    guard let c = CGContext(data: nil, width: gw, height: gh, bitsPerComponent: 8, bytesPerRow: gw * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
    c.interpolationQuality = .high
    c.draw(img, in: CGRect(x: 0, y: 0, width: gw, height: gh))
    let px = c.data!.bindMemory(to: UInt8.self, capacity: gw * gh * 4)
    var found: [(Double, Cloud)] = []
    for y in 0..<gh { for x in 0..<gw {
        let i = (y * gw + x) * 4   // a bitmap context keeps its top row first
        let r = Double(px[i]) / 255, g = Double(px[i + 1]) / 255, b = Double(px[i + 2]) / 255
        let mx = max(r, g, b), mn = min(r, g, b)
        guard mx > minLight, (mx - mn) / mx > minSat else { continue }
        let fx = (Double(x) + 0.5) / Double(gw), fy = (Double(y) + 0.5) / Double(gh)
        guard region.contains(CGPoint(x: fx, y: fy)) else { continue }
        let colour = SRGBColor(red: r / mx, green: g / mx, blue: b / mx)
        found.append((mx * (mx - mn), Cloud(x: rect.minX + fx * rect.width, y: rect.minY + fy * rect.height, sigma: sigma, color: colour, peak: peak * min(1, mx * 2))))
    } }
    return found.sorted { $0.0 > $1.0 }.prefix(limit).map { $0.1 }
}

enum AppMock: String, CaseIterable { case map, path, plans, mixed }

/// A real screen with the nebula added under it: the nebula is drawn first and the screen over it with Lighten,
/// so type and controls stay exactly as they are and the cloud shows only where the screen is dark sky.
struct AppMockView: View {
    var mock: AppMock
    var path: String
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height, full = CGRect(origin: .zero, size: size)
            guard let img = loadImage(path) else { return }
            ctx.fill(Path(full), with: .color(.black))
            switch mock {
            case .map:
                // The Star Map in Links: clouds round every constellation in its keys' colours, about twice the
                // app's constellation recipe, kept off the bars.
                drawNebula(&ctx, clouds: cloudsFromScreen(img, in: full, region: CGRect(x: 0, y: 0.14, width: 1, height: 0.68), cell: 24, sigma: w * 0.04, peak: 0.045),
                           in: full, noisePeriod: w * 0.12)
            case .path:
                // Find a Path: a lane of cloud along the lit route only, in the route's colours; the rest as it is.
                drawNebula(&ctx, clouds: cloudsFromScreen(img, in: full, region: CGRect(x: 0, y: 0.36, width: 1, height: 0.24), cell: 24, sigma: w * 0.045, peak: 0.09, minSat: 0.4, minLight: 0.3),
                           in: full, noisePeriod: w * 0.1)
            case .plans:
                // Plans: the header's sky. Clouds round the mark and behind the title, none under the list or the
                // prices, so the page stays a page.
                drawNebula(&ctx, clouds: skyClouds([(0.22, 0.16, "9A", 1), (0.80, 0.13, "11A", 1), (0.55, 0.22, "10A", 0.8), (0.40, 0.08, "12A", 0.6)], unit: size,
                                                   sigma: w * 0.11, peak: 0.28, seed: 21), in: CGRect(x: 0, y: 0, width: w, height: h * 0.36), noisePeriod: w * 0.25)
            case .mixed:
                // Booth's Mixed In: for two seconds a cloud in the new song's key (Ritual, 2B) rises behind Now, then
                // fades to black. Drawn here at its brightest.
                drawNebula(&ctx, clouds: cloudsAround([(CGPoint(x: w * 0.30, y: h * 0.17), Key("2B")), (CGPoint(x: w * 0.62, y: h * 0.13), Key("2A"))], sigma: w * 0.13, peak: 0.18,
                                                      satellites: 4, spread: 1.5, seed: 31), in: CGRect(x: 0, y: 0, width: w, height: h * 0.34), noisePeriod: w * 0.25)
            }
            var screen = ctx
            screen.blendMode = .lighten
            screen.draw(Image(decorative: img, scale: 1), in: full)
        }
    }
}
