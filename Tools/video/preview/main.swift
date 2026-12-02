// The App Preview's film (docs/marketing/store/storyboard/app-preview-v3.pdf): the takes the take director recorded,
// each the whole screen filling the frame, a cut a zoom through on the beat, the captions straight on the screen where
// it has room for them; then the ring-out: the map pulls back under the lockup and the frame fades with the music.
// Full screen since 2026-12-02: App Review rejected 1.0.1 under 2.3.4 for "framing around the video screen capture",
// which was the floated screen on the nebula. FRAMED=1 in preview_cuts.py still cuts that version, which only
// the site or social may use.
//
//   build/video/preview-film <cuts.json>  |  ffmpeg -f rawvideo -pix_fmt bgra -s WxH -r 30 -i - ...
//
// Tools/video/preview.sh writes the cut list and runs this. Frames go to stdout as raw BGRA, top row first. The
// takes are variable frame rate (simctl writes a frame only when the screen changes), so each frame is the take's
// picture at that moment, as AVFoundation decodes it. Drawn y-down; the kit (Tools/video/film) supplies the type,
// the images and the logo.
import AVFoundation
import AppKit
import CoreText

struct Cuts: Decodable {
    let size: [Int]
    let fps: Double
    let duration: Double
    let sky: String
    let screen: Screen
    let caption: CaptionStyle
    let shots: [Shot]
    let lockup: Lockup
    let fadeOut: [Double]
    /// A touch's radius, a share of the frame's width: a fingertip at the screen's scale (0.036 on the phone).
    let touch: Double?
    /// Full screen (App Review 2.3.4): every shot fills the frame, and a cut is a zoom through from one to the next.
    let full: Bool?
}
/// Where a floated screen sits: `width` of the frame, its top at `top` of the frame's height; the corner a share of
/// its width.
struct Screen: Decodable { let width, top, corner: Double }
struct CaptionStyle: Decodable { let size, lineHeight, maxWidth, sky, bleed: Double }
/// A touch at t on (x, y), in the take's pixels. With x2, y2 and d it's a drag: the finger lands, slides to (x2, y2)
/// over d seconds at an even pace, as the cap's spring travels, and lifts there.
struct Tap: Decodable { let t, x, y: Double; let x2, y2, d: Double? }
/// A move: scale `from` to `to` round (x, y), in the frame's pixels, between times a and b, eased in and out (push)
/// or out only (pull). On the sky it moves the screen and its touches, and the sky stays (the screen comes to the
/// camera); full bleed it moves the picture. Never the caption.
struct Move: Decodable { let a, b, from, to, x, y: Double; let ease: String }
struct Shot: Decodable {
    let start, end: Double
    let movie: String?
    let still: String?
    /// The take's time at the shot's start; its clock runs with the film's from there.
    let t0: Double?
    /// Holds the take's picture at least at this time (a page still settling at the cut).
    let hold: Double?
    /// Only this moment of the take, held for the whole shot.
    let freeze: Double?
    /// The part of the take shown, in its pixels: [x, y, w, h].
    let crop: [Double]
    let place: String
    let caption: String?
    let taps: [Tap]?
    let move: Move?
    let dim: [Double]?
    /// The app's chrome feathered into its own night, in the frame's pixels: solid to [0], clear from [1] to [2],
    /// solid again from [3]. The ring-out's map, so the lockup has clear sky above it.
    let mask: [Double]?
    /// The sky's colour while the shot is up (a sky shot): the key of the song on screen, as the app's sky takes the
    /// song's colour. Two keys move from the first to the second between washAt's times.
    let wash: [String]?
    let washAt: [Double]?
    /// Times the sky swells with the shot's colour (Mixed In).
    let swell: [Double]?
    /// Where the caption's centre sits, a share of the frame's height (the full-screen cut: the part of its screen with
    /// room for it).
    let captionY: Double?
    /// When the caption arrives, if not at the shot's start (Booth on the phone: once Mixed In has moved the band on,
    /// so the caption never sits on Up Next's name).
    let captionAt: Double?
    /// The caption's centre across the frame and its widest line, shares of the frame's width, when it sits on a part
    /// of the screen and not the whole (the iPad's Jot: on the sheet's empty foot).
    let captionX: Double?
    let captionWidth: Double?
    /// When the caption is gone, if before the shot's end (Jot: before its sheet closes onto the map's names).
    let captionEnd: Double?
}
struct Lockup: Decodable { let at, y, cap: Double }

