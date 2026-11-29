// The promoted in-app purchase images (1024 × 1024) and the retention message's image (3840 × 2160 and
// 5244 × 2950), in the Star Map's own drawing (kit.swift). docs/marketing/store/promo.md has the brief.
import SwiftUI

/// Where key n sits on the Wheel: 12 at the top, clockwise, 30° a step.
func wheelAngle(_ n: Int) -> Double { -Double.pi / 2 + Double(n % 12) * .pi / 6 }

// MARK: Pro Yearly: one turn of the wheel

struct YearlyArt: View {
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let R = size.width * 0.40
            let rb = R * 0.80, ra = R * 0.56
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.night))
            drawFarStars(&ctx, size: size, seed: 7, boost: 1.6)
            // The Wheel's clouds: each key's cloud on its cell, the majors a little brighter (the app's recipe,
            // turned up for a picture).
            var clouds: [Cloud] = []
            var r = Seeded(101)
            for n in 1...12 {
                for b in [false, true] {
                    let key = Key(n, b), rad = b ? rb : ra, a = wheelAngle(n)
                    let peak = (b ? 0.20 : 0.16) * r.range(0.75, 1.15)
                    clouds.append(Cloud(x: c.x + cos(a) * rad, y: c.y + sin(a) * rad, sigma: 0.15 * R, color: key.srgb, peak: peak))
                    for _ in 0..<2 {
                        let off = r.range(-0.22, 0.22), d = rad * r.range(0.85, 1.18)
                        clouds.append(Cloud(x: c.x + cos(a + off) * d, y: c.y + sin(a + off) * d, sigma: r.range(0.07, 0.11) * R, color: key.srgb, peak: peak * 0.7))
                    }
                }
            }
            drawNebula(&ctx, clouds: clouds, in: CGRect(origin: .zero, size: size), noisePeriod: 0.6 * R, quiet: (c, 0.34 * R))
            // The year: one turn through the twelve majors, in gold, from the top star back to it.
            let scale = 2.4
            var pts: [CGPoint] = []
            for n in 1...12 { pts.append(CGPoint(x: c.x + cos(wheelAngle(n)) * rb, y: c.y + sin(wheelAngle(n)) * rb)) }
            // The saved lines inside the wheel, in their keys' colours: each minor to its major and its neighbour.
            for n in 1...12 {
                let a = CGPoint(x: c.x + cos(wheelAngle(n)) * ra, y: c.y + sin(wheelAngle(n)) * ra)
                let bpt = pts[n - 1]
                if let cv = curve(from: a, to: bpt, ra: 6 * scale, rb: 7 * scale, scale: scale) {
                    drawLine(&ctx, cv, from: Key(n, false).color, to: Key(n, true).color, width: 1.5, alpha: 0.45, scale: scale, dot: false)
                }
                let a2 = CGPoint(x: c.x + cos(wheelAngle(n + 1)) * ra, y: c.y + sin(wheelAngle(n + 1)) * ra)
                if let cv = curve(from: a, to: a2, ra: 6 * scale, rb: 6 * scale, bend: -0.12, scale: scale) {
                    drawLine(&ctx, cv, from: Key(n, false).color, to: Key(n + 1, false).color, width: 1.5, alpha: 0.4, scale: scale, dot: false)
                }
            }
            for k in 0..<12 {
                let a = pts[(k + 11) % 12], b = pts[k]  // 12 → 1 → 2 … → 12
                let from = k == 0 ? Ink.gold : Key(k, true).color, to = Key(k + 1, true).color
                if let cv = curve(from: a, to: b, ra: 7 * scale, rb: 7 * scale, bend: -0.14, scale: scale) {
                    drawRouteHop(&ctx, cv, from: from, to: k == 11 ? Ink.gold : to, scale: scale, haloBoost: 1.15, core: 2.6)
                }
            }
            for n in 1...12 {
                let a = CGPoint(x: c.x + cos(wheelAngle(n)) * ra, y: c.y + sin(wheelAngle(n)) * ra)
                drawStar(&ctx, at: a, color: Key(n, false).color, magnitude: .third, scale: scale, glow: 1.3)
            }
            for n in 1...12 where n != 12 {
                drawStar(&ctx, at: pts[n - 1], color: Key(n, true).color, magnitude: .second, scale: scale, glow: 1.4)
            }
            // The turn's start and end: a gold first-magnitude star at the top.
            drawStar(&ctx, at: pts[11], color: Ink.gold, magnitude: .first, scale: scale * 1.35, glow: 2.2)
            drawVignette(&ctx, size: size, strength: 0.5)
        }
    }
}

// MARK: Pro Lifetime: the road that doesn't end

