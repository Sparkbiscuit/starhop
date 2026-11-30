// Starhop's social cut, 9:16, 24.9 s, on music v3: the master's sync take from bar 10's fourth beat into the approved
// 25-second edit (Tools/video/music.py), so there's room to establish before the drop at 4.29 s.
//
//   build/video/film --out build/video/social/frames [--from 0] [--to 747] [--every 1 --part 0] [--frames a,b] [--scale 1]
//
// Bar numbers are the full song's. Why each thing happens where it does is in docs/marketing/store/video.md.
import AppKit
import simd

let beat = 60.0 / 126.0, bar = beat * 4
/// A bar (and beats into it) of the full song, as seconds in this cut, which opens on bar 10's fourth beat.
func T(_ b: Double, _ beats: Double = 0) -> Double { (b - 12) * bar + (beats + 5) * beat }
let tDrop = T(13), tMix = T(17), tReq = T(18), tRoute = T(19), tButton = T(21), tCard = T(22), tOut = 24.9
let frames = Int((tOut * FPS).rounded())
let sixteenth = beat / 4
let deg = Double.pi / 180

let C = scene.cast
let V = C.velvet, D = C.dove, TIDE = C.tide
let LTH = C.path[1], LO = C.path[2], GH = C.path[3]
/// What Request finds from Glasshouse to Velvet Static over the demo library's saved mixes (StarhopCore's Route).
let ROUTE = [GH, LO, LTH, V]
let tide = song("Tidewater"), glass = song("Glasshouse"), velvet = song("Velvet Static")
func Y(_ v: Double) -> Double { v * p1 }
func clock(_ s: Double) -> String { String(format: "%d:%02d", Int(max(0, s)) / 60, Int(max(0, s)) % 60) }
/// The film's ease for anything that starts and settles: quick to leave, long to land.
let ease = Bezier(0.3, 0, 0.2, 1)

// MARK: - The beat map
//
//  0.00  bar 10 b4  The kick. Far out and low over the disc, gliding in to two stars. "Never lose a mix that worked".
//  1.43  bar 11 b3  Jot a Transition rises: the app's own sheet. The sky goes soft behind it.
//  2.38  bar 12     The build: a flame set on each beat, 1, 2, 3 and the and of 3.
//  3.81  bar 12 b4  Save, on the beat of air before the drop.
//  4.29  bar 13     The drop: the sheet goes, the gold hop draws Velvet Static to Dovetail, and the map's lines trace
//                   out from it across the galaxy as the camera pulls back. "Your transitions, mapped".
// 10.00  bar 16     Down to Booth, mid-set: Tidewater playing, Glasshouse up next. "Your next mix, mid-set".
// 11.90  bar 17     The vocal hook: Mixed In. Glasshouse rises into Now.
// 13.81  bar 18     Request: "Velvet", Velvet Static, a path of 3 hops. "Find the way to any request".
// 15.71  bar 19     The route lights hop by hop in its keys' colours, the camera riding the light.
// 19.52  bar 21     The button: the sky goes out of focus; A5's sign-off.
// 21.43  bar 22     The end card, held through the ring-out.
let tSheet = T(11, 2), flameTimes = [T(12), T(12, 1), T(12, 2), T(12, 2.5)], tSave = T(12, 3)
let tPull0 = tDrop + 0.35, tPull1 = T(15, 2)
let tBooth = T(16), tGlide0 = T(15, 2), tGlide1 = T(16, 3)
let tPick = T(18, 3)
let tChase0 = T(18, 3), tChase1 = T(19, 2)
let tCrane0 = T(20, 1.5)
let hopStart = [T(19), T(19, 2), T(20)], hopLen = 0.74
func land(_ k: Int) -> Double { hopStart[k] + hopLen * 0.9 }

/// A star's flash as a hop lands on it: up in about 40 ms, gone in about a second.
func flash(_ dt: Double, _ peak: Double) -> Double { dt <= 0 ? 0 : peak * (1 - exp(-dt / 0.04)) * exp(-dt / 0.25) }

/// The three hits the whole sky feels: the drop, Mixed In, the button. Nothing else pulses.
let hits: [(Double, Double)] = [(tDrop, 0.7), (tMix + 0.3, 0.35), (tButton, 0.9)]
func pulse(_ t: Double) -> Double { hits.reduce(0) { t >= $1.0 ? max($0, $1.1 * exp(-(t - $1.0) / 0.12)) : $0 } }

// MARK: - The camera: one continuous move, each stage taking over from the last with an ease that starts and lands