let cuts: Cuts = {
    guard CommandLine.arguments.count > 1, let data = FileManager.default.contents(atPath: CommandLine.arguments[1])
    else { fatalError("usage: preview-film <cuts.json>") }
    do { return try JSONDecoder().decode(Cuts.self, from: data) } catch { fatalError("cuts: \(error)") }
}()
let FW = cuts.size[0], FH = cuts.size[1]
let fw = Double(FW), fh = Double(FH)

// MARK: - The takes

final class Take {
    let gen: AVAssetImageGenerator
    let last: Double
    var cache: (Double, CGImage)?
    init(_ path: String) async {
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        gen = AVAssetImageGenerator(asset: asset)
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        gen.appliesPreferredTrackTransform = true
        let d = (try? await asset.load(.duration)).map(CMTimeGetSeconds) ?? 0
        last = max(0, d - 0.02)
    }
    func frame(_ t: Double) async -> CGImage? {
        let t = min(max(0, t), last)
        if let c = cache, abs(c.0 - t) < 0.0005 { return c.1 }
        guard let img = try? await gen.image(at: CMTime(seconds: t, preferredTimescale: 6000)).image else {
            FileHandle.standardError.write("no frame at \(t)\n".data(using: .utf8)!)
            return cache?.1
        }
        cache = (t, img)
        return img
    }
}
var takes: [String: Take] = [:]
var stills: [String: CGImage] = [:]
for s in cuts.shots {
    if let m = s.movie, takes[m] == nil { takes[m] = await Take(m) }
    if let p = s.still, stills[p] == nil {
        guard let img = loadImage(p) else { fatalError("missing \(p)") }
        stills[p] = img
    }
}
guard let sky = loadImage(cuts.sky) else { fatalError("missing \(cuts.sky)") }

// MARK: - Drawing

func eased(_ m: Move, _ t: Double) -> Double {
    let x = ramp(t, m.a, m.b)
    return m.ease == "out" ? easeOut(x) : easeInOut(x)
}
/// Draws the crop of img to fill dst.
func drawCrop(_ ctx: CGContext, _ img: CGImage, crop c: [Double], in dst: CGRect) {
    let sx = dst.width / c[2], sy = dst.height / c[3]
    ctx.saveGState()
    ctx.clip(to: dst)
    drawImage(ctx, img, in: CGRect(x: dst.minX - c[0] * sx, y: dst.minY - c[1] * sy,
                                   width: Double(img.width) * sx, height: Double(img.height) * sy))
    ctx.restoreGState()
}
/// A touch on the screen, as a finger's: a soft disc that arrives, presses, holds `hold` seconds (a drag's length),
/// and lifts away, 0.45 s in all for a tap.
func touch(_ ctx: CGContext, _ p: CGPoint, _ dt: Double, hold: Double = 0) {
    guard dt > -0.12, dt < 0.36 + hold else { return }
    let r0 = fw * (cuts.touch ?? 0.036), u = r0 / 0.036
    let up = max(0, dt - hold)
    let press = dt < 0 ? 1.0 + 0.15 * (-dt / 0.12) : dt < 0.08 ? 1 - 0.12 * smooth(dt / 0.08) : 0.88 + 0.32 * easeOut(max(0, up - 0.08) / 0.28)
    let a = dt < 0 ? 1 - (-dt / 0.12) : up < 0.08 ? 1.0 : 1 - smooth((up - 0.08) / 0.28)
    let r = r0 * press
    ctx.saveGState()
    ctx.setAlpha(a)
    ctx.setShadow(offset: CGSize(width: 0, height: -u * 0.002), blur: u * 0.012, color: CGColor(gray: 0, alpha: 0.35))
    ctx.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
    ctx.setFillColor(CGColor(gray: 1, alpha: 0.28)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState(); ctx.setAlpha(a)
    ctx.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.7)); ctx.setLineWidth(u * 0.0035); ctx.strokePath()
    ctx.restoreGState()
}
// MARK: - Motion (2026-12-01, night)
//
// Nick, on the first cut: "a little more motion design pizzazz ... flex a little bit, so long as Apple would permit
// that". The footage stays the app's own capture, untouched (App Review 2.3.4); the craft is in the frame:
// - A cut between two screens on the sky is a hop: the old screen lifts away and the new one comes in along a short
//   arc, landing just after the downbeat, with a real shutter (six samples across half a frame).
// - Into the Star Map full bleed (the drop, the ring-out), the screen comes to the camera and the map settles in.
// - The sky surges forward a little on each cut, so the film keeps flying forward, and takes the colour of the song
//   on screen, as the app's sky does. It swells once, on Mixed In.
// - Captions arrive a word at a time on the beat; the old one leaves before the new one comes (art-bar.md rule 8).
// - The lockup takes the comet's shot from the social cut: the star leaves the r and brakes to a stop.

