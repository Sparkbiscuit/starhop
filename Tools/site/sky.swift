// The site hero's sky: little stars and a soft key-wheel wash, with no noise clouds (Nick, 2026-12-01: "a less
// 'procedural noise' hero sky, and it should have little stars"). The Star Map itself is the page's live overlay
// (docs/design/site-sky.md), so the picture is only the night behind it.
//
//   swiftc -O -o build/site/sky Tools/site/sky.swift && build/site/sky site/img
//
// Writes sky-wide.png (2400 x 1250) and sky-narrow.png (1200 x 1300) at full size into the folder given;
// Tools/site/make-sky.sh turns them into the page's WebPs and half-size PNG fallbacks. Deterministic.

import AppKit
import Foundation

// MARK: - Plumbing

struct RNG {
    var s: UInt64
    init(_ seed: UInt64) { s = seed &* 0x9E3779B97F4A7C15 | 1 }
    mutating func next() -> Double {
        s ^= s << 13; s ^= s >> 7; s ^= s << 17
        return Double(s >> 11) / Double(1 << 53)
    }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
    mutating func gauss() -> Double {
        let u = max(next(), 1e-12), v = next()
        return sqrt(-2 * log(u)) * cos(2 * .pi * v)
    }
}

func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
func enc(_ c: Double) -> Double { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055 }

struct RGB { var r, g, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    init(hex: UInt32) {
        r = lin(Double((hex >> 16) & 0xFF) / 255); g = lin(Double((hex >> 8) & 0xFF) / 255); b = lin(Double(hex & 0xFF) / 255)
    }
    static func * (a: RGB, k: Double) -> RGB { RGB(a.r * k, a.g * k, a.b * k) }
    static func + (a: RGB, b: RGB) -> RGB { RGB(a.r + b.r, a.g + b.g, a.b + b.b) }
    func mix(_ o: RGB, _ t: Double) -> RGB { RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t) }
}

final class Canvas {
    let w: Int, h: Int
    var px: [Float]
    init(_ w: Int, _ h: Int) { self.w = w; self.h = h; px = [Float](repeating: 0, count: w * h * 3) }

    /// A round Gaussian spot of light, peak `peak` at its centre (linear light).
    func splat(_ x: Double, _ y: Double, sigma: Double, peak: Double, _ c: RGB) {
        let r = Int(ceil(sigma * 3.2))
        let x0 = max(0, Int(x) - r), x1 = min(w - 1, Int(x) + r)
        let y0 = max(0, Int(y) - r), y1 = min(h - 1, Int(y) + r)
        if x0 > x1 || y0 > y1 { return }
        let k = -1 / (2 * sigma * sigma)
        for j in y0...y1 {
            let dy = Double(j) + 0.5 - y
            for i in x0...x1 {
                let dx = Double(i) + 0.5 - x
                let a = peak * exp((dx * dx + dy * dy) * k)
                if a < 1e-5 { continue }
                let o = (j * w + i) * 3
                px[o] += Float(c.r * a); px[o + 1] += Float(c.g * a); px[o + 2] += Float(c.b * a)
            }
        }
    }

    func write(_ path: String, seed: UInt64) {
        var rng = RNG(seed)
        var bytes = [UInt8](repeating: 255, count: w * h * 4)
        for p in 0..<(w * h) {
            var c = [Double(px[p * 3]), Double(px[p * 3 + 1]), Double(px[p * 3 + 2])]
            // A soft shoulder so a bright star's core goes white instead of clipping to its hue.
            let m = c.max()!
            if m > 0.75 {
                let t = 0.75 + 0.25 * (1 - exp(-(m - 0.75) / 0.25))
                let over = (m - t) / m
                c = c.map { $0 * t / m + over * 0.9 * t }
            }
            for k in 0..<3 {
                // Triangular dither below one step, so the wash has no bands.
                let d = (rng.next() + rng.next() - 1) / 255
                bytes[p * 4 + k] = UInt8(max(0, min(255, (enc(max(0, min(1, c[k]))) + d) * 255 + 0.5)))
            }
        }
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: w * 4, bitsPerPixel: 32)!
        bytes.withUnsafeBufferPointer { _ = memcpy(rep.bitmapData!, $0.baseAddress!, w * h * 4) }
        let tagged = rep.retagging(with: .sRGB)!
        try! tagged.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
}

// MARK: - The sky

struct Layout {
    let w: Int, h: Int
    /// The Milky Way's middle line, as a fraction of the height at x (0 to 1 across), and its half-height.
    let bandY: (Double) -> Double
    let bandSigma: Double
    let fieldStars: Int, bandStars: Int, dust: Int
    let seed: UInt64
}

