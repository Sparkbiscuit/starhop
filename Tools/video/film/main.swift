// Starhop's social cut, 9:16, 23.8 s, on music v3's social edit (build/music/v3/sketches/starhop-v3-social-25.m4a).
// The storyboard is docs/marketing/store/storyboard/social-v3.pdf; the beat map below is its, frame for frame.
//
//   build/video/film --out build/video/social/frames [--from 0] [--to 714] [--every 1 --part 0] [--scale 1]
//
// Bar numbers are the full song's: this cut opens on bar 12 (the build's last bar), drops on bar 13 at 1.905 s, the
// vocal hook comes in on bar 17 (9.52 s), bar 20 is the fill (15.24 s) and the G minor button lands at 17.14 s.
import AppKit

let beat = 60.0 / 126.0, bar = beat * 4
/// A bar (and beats into it) of the full song, as seconds in this cut.
func T(_ b: Double, _ beats: Double = 0) -> Double { (b - 12) * bar + beats * beat }
let tDrop = T(13), tMap = T(14), tTry = T(16), tReq = T(17), tPath = T(18), tBooth = T(19), tFill = T(20)
let tButton = T(21), tCard = T(22), tOut = 23.8
let frames = Int((tOut * FPS).rounded())
let sixteenth = beat / 4

let C = scene.cast
let V = C.velvet, D = C.dove, TIDE = C.tide, PATH = C.path, TRY = C.tryNext
let LTH = PATH[1], LO = PATH[2], GH = PATH[3]

// MARK: - The kick, lifting the stars

/// Every kick from the drop to the button, four on the floor, plus the build's two filtered ones and the button.
let kicks: [(Double, Double)] = {
    var k: [(Double, Double)] = [(T(12, 1), 0.35), (T(12, 2), 0.35)]
    var t = tDrop
    while t < tButton - 0.01 { k.append((t, 1)); t += beat }
    // The fill's snare hits, lighter (from the drums stem: build/music/v3/stems/starhop-v3-social-25/drums.wav).
    for h in [16.175, 16.30, 16.49, 16.645, 16.785, 16.91] { k.append((h, 0.55)) }
    k.append((tButton, 1.4))
    return k
}()
func pulse(_ t: Double) -> Double {
    var p = 0.0
    for (at, a) in kicks where at <= t && t - at < 0.6 { p = max(p, a * exp(-(t - at) / 0.085)) }
    return p
}

// MARK: - Panels (the app's own words and the demo library's songs)

let U = u
let panelX = 0.06 * Wd, panelW = 0.82 * Wd

/// Jot a Transition, as the sheet draws it: From and Into picked, Relative, the flames filling, Save.
func jotPanel(_ L: Layer, _ t: Double) {
    let ctx = L.ctx
    let x = panelX, y = 0.29 * Hd, w = panelW, h = 262 * U
    L.glass(CGRect(x: x, y: y, width: w, height: h), radius: 26 * U, tint: 0.52)
    // The header: close, the title, Save.
    L.fill(CGRect(x: x + 14 * U, y: y + 14 * U, width: 32 * U, height: 32 * U), radius: 16 * U, white, 0.1)
    drawSymbol(ctx, symbol("xmark", 13 * U, .semibold, starGold), centre: CGPoint(x: x + 30 * U, y: y + 30 * U))
    text(ctx, "Jot a Transition", x + w / 2, y + 36 * U, sf(16.5 * U, .semibold), ink1, align: 0.5)
    let lit = ramp(t, flameTimes[4], flameTimes[4] + 0.12)
    let press = t > flameTimes[4] + 0.3 ? 1 - 0.05 * sin(.pi * ramp(t, flameTimes[4] + 0.3, tDrop)) : 1
    let sw = 70 * U, sh = 34 * U, sx = x + w - 14 * U - sw, sy = y + 13 * U
    let sc = CGPoint(x: sx + sw / 2, y: sy + sh / 2)
    ctx.saveGState()
    ctx.translateBy(x: sc.x, y: sc.y); ctx.scaleBy(x: press, y: press); ctx.translateBy(x: -sc.x, y: -sc.y)
    if lit > 0 {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 18 * U * lit, color: starGold.cg(0.85 * lit))
        L.fill(CGRect(x: sx, y: sy, width: sw, height: sh), radius: sh / 2, starGold, 0.95 * lit)
        ctx.restoreGState()
    }
    L.fill(CGRect(x: sx, y: sy, width: sw, height: sh), radius: sh / 2, starGold, 0.2 * (1 - lit))
    text(ctx, "Save", sc.x, sy + 23 * U, sf(15.5 * U, .semibold), mix(starGold, hex(0x1A1206), lit), align: 0.5)
    ctx.restoreGState()
    // From and Into.
    let fy = y + 62 * U
    for (k, (lab, title)) in [("From", "Velvet Static"), ("Into", "Dovetail")].enumerated() {
        let ry = fy + Double(k) * 84 * U
        L.fill(CGRect(x: x + 14 * U, y: ry, width: w - 28 * U, height: 58 * U), radius: 14 * U, white, 0.07)
        text(ctx, lab, x + 28 * U, ry + 34 * U, sf(14 * U), ink2)
        L.coverArt(title, CGRect(x: x + 74 * U, y: ry + 8 * U, width: 42 * U, height: 42 * U), radius: 8 * U)
        text(ctx, title, x + 128 * U, ry + 27 * U, sf(18 * U, .semibold), ink1)
        text(ctx, song(title).artist, x + 128 * U, ry + 46 * U, sf(13 * U), ink2)
        let s = song(title)
        text(ctx, "\(s.bpm)", x + w - 50 * U, ry + 34 * U, sfDigits(15 * U, .medium), ink1, align: 1)
        text(ctx, s.key, x + w - 92 * U, ry + 34 * U, sf(15 * U, .semibold), keyColour(s.key), align: 1)
        L.clearMark(CGPoint(x: x + w - 30 * U, y: ry + 29 * U), size: 15 * U)
    }
    // Between them: the line that joins them, Relative, the tempo step.
    let lx = x + 95 * U
    ctx.setStrokeColor(keyColour("12A").cg()); ctx.setLineWidth(2 * U)
    ctx.move(to: CGPoint(x: lx, y: fy + 58 * U)); ctx.addLine(to: CGPoint(x: lx, y: fy + 84 * U)); ctx.strokePath()
    let pw = L.pill(lx + 12 * U, fy + 71 * U, "Relative", size: 11 * U, bandGood, fillAlpha: 0.16)
    L.pill(lx + 18 * U + pw, fy + 71 * U, "≈+0.8%", size: 11 * U)
    // The flames, one landing on each beat of the build, the fifth on the beat of air before the drop.
    let set = flameTimes.map { t >= $0 ? clamp((t - $0) / 0.22) + (t >= $0 ? 0.0001 : 0) : 0 }
    L.flames(x + 22 * U, fy + 192 * U, of: 5, set: set, pt: 24 * U, gap: 40 * U)
}
/// Flame 1 is set on frame one; then the build: beats 2 and 3, the and of 3, and beat 4 (the air before the drop).
let flameTimes = [-1.0, T(12, 1), T(12, 2), T(12, 2.5), T(12, 3)]