let jotKey = key("jot")
/// The open: far out and low over the disc, banked, gliding in and levelling off over the saved pair.
let openFrom: Orbit = { var o = jotKey.moved(dolly: 1 / 2.7, turn: 34 * deg, rise: -24 * deg); o.roll = 0.07; return o }()
let openEase = Bezier(0.2, 0.35, 0.15, 1)
/// The whole map, swung round so the saved hop sits in the lower left as the anchor, turning slowly.
let mapEnd: Orbit = { var o = key("map"); o.look = V3(-2.2, -0.4, -1.0); o.az = -172 * deg; o.dist *= 1.15; o.shift = 0; return o }()
func mapOrbit(_ t: Double) -> Orbit { mapEnd.moved(turn: 0.03 * (t - tDrop)) }
/// Back off the line first, then let the look slide over to the galaxy, so the hop never leaves the frame.
func pullBack(_ a: Orbit, _ b: Orbit, _ k: Double) -> Orbit {
    var o = blend(a, b, k)
    o.look = lerp(a.look, b.look, smooth(ramp(k, 0.2, 1)))
    return o
}
let boothLook = (P(TIDE) + P(GH)) / 2 + V3(0, 1.3, 0)
func boothOrbit(_ t: Double) -> Orbit {
    var o = Orbit(look: boothLook, dist: 6.4, az: -108 * deg + 0.012 * (t - tBooth), el: 50 * deg, fov: 56, roll: 0, shift: 0.16)
    o = o.moved(dolly: 1 + 0.01 * (t - tBooth))
    // Mixed In: the camera's attention moves to the new Now, as the map refocuses (Motion.refocus).
    o.look = lerp(o.look, P(GH), 0.25 * spring(t - (tMix + 0.3), response: 0.5, damping: 0.88))
    return o
}
/// The route, as it lights: the head of the light, then the same smoothed over 0.3 s each way so the camera rides
/// it without a jolt where one hop ends and the next starts.
let routeArcs: [[V3]] = (0..<3).map { hopPoints(P(ROUTE[$0]), P(ROUTE[$0 + 1]), lift: 0.16, n: 32) }
func hopDrawn(_ k: Int, _ t: Double) -> Double { Bezier(0.4, 0, 0.3, 1)((t - hopStart[k]) / hopLen) }
func head(_ t: Double) -> V3 {
    for k in (0..<3).reversed() where t >= hopStart[k] {
        let pts = routeArcs[k], x = hopDrawn(k, t) * Double(pts.count - 1), i = min(pts.count - 2, Int(x))
        return lerp(pts[i], pts[i + 1], x - Double(i))
    }
    return P(GH)
}
func smoothedHead(_ t: Double) -> V3 {
    let sigma = 0.3
    var s = V3.zero, wsum = 0.0
    for k in -54...54 {
        let dt = Double(k) / 60, w = exp(-dt * dt / (2 * sigma * sigma))
        s += head(t + dt) * w; wsum += w
    }
    return s / wsum
}
func chaseOrbit(_ t: Double) -> Orbit {
    Orbit(look: smoothedHead(t), dist: 2.6 * exp(-0.09 * max(0, t - tRoute)), az: -98 * deg + 0.025 * (t - tRoute),
          el: 30 * deg, fov: 58, roll: 0, shift: 0.1)
}
func craneOrbit(_ t: Double) -> Orbit {
    Orbit(look: V3(-7.5, -1.1, -0.05), dist: 8.5, az: -96 * deg + 0.02 * (t - tCrane0), el: 60 * deg, fov: 56, roll: 0, shift: 0.04)
}
/// The drop's thump: a few percent in on the beat, sprung back.
func thump(_ dt: Double) -> Double { dt <= 0 ? 0 : (1 - exp(-dt / 0.05)) * exp(-dt / 0.4) }

let pullEase = Bezier(0.33, 0, 0.15, 1), glideEase = Bezier(0.45, 0, 0.25, 1), craneEase = Bezier(0.35, 0, 0.2, 1)
func camera(_ t: Double) -> (Orbit, Int) {
    if t >= tCard { return (key("top").moved(dolly: 1 + 0.004 * (t - tCard), turn: 0.014 * (t - tCard)), 1) }
    var o = blend(openFrom, jotKey, openEase(t / tDrop)).moved(dolly: 1 + 0.025 * thump(t - tDrop))
    if t > tPull0 { o = pullBack(o, mapOrbit(t), pullEase(ramp(t, tPull0, tPull1))) }
    if t > tGlide0 { o = blend(o, boothOrbit(t), glideEase(ramp(t, tGlide0, tGlide1))) }
    if t > tChase0 { o = blend(o, chaseOrbit(t), smootherstep(ramp(t, tChase0, tChase1))) }
    if t > tCrane0 { o = blend(o, craneOrbit(t), craneEase(ramp(t, tCrane0, tCard))) }
    return (o, 0)
}
func smootherstep(_ x: Double) -> Double { let t = clamp(x); return t * t * t * (t * (t * 6 - 15) + 10) }

