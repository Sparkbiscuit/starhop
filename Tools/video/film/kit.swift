// The film's engine: the scene (Tools/video/scene.py's export of the storyboards' galaxy), the camera, and the galaxy
// drawn at full size, frame by frame. The boards drew this sky as SVG stills (Tools/promo/storyboard/previz.py); the
// film draws the same stars, lines and clouds with the same rules, in light that adds up, with a soft bloom and a
// film's shoulder, so stars glow as the app's do. Panels, names and words go over it in ui.swift.
import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers
import simd

typealias V3 = SIMD3<Double>

// MARK: - Arguments and the frame

let argv = CommandLine.arguments
func arg(_ name: String) -> String? {
    guard let i = argv.firstIndex(of: name), i + 1 < argv.count else { return nil }
    return argv[i + 1]
}
let renderScale = Double(arg("--scale") ?? "1") ?? 1
let W = Int((1080 * renderScale).rounded()), H = Int((1920 * renderScale).rounded())
let Wd = Double(W), Hd = Double(H)
/// A board unit: the storyboards drew 9:16 frames at 540 wide.
let u = Wd / 540
let FPS = 30.0

// MARK: - Maths

@inline(__always) func clamp(_ x: Double, _ a: Double = 0, _ b: Double = 1) -> Double { min(b, max(a, x)) }
@inline(__always) func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inline(__always) func lerp(_ a: V3, _ b: V3, _ t: Double) -> V3 { a + (b - a) * t }
/// 0 before a, 1 after b, a straight ramp between.
@inline(__always) func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double { clamp((t - a) / (b - a)) }
func smooth(_ x: Double) -> Double { let t = clamp(x); return t * t * (3 - 2 * t) }
func easeInOut(_ x: Double) -> Double { let t = clamp(x); return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
func easeOut(_ x: Double) -> Double { let t = clamp(x); return 1 - pow(1 - t, 3) }
func easeOutQuint(_ x: Double) -> Double { let t = clamp(x); return 1 - pow(1 - t, 5) }
func easeIn(_ x: Double) -> Double { let t = clamp(x); return t * t * t }
/// A cubic Bézier timing curve, as a motion designer sets one (x1, y1, x2, y2, CSS's order), solved for time.
struct Bezier {
    let x1, y1, x2, y2: Double
    init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) { self.x1 = x1; self.y1 = y1; self.x2 = x2; self.y2 = y2 }
    func callAsFunction(_ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        func at(_ s: Double, _ a: Double, _ b: Double) -> Double { let m = 1 - s; return 3 * m * m * s * a + 3 * m * s * s * b + s * s * s }
        var lo = 0.0, hi = 1.0, s = x
        for _ in 0..<32 { s = (lo + hi) / 2; if at(s, x1, x2) < x { lo = s } else { hi = s } }
        return at(s, y1, y2)
    }
}
/// The app's springs, as SwiftUI runs them (App/Components/Motion.swift): the step from 0 to 1, `dt` seconds in.
/// `response` is the spring's duration; `damping` is 1 for a critically damped one, 1 minus the bounce otherwise.
func spring(_ dt: Double, response: Double, damping: Double = 1) -> Double {
    if dt <= 0 { return 0 }
    let w0 = 2 * .pi / response
    if damping >= 1 { return 1 - exp(-w0 * dt) * (1 + w0 * dt) }
    let wd = w0 * sqrt(1 - damping * damping)
    return 1 - exp(-damping * w0 * dt) * (cos(wd * dt) + damping * w0 / wd * sin(wd * dt))
}

// MARK: - Colour