let shutter = 0.5 / cuts.fps, blurN = 6
let hopPre = 0.10, hopPost = 0.32
let isSky = cuts.shots.map { $0.place != "bleed" }
let bounds = cuts.shots.dropFirst().map(\.start)

func screenRect(_ s: Shot) -> CGRect {
    let c = s.crop, sw = fw * cuts.screen.width, sh = sw * c[3] / c[2]
    return CGRect(x: fw / 2 - sw / 2, y: fh * cuts.screen.top, width: sw, height: sh)
}
func applyMove(_ s: Shot, _ t: Double) {
    guard let m = s.move else { return }
    let k = lerp(m.from, m.to, eased(m, t))
    ctx.translateBy(x: m.x, y: m.y); ctx.scaleBy(x: k, y: k); ctx.translateBy(x: -m.x, y: -m.y)
}
/// Offset and scale round the screen's centre, and an alpha.
struct Pose { var dx = 0.0, dy = 0.0, k = 1.0, a = 1.0 }

/// The hop out: up and away, a little smaller, gone by 0.12 s after the beat.
func hopOut(_ b: Double, _ t: Double) -> Pose {
    let p = ramp(t, b - hopPre, b + 0.12)
    return Pose(dx: -0.012 * fw * easeIn(p), dy: -0.05 * fh * easeIn(p), k: 1 - 0.035 * p, a: 1 - smooth(ramp(p, 0.1, 0.75)))
}
/// A sky shot's screen as its own push has it at t, in the frame's pixels.
func screenRect(_ s: Shot, at t: Double) -> CGRect {
    let r = screenRect(s)
    guard let m = s.move else { return r }
    let k = lerp(m.from, m.to, eased(m, t))
    return CGRect(x: m.x + (r.minX - m.x) * k, y: m.y + (r.minY - m.y) * k, width: r.width * k, height: r.height * k)
}
func lerpRect(_ a: CGRect, _ b: CGRect, _ q: Double) -> CGRect {
    CGRect(x: lerp(a.minX, b.minX, q), y: lerp(a.minY, b.minY, q), width: lerp(a.width, b.width, q), height: lerp(a.height, b.height, q))
}
/// Between a screen and the Star Map full bleed, as the app grows a card into the focus: one window that grows from
/// the screen to the frame (`q` 0 to 1) or shrinks back. The screen's picture is drawn into the window, so it comes
/// to the camera or settles from it; the full-bleed map is the window onto the frame's own picture. They cross inside
/// it between `q` 0.3 and 0.7.
func morph(screen sc: Shot, _ sImg: CGImage?, screenAt st: Double, bleed bl: Shot, _ bImg: CGImage?, bleedAt bt: Double, q: Double) {
    let r = lerpRect(screenRect(sc, at: st), frame, q)
    let cw = lerp(screenRect(sc).width * cuts.screen.corner, 0, q)
    let edge = CGPath(roundedRect: r, cornerWidth: cw, cornerHeight: cw, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -fw * 0.012), blur: fw * 0.06, color: CGColor(gray: 0, alpha: 0.55 * (1 - q)))
    ctx.addPath(edge); ctx.setFillColor(CGColor(gray: 0, alpha: 1)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState(); ctx.addPath(edge); ctx.clip()
    let x = smooth(ramp(q, 0.3, 0.7))
    if x > 0.001 { drawBleed(bl, bImg, bt, k: 1.05 - 0.05 * q, a: x) }
    if x < 0.999, let sImg {
        ctx.saveGState(); ctx.setAlpha(1 - x)
        drawCrop(ctx, sImg, crop: sc.crop, in: r)
        ctx.restoreGState()
    }
    ctx.restoreGState()
}
/// The hop in: from below and to the side along an arc, landing 0.32 s after the beat with no overshoot.
func hopIn(_ b: Double, _ t: Double) -> Pose {
    let q = easeOutQuint(ramp(t, b - hopPre * 0.4, b + hopPost))
    return Pose(dx: 0.03 * fw * sin(.pi * (1 - q)) * (1 - q), dy: 0.07 * fh * (1 - q), k: 1.035 - 0.035 * q,
                a: smooth(ramp(t, b - hopPre * 0.4, b + 0.1)))
}
func washColour(_ s: Shot, _ t: Double) -> RGB? {
    guard let w = s.wash, let k0 = w.first else { return nil }
    guard w.count > 1, let at = s.washAt else { return keyColour(k0) }
    return mix(keyColour(k0), keyColour(w[1]), smooth(ramp(t, at[0], at[1])))
}
/// The sky's colour at t: each sky shot's, crossfading over half a second from its cut; full bleed keeps the last.
func skyColour(_ i: Int, _ t: Double) -> RGB {
    var j = i
    while j > 0, washColour(cuts.shots[j], t) == nil { j -= 1 }
    let here = washColour(cuts.shots[j], t) ?? keyColour("9A")
    var k = j - 1
    while k >= 0, washColour(cuts.shots[k], t) == nil { k -= 1 }
    guard k >= 0, let before = washColour(cuts.shots[k], cuts.shots[j].start) else { return here }
    return mix(before, here, smooth(ramp(t, cuts.shots[j].start - 0.1, cuts.shots[j].start + 0.5)))
}