// MARK: - The map's lines, traced out from the saved mix

/// When the wave from Velvet Static reaches a point: it leaves on the drop and crosses the galaxy in about 3 s.
func waveAt(_ p: V3) -> Double { tDrop + 0.25 + simd_length(p - P(V)) * 0.19 }
let edgeWave: [(start: Double, fromSecond: Bool)] = edges.map { (i, j) in
    let di = simd_length(P(i) - P(V)), dj = simd_length(P(j) - P(V))
    return (waveAt(di < dj ? P(i) : P(j)), dj < di)
}
func edgeDraw(_ t: Double) -> [(Double, Bool)] { edgeWave.map { (easeOut((t - $0.start) / 0.35), $0.fromSecond) } }

/// A few names to show the map is a library: stars in the lower, quieter half of the wide frame (off the galaxy's
/// bright core), nearest first, spaced, none on another or on the saved pair.
let mapNames: [(Int, Side)] = {
    let cam = mapOrbit(9.3).cam
    var picked: [(Int, Side)] = [], rects: [CGRect] = []
    let skip = Set([V, D, TIDE] + ROUTE + C.tryNext)
    var used = Set(([V, D, TIDE] + ROUTE).map(name))
    var cands: [(Double, Int, CGPoint)] = []
    for i in 0..<scene.songs.count where !skip.contains(i) {
        guard let q = cam.project(P(i)) else { continue }
        if q.x > 0.1 * Wd && q.x < 0.84 * Wd && q.y > 0.56 * Hd && q.y < 0.8 * Hd { cands.append((q.z, i, CGPoint(x: q.x, y: q.y))) }
    }
    cands.sort { $0.0 < $1.0 }
    let anchors = [V, D].compactMap { cam.pt(P($0)) }
    for (_, i, p) in cands where picked.count < 5 && !used.contains(name(i)) {
        let w = width(name(i), sf(26 * p1, .medium))
        let side: Side = p.x > 0.55 * Wd ? .left : .right
        let r = side == .right ? CGRect(x: p.x + 24 * p1, y: p.y - 22 * p1, width: w, height: 32 * p1)
                               : CGRect(x: p.x - 24 * p1 - w, y: p.y - 22 * p1, width: w, height: 32 * p1)
        if r.minX < 0.05 * Wd || r.maxX > 0.92 * Wd { continue }
        if rects.contains(where: { $0.insetBy(dx: -60 * p1, dy: -50 * p1).intersects(r) }) { continue }
        if anchors.contains(where: { hypot($0.x - p.x, $0.y - p.y) < 180 * p1 }) { continue }
        picked.append((i, side)); rects.append(r); used.insert(name(i))
    }
    return picked
}()

// MARK: - Booth (docs/design/booth.md, iPhone portrait), as type on the darkened sky

let bx = 0.125 * Wd           // every title's left edge
let bs = bx - 40 * p1         // the star column
let br = 0.885 * Wd           // the trailing edge
let boothRect = CGRect(x: 0, y: Y(540), width: Wd, height: Y(800))
let boothCentre = CGPoint(x: Wd / 2, y: Y(900))
let tSlide = tMix + 0.3       // Mixed In: the arc draws (0.3 s), then Up Next rises into Now
let boothShadow = { (c: CGContext) in c.setShadow(offset: CGSize(width: 0, height: -1.5 * p1), blur: 12 * p1, color: CGColor(gray: 0, alpha: 0.6)) }

/// A song's key and BPM as Booth sets them: the code in its key colour, monospaced; the tempo in boothInk2.
@discardableResult
func facts(_ c: CGContext, _ s: Song, _ x: Double, _ y: Double, alpha a: Double, align: Double = 0) -> Double {
    let kf = sfMono(20 * kB, .semibold), bf = sfDigits(20 * kB)
    let kw = width(s.key, kf), bw = width("\(s.bpm)", bf), gap = 12 * kB, total = kw + gap + bw
    let x0 = x - total * align
    text(c, s.key, x0, y, kf, keyColour(s.key), a)
    text(c, "\(s.bpm)", x0 + kw + gap, y, bf, boothInk2, a)
    return total
}