/// Saved: the pair, five flames, Save turned to its checkmark.
func savedCard(_ L: Layer) -> CGRect {
    let ctx = L.ctx
    let w = 0.8 * Wd, h = 166 * U, cx = 0.47 * Wd, y = 0.3 * Hd, x = cx - w / 2
    L.glass(CGRect(x: x, y: y, width: w, height: h), radius: 28 * U, tint: 0.5)
    L.coverArt("Velvet Static", CGRect(x: x + 18 * U, y: y + 18 * U, width: 48 * U, height: 48 * U), radius: 9 * U)
    L.coverArt("Dovetail", CGRect(x: x + w - 66 * U, y: y + 18 * U, width: 48 * U, height: 48 * U), radius: 9 * U)
    text(ctx, "Velvet Static", x + 78 * U, y + 40 * U, sf(17 * U, .semibold), ink1)
    text(ctx, "12A · 127", x + 78 * U, y + 59 * U, sf(12.5 * U, .medium), ink2)
    text(ctx, "Dovetail", x + w - 78 * U, y + 40 * U, sf(17 * U, .semibold), ink1, align: 1)
    text(ctx, "12B · 128", x + w - 78 * U, y + 59 * U, sf(12.5 * U, .medium), ink2, align: 1)
    drawSymbol(ctx, symbol("arrow.right", 17 * U, .semibold, starGold), centre: CGPoint(x: cx, y: y + 41 * U))
    L.flames(cx - 2 * 38 * U - 12 * U, y + 100 * U, of: 5, set: [1, 1, 1, 1, 1], pt: 24 * U, gap: 38 * U)
    let f = sf(21 * U, .semibold), tw = width("Saved", f), x0 = cx - (tw + 30 * U) / 2
    drawSymbol(ctx, symbol("checkmark", 18 * U, .bold, starGold), centre: CGPoint(x: x0 + 10 * U, y: y + 138 * U))
    text(ctx, "Saved", x0 + 30 * U, y + 145 * U, f, starGold)
    return CGRect(x: x, y: y, width: w, height: h)
}

/// Try Next, as a song's page has it: what follows well, each with how well, the best with its reasons. Rows land
/// one a beat.
func tryNextPanel(_ L: Layer, rows shown: [Double]) {
    let ctx = L.ctx
    let x = panelX, y = 0.29 * Hd, w = 0.8 * Wd
    let rows: [(String, String, String?)] = [("Dovetail", "Should work", "127 to 128 BPM (+0.8%), 12A to 12B, same energy"),
                                             (name(TRY[0]), "Should work", nil), (name(TRY[1]), "Worth a try", nil)]
    let h = (46 + 76 + 2 * 56 + 8) * U
    L.glass(CGRect(x: x, y: y, width: w, height: h), radius: 24 * U, tint: 0.5)
    caps(ctx, "Try Next", x + 20 * U, y + 30 * U, size: 11.5 * U)
    text(ctx, "after Velvet Static", x + w - 20 * U, y + 30 * U, sf(12 * U), ink2, align: 1)
    var ry = y + 42 * U
    for (k, (title, band, why)) in rows.enumerated() {
        let rh = (why == nil ? 56 : 76) * U
        let a = k < shown.count ? shown[k] : 0
        if a > 0 {
            let s = song(title)
            ctx.saveGState(); ctx.setAlpha(easeOut(a)); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            ctx.translateBy(x: 0, y: (1 - easeOut(a)) * 10 * U)
            if k > 0 {
                ctx.setStrokeColor(white.cg(0.1)); ctx.setLineWidth(1 * U)
                ctx.move(to: CGPoint(x: x + 72 * U, y: ry)); ctx.addLine(to: CGPoint(x: x + w - 18 * U, y: ry)); ctx.strokePath()
            }
            L.coverArt(title, CGRect(x: x + 18 * U, y: ry + 8 * U, width: 42 * U, height: 42 * U), radius: 8 * U)
            text(ctx, title, x + 72 * U, ry + 27 * U, sf(16.5 * U, .semibold), ink1)
            let cw = L.chip(x + 72 * U, ry + 42 * U, s.key, size: 11 * U)
            text(ctx, "\(s.bpm)", x + 72 * U + cw + 7 * U, ry + 46 * U, sfDigits(12.5 * U, .medium), ink1, 0.85)
            text(ctx, band, x + w - 20 * U, ry + 27 * U, sf(12.5 * U, .semibold), band == "Should work" ? bandGood : bandTrick, align: 1)
            if let why { text(ctx, why, x + 72 * U, ry + 66 * U, sf(11.5 * U), ink2) }
            ctx.endTransparencyLayer(); ctx.restoreGState()
        }
        ry += rh
    }
}