func drawSky(_ i: Int, _ t: Double) {
    // Forward, always: the slow drift plus a surge on each cut into a sky shot.
    var k = 1 + 0.06 * t / cuts.duration
    for (n, b) in bounds.enumerated() where isSky[n + 1] && t > b - 0.1 { k *= 1 + 0.016 * easeOutQuint(ramp(t, b - 0.1, b + 0.8)) }
    let sk = max(fw / Double(sky.width), fh / Double(sky.height)) * k
    let r = CGRect(x: fw / 2 - Double(sky.width) * sk / 2, y: fh * 0.45 - Double(sky.height) * sk * 0.45,
                   width: Double(sky.width) * sk, height: Double(sky.height) * sk)
    drawImage(ctx, sky, in: r)
    let c = skyColour(i, t)
    ctx.saveGState()
    ctx.setBlendMode(.color); ctx.setFillColor(CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 0.32)); ctx.fill(frame)
    ctx.restoreGState()
    // The swell: the song's colour blooms behind the screen and settles over half a second.
    var sw = 0.0
    for s in cuts.shots { for m in s.swell ?? [] where t > m - 0.06 { sw = max(sw, ramp(t, m - 0.06, m) * exp(-max(0, t - m) / 0.45)) } }
    if sw > 0.001 {
        let g = CGGradient(colorsSpace: sRGB, colors: [CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 0.36 * sw),
                                                       CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 0)] as CFArray,
                           locations: [0, 1])!
        ctx.saveGState(); ctx.setBlendMode(.screen)
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: fw / 2, y: fh * 0.62), startRadius: 0,
                               endCenter: CGPoint(x: fw / 2, y: fh * 0.62), endRadius: fh * 0.7, options: [])
        ctx.restoreGState()
    }
}