func boothPage(_ L: Layer, _ t: Double) {
    let out = t - (tReq + 0.04)
    let slide = spring(t - tSlide, response: 0.4, damping: 0.85)
    let gone = ramp(t, tSlide, tSlide + 0.15)                 // what Mixed In takes away
    let newIn = ease(ramp(t, tSlide + 0.22, tSlide + 0.5))     // Glasshouse's Now lines
    let playing = 306 + (t - T(16, 0.5))

    // Now: Tidewater, then Glasshouse.
    let la = lens(t - T(16, 0.5), out: out, blur: 20 * p1, outTime: 0.26)
    L.focus(alpha: la.alpha, blur: la.blur, scale: la.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        text(c, "Now", bx, Y(600), sf(15 * kB, .semibold), ink3)
        let a = 1 - gone
        if a > 0.002 {
            boothStar(c, CGPoint(x: bs, y: Y(676) - 0.35 * 40 * kB), keyColour(tide.key), pt: 11, ring: 1, alpha: a)
            text(c, tide.name, bx, Y(676), sf(40 * kB, .bold), boothInk, a)
            text(c, tide.artist, bx, Y(722), sf(20 * kB), boothInk2, a)
            facts(c, tide, bx, Y(768), alpha: a)
            text(c, "≈ \(clock(playing)) / \(clock(382))", br, Y(768), sfDigits(20 * kB), boothInk2, a, align: 1)
        }
        if newIn > 0.002 {
            text(c, glass.artist, bx, Y(722), sf(20 * kB), boothInk2, newIn)
            facts(c, glass, bx, Y(768), alpha: newIn)
            text(c, "≈ \(clock(t - tSlide)) / \(clock(401))", br, Y(768), sfDigits(20 * kB), boothInk2, newIn, align: 1)
        }
    }

    // Up Next: Glasshouse, its cues, how, the flames and the note; at Mixed In it rises into Now.
    let lb = lens(t - T(16, 1.5), out: out, blur: 20 * p1, outTime: 0.26)
    L.focus(alpha: lb.alpha, blur: lb.blur, scale: lb.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        let a = 1 - gone
        if a > 0.002 {
            text(c, "Up Next", bx, Y(846), sf(15 * kB, .semibold), ink3, a)
            facts(c, glass, br, Y(846), alpha: a, align: 1)
            // The out cue is gold: Now is within 30 seconds of it, the hop is coming.
            let f = sfDigits(28 * kB, .semibold)
            var x = bx + text(c, "Out 5:22", bx, Y(968), f, starGold, a)
            x += text(c, "  →  ", x, Y(968), f, boothInk2, a)
            text(c, "In 0:00", x, Y(968), f, boothInk, a)
            let hw = text(c, "Blend", bx, Y(1018), sf(20 * kB), boothInk2, a)
            for k in 0..<4 {
                drawSymbol(c, symbol("flame.fill", 17 * kB, .regular, starGold),
                           centre: CGPoint(x: bx + hw + 22 * kB + Double(k) * 19 * kB, y: Y(1018) - 7 * kB), alpha: a)
            }
            var y = Y(1064)
            for l in wrap("\u{201C}Long blend, 32 bars. Bass swap on the drop.\u{201D}", sf(20 * kB), br - bx) {
                text(c, l, bx, y, sf(20 * kB), boothInk2, a); y += 25 * kB
            }
        }
        let size = lerp(32, 40, slide) * kB, ty = lerp(Y(908), Y(676), slide)
        boothStar(c, CGPoint(x: bs, y: ty - 0.35 * size), keyColour(glass.key), pt: lerp(9, 11, slide),
                  ring: easeOut(ramp(t, tSlide + 0.1, tSlide + 0.45)))
        text(c, glass.name, bx, ty, sf(size, .bold), boothInk)
        let pa = ramp(t, tSlide + 0.12, tSlide + 0.35)
        if pa > 0 {
            let rise = 1 - spring(t - tSlide - 0.12, response: 0.35, damping: 0.85)
            text(c, "Pick what's next", bx, Y(908) + rise * Y(24), sf(28 * kB), boothInk2, pa)
        }
    }

    // The bottom row: Back, Mixed In (the hop itself), Request.
    let lc = lens(t - T(16, 2.5), out: out, blur: 20 * p1, outTime: 0.26)
    L.focus(alpha: lc.alpha, blur: lc.blur, scale: lc.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        let rowY = Y(1262), wf = sf(20 * kB, .medium)
        drawSymbol(c, symbol("arrow.uturn.backward", 19 * kB, .medium, boothInk2), centre: CGPoint(x: bs, y: rowY - 7 * kB))
        text(c, "Back", bs + 16 * kB, rowY, wf, boothInk2)
        let rp = 1 - 0.03 * sin(.pi * clamp((t - tReq) / 0.2))
        let rw = width("Request", wf), gx = br - 10 * kB
        c.saveGState()
        c.translateBy(x: gx - rw / 2, y: rowY - 7 * kB); c.scaleBy(x: rp, y: rp); c.translateBy(x: -(gx - rw / 2), y: -(rowY - 7 * kB))
        text(c, "Request", gx - 16 * kB, rowY, wf, boothInk, align: 1)
        drawSymbol(c, symbol("magnifyingglass", 19 * kB, .medium, boothInk), centre: CGPoint(x: gx, y: rowY - 7 * kB))
        c.restoreGState()
        // Mixed In: Now's star and Up Next's joined by the gold arc, the words under it. Pressed on the vocal hook,
        // the arc draws again star to star; with no Up Next after it, the far end is a hollow ring and it rests at 40%.
        let cx = Wd / 2, ay = Y(1236), span = 112 * kB, lift = 22 * kB
        let off = ease(ramp(t, tSlide + 0.1, tSlide + 0.35))
        let mp = 1 - 0.03 * sin(.pi * clamp((t - tMix) / 0.2))
        c.saveGState()
        c.translateBy(x: cx, y: ay + 20 * kB); c.scaleBy(x: mp, y: mp); c.translateBy(x: -cx, y: -(ay + 20 * kB))
        let pts = (0...40).map { (k: Int) -> CGPoint in
            let s = Double(k) / 40, m = 1 - s
            return CGPoint(x: m * m * (cx - span / 2) + 2 * m * s * cx + s * s * (cx + span / 2), y: m * m * ay + 2 * m * s * (ay - 2 * lift) + s * s * ay)
        }
        let drawn = t < tMix ? 1 : easeOut((t - tMix) / 0.3)
        if drawn > 0.001 {
            let (path, _, _) = partial(pts, drawn)
            c.addPath(path); c.setStrokeColor(starGold.cg(1 - 0.6 * off)); c.setLineWidth(3 * kB); c.setLineCap(.round); c.strokePath()
        }
        let lead = mix(keyColour(tide.key), keyColour(glass.key), off)
        boothStar(c, pts[0], lead, pt: 9)
        boothStar(c, pts[40], keyColour(glass.key), pt: 9, alpha: 1 - off)
        boothStar(c, pts[40], boothInk2, pt: 9, hollow: true, alpha: off)
        text(c, "Mixed In", cx, Y(1294), sf(24 * kB, .semibold), starGold, 1 - 0.6 * off, align: 0.5)
        c.restoreGState()
    }
}