/// Booth's Request: the song you're asked for.
func requestField(_ L: Layer, typed: String, caret: Double) {
    let ctx = L.ctx
    let x = panelX, y = 0.29 * Hd, w = 344 * U, h = 56 * U
    L.glass(CGRect(x: x, y: y, width: w, height: h), radius: h / 2, tint: 0.52)
    drawSymbol(ctx, symbol("magnifyingglass", 17 * U, .semibold, starGold), centre: CGPoint(x: x + 29 * U, y: y + h / 2))
    text(ctx, "Request", x + 52 * U, y + 34 * U, sf(14 * U, .medium), ink2)
    let f = sf(20 * U, .semibold)
    let tw = text(ctx, typed, x + 124 * U, y + 35 * U, f, ink1)
    if caret > 0 { L.fill(CGRect(x: x + 126 * U + tw, y: y + 15 * U, width: 2.4 * U, height: 26 * U), radius: 1.2 * U, starGold, caret) }
}

struct BoothState { let now, next, cue, how: String; let flames: Int; let note: String; let hops: Int; let at: Double }
let booth = [
    BoothState(now: "Last Tram Home", next: "Low Orbit", cue: "Out 4:48  →  In 0:16", how: "Blend · 16 bars", flames: 3,
               note: "Low cut on Low Orbit as the vocal comes in.", hops: 3, at: 4 * 60 + 12),
    BoothState(now: "Low Orbit", next: "Glasshouse", cue: "Out 5:12  →  In 0:32", how: "Echo Out · 8 bars", flames: 4,
               note: "Let the echo ring, then the kick.", hops: 2, at: 16),
]
func clock(_ s: Double) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }

/// Booth: Now big, Up Next under it with the cue points, how, the flames and the note; Mixed In. `flip` runs the
/// change Mixed In makes (0 to 1); `press` the button's press.
func boothPanel(_ L: Layer, _ t: Double, flip: Double, press: Double) {
    let ctx = L.ctx
    let x = panelX, y = 0.28 * Hd, w = 0.8 * Wd, h = 380 * U
    L.glass(CGRect(x: x, y: y, width: w, height: h), radius: 30 * U, tint: 0.58)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: 30 * U, cornerHeight: 30 * U, transform: nil))
    ctx.clip()
    for (k, st) in booth.enumerated() {
        // The old state slides up and out as the new one comes up from under it.
        let out = ramp(flip, 0, 0.45), inn = ramp(flip, 0.45, 1)
        let a = k == 0 ? 1 - smooth(out) : smooth(inn)
        if a <= 0.002 { continue }
        let dy = k == 0 ? -easeIn(out) * 26 * U : (1 - easeOut(inn)) * 34 * U
        ctx.saveGState(); ctx.setAlpha(a); ctx.beginTransparencyLayer(auxiliaryInfo: nil); ctx.translateBy(x: 0, y: dy)
        let now = song(st.now), nxt = song(st.next)
        text(ctx, "Path to Tidewater, \(st.hops) hops", x + 22 * U, y + 32 * U, sf(12.5 * U, .semibold), starGold)
        caps(ctx, "Now", x + 22 * U, y + 58 * U, size: 11 * U)
        text(ctx, st.now, x + 22 * U, y + 100 * U, sf(38 * U, .bold), ink1)
        text(ctx, now.artist, x + 22 * U, y + 123 * U, sf(15 * U), ink2)
        let cw = L.chip(x + 22 * U, y + 146 * U, now.key, size: 14 * U, mono: true)
        text(ctx, "\(now.bpm)", x + 22 * U + cw + 10 * U, y + 151.5 * U, sfMono(16 * U, .medium), ink1, 0.9)
        let length = st.now == "Last Tram Home" ? 348.0 : 365.0
        let playing = st.at + max(0, t - (k == 0 ? tBooth : tFill))
        text(ctx, "≈ \(clock(playing)) / \(clock(length))", x + w - 22 * U, y + 151.5 * U, sfMono(14 * U, .medium), ink2, align: 1)
        let cy = y + 170 * U
        L.fill(CGRect(x: x + 14 * U, y: cy, width: w - 28 * U, height: 130 * U), radius: 18 * U, white, 0.07)
        caps(ctx, "Up Next", x + 30 * U, cy + 27 * U, size: 11 * U)
        text(ctx, "\(nxt.bpm)", x + w - 30 * U, cy + 27 * U, sfMono(13.5 * U, .medium), ink1, 0.9, align: 1)
        let kw = width(nxt.key, sfMono(11 * U, .semibold)) + 11 * 0.85 * U
        L.chip(x + w - 30 * U - width("\(nxt.bpm)", sfMono(13.5 * U, .medium)) - 8 * U - kw, cy + 22.5 * U, nxt.key, size: 11 * U, mono: true)
        text(ctx, st.next, x + 30 * U, cy + 62 * U, sf(27 * U, .bold), ink1)
        text(ctx, st.cue, x + 30 * U, cy + 87 * U, sf(15.5 * U, .semibold), ink1, 0.92)
        let hw = text(ctx, st.how, x + 30 * U, cy + 112 * U, sf(13.5 * U), ink2)
        L.flames(x + 40 * U + hw, cy + 107 * U, of: st.flames, set: Array(repeating: 1, count: st.flames), pt: 13 * U, gap: 17 * U)
        text(ctx, "\u{201C}\(st.note)\u{201D}", x + 22 * U, y + 322 * U, sf(13.5 * U), ink2)
        ctx.endTransparencyLayer(); ctx.restoreGState()
    }
    ctx.restoreGState()
    // Mixed In, pressed on the fill's downbeat.
    let by = y + h - 50 * U, bw = w - 28 * U, bx = x + 14 * U
    let k = 1 - 0.04 * press
    let bc = CGPoint(x: bx + bw / 2, y: by + 20 * U)
    ctx.saveGState()
    ctx.translateBy(x: bc.x, y: bc.y); ctx.scaleBy(x: k, y: k); ctx.translateBy(x: -bc.x, y: -bc.y)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: (8 + 22 * press) * U, color: starGold.cg(0.35 + 0.55 * press))
    L.fill(CGRect(x: bx, y: by, width: bw, height: 42 * U), radius: 21 * U, mix(starGold, white, 0.25 * press), 1)
    ctx.restoreGState()
    text(ctx, "Mixed In", bc.x, by + 28 * U, sf(17 * U, .semibold), hex(0x1A1206), align: 0.5)
    ctx.restoreGState()
}