struct RGB { var r, g, b: Double }
func hex(_ s: String) -> RGB {
    let v = UInt32(s.dropFirst(), radix: 16) ?? 0
    return RGB(r: Double((v >> 16) & 255) / 255, g: Double((v >> 8) & 255) / 255, b: Double(v & 255) / 255)
}
func hex(_ v: UInt32) -> RGB { RGB(r: Double((v >> 16) & 255) / 255, g: Double((v >> 8) & 255) / 255, b: Double(v & 255) / 255) }
func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB { RGB(r: lerp(a.r, b.r, t), g: lerp(a.g, b.g, t), b: lerp(a.b, b.b, t)) }
@inline(__always) func toLinear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
@inline(__always) func toSRGB(_ c: Double) -> Double { c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055 }
extension RGB {
    var linear: RGB { RGB(r: toLinear(r), g: toLinear(g), b: toLinear(b)) }
    func cg(_ a: Double = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
}
let white = RGB(r: 1, g: 1, b: 1)
/// The app's own colours (App/Resources/Assets.xcassets, dark).
let starGold = hex(0xF7B83D), ink1 = hex(0xE8ECF4), ink2 = hex(0xA5ABB8), ink3 = hex(0x6F7581)
let bandGood = hex(0x61DA92), bandTrick = hex(0xFF9044)
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

// MARK: - The scene

struct Song: Decodable { let p: [Double]; let col: String; let name, artist, key: String; let bpm: Int; let slug: String; let keyCol: String }
struct Dust: Decodable { let p: [Double]; let col: String; let br: Double }
struct Cloud: Decodable { let c: [Double]; let r: Double; let col: String; let op: Double }
struct KeyCam: Decodable { let pos, look: [Double]; let fov, roll, shift: Double }
struct Cast: Decodable { let velvet, dove, tide: Int; let path: [Int]; let tryNext: [Int]; let set: [Int] }
struct SceneData: Decodable {
    let songs: [Song]; let dust: [Dust]; let clouds: [Cloud]; let edges: [[Int]]; let cast: Cast
    let keys: [String: KeyCam]; let gold: String; let covers: String
}

let scene: SceneData = {
    let path = arg("--scene") ?? "build/video/scene.json"
    guard let d = try? Data(contentsOf: URL(fileURLWithPath: path)), let s = try? JSONDecoder().decode(SceneData.self, from: d)
    else { fatalError("no scene at \(path): run Tools/video/scene.py") }
    return s
}()
func v3(_ a: [Double]) -> V3 { V3(a[0], a[1], a[2]) }
let songPos = scene.songs.map { v3($0.p) }
let songCol = scene.songs.map { hex($0.col) }
let dustPos = scene.dust.map { v3($0.p) }
let dustCol = scene.dust.map { mix(hex($0.col), white, 0.55).linear }
let edges = scene.edges.map { ($0[0], $0[1]) }
func P(_ i: Int) -> V3 { songPos[i] }
func name(_ i: Int) -> String { scene.songs[i].name }
func song(_ title: String) -> Song { scene.songs.first { $0.name == title }! }
let neighbours: [Set<Int>] = {
    var n = [Set<Int>](repeating: [], count: scene.songs.count)
    for (i, j) in edges { n[i].insert(j); n[j].insert(i) }
    return n
}()

// MARK: - The camera

/// As the boards' Cam: z up, the frame's centre shifted down a share of its height, focal from the vertical fov.
struct Cam {
    var pos, f, r, up: V3
    var focal, shift: Double
    init(pos: V3, look: V3, fov: Double, roll: Double, shift: Double) {
        self.pos = pos
        let f = simd_normalize(look - pos)
        let world = abs(f.z) < 0.98 ? V3(0, 0, 1) : V3(0, 1, 0)
        let r = simd_normalize(simd_cross(f, world)), up0 = simd_cross(r, f)
        let c = cos(roll), s = sin(roll)
        self.f = f; self.r = r * c + up0 * s; self.up = up0 * c - r * s
        self.focal = (Hd / 2) / tan(fov * .pi / 360)
        self.shift = shift
    }
    /// A camera as Blender's: forward, up, the vertical fov, no shift (Tools/video/flight.py's frames).
    init(pos: V3, forward: V3, up u: V3, fov: Double) {
        self.pos = pos
        let f = simd_normalize(forward), r = simd_normalize(simd_cross(f, u))
        self.f = f; self.r = r; self.up = simd_cross(r, f)
        self.focal = (Hd / 2) / tan(fov * .pi / 360)
        self.shift = 0
    }
    @inline(__always) func project(_ p: V3) -> (x: Double, y: Double, z: Double)? {
        let d = p - pos, z = simd_dot(d, f)
        if z < 0.05 { return nil }
        return (Wd / 2 + simd_dot(d, r) / z * focal, Hd * (0.5 + shift) - simd_dot(d, up) / z * focal, z)
    }
    func pt(_ p: V3) -> CGPoint? { project(p).map { CGPoint(x: $0.x, y: $0.y) } }
}

/// A camera as an orbit about what it looks at, so moves between keys swing and zoom evenly: the look point slides,
/// the angles turn the short way, the distance changes by a constant ratio per frame.
struct Orbit {
    var look: V3; var dist, az, el, fov, roll, shift: Double
    init(_ k: KeyCam) {
        look = v3(k.look)
        let o = v3(k.pos) - look
        dist = simd_length(o); az = atan2(o.y, o.x); el = asin(o.z / dist)
        fov = k.fov; roll = k.roll; shift = k.shift
    }
    init(look: V3, dist: Double, az: Double, el: Double, fov: Double, roll: Double, shift: Double) {
        self.look = look; self.dist = dist; self.az = az; self.el = el; self.fov = fov; self.roll = roll; self.shift = shift
    }
    var cam: Cam {
        let o = V3(cos(el) * cos(az), cos(el) * sin(az), sin(el)) * dist
        return Cam(pos: look + o, look: look, fov: fov, roll: roll, shift: shift)
    }
    /// The same view, moved: in (or out, <1) by a ratio, turned about the look point, raised.
    func moved(dolly: Double = 1, turn: Double = 0, rise: Double = 0, slide: V3 = .zero) -> Orbit {
        var o = self; o.dist /= dolly; o.az += turn; o.el += rise; o.look += slide; return o
    }
}
func key(_ name: String) -> Orbit { Orbit(scene.keys[name]!) }
func blend(_ a: Orbit, _ b: Orbit, _ t: Double) -> Orbit {
    var da = b.az - a.az
    while da > .pi { da -= 2 * .pi }
    while da < -.pi { da += 2 * .pi }
    return Orbit(look: lerp(a.look, b.look, t), dist: exp(lerp(log(a.dist), log(b.dist), t)), az: a.az + da * t,
                 el: lerp(a.el, b.el, t), fov: lerp(a.fov, b.fov, t), roll: lerp(a.roll, b.roll, t), shift: lerp(a.shift, b.shift, t))
}

// MARK: - What the galaxy shows in a frame

struct Hop { var a, b: Int; var drawn: Double = 1; var glow: Double = 1 }
/// A hop of a found route: lit in its two keys' colours as it draws on, with a lane of cloud along it.
struct RouteHop { var a, b: Int; var drawn: Double; var lane: Double }
struct Look {
    var routes = 0.16                    // the lines' opacity
    var edgeDraw: [(Double, Bool)]? = nil// each line drawn on (0 to 1), and whether it grows from its second star
    var route: [RouteHop] = []           // a found route
    var gold: [Hop] = []                 // gold hops, drawn on
    var bright: [Int: Double] = [:]      // stars blooming (0 to 1)
    var big: [Int: Double] = [:]         // the stars a shot is about (0 to 1)
    var goldStar: [Int: Double] = [:]    // Now, in gold
    var flash: [Int: Double] = [:]       // a star's flash as a hop lands (0 to 1, decaying)
    var pulse = 0.0                      // the kick, lifting every star (0 to 1)
    var dim = 0.0                        // the end card's darkening
    var clouds = 1.0
    var focus: Double? = nil             // the distance in focus; nil: the look point
    var blur = 0.0                       // the lens out of focus, in board units: the sky soft behind the app's words
}

// MARK: - The galaxy, in light

/// A linear-light canvas, RGBA float, premultiplied with alpha always 1, rows top-down (CG draws into it y-down too).
final class Canvas {
    let w: Int, h: Int
    let px: UnsafeMutablePointer<Float>
    let ctx: CGContext
    init(_ w: Int, _ h: Int) {
        self.w = w; self.h = h
        px = .allocate(capacity: w * h * 4)
        px.initialize(repeating: 0, count: w * h * 4)
        ctx = CGContext(data: px, width: w, height: h, bitsPerComponent: 32, bytesPerRow: w * 16,
                        space: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
                            | CGBitmapInfo.byteOrder32Little.rawValue)!
        ctx.translateBy(x: 0, y: Double(h)); ctx.scaleBy(x: 1, y: -1)
    }
    func fill(_ c: RGB) {
        let l = c.linear
        for i in 0..<(w * h) {
            px[i * 4] = Float(l.r); px[i * 4 + 1] = Float(l.g); px[i * 4 + 2] = Float(l.b); px[i * 4 + 3] = 1
        }
    }
    /// Adds a round gaussian of light: a dot `r` across at peak `o`, kept to its energy when it's under a pixel.
    @inline(__always) func dot(_ x: Double, _ y: Double, r: Double, _ c: RGB, _ o: Double) {
        let sigma = max(r / 1.4, 0.55)
        let peak = o * (r * r * .pi) / (2 * .pi * sigma * sigma)
        gauss(x, y, sigma: sigma, c, min(peak, o * 1.6))
    }
    @inline(__always) func gauss(_ x: Double, _ y: Double, sigma: Double, _ c: RGB, _ peak: Double) {
        let reach = sigma * 3
        let x0 = max(0, Int(x - reach)), x1 = min(w - 1, Int(x + reach) + 1)
        let y0 = max(0, Int(y - reach)), y1 = min(h - 1, Int(y + reach) + 1)
        if x0 > x1 || y0 > y1 { return }
        let k = Float(-0.5 / (sigma * sigma))
        let cr = Float(c.r * peak), cg = Float(c.g * peak), cb = Float(c.b * peak)
        let fx = Float(x - 0.5), fy = Float(y - 0.5)
        for yy in y0...y1 {
            let dy = Float(yy) - fy, dy2 = dy * dy
            var i = (yy * w + x0) * 4
            for xx in x0...x1 {
                let dx = Float(xx) - fx
                let g = expf((dx * dx + dy2) * k)
                if g > 0.002 { px[i] += cr * g; px[i + 1] += cg * g; px[i + 2] += cb * g }
                i += 4
            }
        }
    }
    /// The whole canvas out of focus, `sigma` pixels.
    func blur(_ sigma: Double) { blurRGBA(px, w: w, h: h, sigma: sigma) }
    /// A soft round halo with a gentler fall than a gaussian, out to `reach`.
    func halo(_ x: Double, _ y: Double, reach: Double, _ c: RGB, _ peak: Double) {
        let x0 = max(0, Int(x - reach)), x1 = min(w - 1, Int(x + reach) + 1)
        let y0 = max(0, Int(y - reach)), y1 = min(h - 1, Int(y + reach) + 1)
        if x0 > x1 || y0 > y1 || reach < 0.5 { return }
        let inv = Float(1 / (reach * reach))
        let cr = Float(c.r * peak), cg = Float(c.g * peak), cb = Float(c.b * peak)
        let fx = Float(x - 0.5), fy = Float(y - 0.5)
        for yy in y0...y1 {
            let dy = Float(yy) - fy
            var i = (yy * w + x0) * 4
            for xx in x0...x1 {
                let dx = Float(xx) - fx
                let t = (dx * dx + dy * dy) * inv
                if t < 1 {
                    let q = 1 - t, g = q * q * q * expf(-t * 3.2)
                    px[i] += cr * g; px[i + 1] += cg * g; px[i + 2] += cb * g
                }
                i += 4
            }
        }
    }
}

/// A gaussian blur of about `sigma` pixels on RGBA floats: three box passes each way. Each box's half width is
/// fractional (its two end pixels part-weighted), so a blur that grows a little each frame grows smoothly, never in
/// whole-pixel steps; a running sum makes every pass cost the same whatever the width.
func blurRGBA(_ p: UnsafeMutablePointer<Float>, w: Int, h: Int, sigma: Double) {
    guard sigma > 0.05, w > 1, h > 1 else { return }
    // Three boxes of width 2r+1 have a variance of ((2r+1)^2 - 1) / 4.
    let r = (sqrt(4 * sigma * sigma + 1) - 1) / 2
    let n = max(w, h)
    let a = UnsafeMutablePointer<Float>.allocate(capacity: n * 4), b = UnsafeMutablePointer<Float>.allocate(capacity: n * 4)
    defer { a.deallocate(); b.deallocate() }
    for y in 0..<h {
        let row = p + y * w * 4
        a.update(from: row, count: w * 4)
        boxPass(a, b, w, r); boxPass(b, a, w, r); boxPass(a, row, w, r)
    }
    for x in 0..<w {
        for y in 0..<h { let s = (y * w + x) * 4, d = y * 4; a[d] = p[s]; a[d + 1] = p[s + 1]; a[d + 2] = p[s + 2]; a[d + 3] = p[s + 3] }
        boxPass(a, b, h, r); boxPass(b, a, h, r)
        boxPass(a, b, h, r)
        for y in 0..<h { let s = y * 4, d = (y * w + x) * 4; p[d] = b[s]; p[d + 1] = b[s + 1]; p[d + 2] = b[s + 2]; p[d + 3] = b[s + 3] }
    }
}
@inline(__always) func boxPass(_ s: UnsafeMutablePointer<Float>, _ d: UnsafeMutablePointer<Float>, _ n: Int, _ r: Double) {
    let m = Int(r), fa = Float(r - Double(m)), norm = 1 / Float(2 * r + 1)
    @inline(__always) func at(_ i: Int) -> Int { (i < 0 ? 0 : (i >= n ? n - 1 : i)) * 4 }
    var s0: Float = 0, s1: Float = 0, s2: Float = 0, s3: Float = 0
    for j in -m...m { let k = at(j); s0 += s[k]; s1 += s[k + 1]; s2 += s[k + 2]; s3 += s[k + 3] }
    for i in 0..<n {
        let lo = at(i - m - 1), hi = at(i + m + 1), o = i * 4
        d[o] = (s0 + fa * (s[lo] + s[hi])) * norm
        d[o + 1] = (s1 + fa * (s[lo + 1] + s[hi + 1])) * norm
        d[o + 2] = (s2 + fa * (s[lo + 2] + s[hi + 2])) * norm
        d[o + 3] = (s3 + fa * (s[lo + 3] + s[hi + 3])) * norm
        let sub = at(i - m)
        s0 += s[hi] - s[sub]; s1 += s[hi + 1] - s[sub + 1]; s2 += s[hi + 2] - s[sub + 2]; s3 += s[hi + 3] - s[sub + 3]
    }
}

/// The clouds, at half size in display light, laid over each other as the boards' were (Nick liked that wash).
final class CloudLayer {
    let w: Int, h: Int
    var px: [Float]
    init(_ w: Int, _ h: Int) { self.w = w; self.h = h; px = [Float](repeating: 0, count: w * h * 3) }
}

/// A tileable fractal noise, so a cloud has some grain to it and isn't an airbrushed oval.
let noiseN = 256
let noiseTex: [Float] = {
    var seed: UInt64 = 0x5EED_5A1C
    func rnd() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 40) / Float(1 << 24) }
    var out = [Float](repeating: 0, count: noiseN * noiseN)
    var amp: Float = 0.5, total: Float = 0
    for octave in [8, 16, 32, 64] {
        var lattice = [Float](repeating: 0, count: octave * octave)
        for i in 0..<lattice.count { lattice[i] = rnd() }
        let cell = Float(noiseN) / Float(octave)
        for y in 0..<noiseN {
            for x in 0..<noiseN {
                let fx = Float(x) / cell, fy = Float(y) / cell
                let ix = Int(fx), iy = Int(fy)
                let tx = fx - Float(ix), ty = fy - Float(iy)
                let sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty)
                func L(_ a: Int, _ b: Int) -> Float { lattice[(b % octave) * octave + (a % octave)] }
                let v = (L(ix, iy) * (1 - sx) + L(ix + 1, iy) * sx) * (1 - sy) + (L(ix, iy + 1) * (1 - sx) + L(ix + 1, iy + 1) * sx) * sy
                out[y * noiseN + x] += v * amp
            }
        }
        total += amp; amp *= 0.55
    }
    return out.map { $0 / total }
}()
@inline(__always) func noise(_ x: Float, _ y: Float) -> Float {
    let n = Float(noiseN)
    var fx = x.truncatingRemainder(dividingBy: n), fy = y.truncatingRemainder(dividingBy: n)
    if fx < 0 { fx += n }; if fy < 0 { fy += n }
    // fx can round up to exactly n; wrap the lattice index so it never steps past the texture.
    let ix = Int(fx) % noiseN, iy = Int(fy) % noiseN, tx = fx - Float(Int(fx)), ty = fy - Float(Int(fy))
    let a = noiseTex[iy * noiseN + ix], b = noiseTex[iy * noiseN + (ix + 1) % noiseN]
    let c = noiseTex[((iy + 1) % noiseN) * noiseN + ix], d = noiseTex[((iy + 1) % noiseN) * noiseN + (ix + 1) % noiseN]
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty
}