/// A screen on the sky, posed, with the shutter when it moves; its touches drawn once, sharp, on top.
func drawScreenShot(_ s: Shot, _ img: CGImage?, _ t: Double, pose: (Double) -> Pose, moving: Bool) {
    let n = moving ? blurN : 1
    let r0 = screenRect(s)
    ctx.saveGState(); ctx.setAlpha(pose(t).a); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    for i in 0..<n {
        let ti = n == 1 ? t : t + (Double(i) / Double(n - 1) - 0.5) * shutter
        let p = pose(ti)
        ctx.saveGState(); ctx.setAlpha(1 / Double(i + 1)); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.translateBy(x: r0.midX + p.dx, y: r0.midY + p.dy); ctx.scaleBy(x: p.k, y: p.k); ctx.translateBy(x: -r0.midX, y: -r0.midY)
        applyMove(s, ti)
        let cw = r0.width * cuts.screen.corner
        let edge = CGPath(roundedRect: r0, cornerWidth: cw, cornerHeight: cw, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -fw * 0.012), blur: fw * 0.06, color: CGColor(gray: 0, alpha: 0.55))
        ctx.addPath(edge); ctx.setFillColor(CGColor(gray: 0, alpha: 1)); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState(); ctx.addPath(edge); ctx.clip()
        if let img { drawCrop(ctx, img, crop: s.crop, in: r0) }
        ctx.restoreGState()
        ctx.endTransparencyLayer(); ctx.restoreGState()
    }
    // Touches, in the take's pixels, onto the screen as posed at t.
    let p = pose(t)
    ctx.translateBy(x: r0.midX + p.dx, y: r0.midY + p.dy); ctx.scaleBy(x: p.k, y: p.k); ctx.translateBy(x: -r0.midX, y: -r0.midY)
    applyMove(s, t)
    drawTaps(s, t, r0)
    ctx.endTransparencyLayer(); ctx.restoreGState()
}
func drawTaps(_ s: Shot, _ t: Double, _ dst: CGRect) {
    for tap in s.taps ?? [] {
        let c = s.crop
        var x = tap.x, y = tap.y, hold = 0.0
        if let x2 = tap.x2, let y2 = tap.y2, let d = tap.d {
            let k = ramp(t, tap.t + 0.04, tap.t + 0.04 + d)
            x = lerp(tap.x, x2, k); y = lerp(tap.y, y2, k); hold = d
        }
        touch(ctx, CGPoint(x: dst.minX + (x - c[0]) / c[2] * dst.width, y: dst.minY + (y - c[1]) / c[3] * dst.height), t - tap.t, hold: hold)
    }
}
/// The Star Map full bleed, settling from `k0` as it comes in, at an alpha.
func drawBleed(_ s: Shot, _ img: CGImage?, _ t: Double, k: Double, a: Double) {
    guard a > 0.001 else { return }
    ctx.saveGState(); ctx.setAlpha(a); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.translateBy(x: fw / 2, y: fh / 2); ctx.scaleBy(x: k, y: k); ctx.translateBy(x: -fw / 2, y: -fh / 2)
    applyMove(s, t)
    let c = s.crop, kk = max(fw / c[2], fh / c[3])
    let dst = CGRect(x: fw / 2 - c[2] * kk / 2, y: fh / 2 - c[3] * kk / 2, width: c[2] * kk, height: c[3] * kk)
    if let img { drawCrop(ctx, img, crop: c, in: dst) }
    drawTaps(s, t, dst)
    ctx.endTransparencyLayer(); ctx.restoreGState()
}