/// "Path to Tidewater, 4 hops", Booth's words for the route, in a glass pill by the request.
func pathPill(_ L: Layer, at p: CGPoint) {
    let f = sf(13.5 * U, .semibold), s = "Path to Tidewater, 4 hops"
    let tw = width(s, f) + 30 * U, h = 34 * U
    let bx = min(max(p.x - tw / 2, 0.05 * Wd), 0.86 * Wd - tw)
    L.glass(CGRect(x: bx, y: p.y, width: tw, height: h), radius: h / 2, tint: 0.5, lift: false)
    text(L.ctx, s, bx + tw / 2, p.y + 22.5 * U, f, starGold, align: 0.5)
}

// MARK: - The map's names

/// The whole map, swung round from the board's so the saved hop stays in the lower left as the anchor.
let mapEnd: Orbit = {
    var o = key("map")
    o.look = V3(-1.1, -0.3, -1.0); o.az = -160 * .pi / 180; o.dist *= 1.16
    return o
}()
/// Back off the line first, then let the look slide over to the galaxy, so the hop never leaves the frame.
func pullBack(_ a: Orbit, _ b: Orbit, _ k: Double) -> Orbit {
    var o = blend(a, b, k)
    o.look = lerp(a.look, b.look, smooth(ramp(k, 0.2, 1)))
    return o
}


/// The names that show the map is a library: stars in the clear part of the frame at the map's key, nearest first,
/// spaced, none on another or on the caption.
let mapNames: [(Int, Side)] = {
    let cam = mapEnd.moved(turn: 0.012 * (tTry - tMap)).cam
    var picked: [(Int, Side)] = [], rects: [CGRect] = []
    var cands: [(Double, Int, Double, Double)] = []
    let hero = [cam.pt(P(V))!, cam.pt(P(D))!]
    for i in 0..<scene.songs.count where i != V && i != D {
        guard let q = cam.project(P(i)) else { continue }
        if q.x > 0.06 * Wd && q.x < 0.84 * Wd && q.y > 0.33 * Hd && q.y < 0.78 * Hd { cands.append((q.z, i, q.x, q.y)) }
    }
    cands.sort { $0.0 < $1.0 }
    // The cast's names stay for their own shots.
    var used = Set<String>(([V, D, TIDE] + PATH + TRY).map(name))
    for (_, i, x, y) in cands where picked.count < 7 {
        if used.contains(name(i)) { continue }
        let f = sf(13 * u, .semibold), w = width(name(i), f)
        let side: Side = x > 0.55 * Wd ? .left : .right
        let r = side == .right ? CGRect(x: x + 10 * u, y: y - 14 * u, width: w + 6 * u, height: 22 * u)
                               : CGRect(x: x - 16 * u - w, y: y - 14 * u, width: w + 6 * u, height: 22 * u)
        if r.minX < 0.04 * Wd || r.maxX > 0.88 * Wd { continue }
        if rects.contains(where: { $0.insetBy(dx: -40 * u, dy: -26 * u).intersects(r) }) { continue }
        if picked.contains(where: { hypot(cam.pt(P($0.0))!.x - x, cam.pt(P($0.0))!.y - y) < 110 * u }) { continue }
        if hero.contains(where: { hypot($0.x - x, $0.y - y) < 150 * u }) { continue }
        picked.append((i, side)); rects.append(r); used.insert(name(i))
    }
    return picked
}()

// MARK: - The cut

struct Frame {
    var cam: Cam
    var before: Cam?
    var look = Look()
    var glass = false
    var ui: (Layer, Cam) -> Void = { _, _ in }
}