/// A soft ellipsoid's outline on screen (the boards' Cam.ellipse): centre, and the matrix taking the unit circle onto it.
func ellipse(_ cam: Cam, _ c: V3, _ radii: V3) -> (x: Double, y: Double, z: Double, a: Double, b: Double, c: Double, d: Double)? {
    guard let pc = cam.project(c) else { return nil }
    var cols: [(Double, Double)] = []
    for (axis, rad) in zip([V3(1, 0, 0), V3(0, 1, 0), V3(0, 0, 1)], [radii.x, radii.y, radii.z]) {
        let e = 1e-3
        guard let q = cam.project(c + axis * e) else { return nil }
        cols.append(((q.x - pc.x) / e * rad, (q.y - pc.y) / e * rad))
    }
    let sxx = cols.reduce(0) { $0 + $1.0 * $1.0 }, syy = cols.reduce(0) { $0 + $1.1 * $1.1 }, sxy = cols.reduce(0) { $0 + $1.0 * $1.1 }
    let tr = sxx + syy, det = sxx * syy - sxy * sxy
    let disc = sqrt(max(0, tr * tr / 4 - det))
    let l1 = tr / 2 + disc, l2 = max(1e-9, tr / 2 - disc)
    let ang = 0.5 * atan2(2 * sxy, sxx - syy)
    let a = sqrt(l1), b = sqrt(l2)
    return (pc.x, pc.y, pc.z, a * cos(ang), a * sin(ang), -b * sin(ang), b * cos(ang))
}