/// Request: "Velvet" typed on the sixteenths, Velvet Static found, picked, and the path line: "Path to Velvet
/// Static, 3 hops".
let typedAt = (0..<6).map { T(18, 0.75) + Double($0) * sixteenth }
func requestPage(_ L: Layer, _ t: Double) {
    let lf = lens(t - (tReq + 0.25), out: t - T(19, 1), blur: 20 * p1)
    L.focus(alpha: lf.alpha, blur: lf.blur, scale: lf.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        // The field.
        let fy = Y(676), ff = sf(28 * kB, .semibold)
        drawSymbol(c, symbol("magnifyingglass", 24 * kB, .medium, boothInk2), centre: CGPoint(x: bs, y: fy - 10 * kB))
        let n = typedAt.filter { t >= $0 }.count
        let tw = text(c, String("Velvet".prefix(n)), bx, fy, ff, boothInk)
        let done = typedAt[5] + sixteenth
        let caret = t > tPick ? 0 : (t < done ? 1 : (fmod(t - done, 1) < 0.55 ? 1 : 0))
        if caret > 0 {
            c.setFillColor(starGold.cg()); c.fill(CGRect(x: bx + tw + 3 * p1, y: fy - 24 * kB, width: 2 * kB, height: 30 * kB))
        }
        // The song it found.
        let lr = lens(t - T(18, 2), blur: 14 * p1, inTime: 0.4)
        let ry = Y(772), rowC = CGPoint(x: Wd / 2, y: ry - 8 * kB)
        let press = 1 - 0.03 * sin(.pi * clamp((t - tPick) / 0.2))
        L.focus(alpha: lr.alpha, blur: lr.blur, scale: lr.scale * press, centre: rowC, rect: CGRect(x: 0, y: ry - Y(70), width: Wd, height: Y(100))) {
            let c = L.ctx
            boothShadow(c)
            boothStar(c, CGPoint(x: bs, y: ry - 0.35 * 22 * kB), keyColour(velvet.key), pt: 9, ring: easeOut(ramp(t, tPick, tPick + 0.35)))
            text(c, velvet.name, bx, ry, sf(22 * kB, .semibold), boothInk)
            facts(c, velvet, br, ry, alpha: 1, align: 1)
        }
        // The path line, plain text on black: the path glyph, "Path to Velvet Static, 3 hops".
        let lp = lens(t - (tPick + 0.1), blur: 14 * p1, inTime: 0.45)
        let py = Y(856)
        L.focus(alpha: lp.alpha, blur: lp.blur, scale: lp.scale, centre: CGPoint(x: Wd / 2, y: py), rect: CGRect(x: 0, y: py - Y(60), width: Wd, height: Y(90))) {
            let c = L.ctx
            boothShadow(c)
            drawSymbol(c, symbol("point.topleft.down.to.point.bottomright.curvepath", 18 * kB, .medium, boothInk2),
                       centre: CGPoint(x: bs, y: py - 7 * kB))
            let f = sf(20 * kB), fb = sf(20 * kB, .semibold)
            var x = bx + text(c, "Path to ", bx, py, f, boothInk2)
            x += text(c, velvet.name, x, py, fb, boothInk)
            text(c, ", 3 hops", x, py, f, boothInk2)
        }
    }
}