/// The camera at t, and which shot it belongs to (no streak across a cut).
func camera(_ t: Double) -> (Orbit, Int) {
    let drift = { (o: Orbit, t0: Double, rate: Double, turn: Double) -> Orbit in
        o.moved(dolly: 1 + rate * (t - t0), turn: turn * (t - t0))
    }
    switch t {
    case ..<tDrop:
        return (drift(key("jot"), 0, 0.02, 0.012), 0)
    case ..<tMap:
        // The drop's punch: a touch closer on the beat, easing back.
        let punch = 1 + 0.025 * (1 - easeOut(ramp(t, tDrop, tDrop + 0.5)))
        return (drift(key("saved"), tDrop, 0.012, 0.01).moved(dolly: punch), 1)
    case ..<tTry:
        let from = key("saved").moved(dolly: 1 + 0.012 * (tMap - tDrop), turn: 0.01 * (tMap - tDrop))
        let k = easeInOut(ramp(t, tMap, tTry - 0.12))
        return (pullBack(from, mapEnd, k).moved(turn: 0.012 * (t - tMap)), 2)
    case ..<tReq:
        return (drift(key("trynext"), tTry, 0.022, -0.012), 3)
    case ..<tBooth:
        return (drift(key("request"), tReq, 0.008, 0.006), 4)
    case ..<tFill:
        return (drift(key("booth"), tBooth, 0.016, 0.008), 5)
    case ..<tButton:
        let from = key("booth").moved(dolly: 1 + 0.016 * (tFill - tBooth), turn: 0.008 * (tFill - tBooth))
        let k = easeInOut(ramp(t, tFill + 0.15, tButton - 0.08))
        return (blend(from, key("mixed"), k), 5)
    default:
        return (key("top").moved(dolly: 1 + 0.004 * (t - tButton), turn: 0.014 * (t - tButton)), 6)
    }
}