let night = hex(0x03050B)
let goldLine = starGold

func drawClouds(_ layer: CloudLayer, _ cam: Cam, opacity: Double) {
    let w = layer.w, h = layer.h, k = Double(w) / Wd
    let bg = night
    for i in 0..<(w * h) { layer.px[i * 3] = Float(bg.r); layer.px[i * 3 + 1] = Float(bg.g); layer.px[i * 3 + 2] = Float(bg.b) }
    var items: [(Double, Int)] = []
    for (i, c) in scene.clouds.enumerated() { if let q = cam.project(v3(c.c)) { items.append((q.z, i)) } }
    items.sort { $0.0 > $1.0 }
    layer.px.withUnsafeMutableBufferPointer { px in
        for (_, ci) in items {
            let cl = scene.clouds[ci]
            let rad = cl.r
            guard var e = ellipse(cam, v3(cl.c), V3(rad, rad, rad * 0.32)) else { continue }
            // A cloud very near, or grown past the frame, fades out rather than being dropped: a dropped one pops.
            let reach = max(abs(e.a), abs(e.b), abs(e.c), abs(e.d))
            let keep = smooth((e.z - 0.3) / 0.6) * smooth((4 * Wd - reach) / (2 * Wd))
            if keep <= 0.001 { continue }
            e.x *= k; e.y *= k; e.a *= k; e.b *= k; e.c *= k; e.d *= k
            // Inverse of [[a, c], [b, d]] (screen = centre + a*ux + c*uy, b*ux + d*uy).
            let det = e.a * e.d - e.c * e.b
            if abs(det) < 1e-9 { continue }
            let ia = e.d / det, ib = -e.c / det, ic = -e.b / det, id = e.a / det
            let ex = sqrt(e.a * e.a + e.c * e.c), ey = sqrt(e.b * e.b + e.d * e.d)
            let x0 = max(0, Int(e.x - ex)), x1 = min(w - 1, Int(e.x + ex) + 1)
            let y0 = max(0, Int(e.y - ey)), y1 = min(h - 1, Int(e.y + ey) + 1)
            if x0 > x1 || y0 > y1 { continue }
            let col = hex(cl.col)
            let op = Float(cl.op * opacity * keep)
            let cr = Float(col.r), cg = Float(col.g), cb = Float(col.b)
            let ox = Float(ci * 37 % 251), oy = Float(ci * 91 % 241)
            let fia = Float(ia), fib = Float(ib), fic = Float(ic), fid = Float(id)
            // Grain at a size that reads on screen: finer for small clouds, and gentler on a cloud stretched across
            // the frame (up close a flattened cloud seen edge-on would smear its grain into streaks).
            let span = Float(max(ex, ey) / k), stretch = Float(max(ex, ey) / max(1, min(ex, ey)))
            let grainF: Float = max(6, min(30, span / 40))
            let grainA: Float = 0.62 * max(0.25, min(1, 3.5 / stretch)) * max(0.35, min(1, 1400 / span))
            for yy in y0...y1 {
                let dy = Float(Double(yy) + 0.5 - e.y)
                for xx in x0...x1 {
                    let dx = Float(Double(xx) + 0.5 - e.x)
                    let ux = fia * dx + fib * dy, uy = fic * dx + fid * dy
                    let t2 = ux * ux + uy * uy
                    if t2 >= 1 { continue }
                    let q = 1 - t2
                    // The boards' stops (1 at the middle, 0.45 at 0.45 of the way, 0 at the rim), as a smooth fall.
                    var a = op * expf(-2.3 * t2) * q * q
                    // Grain, in the cloud's own space so it moves with it: wisps, not an oval.
                    let n = noise(ux * grainF + ox, uy * grainF + oy)
                    a *= 1 - grainA + 2 * grainA * n
                    let i = (yy * w + xx) * 3
                    px[i] += (cr - px[i]) * a
                    px[i + 1] += (cg - px[i + 1]) * a
                    px[i + 2] += (cb - px[i + 2]) * a
                }
            }
        }
    }
}