// MARK: - The cut, frame by frame

struct Frame {
    var cam: Cam
    var before: Cam?
    var look = Look()
    var ui: (Layer, Cam) -> Void = { _, _ in }
}

func compose(_ t: Double) -> Frame {
    let (orbit, shot) = camera(t)
    let (ob, sb) = camera(t - 0.5 / FPS)
    var f = Frame(cam: orbit.cam, before: sb == shot ? ob.cam : nil)
    var L = Look()
    L.pulse = pulse(t)
    L.focus = orbit.dist

    if t >= tCard {
        L.routes = 0.3
        L.edgeDraw = nil
        L.gold = [Hop(a: V, b: D), Hop(a: TIDE, b: GH)]
        L.route = (0..<3).map { RouteHop(a: ROUTE[$0], b: ROUTE[$0 + 1], drawn: 1, lane: 1) }
        L.dim = 0.7
        L.blur = 4
        f.look = L
        f.ui = { layer, _ in endCard(layer, t) }
        return f
    }

    // How far each stage has come.
    let pk = pullEase(ramp(t, tPull0, tPull1))
    let bp = ease(ramp(t, tBooth, tBooth + 1.0))               // Booth on the sky
    let rel = ease(ramp(t, tPick + 0.2, T(19, 1.5)))                   // the sky back in focus as the path is found
    let ck = smootherstep(ramp(t, tChase0, tChase1))
    let cr = craneEase(ramp(t, tCrane0, tCard))
    let so = ease(ramp(t, tButton - 0.05, tButton + 0.7))        // the sign-off's sky

    // The sheet: raised on bar 11's third beat with the sheet's own spring, gone on the drop.
    let sheetIn = spring(t - tSheet, response: 0.55, damping: 0.88)
    let sheetOut = spring(t - tDrop + 0.02, response: 0.45)
    let sheetShown = ease(ramp(t, tSheet, tSheet + 0.25)) * (1 - Bezier(0.4, 0, 1, 1)(ramp(t, tDrop - 0.02, tDrop + 0.28)))

    // The lines: none in the open; at the drop they trace out from the saved mix.
    if t >= tDrop { L.edgeDraw = edgeDraw(t) }
    L.routes = t < tDrop ? 0 : lerp(lerp(lerp(lerp(0.22, 0.38, pk), 0.14, bp), 0.15, ck), 0.24, cr)
    L.gold = [Hop(a: V, b: D, drawn: easeOut((t - tDrop) / 0.35), glow: 1 + 0.8 * exp(-max(0, t - tDrop - 0.35) / 0.5))]
    if t >= tMix { L.gold.append(Hop(a: TIDE, b: GH, drawn: easeOut((t - tMix) / 0.3), glow: 1 + 0.6 * exp(-max(0, t - tMix - 0.3) / 0.5))) }
    // The pair the sheet is about, a little larger as the camera reaches them.
    let pair = smooth(ramp(t, 1.0, 2.6)) * (1 - pk)
    L.big = [V: pair, D: pair]
    L.bright = [V: max(pair, 0.5), D: max(pair, 0.5), TIDE: bp * (1 - ck), GH: bp]
    L.flash[D] = flash(t - tDrop - 0.3, 1)
    // The route, lit hop by hop, with its lane of cloud; each star flashes as the light reaches it.
    if t >= tRoute {
        L.route = (0..<3).map { RouteHop(a: ROUTE[$0], b: ROUTE[$0 + 1], drawn: hopDrawn($0, t),
                                         lane: ease(ramp(t, hopStart[$0] + 0.1, hopStart[$0] + 0.7))) }
        for k in 0..<3 {
            L.bright[ROUTE[k + 1]] = max(L.bright[ROUTE[k + 1]] ?? 0, ramp(hopDrawn(k, t), 0.85, 1))
            L.flash[ROUTE[k + 1]] = flash(t - land(k), 0.45)
        }
        L.big[V] = max(L.big[V] ?? 0, 0.35 * ease(ramp(t, land(2), land(2) + 0.4)))
    }
    // The lens: soft behind the sheet, behind Booth, and behind the sign-off.
    // Booth is the one place the night goes almost black, because the room is (booth.md); the map lights back up
    // when the request finds its path.
    L.blur = 1.6 * sheetShown + 2.6 * bp * (1 - rel) + 10 * so
    L.dim = 0.72 * bp * (1 - rel) + 0.45 * so
    f.look = L

    f.ui = { layer, cam in
        // Names on the stars.
        let named = ease(ramp(t, tDrop + 0.12, tDrop + 0.5)) * (1 - ease(ramp(t, tPull0 + 0.9, tPull0 + 1.4)))
        layer.nameplate(cam, V, alpha: named, side: .below, key: true)
        layer.nameplate(cam, D, alpha: named, side: .below, key: true)
        let mapOut = 1 - ease(ramp(t, tGlide0 + 0.2, tGlide0 + 0.6))
        for (i, side) in mapNames {
            let a = ease(ramp(t, max(waveAt(P(i)) + 0.3, tPull0 + 1.6), max(waveAt(P(i)) + 0.3, tPull0 + 1.6) + 0.5)) * mapOut
            layer.nameplate(cam, i, alpha: a, size: 26, side: side, ink: 0.82)
        }
        if t > tChase0 {
            let gone = 1 - ease(ramp(t, tButton - 0.15, tButton + 0.2))
            layer.nameplate(cam, GH, alpha: ease(ramp(t, tChase1 - 0.6, tChase1 - 0.1)) * (1 - ease(ramp(t, land(1), land(1) + 0.4))), side: .left)
            layer.nameplate(cam, LO, alpha: ease(ramp(t, land(0), land(0) + 0.4)) * gone, side: .left)
            layer.nameplate(cam, LTH, alpha: ease(ramp(t, land(1), land(1) + 0.4)) * gone, side: .right)
            layer.nameplate(cam, V, alpha: ease(ramp(t, land(2), land(2) + 0.4)) * gone, side: .left, key: true)
            if let q = cam.project(P(V)) {
                layer.ring(cam, V, radius: clamp(0.2 * cam.focal / q.z, 16 * p1, 44 * p1), drawn: ease(ramp(t, land(2), land(2) + 0.45)), alpha: gone)
            }
        }
        // The app's pieces.
        if t > tSheet && sheetShown > 0.002 {
            let sl = lens(t - tSheet, blur: 18 * p1, inTime: 0.45, grow: 0)
            let top = 0.3 * Hd + Y(170) * (1 - sheetIn) + Y(420) * sheetOut
            let r = CGRect(x: (Wd - sheetSize.width) / 2, y: top, width: sheetSize.width, height: sheetSize.height).insetBy(dx: -Y(90), dy: -Y(110))
            layer.focus(alpha: sheetShown, blur: sl.blur, centre: CGPoint(x: r.midX, y: r.midY), rect: r) {
                layer.jotSheet(t, top: top, alpha: 1, flames: flameTimes, saved: tSave)
            }
        }
        if t > tBooth && t < T(19, 2) { boothPage(layer, t) }
        if t > tReq && t < T(19, 2) { requestPage(layer, t) }
        // The words.
        layer.caption("Never lose a mix that worked", t, 0.08, tDrop + 0.05)
        layer.caption("Your transitions, mapped", t, T(13, 2), T(15, 3.5))
        layer.caption("Your next mix, mid-set", t, T(16, 0.25), T(17, 3.5))
        layer.caption("Find the way to any request", t, T(18, 0.25), T(20, 3.25))
        if t >= tButton - 0.05 { signOff(layer, t) }
    }
    return f
}