func compose(_ t: Double) -> Frame {
    let (orbit, shot) = camera(t)
    let cam = orbit.cam
    let (ob, sb) = camera(t - 0.5 / FPS)
    var f = Frame(cam: cam, before: sb == shot ? ob.cam : nil)
    f.look.pulse = pulse(t)
    f.look.focus = orbit.dist

    switch t {
    case ..<tDrop:
        // Bar 12, the build: Jot a Transition, the flames filling. The hook on frame one.
        f.look.routes = 0.12
        f.look.dashed = [(V, D, 1)]
        f.look.bright = [V: 1, D: 1]; f.look.big = [V: 1, D: 1]
        f.glass = true
        f.ui = { L, cam in
            L.label(cam, V, side: .below)
            L.label(cam, D, side: .below)
            jotPanel(L, t)
            L.caption("Never lose a mix that worked", alpha: 1)
        }
    case ..<tMap:
        // Bar 13, the drop: Saved. The gold hop snaps between the two stars, the card lands.
        let snap = easeOut(ramp(t, tDrop, tDrop + 0.13))
        f.look.routes = 0.16
        f.look.gold = [Hop(a: V, b: D, drawn: snap, glow: 1 + 0.6 * (1 - ramp(t, tDrop + 0.13, tDrop + 0.8)))]
        f.look.bright = [V: 1, D: 1]; f.look.big = [V: 1, D: 1]
        f.look.goldStar = [D: ramp(t, tDrop + 0.1, tDrop + 0.2)]
        f.look.flash = [D: t > tDrop + 0.13 ? exp(-(t - tDrop - 0.13) / 0.18) : 0]
        f.glass = true
        f.ui = { L, cam in
            L.label(cam, V, side: .below)
            L.label(cam, D, side: .right)
            let land = ramp(t, tDrop, tDrop + 0.32)
            L.piece(alpha: clamp(land * 5), scale: lerp(0.9, 1, easeOutBack(land, 1.4)), centre: CGPoint(x: 0.47 * Wd, y: 0.3 * Hd + 83 * U)) {
                // The card's warmth as it lands.
                let glow = 1 - ramp(t, tDrop, tDrop + 0.9)
                if glow > 0 {
                    L.ctx.saveGState()
                    L.ctx.setShadow(offset: .zero, blur: 60 * U, color: starGold.cg(0.55 * glow))
                    L.fill(CGRect(x: 0.47 * Wd - 0.38 * Wd, y: 0.3 * Hd + 20 * U, width: 0.76 * Wd, height: 126 * U), radius: 24 * U, starGold, 0.25 * glow)
                    L.ctx.restoreGState()
                }
                _ = savedCard(L)
            }
            L.caption("Never lose a mix that worked", alpha: 1)
        }
    case ..<tTry:
        // Bars 14 and 15: the camera pulls back off the gold line into the whole map, names on the stars.
        let k = easeInOut(ramp(t, tMap, tTry - 0.12))
        f.look.routes = lerp(0.16, 0.42, smooth(k))
        f.look.gold = [Hop(a: V, b: D)]
        f.look.bright = [V: 1 - 0.5 * k, D: 1 - 0.5 * k]; f.look.big = [V: 1 - k, D: 1 - k]
        f.look.goldStar = [D: 1]
        f.glass = t < tMap + 0.4
        f.ui = { L, cam in
            let out = ramp(t, tMap, tMap + 0.3)
            L.label(cam, V, side: .below, alpha: 1 - out)
            L.label(cam, D, side: .right, chip: k < 0.5, alpha: 1 - ramp(t, tMap + 0.1, tMap + 0.45))
            if out < 1 {
                L.piece(alpha: 1 - out, scale: 1 - 0.04 * out, centre: CGPoint(x: 0.47 * Wd, y: 0.3 * Hd + 83 * U), dy: -50 * U * easeIn(out)) {
                    _ = savedCard(L)
                }
            }
            for (n, (i, side)) in mapNames.enumerated() {
                let a = smooth(ramp(k, 0.86 + Double(n) * 0.015, 0.96 + Double(n) * 0.015))
                L.label(cam, i, side: side, size: 13, chip: false, alpha: a, nameAlpha: 0.82)
            }
            L.label(cam, D, side: .right, size: 13.5, chip: false, alpha: smooth(ramp(k, 0.7, 0.9)))
            L.caption("Never lose a mix that worked", alpha: 1 - ramp(t, tMap, tMap + 0.12))
            let c = ramp(t, tMap, tMap + 0.12)
            L.caption("Your transitions, mapped", alpha: c, dy: (1 - easeOut(c)) * 14 * U)
        }
    case ..<tReq:
        // Bar 16: Try Next, what follows Velvet Static and how well; a dashed line reaches each star on its beat.
        let cands = [D, TRY[0], TRY[1]]
        let reach = cands.indices.map { easeOut(ramp(t, tTry + Double($0) * beat, tTry + Double($0) * beat + 0.28)) }
        f.look.routes = 0.12
        f.look.dashed = cands.indices.map { (V, cands[$0], reach[$0]) }
        f.look.big = [V: 1]
        var b: [Int: Double] = [V: 1]
        for (n, c) in cands.enumerated() { b[c] = ramp(reach[n], 0.8, 1) }
        f.look.bright = b
        f.glass = true
        f.ui = { L, cam in
            L.label(cam, V, side: .below)
            for (n, c) in cands.enumerated() {
                guard let p = cam.pt(P(c)) else { continue }
                L.label(cam, c, side: p.x > 0.62 * Wd ? .left : .right, size: 13.5, chip: false, alpha: ramp(reach[n], 0.7, 1))
            }
            let land = ramp(t, tTry, tTry + 0.3)
            L.piece(alpha: clamp(land * 7), scale: lerp(0.94, 1, easeOutBack(land, 1.2)), centre: CGPoint(x: panelX + 0.4 * Wd, y: 0.29 * Hd + 110 * U)) {
                tryNextPanel(L, rows: cands.indices.map { ramp(t, tTry + Double($0) * beat, tTry + Double($0) * beat + 0.2) })
            }
            let c = ramp(t, tTry, tTry + 0.1)
            L.caption("Know what to play next", alpha: c, dy: (1 - easeOut(c)) * 14 * U)
        }
    case ..<tBooth:
        // Bars 17 and 18: Request "Tidewater", far across the map; then the path lights, one hop a beat, the keys
        // stepping down.
        let typedN = min(9, max(0, Int((t - tReq - 0.04) / sixteenth) + 1))
        let found = tReq + 0.04 + 9 * sixteenth
        f.look.routes = 0.2
        f.look.big = [TIDE: 1, V: 1]
        f.look.goldStar = [V: 1]
        var bright: [Int: Double] = [TIDE: ramp(t, found, found + 0.2)]
        var hops: [Hop] = []
        var flash: [Int: Double] = [:]
        for k in 0..<4 {
            let t0 = tPath + Double(k) * beat
            let d = easeOut(ramp(t, t0, t0 + 0.24))
            if d > 0 { hops.append(Hop(a: PATH[k], b: PATH[k + 1], drawn: d, glow: 1 + 0.5 * (1 - ramp(t, t0 + 0.24, t0 + 0.7)))) }
            bright[PATH[k + 1]] = max(bright[PATH[k + 1]] ?? 0, ramp(t, t0 + 0.2, t0 + 0.3))
            if t > t0 + 0.24 { flash[PATH[k + 1]] = exp(-(t - t0 - 0.24) / 0.16) * 0.8 }
        }
        f.look.gold = hops; f.look.bright = bright; f.look.flash = flash
        f.glass = true
        f.ui = { L, cam in
            let ringA = ramp(t, found, found + 0.12)
            if ringA > 0, let q = cam.project(P(TIDE)) {
                let r = clamp(0.32 * cam.focal / q.z, 9 * u, 26 * u)
                L.ring(cam, TIDE, radius: r * (1 + 0.5 * (1 - easeOut(ramp(t, found, found + 0.35)))), alpha: ringA)
            }
            L.label(cam, V, side: .above, under: "Now")
            L.label(cam, TIDE, side: .below, alpha: ramp(t, found, found + 0.15), gap: 12 * u)
            for k in 1..<4 {
                L.label(cam, PATH[k], side: .below, size: 14, alpha: ramp(t, tPath + Double(k - 1) * beat + 0.18, tPath + Double(k - 1) * beat + 0.32))
            }
            let typed = String("Tidewater".prefix(typedN))
            let caret = t < found + 0.1 ? 1.0 : (t < tPath ? (sin((t - found) * 2 * .pi / (beat * 2)) > -0.2 ? 1 : 0) : 0)
            let land = ramp(t, tReq, tReq + 0.25)
            L.piece(alpha: clamp(land * 7), scale: lerp(0.94, 1, easeOutBack(land, 1.2)), centre: CGPoint(x: panelX + 172 * U, y: 0.29 * Hd + 28 * U)) {
                requestField(L, typed: typed, caret: caret)
            }
            let pa = ramp(t, tPath + 3 * beat + 0.2, tPath + 3 * beat + 0.4)
            if pa > 0, let p = cam.pt(P(TIDE)) {
                L.piece(alpha: pa, scale: lerp(0.9, 1, easeOutBack(pa, 1.4)), centre: CGPoint(x: p.x, y: p.y - 70 * U)) {
                    pathPill(L, at: CGPoint(x: p.x, y: p.y - 86 * U))
                }
            }
            let c = ramp(t, tReq, tReq + 0.1)
            L.caption("Find the way to any request", alpha: c, dy: (1 - easeOut(c)) * 14 * U)
        }
    case ..<tButton:
        // Bars 19 and 20: Booth mid-set, Now and Up Next; on the fill's downbeat Mixed In, and the gold moves on.
        let pressT = tFill
        let press = t < pressT ? 0 : exp(-(t - pressT) / 0.22)
        let flip = ramp(t, pressT + 0.1, pressT + 0.45)
        let hop2 = easeOut(ramp(t, pressT, pressT + 0.35))
        f.look.routes = 0.16
        f.look.gold = t < pressT ? [Hop(a: V, b: LTH)] : [Hop(a: V, b: LTH), Hop(a: LTH, b: LO, drawn: hop2, glow: 1 + 0.6 * press)]
        f.look.lit = t < pressT ? [(LTH, LO, 1)] : [(LO, GH, ramp(t, pressT + 0.3, pressT + 0.5))]
        f.look.goldStar = [LTH: 1 - ramp(t, pressT + 0.25, pressT + 0.4), LO: ramp(t, pressT + 0.25, pressT + 0.4)]
        f.look.big = [LTH: 1 - flip, LO: 1, GH: flip]
        f.look.bright = [LO: 1, GH: 1, TIDE: 1, LTH: 1]
        f.look.flash = [LO: t > pressT + 0.35 ? exp(-(t - pressT - 0.35) / 0.18) : 0]
        f.glass = true
        f.ui = { L, cam in
            L.label(cam, LTH, side: .below, size: 14, chip: false, alpha: 1 - ramp(t, tFill + 0.3, tFill + 0.8))
            L.label(cam, LO, side: .below, size: 14, chip: false)
            L.label(cam, GH, side: .below, size: 14, chip: false, alpha: ramp(t, tButton - 0.75, tButton - 0.45))
            let land = ramp(t, tBooth, tBooth + 0.3)
            L.piece(alpha: clamp(land * 7), scale: lerp(0.94, 1, easeOutBack(land, 1.2)), centre: CGPoint(x: panelX + 0.4 * Wd, y: 0.28 * Hd + 190 * U)) {
                boothPanel(L, t, flip: flip, press: press)
            }
            let c = ramp(t, tBooth, tBooth + 0.1)
            L.caption("Your next mix, mid-set", alpha: c, dy: (1 - easeOut(c)) * 14 * U)
        }
    case ..<tCard:
        // The G minor button: A5's sign-off on the dimmed sky. The star climbs the r's arm on beat 2, flies over
        // "hop" and lands as the full stop on beat 4.
        f.look.routes = 0.3
        f.look.gold = [Hop(a: V, b: D)] + (0..<4).map { Hop(a: PATH[$0], b: PATH[$0 + 1]) }
        f.look.dim = 0.5
        f.ui = { L, _ in signOff(L, t) }
    default:
        // The end card: plain A with its line, Apple's badge, the price line. It holds as the ring-out fades.
        f.look.routes = 0.3
        f.look.gold = [Hop(a: V, b: D)] + (0..<4).map { Hop(a: PATH[$0], b: PATH[$0 + 1]) }
        f.look.dim = 0.78
        f.ui = { L, _ in endCard(L, t) }
    }
    return f
}