/// The clouds layer, scaled up into the canvas as its ground (display light to linear).
func laydown(_ layer: CloudLayer, into c: Canvas) {
    let sw = layer.w, sh = layer.h
    let kx = Double(sw) / Double(c.w), ky = Double(sh) / Double(c.h)
    // A lookup from display light to linear, fine enough for a smooth ramp.
    let lut: [Float] = (0...4096).map { Float(toLinear(Double($0) / 4096)) }
    layer.px.withUnsafeBufferPointer { s in
        for y in 0..<c.h {
            let sy = max(0, (Double(y) + 0.5) * ky - 0.5)
            let y0 = min(sh - 1, Int(sy)), y1 = min(sh - 1, y0 + 1), ty = Float(sy - Double(y0))
            for x in 0..<c.w {
                let sx = max(0, (Double(x) + 0.5) * kx - 0.5)
                let x0 = min(sw - 1, Int(sx)), x1 = min(sw - 1, x0 + 1), tx = Float(sx - Double(x0))
                let o = (y * c.w + x) * 4
                for ch in 0..<3 {
                    let a = s[(y0 * sw + x0) * 3 + ch], b = s[(y0 * sw + x1) * 3 + ch]
                    let cc = s[(y1 * sw + x0) * 3 + ch], d = s[(y1 * sw + x1) * 3 + ch]
                    let v = (a * (1 - tx) + b * tx) * (1 - ty) + (cc * (1 - tx) + d * tx) * ty
                    c.px[o + ch] = lut[Int(max(0, min(1, v)) * 4096)]
                }
                c.px[o + 3] = 1
            }
        }
    }
}

/// Where a star was half a frame ago, for the streak of a fast move.
struct Shutter { let now: Cam; let before: Cam? }