/// Full screen, a cut is a zoom through (the social cut's move, on the app's own capture): the old shot pushes in
/// 5% over its last 0.12 s and the new one settles from 105% over 0.3 s, crossing in 80 ms on the beat, with a
/// shutter while they move. Both always fill the frame, so nothing but the app is ever on screen.
func drawThrough(_ os: Shot, _ oImg: CGImage?, _ ns: Shot, _ nImg: CGImage?, _ t: Double, _ b: Double) {
    let kOut = { (u: Double) in 1 + 0.05 * easeIn(ramp(u, b - 0.12, b)) }
    let kIn = { (u: Double) in 1.05 - 0.05 * easeOutQuint(ramp(u, b, b + 0.3)) }
    let x = smooth(ramp(t, b - 0.03, b + 0.05))
    if x < 0.999 { drawBleedShutter(os, oImg, t, k: kOut, a: 1, moving: t > b - 0.12) }
    if x > 0.001 { drawBleedShutter(ns, nImg, max(t, ns.start), k: kIn, a: x, moving: t < b + 0.3) }
}
func drawBleedShutter(_ s: Shot, _ img: CGImage?, _ t: Double, k: (Double) -> Double, a: Double, moving: Bool) {
    let n = moving ? blurN : 1
    ctx.saveGState(); ctx.setAlpha(a); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    for i in 0..<n {
        let ti = n == 1 ? t : t + (Double(i) / Double(n - 1) - 0.5) * shutter
        ctx.saveGState(); ctx.setAlpha(1 / Double(i + 1)); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        drawBleed(s, img, t, k: k(ti), a: 1)
        ctx.endTransparencyLayer(); ctx.restoreGState()
    }
    ctx.endTransparencyLayer(); ctx.restoreGState()
}

/// The caption a word at a time from `t0`: each word rises a third of its size into place over 0.42 s, 45 ms after the
/// one before, then holds; `out` fades the whole caption.
func caption(_ ctx: CGContext, _ s: String, centreX: Double? = nil, maxWidth: Double? = nil, centreY: Double, t0: Double,
             t: Double, out: Double) {
    guard out > 0.001 else { return }
    let size = fw * cuts.caption.size, f = face(size), lh = size * cuts.caption.lineHeight
    let cx = centreX ?? fw / 2
    let ls = captionLines(s, f, maxWidth ?? fw * cuts.caption.maxWidth)
    var y = centreY - Double(ls.count) * lh / 2 + lh / 2 + CTFontGetCapHeight(f) / 2
    let space = width(" ", f)
    var w = 0
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.04), blur: size * 0.14, color: CGColor(gray: 0, alpha: 0.4))
    for l in ls {
        let words = l.split(separator: " ").map(String.init)
        var x = cx - width(l, f) / 2
        for word in words {
            let p = easeOutQuint(ramp(t, t0 + Double(w) * 0.045, t0 + Double(w) * 0.045 + 0.42))
            let a = smooth(ramp(t, t0 + Double(w) * 0.045, t0 + Double(w) * 0.045 + 0.22)) * out
            if a > 0.001 { _ = text(ctx, word, x, y + size * 0.33 * (1 - p), f, white, a) }
            x += width(word, f) + space
            w += 1
        }
        y += lh
    }
    ctx.restoreGState()
}
func shotImage(_ s: Shot, _ t: Double) async -> CGImage? {
    if let m = s.movie, let take = takes[m] {
        var st = s.freeze ?? ((s.t0 ?? 0) + t - s.start)
        if let h = s.hold { st = max(st, h) }
        return await take.frame(st)
    }
    if let p = s.still { return stills[p] }
    return nil
}
func drawLockup(_ ctx: CGContext, centre c: CGPoint, cap: Double, t: Double) {
    let g = lockup(centre: c, cap: cap, line: true)
    drawImage(ctx, logoIcon, in: g.icon)
    ctx.saveGState()
    ctx.translateBy(x: g.name.x, y: g.name.y); ctx.scaleBy(x: g.k, y: -g.k)
    // The comet's shot, as the social cut's end card (Tools/video/film main.swift, shot): the gold comes up the r's
    // arm, then the star leaves, streaked, and brakes on an exponential to rest, sharp and still.
    let tShot = cuts.lockup.at + 0.42, charge = smooth(ramp(t, tShot - 0.15, tShot))
    var progress = 0.0, blur = 0.0
    if t > tShot {
        let x = clamp((t - tShot) / 1.1)
        progress = (1 - exp(-6.5 * x)) / (1 - exp(-6.5))
        blur = x >= 1 ? 0 : clamp(exp(-6.5 * x) / (1 - exp(-6.5)) - 0.03)
    }
    drawCometMark(ctx, logoMark, k: g.k * 1080 / fw, ink: cometNight, progress: progress, blur: blur, charge: charge)
    ctx.restoreGState()
    fillUnits(ctx, logoLine.path, at: g.lineAt, k: g.lineK, white, 0.78)
}