func render(_ L: Layout) -> Canvas {
    let W = Double(L.w), H = Double(L.h)
    let cv = Canvas(L.w, L.h)
    var rng = RNG(L.seed)
    let night = RGB(hex: 0x060911)

    // The band's shape: star clouds (where it thickens) and two dark rifts (where dust hides it), each a smooth
    // shape placed along it. No noise: the texture is all stars.
    struct Blob { let x, y, sx, sy, k: Double }
    var clouds: [Blob] = []
    for i in 0..<9 {
        let fx = (Double(i) + rng.range(0.15, 0.85)) / 9
        clouds.append(Blob(x: fx, y: L.bandY(fx) + rng.range(-0.3, 0.3) * L.bandSigma,
                           sx: rng.range(0.05, 0.10), sy: L.bandSigma * rng.range(0.45, 0.8), k: rng.range(0.5, 1.0)))
    }
    let riftPhase = rng.range(0, 6.28), riftPhase2 = rng.range(0, 6.28)
    func rift(_ fx: Double, _ fy: Double) -> Double {
        let c = L.bandY(fx)
        let a = (fy - (c - 0.12 * L.bandSigma + 0.18 * L.bandSigma * sin(fx * 7 + riftPhase))) / (0.16 * L.bandSigma)
        let b = (fy - (c + 0.35 * L.bandSigma + 0.15 * L.bandSigma * sin(fx * 5 + riftPhase2))) / (0.11 * L.bandSigma)
        let sa = 0.5 + 0.5 * sin(fx * 4.3 + riftPhase2), sb = max(0, sin(fx * 3.1 + riftPhase))
        return min(1, 0.85 * sa * exp(-a * a / 2) + 0.6 * sb * exp(-b * b / 2))
    }
    func band(_ fx: Double, _ fy: Double) -> Double {
        let d = (fy - L.bandY(fx)) / L.bandSigma
        var v = 0.55 * exp(-d * d / 2)
        for c in clouds {
            let dx = (fx - c.x) / c.sx, dy = (fy - c.y) / c.sy
            v += 0.6 * c.k * exp(-(dx * dx + dy * dy) / 2)
        }
        return min(1.4, v) * (1 - 0.8 * rift(fx, fy))
    }

    // 1. The ground: night, a faint cool lift high in the middle, and the band's own light, pale at its heart and
    //    bluer at its edges, never more than a breath over the night.
    let heart = RGB(hex: 0xB9B4CC), edge = RGB(hex: 0x4A5C96), lift = RGB(hex: 0x0D1430)
    for j in 0..<L.h {
        let fy = (Double(j) + 0.5) / H
        for i in 0..<L.w {
            let fx = (Double(i) + 0.5) / W
            let b = band(fx, fy)
            let d = abs(fy - L.bandY(fx)) / L.bandSigma
            let col = heart.mix(edge, min(1, d / 1.6))
            let up = exp(-pow((fx - 0.5) / 0.5, 2) - pow((fy - 0.15) / 0.4, 2))
            let c = night + lift * (0.5 * up) + col * (0.0085 * b)
            let o = (j * L.w + i) * 3
            cv.px[o] = Float(c.r); cv.px[o + 1] = Float(c.g); cv.px[o + 2] = Float(c.b)
        }
    }

    // Star colours: mostly white, some blue-white, some warm, as a real sky's are.
    func starTint() -> RGB {
        let u = rng.next()
        if u < 0.50 { return RGB(1, 1, 1) }
        if u < 0.80 { return RGB(0.76, 0.85, 1.0) }
        if u < 0.95 { return RGB(1.0, 0.89, 0.74) }
        return RGB(1.0, 0.76, 0.58)
    }

    // A star's brightness: many faint, few bright (a power law, as star counts rise with magnitude).
    func peak(_ lo: Double, _ hi: Double, _ k: Double) -> Double { min(hi, lo * pow(max(rng.next(), 1e-9), -k)) }

    func star(_ x: Double, _ y: Double, _ p: Double) {
        let tint = starTint()
        let s = 0.5 + 0.28 * min(1.6, p)
        cv.splat(x, y, sigma: s, peak: min(p, 1.2), tint)
        if p > 0.9 { cv.splat(x, y, sigma: 2.4 + 1.6 * min(1, p - 0.9), peak: 0.028 * p, tint) }
    }

    // 2. The dust: tens of thousands of stars too faint to pick out, thick in the band's clouds and thin in its
    //    rifts. This is what reads as the Milky Way.
    var placed = 0
    while placed < L.dust {
        let fx = rng.next(), fy = rng.next()
        if rng.next() * 1.4 > band(fx, fy) { continue }
        cv.splat(fx * W, fy * H, sigma: 0.5, peak: rng.range(0.008, 0.04), starTint())
        placed += 1
    }

    // 3. The band's stars, a little brighter on average.
    placed = 0
    while placed < L.bandStars {
        let fx = rng.next(), fy = rng.next()
        if rng.next() * 1.4 > band(fx, fy) { continue }
        star(fx * W, fy * H, peak(0.05, 1.8, 0.95))
        placed += 1
    }

    // 4. The field: little stars everywhere, a few of them bright.
    for _ in 0..<L.fieldStars {
        star(rng.range(0, W), rng.range(0, H), peak(0.035, 2.0, 1.0))
    }
    return cv
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "site/img"
// The band crosses the hero's visible top half on a gentle diagonal, low on the left and high on the right.
let wide = Layout(w: 2400, h: 1250,
                  bandY: { fx in 0.44 - 0.30 * fx + 0.035 * sin(fx * 5.5) },
                  bandSigma: 0.10, fieldStars: 2600, bandStars: 1800, dust: 30000, seed: 7)
let narrow = Layout(w: 1200, h: 1300,
                    bandY: { fx in 0.46 - 0.32 * fx + 0.03 * sin(fx * 4.5) },
                    bandSigma: 0.11, fieldStars: 1300, bandStars: 900, dust: 15000, seed: 11)
render(wide).write("\(out)/sky-wide.png", seed: 1)
render(narrow).write("\(out)/sky-narrow.png", seed: 2)
print("wrote \(out)/sky-wide.png, \(out)/sky-narrow.png")