func drawStarsAndDust(_ c: Canvas, _ cam: Shutter, _ look: Look, time t: Double) {
    let k = cam.now
    let focusZ: Double = look.focus ?? 0
    let pulse = look.pulse
    // Dust: thousands of small stars, a few twinkling.
    for (i, p) in dustPos.enumerated() {
        guard let q = k.project(p) else { continue }
        if q.x < -40 || q.x > Wd + 40 || q.y < -40 || q.y > Hd + 40 { continue }
        let br = scene.dust[i].br
        var r = clamp(0.022 * k.focal / q.z, 0.35 * u, 2.2 * u)
        var o = min(1.0, br * (0.5 + 3.0 / q.z))
        o *= 1 + 0.18 * pulse
        // Out of focus when very near: bigger and fainter, as a lens would have it.
        if focusZ > 0 {
            let coc = abs(1 / q.z - 1 / focusZ) * 0.9 * u
            if coc > r { o *= (r * r) / (coc * coc); r = coc }
        }
        let col = dustCol[i]
        if let b = cam.before, let qb = b.project(p) {
            let dx = q.x - qb.x, dy = q.y - qb.y, len = sqrt(dx * dx + dy * dy)
            if len > r * 1.5 {
                let n = min(40, Int(len / max(0.8, r * 0.8)) + 1)
                for s in 0..<n {
                    let f = Double(s) / Double(max(1, n - 1))
                    // The dot's light spread along its streak.
                    c.dot(qb.x + dx * f, qb.y + dy * f, r: r, col, o * 1.25 / Double(n))
                }
                continue
            }
        }
        c.dot(q.x, q.y, r: r, col, o * 1.25)
    }
    // The songs: key-coloured stars, white-hot at the middle.
    for (i, p) in songPos.enumerated() {
        guard let q = k.project(p) else { continue }
        if q.x < -200 || q.x > Wd + 200 || q.y < -200 || q.y > Hd + 200 { continue }
        let lit = look.bright[i] ?? 0, big = look.big[i] ?? 0, gold = look.goldStar[i] ?? 0, flash = look.flash[i] ?? 0
        var size = lerp(0.05, 0.075, lit), glow = lerp(5.0, 7.0, lit)
        size = lerp(size, 0.11, big); glow = lerp(glow, 8.0, big)
        let bright = lerp(0.75, 1.0, max(lit, big, gold)) * (1 + 0.22 * pulse) + 1.2 * flash
        let base = mix(songCol[i], white, 0.15)
        let col = mix(base, starGold, gold)
        let r = clamp(size * k.focal / q.z, 0.7 * u, 5.5 * u)
        let R = r * glow
        let lc = col.linear, mid = mix(col, white, 0.55).linear
        // On a fast move the star smears along its path over the shutter, its light shared along the streak.
        var n = 1, dx = 0.0, dy = 0.0
        if let b = cam.before, let qb = b.project(p) {
            dx = q.x - qb.x; dy = q.y - qb.y
            let len = sqrt(dx * dx + dy * dy)
            if len > r { n = min(10, Int(len / max(1, r * 0.9)) + 1) }
        }
        for s in 0..<n {
            let f = n == 1 ? 0 : Double(s) / Double(n - 1) - 1, x = q.x + dx * f, y = q.y + dy * f, e = 1 / Double(n)
            c.halo(x, y, reach: R * (1 + 0.6 * flash), lc, 0.75 * bright * e)
            c.gauss(x, y, sigma: max(0.6, R * 0.13), mid, 0.85 * bright * e)
            c.dot(x, y, r: r * 0.75, white.linear, 1.1 * bright * e)
        }
    }
}

func strokeLine(_ ctx: CGContext, _ a: CGPoint, _ b: CGPoint, _ c: RGB, width: Double, alpha: Double, dash: [CGFloat]? = nil) {
    ctx.setStrokeColor(c.cg(alpha)); ctx.setLineWidth(width); ctx.setLineCap(.round)
    if let dash { ctx.setLineDash(phase: 0, lengths: dash) } else { ctx.setLineDash(phase: 0, lengths: []) }
    ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
}

/// The gold hop from a to b: an arc lifting off the disc, as the Star Map's hop does.
func hopPoints(_ a: V3, _ b: V3, lift: Double = 0.32, n: Int = 40) -> [V3] {
    let mid = (a + b) / 2 + V3(0, 0, lift * simd_length(b - a))
    var out: [V3] = []
    for k in 0...n {
        let t = Double(k) / Double(n), s = 1 - t
        let pa: V3 = a * (s * s), pm: V3 = mid * (2 * s * t), pb: V3 = b * (t * t)
        out.append(pa + pm + pb)
    }
    return out
}

/// A key's colour as the Star Map draws it (the A ring on dark, the B ring lighter): the route lights in these.
func keyColour(_ k: String) -> RGB {
    let a: [Int: UInt32] = [1: 0x0BC7A6, 2: 0x68C36D, 3: 0xA8B532, 4: 0xD6A20A, 5: 0xF28E42, 6: 0xFB817A, 7: 0xF37FB0,
                            8: 0xDA87DE, 9: 0xB296FF, 10: 0x81A8FF, 11: 0x22B8FB, 12: 0x0DC1D0]
    let c = hex(a[Int(k.dropLast()) ?? 1] ?? 0xFFFFFF)
    return k.hasSuffix("B") ? mix(c, white, 0.35) : c
}
func keyColour(of i: Int) -> RGB { keyColour(scene.songs[i].key) }

/// A path along points, cut at `drawn` of the way, and where it ends.
func partial(_ pts: [CGPoint], _ drawn: Double) -> (CGMutablePath, CGPoint, Int) {
    let n = Double(pts.count - 1) * clamp(drawn)
    let whole = Int(n)
    let path = CGMutablePath()
    path.move(to: pts[0])
    for k in 1...max(1, whole) where k < pts.count { path.addLine(to: pts[k]) }
    var tip = pts[min(whole, pts.count - 1)]
    if whole < pts.count - 1 {
        let f = n - Double(whole), a = pts[whole], b = pts[whole + 1]
        tip = CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
        path.addLine(to: tip)
    }
    return (path, tip, whole)
}