// MARK: - The sign-off and the end card

let badge: CGImage? = loadImage("build/video/badge-black.png")

func signOff(_ L: Layer, _ t: Double) {
    let ctx = L.ctx
    let s = Wd, cap = s * 0.07
    let g = lockup(centre: CGPoint(x: Wd / 2, y: Hd * 0.4), cap: cap, line: false, sting: true)
    let k = g.k
    func at(_ p: CGPoint) -> CGPoint { CGPoint(x: g.name.x + p.x * k, y: g.name.y - p.y * k) }
    let inA = ramp(t, tButton, tButton + 0.16)
    let climb0 = tButton + beat, climb1 = climb0 + 0.22, land = tButton + 3 * beat
    L.piece(alpha: inA, scale: lerp(1.035, 1, easeOut(ramp(t, tButton, tButton + 0.7))), centre: CGPoint(x: Wd / 2, y: Hd * 0.4)) {
        drawImage(ctx, logoIcon, in: g.icon)
        fillUnits(ctx, hopBase, at: g.name, k: k, white)
        // The arm draws on behind the star as it climbs out of the r.
        let armP = easeOut(ramp(t, climb0, climb1))
        if armP > 0, armLine.count > 1 {
            let n = Double(armLine.count - 1) * armP
            let path = CGMutablePath()
            path.move(to: armLine[0])
            for i in 1...max(1, Int(n)) where i < armLine.count { path.addLine(to: armLine[i]) }
            ctx.saveGState()
            ctx.translateBy(x: g.name.x, y: g.name.y); ctx.scaleBy(x: k, y: -k)
            ctx.addPath(path); ctx.setLineWidth(240); ctx.setLineCap(.round); ctx.replacePathWithStrokedPath(); ctx.clip()
            ctx.addPath(hopArm); ctx.setFillColor(white.cg()); ctx.fillPath()
            ctx.restoreGState()
        }
    }
    // The star: out of the r on beat 2, up the arm, over "hop", down as the full stop on beat 4.
    guard t >= climb0, let last = armLine.last else { return }
    let end = CGPoint(x: stop.cx, y: stop.cy)
    let ctrl = CGPoint(x: (last.x + end.x) / 2 + 120, y: 1380)
    func flight(_ u: Double) -> CGPoint {
        let s = 1 - u
        return CGPoint(x: s * s * last.x + 2 * s * u * ctrl.x + u * u * end.x, y: s * s * last.y + 2 * s * u * ctrl.y + u * u * end.y)
    }
    func pos(_ tt: Double) -> CGPoint {
        if tt < climb1 {
            let a = easeOut(ramp(tt, climb0, climb1)) * Double(armLine.count - 1)
            let i = min(armLine.count - 2, Int(a)), f = a - Double(i)
            return CGPoint(x: armLine[i].x + (armLine[i + 1].x - armLine[i].x) * f, y: armLine[i].y + (armLine[i + 1].y - armLine[i].y) * f)
        }
        // Up and over, slowing at the top, quickening down into the stop, then a soft landing.
        let v = ramp(tt, climb1, land)
        return flight(v < 1 ? 1 - pow(1 - v, 1.6) * (1 - 0.15 * v) : 1)
    }
    let r = stop.r * k
    // A short trail while it flies, gone the moment it lands.
    if t < land + 0.05 {
        let pts = stride(from: 0.0, through: 0.14, by: 0.01).map { at(pos(max(climb0, t - $0))) }
        for i in 1..<pts.count {
            let a = (1 - Double(i) / Double(pts.count)) * (1 - ramp(t, land - 0.05, land + 0.05))
            ctx.setStrokeColor(starGold.cg(0.55 * a)); ctx.setLineWidth(r * 1.5 * (1 - Double(i) / Double(pts.count)) + 1)
            ctx.setLineCap(.round)
            ctx.move(to: pts[i - 1]); ctx.addLine(to: pts[i]); ctx.strokePath()
        }
    }
    let flare = t > land ? exp(-(t - land) / 0.22) : 0
    let grow = lerp(0.55, 1, easeOut(ramp(t, climb0, climb1 + 0.1)))
    logoStar(ctx, at(pos(t)), r: r * grow * (1 + 0.15 * flare), flare: flare)
}