let ctx = CGContext(data: nil, width: FW, height: FH, bitsPerComponent: 8, bytesPerRow: FW * 4, space: sRGB,
                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
// y-down, as the kit draws.
ctx.translateBy(x: 0, y: fh); ctx.scaleBy(x: 1, y: -1)
let frame = CGRect(x: 0, y: 0, width: fw, height: fh)
let out = FileHandle.standardOutput
let frames = Int((cuts.duration * cuts.fps).rounded())
let shots = cuts.shots

// FRAMES=a-b renders only those frames (a quick look at one cut); the default is the whole film.
let span: Range<Int> = {
    guard let f = ProcessInfo.processInfo.environment["FRAMES"], let d = f.firstIndex(of: "-"),
          let a = Int(f[..<d]), let b = Int(f[f.index(after: d)...]) else { return 0..<frames }
    return max(0, a)..<min(frames, b + 1)
}()
for n in span {
    let t = Double(n) / cuts.fps
    ctx.setFillColor(CGColor(gray: 0, alpha: 1)); ctx.fill(frame)
    guard let i = shots.lastIndex(where: { $0.start <= t + 1e-6 }) else { continue }
    let s = shots[i]
    // The cut that's under way, if any: into this shot (just after its start) or out of it (just before the next).
    var o: Int? = nil, inc = i, b = 0.0
    if i + 1 < shots.count, t >= shots[i + 1].start - 0.3 { o = i; inc = i + 1; b = shots[i + 1].start }
    else if i > 0, t < s.start + hopPost { o = i - 1; inc = i; b = s.start }
    if let oi = o {
        let os = shots[oi], ns = shots[inc]
        let oImg = await shotImage(os, t), nImg = await shotImage(ns, max(t, ns.start))
        if isSky[oi] || isSky[inc] { drawSky(t < b ? oi : inc, t) }
        switch (isSky[oi], isSky[inc]) {
        case (true, true):
            if t < b + 0.12 { drawScreenShot(os, oImg, t, pose: { hopOut(b, $0) }, moving: true) }
            if t > b - hopPre * 0.4 { drawScreenShot(ns, nImg, max(t, ns.start), pose: { hopIn(b, $0) }, moving: t < b + hopPost) }
        case (true, false):
            // Into the map: the screen grows to the frame, landing on the beat.
            let q = easeInOut(ramp(t, b - 0.26, b + 0.04))
            if q >= 1 { drawBleed(ns, nImg, t, k: 1, a: 1) }
            else { morph(screen: os, oImg, screenAt: min(t, b), bleed: ns, nImg, bleedAt: max(t, ns.start), q: q) }
        case (false, true):
            // Out of it: the frame pulls back into the next screen, from the beat.
            let q = 1 - easeInOut(ramp(t, b - 0.04, b + 0.34))
            if q <= 0 { drawScreenShot(ns, nImg, t, pose: { _ in Pose() }, moving: false) }
            else { morph(screen: ns, nImg, screenAt: max(t, ns.start), bleed: os, oImg, bleedAt: t, q: q) }
        case (false, false):
            if cuts.full == true { drawThrough(os, oImg, ns, nImg, t, b) }
            else { drawBleed(t < b ? os : ns, t < b ? oImg : nImg, t, k: 1, a: 1) }
        }
    } else {
        let img = await shotImage(s, t)
        if isSky[i] {
            drawSky(i, t)
            drawScreenShot(s, img, t, pose: { _ in Pose() }, moving: false)
        } else {
            drawBleed(s, img, t, k: 1, a: 1)
        }
    }
    // The ring-out's feathered chrome and its dim belong to the shot that's up.
    let cur = shots[i]
    if let m = cur.mask, t >= cur.start {
        let night = CGColor(srgbRed: 3 / 255, green: 8 / 255, blue: 16 / 255, alpha: 1)
        let clear = CGColor(srgbRed: 3 / 255, green: 8 / 255, blue: 16 / 255, alpha: 0)
        let g = CGGradient(colorsSpace: sRGB, colors: [night, clear] as CFArray, locations: [0, 1])!
        ctx.saveGState(); ctx.setAlpha(smooth(ramp(t, cur.start, cur.start + 0.3)))
        ctx.setFillColor(night)
        ctx.fill(CGRect(x: 0, y: 0, width: fw, height: m[0]))
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: m[0]), end: CGPoint(x: 0, y: m[1]), options: [])
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: m[3]), end: CGPoint(x: 0, y: m[2]), options: [])
        ctx.fill(CGRect(x: 0, y: m[3], width: fw, height: fh - m[3]))
        ctx.restoreGState()
    }
    if let d = cur.dim {
        let a = d[2] * smooth(ramp(t, d[0], d[1]))
        ctx.setFillColor(CGColor(gray: 0, alpha: a)); ctx.fill(frame)
    }
    // Captions: the one leaving fades in the 0.12 s before its cut; the next arrives a word at a time from the beat.
    for (j, sh) in shots.enumerated() {
        guard let cap = sh.caption, !cap.isEmpty, t >= sh.start - 0.01 else { continue }
        let end = sh.captionEnd ?? (j + 1 < shots.count ? shots[j + 1].start : cuts.duration)
        guard t < end else { continue }
        // Into a morph the caption leaves before the window starts to grow, so it never sits on the app's own title;
        // out of one it waits until the window has pulled back clear of it.
        let intoBleed = j + 1 < shots.count && !isSky[j + 1] && isSky[j]
        let fromBleed = j > 0 && !isSky[j - 1] && isSky[j]
        let leave = intoBleed ? 1 - smooth(ramp(t, end - 0.30, end - 0.18)) : 1 - smooth(ramp(t, end - 0.14, end - 0.02))
        caption(ctx, cap, centreX: sh.captionX.map { fw * $0 }, maxWidth: sh.captionWidth.map { fw * $0 },
                centreY: fh * (sh.captionY ?? (sh.place == "bleed" ? cuts.caption.bleed : cuts.caption.sky)),
                t0: sh.captionAt ?? (sh.start + (fromBleed ? 0.24 : 0)), t: t, out: leave)
    }
    if t >= cuts.lockup.at {
        let a = smooth(ramp(t, cuts.lockup.at, cuts.lockup.at + 0.45))
        ctx.saveGState(); ctx.setAlpha(a); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        drawLockup(ctx, centre: CGPoint(x: fw / 2, y: fh * cuts.lockup.y), cap: fw * cuts.lockup.cap, t: t)
        ctx.endTransparencyLayer(); ctx.restoreGState()
    }
    let fade = smooth(ramp(t, cuts.fadeOut[0], cuts.fadeOut[1]))
    if fade > 0 { ctx.setFillColor(CGColor(gray: 0, alpha: fade)); ctx.fill(frame) }
    guard let data = ctx.data else { fatalError("no frame buffer") }
    out.write(Data(bytes: data, count: FW * FH * 4))
}