func drawLines(_ c: Canvas, _ cam: Cam, _ look: Look) {
    let ctx = c.ctx
    func width(_ base: Double, _ za: Double, _ zb: Double) -> Double { clamp(base * cam.focal / ((za + zb) / 2), 0.35 * u, 2.2 * u) }
    var skip = Set<Int>()
    for h in look.route { skip.insert(h.a * 1000 + h.b); skip.insert(h.b * 1000 + h.a) }
    for h in look.gold { skip.insert(h.a * 1000 + h.b); skip.insert(h.b * 1000 + h.a) }
    // The map's lines, each drawn on from the star nearer where the map started.
    if look.routes > 0.005 {
        for (e, (i, j)) in edges.enumerated() where !skip.contains(i * 1000 + j) {
            var d = 1.0, from = i, to = j
            if let ed = look.edgeDraw { d = ed[e].0; if ed[e].1 { from = j; to = i } }
            if d <= 0.001 { continue }
            guard let pa = cam.project(P(from)), let pb0 = cam.project(P(to)) else { continue }
            let pb = (x: pa.x + (pb0.x - pa.x) * d, y: pa.y + (pb0.y - pa.y) * d)
            let col = mix(mix(songCol[i], songCol[j], 0.5), white, 0.25)
            strokeLine(ctx, CGPoint(x: pa.x, y: pa.y), CGPoint(x: pb.x, y: pb.y), col, width: width(0.012, pa.z, pb0.z),
                       alpha: min(1, look.routes * (1 + 0.15 * look.pulse)))
        }
    }
    // A found route: each hop a low arc in its two keys' colours, glowing, a bright head while it draws.
    for h in look.route where h.drawn > 0 {
        let world = hopPoints(P(h.a), P(h.b), lift: 0.16, n: 32)
        let pts = world.compactMap { cam.project($0) }
        guard pts.count == world.count else { continue }
        let cps = pts.map { CGPoint(x: $0.x, y: $0.y) }
        let (_, tip, whole) = partial(cps, h.drawn)
        let ca = keyColour(of: h.a), cb = keyColour(of: h.b)
        let zs = pts.reduce(0) { $0 + $1.z } / Double(pts.count)
        let w = clamp(0.022 * cam.focal / zs, 1.3 * u, 3.0 * u)
        ctx.saveGState()
        ctx.setLineCap(.round)
        let last = min(whole + 1, cps.count - 1)
        for k in 0..<last {
            let a = cps[k], b = k + 1 > whole ? tip : cps[k + 1]
            let col = mix(ca, cb, Double(k) / Double(cps.count - 1))
            ctx.setShadow(offset: .zero, blur: 9 * u, color: col.cg(0.9))
            strokeLine(ctx, a, b, mix(col, white, 0.2), width: w, alpha: 0.95)
        }
        ctx.restoreGState()
        // The head of the light, handing over to the star's own flash as it lands.
        let lead = 1 - smooth(ramp(h.drawn, 0.8, 1))
        if lead > 0.001 {
            let col = mix(mix(ca, cb, h.drawn), white, 0.5)
            c.halo(tip.x, tip.y, reach: 22 * u, col.linear, 0.7 * lead)
            c.dot(tip.x, tip.y, r: 2.2 * u, white.linear, 1.6 * lead)
        }
    }
    // Gold hops: the mixes made.
    for h in look.gold where h.drawn > 0 {
        let pts = hopPoints(P(h.a), P(h.b)).compactMap { cam.project($0) }
        guard pts.count > 2 else { continue }
        let (path, tip, _) = partial(pts.map { CGPoint(x: $0.x, y: $0.y) }, h.drawn)
        let zs = pts.reduce(0) { $0 + $1.z } / Double(pts.count)
        let w = clamp(0.03 * cam.focal / zs, 1.6 * u, 3.6 * u)
        ctx.saveGState()
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.addPath(path); ctx.setStrokeColor(goldLine.cg(0.35 * h.glow)); ctx.setLineWidth(w * 4.5)
        ctx.setShadow(offset: .zero, blur: 10 * u, color: goldLine.cg(min(1, 0.8 * h.glow))); ctx.strokePath()
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.addPath(path); ctx.setStrokeColor(mix(goldLine, white, 0.25).cg(0.98)); ctx.setLineWidth(w); ctx.strokePath()
        ctx.restoreGState()
        // The spark leading the line as it draws, handing over to the star's flash as it lands.
        let lead = 1 - smooth(ramp(h.drawn, 0.8, 1))
        if lead > 0.001 {
            c.halo(tip.x, tip.y, reach: 26 * u, starGold.linear, 0.9 * lead)
            c.dot(tip.x, tip.y, r: 2.6 * u, white.linear, 2.0 * lead)
        }
    }
}

/// The lane of cloud along a lit route (docs/design/nebula-moments.md, Find a Path): soft blobs along each hop in the
/// blend of its two keys' colours, fading in as the hop draws.
func drawLane(_ c: Canvas, _ cam: Cam, _ look: Look) {
    for h in look.route where h.lane > 0.002 {
        let world = hopPoints(P(h.a), P(h.b), lift: 0.16, n: 24)
        let ca = keyColour(of: h.a), cb = keyColour(of: h.b)
        var last: (x: Double, y: Double, z: Double)? = nil
        for (k, p) in world.enumerated() {
            let f = Double(k) / Double(world.count - 1)
            if f > h.drawn + 0.04 { break }
            guard let q = cam.project(p) else { last = nil; continue }
            let sigma = clamp(0.12 * cam.focal / q.z, 4 * u, 34 * u)
            // Blobs closer together than they are wide add up: share the light so the lane is as bright near as far.
            let gap = last.map { hypot(q.x - $0.x, q.y - $0.y) } ?? sigma * 2.5
            c.gauss(q.x, q.y, sigma: sigma, mix(ca, cb, f).linear, 0.05 * h.lane * min(1, gap / (sigma * 2.5)))
            last = q
        }
    }
}