func endCard(_ L: Layer, _ t: Double) {
    let ctx = L.ctx
    let fade = 1 - smooth(ramp(t, tOut - 0.7, tOut))
    let s = Wd, cx = Wd / 2, midY = Hd * 0.4
    let cap = s * 0.0624
    let bh = Hd * 0.045, air = bh * 0.8, under = air + bh * 1.5 + bh * 0.36
    let size = lockup(centre: .zero, cap: cap, line: true).icon
    let c = CGPoint(x: cx, y: midY - (size.height + under) / 2 + size.height / 2)
    let inA = ramp(t, tCard, tCard + 0.12)
    L.piece(alpha: inA * fade, scale: lerp(0.98, 1, easeOut(ramp(t, tCard, tCard + 0.6))), centre: CGPoint(x: cx, y: midY)) {
        let box = drawPlainA(ctx, centre: c, cap: cap, line: true)
        if let b = badge {
            let bw = bh * 119.66407 / 40, top = box.maxY + air
            drawImage(ctx, b, in: CGRect(x: cx - bw / 2, y: top, width: bw, height: bh))
            text(ctx, "Free to start, on iPhone, iPad and Mac", cx, top + bh * 1.5 + bh * 0.3, sf(bh * 0.3), white, 0.6, align: 0.5)
        }
    }
    if fade < 1 {
        ctx.setFillColor(CGColor(gray: 0, alpha: 1 - fade)); ctx.fill(CGRect(x: 0, y: 0, width: Wd, height: Hd))
    }
}

// MARK: - Render

// --names prints the map's names and their sides, for checking the wide shot's labels.
if argv.contains("--names") { print(mapNames.map { (name($0.0), $0.1) }); exit(0) }
let outDir = arg("--out") ?? "build/video/social/frames"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
let from = Int(arg("--from") ?? "0") ?? 0, to = Int(arg("--to") ?? "\(frames)") ?? frames
let every = Int(arg("--every") ?? "1") ?? 1, part = Int(arg("--part") ?? "0") ?? 0
let only: [Int]? = arg("--frames").map { $0.split(separator: ",").compactMap { Int($0) } }

let canvas = Canvas(W, H)
let clouds = CloudLayer(W / 2, H / 2)
let finisher = Finisher(W, H)
let out8 = UnsafeMutablePointer<UInt8>.allocate(capacity: W * H * 4)
let layer = Layer(out8)
let started = Date()
var count = 0
for n in (only ?? Array(from..<to)) where n % every == part {
    let t = (Double(n) + 0.5) / FPS
    let f = compose(t)
    drawClouds(clouds, f.cam, opacity: f.look.clouds)
    laydown(clouds, into: canvas)
    drawStarsAndDust(canvas, Shutter(now: f.cam, before: f.before), f.look, time: t)
    drawLines(canvas, f.cam, f.look)
    finisher.run(canvas, into: out8, dim: f.look.dim, frame: n)
    if f.glass { layer.frost() }
    f.ui(layer, f.cam)
    writePNG(layer.ctx.makeImage()!, String(format: "%@/%04d.png", outDir, n))
    count += 1
}
print(String(format: "part %d: %d frames in %.1fs", part, count, Date().timeIntervalSince(started)))