// MARK: - The sign-off and the end card

let badge: CGImage? = loadImage("build/video/badge-black.png")

/// The G minor button: A5 comes into focus on the softened sky; the star climbs the r's arm on beat 2, flies over
/// "hop" and lands as the full stop on beat 4.
func signOff(_ L: Layer, _ t: Double) {
    let cap = Wd * 0.07, centre = CGPoint(x: Wd / 2, y: Hd * 0.4)
    let g = lockup(centre: centre, cap: cap, line: false, sting: true)
    let k = g.k
    func at(_ p: CGPoint) -> CGPoint { CGPoint(x: g.name.x + p.x * k, y: g.name.y - p.y * k) }
    let climb0 = tButton + beat, climb1 = climb0 + 0.22, landT = tButton + 3 * beat
    let l = lens(t - tButton + 0.02, blur: 34 * p1, inTime: 0.7, grow: 0.03)
    let rect = CGRect(x: g.icon.minX - Y(30), y: g.icon.minY - Y(30), width: g.name.x + stop.width * k - g.icon.minX + Y(90), height: g.icon.height + Y(60))
    L.focus(alpha: l.alpha, blur: l.blur, scale: l.scale, centre: centre, rect: rect) {
        let ctx = L.ctx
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
    let ctx = L.ctx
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
        let v = ramp(tt, climb1, landT)
        return flight(v < 1 ? 1 - pow(1 - v, 1.6) * (1 - 0.15 * v) : 1)
    }
    let r = stop.r * k
    // A short trail while it flies, gone the moment it lands.
    if t < landT + 0.05 {
        let pts = stride(from: 0.0, through: 0.14, by: 0.01).map { at(pos(max(climb0, t - $0))) }
        for i in 1..<pts.count {
            let a = (1 - Double(i) / Double(pts.count)) * (1 - ramp(t, landT - 0.05, landT + 0.05))
            ctx.setStrokeColor(starGold.cg(0.55 * a)); ctx.setLineWidth(r * 1.5 * (1 - Double(i) / Double(pts.count)) + 1)
            ctx.setLineCap(.round)
            ctx.move(to: pts[i - 1]); ctx.addLine(to: pts[i]); ctx.strokePath()
        }
    }
    let flare = t > landT ? exp(-(t - landT) / 0.22) : 0
    let grow = lerp(0.55, 1, easeOut(ramp(t, climb0, climb1 + 0.1)))
    logoStar(ctx, at(pos(t)), r: r * grow * (1 + 0.15 * flare), flare: flare)
}