/// Bloom (a soft glow from everything bright, wider for brighter) and the film's shoulder, then display light, 8 bit.
final class Finisher {
    let w: Int, h: Int
    var levels: [[Float]] = []
    var dims: [(Int, Int)] = []
    init(_ w: Int, _ h: Int) {
        self.w = w; self.h = h
        var lw = w, lh = h
        for _ in 0..<5 { lw = max(1, lw / 2); lh = max(1, lh / 2); dims.append((lw, lh)); levels.append([Float](repeating: 0, count: lw * lh * 3)) }
    }
    func blur(_ a: inout [Float], _ w: Int, _ h: Int) {
        var tmp = a
        let k: [Float] = [1, 4, 6, 4, 1].map { $0 / 16 }
        for _ in 0..<2 {
            for y in 0..<h { for x in 0..<w { for ch in 0..<3 {
                var s: Float = 0
                for (j, kv) in k.enumerated() { let xx = min(w - 1, max(0, x + j - 2)); s += a[(y * w + xx) * 3 + ch] * kv }
                tmp[(y * w + x) * 3 + ch] = s
            } } }
            for y in 0..<h { for x in 0..<w { for ch in 0..<3 {
                var s: Float = 0
                for (j, kv) in k.enumerated() { let yy = min(h - 1, max(0, y + j - 2)); s += tmp[(yy * w + x) * 3 + ch] * kv }
                a[(y * w + x) * 3 + ch] = s
            } } }
        }
    }
    func run(_ c: Canvas, into out: UnsafeMutablePointer<UInt8>, dim: Double, frame: Int, bloom: Double = 1) {
        // Bright pass into the first level (half size).
        let (w1, h1) = dims[0]
        for y in 0..<h1 { for x in 0..<w1 { for ch in 0..<3 {
            var s: Float = 0
            for (dy, dx) in [(0, 0), (0, 1), (1, 0), (1, 1)] {
                s += c.px[((min(c.h - 1, y * 2 + dy)) * c.w + min(c.w - 1, x * 2 + dx)) * 4 + ch]
            }
            s *= 0.25
            levels[0][(y * w1 + x) * 3 + ch] = max(0, s - 0.06)
        } } }
        for l in 1..<levels.count {
            let (pw, ph) = dims[l - 1], (lw, lh) = dims[l]
            for y in 0..<lh { for x in 0..<lw { for ch in 0..<3 {
                let a = levels[l - 1][((min(ph - 1, y * 2)) * pw + min(pw - 1, x * 2)) * 3 + ch]
                let b = levels[l - 1][((min(ph - 1, y * 2)) * pw + min(pw - 1, x * 2 + 1)) * 3 + ch]
                let cc = levels[l - 1][((min(ph - 1, y * 2 + 1)) * pw + min(pw - 1, x * 2)) * 3 + ch]
                let d = levels[l - 1][((min(ph - 1, y * 2 + 1)) * pw + min(pw - 1, x * 2 + 1)) * 3 + ch]
                levels[l][(y * lw + x) * 3 + ch] = (a + b + cc + d) * 0.25
            } } }
        }
        for l in 0..<levels.count { blur(&levels[l], dims[l].0, dims[l].1) }
        // Each level sampled at full size and added: near glow from the fine levels, the wide glow from the coarse.
        let weights: [Float] = [0.35, 0.3, 0.28, 0.24, 0.2].map { $0 * Float(bloom) }
        var seed = UInt32(truncatingIfNeeded: frame &* 2654435761 &+ 12345)
        for y in 0..<h {
            let ny = (Double(y) + 0.5) / Double(h) - 0.5
            for x in 0..<w {
                let o = (y * w + x) * 4
                var rgb: (Float, Float, Float) = (c.px[o], c.px[o + 1], c.px[o + 2])
                for l in 0..<levels.count {
                    let (lw, lh) = dims[l]
                    let sx = (Double(x) + 0.5) * Double(lw) / Double(w) - 0.5, sy = (Double(y) + 0.5) * Double(lh) / Double(h) - 0.5
                    let x0 = max(0, min(lw - 1, Int(floor(sx)))), y0 = max(0, min(lh - 1, Int(floor(sy))))
                    let x1 = min(lw - 1, x0 + 1), y1 = min(lh - 1, y0 + 1)
                    let tx = Float(clamp(sx - Double(x0))), ty = Float(clamp(sy - Double(y0)))
                    let L = levels[l]
                    @inline(__always) func s(_ ch: Int) -> Float {
                        let a = L[(y0 * lw + x0) * 3 + ch], b = L[(y0 * lw + x1) * 3 + ch]
                        let cc = L[(y1 * lw + x0) * 3 + ch], d = L[(y1 * lw + x1) * 3 + ch]
                        return (a * (1 - tx) + b * tx) * (1 - ty) + (cc * (1 - tx) + d * tx) * ty
                    }
                    rgb.0 += s(0) * weights[l]; rgb.1 += s(1) * weights[l]; rgb.2 += s(2) * weights[l]
                }
                // The shoulder: untouched up to 0.7, then rolling off to white.
                @inline(__always) func shoulder(_ v: Float) -> Float { v < 0.7 ? v : 0.7 + 0.3 * (1 - expf(-(v - 0.7) / 0.3)) }
                // The boards' vignette, in display light.
                let nx = (Double(x) + 0.5) / Double(w) - 0.5
                let rho = sqrt((nx / 0.75) * (nx / 0.75) + (ny / 0.75) * (ny / 0.75)) * 2
                let vig = Float((1 - 0.55 * clamp((rho - 0.55) / 0.45)) * (1 - dim))
                seed = seed &* 1664525 &+ 1013904223
                let dither = (Float(seed >> 8) / Float(1 << 24) - 0.5) * 1.1
                for (ch, v) in [rgb.0, rgb.1, rgb.2].enumerated() {
                    let d = Float(toSRGB(Double(shoulder(max(0, v))))) * vig
                    out[o + ch] = UInt8(max(0, min(255, (d * 255 + dither).rounded())))
                }
                out[o + 3] = 255
            }
        }
    }
}

// MARK: - Writing a frame

func writePNG(_ img: CGImage, _ path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    guard let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}