struct LifetimeArt: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.night))
            drawFarStars(&ctx, size: size, seed: 19, boost: 1.6)
            // A sky of small constellations, and one long route across it, entering and leaving off the edges.
            let route: [(Double, Double, String)] = [
                (-0.10, 0.92, "5A"), (0.12, 0.84, "6A"), (0.27, 0.72, "7A"), (0.36, 0.56, "8A"), (0.50, 0.47, "9A"),
                (0.64, 0.46, "10A"), (0.75, 0.36, "11A"), (0.80, 0.22, "12A"), (0.92, 0.10, "1A"), (1.12, 0.02, "2A"),
            ]
            let others: [(Double, Double, String)] = [
                (0.12, 0.58, "7B"), (0.22, 0.66, "6B"), (0.08, 0.40, "8B"), (0.24, 0.30, "9B"), (0.18, 0.16, "10B"),
                (0.52, 0.80, "4A"), (0.66, 0.74, "3B"), (0.80, 0.84, "2B"), (0.90, 0.70, "1B"), (0.94, 0.48, "12B"),
                (0.46, 0.18, "11B"), (0.58, 0.24, "12B"), (0.34, 0.08, "10B"), (0.62, 0.60, "9B"),
            ]
            func pt(_ p: (Double, Double, String)) -> CGPoint { CGPoint(x: p.0 * w, y: p.1 * h) }
            let all = (route + others).map { (pt($0), Key($0.2)) }
            drawNebula(&ctx, clouds: cloudsAround(all, sigma: w * 0.07, peak: 0.11, satellites: 3, spread: 1.4, seed: 55),
                       in: CGRect(origin: .zero, size: size), noisePeriod: w * 0.22)
            let scale = 2.2
            // Faint saved lines among the others.
            let pairs = [(0, 1), (1, 2), (0, 2), (3, 4), (5, 6), (6, 7), (7, 8), (8, 9), (10, 11), (12, 10), (13, 6)]
            for (i, j) in pairs {
                if let cv = curve(from: pt(others[i]), to: pt(others[j]), ra: 5 * scale, rb: 5 * scale, scale: scale) {
                    drawLine(&ctx, cv, from: Key(others[i].2).color, to: Key(others[j].2).color, width: 1.5, alpha: 0.4, scale: scale)
                }
            }
            for k in 0..<(route.count - 1) {
                if let cv = curve(from: pt(route[k]), to: pt(route[k + 1]), ra: 6 * scale, rb: 6 * scale, bend: 0.10, scale: scale) {
                    drawRouteHop(&ctx, cv, from: k == 4 ? Ink.gold : Key(route[k].2).color, to: k + 1 == 4 ? Ink.gold : Key(route[k + 1].2).color,
                                 scale: scale, haloBoost: 1.4, core: 2.8)
                }
            }
            for o in others { drawStar(&ctx, at: pt(o), color: Key(o.2).color, magnitude: .fourth, scale: scale, glow: 1.2, alpha: 0.85) }
            for (k, s) in route.enumerated() where k > 0 && k < route.count - 1 {
                drawStar(&ctx, at: pt(s), color: k == 4 ? Ink.gold : Key(s.2).color, magnitude: k == 4 ? .first : .second,
                         scale: k == 4 ? scale * 1.35 : scale, glow: k == 4 ? 2.0 : 1.5)
            }
            drawVignette(&ctx, size: size, strength: 0.45)
        }
    }
}

// MARK: Pro Monthly: one hop

struct MonthlyArt: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.night))
            drawFarStars(&ctx, size: size, seed: 31, boost: 1.6)
            let a = CGPoint(x: w * 0.27, y: h * 0.64), b = CGPoint(x: w * 0.73, y: h * 0.40)
            let ka = Key("8A"), kb = Key("9A")
            var clouds = cloudsAround([(a, ka), (b, kb)], sigma: w * 0.12, peak: 0.16, satellites: 4, spread: 1.3, seed: 77)
            clouds.append(Cloud(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 + h * 0.06, sigma: w * 0.1, color: ka.srgb, peak: 0.06))
            drawNebula(&ctx, clouds: clouds, in: CGRect(origin: .zero, size: size), noisePeriod: w * 0.3)
            let scale = 5.0
            if let cv = curve(from: a, to: b, ra: 7.5 * scale, rb: 7.5 * scale, bend: 0.16, scale: scale) {
                drawRouteHop(&ctx, cv, from: ka.color, to: Ink.gold, scale: scale, haloBoost: 1.6, core: 3.0)
            }
            drawStar(&ctx, at: a, color: ka.color, magnitude: .first, scale: scale, glow: 1.3)
            drawStar(&ctx, at: b, color: Ink.gold, magnitude: .first, scale: scale, glow: 1.6)
            drawVignette(&ctx, size: size, strength: 0.45)
        }
    }
}

// MARK: The retention image: your sky, waiting

/// A quiet constellation with its saved lines in their keys' colours and its clouds round it. Nothing gold:
/// gold is for buying, not leaving.
struct RetentionArt: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.night))
            drawFarStars(&ctx, size: size, seed: 43, boost: 1.4)
            // Composed in the middle 60% by 70%, so a centre crop of either shape keeps it.
            let stars: [(Double, Double, String, Magnitude)] = [
                (0.30, 0.56, "8A", .second), (0.39, 0.38, "9A", .first), (0.50, 0.47, "10A", .second), (0.58, 0.30, "11A", .third),
                (0.69, 0.42, "12A", .second), (0.56, 0.66, "10B", .third), (0.42, 0.70, "9B", .fourth), (0.76, 0.62, "1A", .fourth),
            ]
            func pt(_ i: Int) -> CGPoint { CGPoint(x: stars[i].0 * w, y: stars[i].1 * h) }
            drawNebula(&ctx, clouds: cloudsAround(stars.indices.map { (pt($0), Key(stars[$0].2)) }, sigma: h * 0.11, peak: 0.09, satellites: 3, spread: 1.4, seed: 91),
                       in: CGRect(origin: .zero, size: size), noisePeriod: h * 0.3)
            let scale = h / 540 * 1.5
            for (i, j) in [(0, 1), (1, 2), (2, 3), (3, 4), (2, 5), (0, 6), (6, 5), (4, 7)] {
                if let cv = curve(from: pt(i), to: pt(j), ra: 6 * scale, rb: 6 * scale, scale: scale) {
                    drawLine(&ctx, cv, from: Key(stars[i].2).color, to: Key(stars[j].2).color, width: 1.6, alpha: 0.6, scale: scale)
                }
            }
            for (i, s) in stars.enumerated() { drawStar(&ctx, at: pt(i), color: Key(s.2).color, magnitude: s.3, scale: scale, glow: 1.3) }
            drawVignette(&ctx, size: size, strength: 0.4)
        }
    }
}
