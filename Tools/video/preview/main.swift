// The App Preview's film (docs/marketing/store/storyboard/app-preview-v3.pdf): the takes the take director recorded,
// each screen floating on the app's own nebula at 82% with its caption on the sky above it, the Star Map full bleed,
// then the ring-out: the map pulls back under the lockup and the frame fades with the music.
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
/// The caption, in the face, straight on the picture: no band, no plate; only a faint shadow (Nick, twice).
func caption(_ ctx: CGContext, _ s: String, centreY: Double) {
    let size = fw * cuts.caption.size, f = face(size), lh = size * cuts.caption.lineHeight
    let ls = captionLines(s, f, fw * cuts.caption.maxWidth)
    // Each line's capitals centred in its line, the block centred on centreY.
    var y = centreY - Double(ls.count) * lh / 2 + lh / 2 + CTFontGetCapHeight(f) / 2
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.04), blur: size * 0.14, color: CGColor(gray: 0, alpha: 0.4))
    for l in ls { text(ctx, l, fw / 2, y, f, white, align: 0.5); y += lh }
    ctx.restoreGState()
}
func drawLockup(_ ctx: CGContext, centre c: CGPoint, cap: Double) {
    let g = lockup(centre: c, cap: cap, line: true)
    drawImage(ctx, logoIcon, in: g.icon)
    ctx.saveGState()
    ctx.translateBy(x: g.name.x, y: g.name.y); ctx.scaleBy(x: g.k, y: -g.k)
    // The comet is still: the store's frames end still (the board, bar 21).
    drawCometMark(ctx, logoMark, k: g.k * 1080 / fw, ink: cometNight)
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

for n in 0..<frames {
    let t = Double(n) / cuts.fps
    ctx.setFillColor(CGColor(gray: 0, alpha: 1)); ctx.fill(frame)
    guard let s = cuts.shots.last(where: { $0.start <= t + 1e-6 }) else { continue }
    var img: CGImage?
    if let m = s.movie, let take = takes[m] {
        var st = s.freeze ?? ((s.t0 ?? 0) + t - s.start)
        if let h = s.hold { st = max(st, h) }
        img = await take.frame(st)
    } else if let p = s.still { img = stills[p] }
    ctx.saveGState()
    func moved() {
        guard let m = s.move else { return }
        let k = lerp(m.from, m.to, eased(m, t))
        ctx.translateBy(x: m.x, y: m.y); ctx.scaleBy(x: k, y: k); ctx.translateBy(x: -m.x, y: -m.y)
    }
    var dst = frame
    if s.place == "bleed" {
        moved()
        let c = s.crop, k = max(fw / c[2], fh / c[3])
        dst = CGRect(x: fw / 2 - c[2] * k / 2, y: fh / 2 - c[3] * k / 2, width: c[2] * k, height: c[3] * k)
        if let img { drawCrop(ctx, img, crop: c, in: dst) }
    } else {
        // The night with the Star Map's nebula, the screen on it with a soft shadow, no edge line.
        // The sky drifts forward through the whole film, 6%, so the ground is never a still.
        let sk = max(fw / Double(sky.width), fh / Double(sky.height)) * (1 + 0.06 * t / cuts.duration)
        drawImage(ctx, sky, in: CGRect(x: fw / 2 - Double(sky.width) * sk / 2, y: fh / 2 - Double(sky.height) * sk / 2,
                                       width: Double(sky.width) * sk, height: Double(sky.height) * sk))
        moved()
        let c = s.crop, sw = fw * cuts.screen.width, sh = sw * c[3] / c[2]
        dst = CGRect(x: fw / 2 - sw / 2, y: fh * cuts.screen.top, width: sw, height: sh)
        let edge = CGPath(roundedRect: dst, cornerWidth: sw * cuts.screen.corner, cornerHeight: sw * cuts.screen.corner, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -fw * 0.012), blur: fw * 0.06, color: CGColor(gray: 0, alpha: 0.55))
        ctx.addPath(edge); ctx.setFillColor(CGColor(gray: 0, alpha: 1)); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState(); ctx.addPath(edge); ctx.clip()
        if let img { drawCrop(ctx, img, crop: c, in: dst) }
        ctx.restoreGState()
    }
    // Taps, in the take's pixels, mapped onto the screen as drawn.
    for tap in s.taps ?? [] {
        let c = s.crop
        var x = tap.x, y = tap.y, hold = 0.0
        if let x2 = tap.x2, let y2 = tap.y2, let d = tap.d {
            let k = ramp(t, tap.t + 0.04, tap.t + 0.04 + d)
            x = lerp(tap.x, x2, k); y = lerp(tap.y, y2, k); hold = d
        }
        let p = CGPoint(x: dst.minX + (x - c[0]) / c[2] * dst.width, y: dst.minY + (y - c[1]) / c[3] * dst.height)
        touch(ctx, p, t - tap.t, hold: hold)
    }
    ctx.restoreGState()
    if let m = s.mask {
        let night = CGColor(srgbRed: 3 / 255, green: 8 / 255, blue: 16 / 255, alpha: 1)
        let clear = CGColor(srgbRed: 3 / 255, green: 8 / 255, blue: 16 / 255, alpha: 0)
        let g = CGGradient(colorsSpace: sRGB, colors: [night, clear] as CFArray, locations: [0, 1])!
        ctx.setFillColor(night)
        ctx.fill(CGRect(x: 0, y: 0, width: fw, height: m[0]))
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: m[0]), end: CGPoint(x: 0, y: m[1]), options: [])
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: m[3]), end: CGPoint(x: 0, y: m[2]), options: [])
        ctx.fill(CGRect(x: 0, y: m[3], width: fw, height: fh - m[3]))
    }
    if let d = s.dim {
        // [from time, to time, amount]
        let a = d[2] * smooth(ramp(t, d[0], d[1]))
        ctx.setFillColor(CGColor(gray: 0, alpha: a)); ctx.fill(frame)
    }
    if let cap = s.caption, !cap.isEmpty {
        caption(ctx, cap, centreY: fh * (s.place == "bleed" ? cuts.caption.bleed : cuts.caption.sky))
    }
    if t >= cuts.lockup.at {
        let a = smooth(ramp(t, cuts.lockup.at, cuts.lockup.at + 0.45))
        ctx.saveGState(); ctx.setAlpha(a); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        drawLockup(ctx, centre: CGPoint(x: fw / 2, y: fh * cuts.lockup.y), cap: fw * cuts.lockup.cap)
        ctx.endTransparencyLayer(); ctx.restoreGState()
    }
    let fade = smooth(ramp(t, cuts.fadeOut[0], cuts.fadeOut[1]))
    if fade > 0 { ctx.setFillColor(CGColor(gray: 0, alpha: fade)); ctx.fill(frame) }
    guard let data = ctx.data else { fatalError("no frame buffer") }
    out.write(Data(bytes: data, count: FW * FH * 4))
}