/// Plain A with its line, Apple's badge and the price line, cut to on bar 22 and held through the ring-out.
func endCard(_ L: Layer, _ t: Double) {
    let ctx = L.ctx
    let fade = 1 - smooth(ramp(t, tOut - 0.45, tOut))
    let cx = Wd / 2, midY = Hd * 0.42
    let cap = Wd * 0.0624
    let bh = Hd * 0.045, air = bh * 0.8, under = air + bh * 1.5 + bh * 0.36
    let size = lockup(centre: .zero, cap: cap, line: true).icon
    let c = CGPoint(x: cx, y: midY - (size.height + under) / 2 + size.height / 2)
    ctx.saveGState(); ctx.setAlpha(fade); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    let box = drawPlainA(ctx, centre: c, cap: cap, line: true)
    let top = box.maxY + air
    if let b = badge {
        let bw = bh * 119.66407 / 40
        let l = lens(t - tCard - 0.12, blur: 12 * p1, inTime: 0.35, grow: 0)
        L.focus(alpha: l.alpha, blur: l.blur, centre: CGPoint(x: cx, y: top + bh / 2), rect: CGRect(x: cx - bw / 2, y: top, width: bw, height: bh)) {
            drawImage(L.ctx, b, in: CGRect(x: cx - bw / 2, y: top, width: bw, height: bh))
        }
    }
    let l2 = lens(t - tCard - 0.24, blur: 12 * p1, inTime: 0.35, grow: 0)
    let ly = top + bh * 1.5 + bh * 0.3
    L.focus(alpha: l2.alpha, blur: l2.blur, centre: CGPoint(x: cx, y: ly), rect: CGRect(x: 0, y: ly - bh, width: Wd, height: bh * 1.5)) {
        text(L.ctx, "Free to start, on iPhone, iPad and Mac", cx, ly, sf(bh * 0.3), white, 0.6, align: 0.5)
    }
    ctx.endTransparencyLayer(); ctx.restoreGState()
    if fade < 1 { ctx.setFillColor(CGColor(gray: 0, alpha: 1 - fade)); ctx.fill(CGRect(x: 0, y: 0, width: Wd, height: Hd)) }
}

// MARK: - Render

// --names prints the wide map's names, for checking them.
if argv.contains("--names") { print(mapNames.map { (name($0.0), $0.1) }); exit(0) }
// --probe prints the camera, frame by frame, for checking the moves are smooth.
if argv.contains("--probe") {
    for n in 0..<frames {
        let t = (Double(n) + 0.5) / FPS, (o, _) = camera(t), c = o.cam
        let v = c.pt(P(V)) ?? .zero
        print(String(format: "%.4f %.5f %.5f %.5f %.5f %.5f %.5f %.5f %.5f %.5f %.1f %.1f", t, c.pos.x, c.pos.y, c.pos.z, o.look.x, o.look.y, o.look.z,
                     o.dist, o.az, o.el, v.x, v.y))
    }
    exit(0)
}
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
    drawLane(canvas, f.cam, f.look)
    drawStarsAndDust(canvas, Shutter(now: f.cam, before: f.before), f.look, time: t)
    drawLines(canvas, f.cam, f.look)
    canvas.blur(f.look.blur * u)
    finisher.run(canvas, into: out8, dim: f.look.dim, frame: n)
    f.ui(layer, f.cam)
    writePNG(layer.ctx.makeImage()!, String(format: "%@/%04d.png", outDir, n))
    count += 1
}
print(String(format: "part %d: %d frames in %.1fs", part, count, Date().timeIntervalSince(started)))
