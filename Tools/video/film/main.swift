// Starhop's social cut, 9:16, 24.9 s, on music v3: the master's sync take from bar 10's fourth beat into the approved
// 25-second edit (Tools/video/music.py), so there's room to establish before the drop at 4.29 s.
//
// The sky is rendered: Tools/video/flight.py lays out the galaxy and the one forward flight through it, and
// Tools/video/blender/sky.py renders it in Blender, frame by frame. This draws the app's own pieces over those frames
// (the Jot sheet, Booth, Request, the names on the stars, the captions, the logo), with the flight's own camera so
// every name sits on its star.
//
//   build/video/film --sky build/video/sky --out build/video/social/frames [--from 0] [--to 747] [--every 1 --part 0]
//                    [--frames a,b] [--scale 1] --scene build/video/flight-scene.json --flight build/video/flight.json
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
/// What Request finds from Glasshouse to Satellite Hearts over the demo library's saved mixes: Night Ferry, Ferris
/// Wheel (Tools/storeshots/demo/make_demo.py).
let ROUTE = C.path
let GH = ROUTE[0], NF = ROUTE[1], FW = ROUTE[2], SH = ROUTE[3]
let tide = song("Tidewater"), glass = song("Glasshouse"), target = song("Satellite Hearts")
func Y(_ v: Double) -> Double { v * p1 }
func clock(_ s: Double) -> String { String(format: "%d:%02d", Int(max(0, s)) / 60, Int(max(0, s)) % 60) }
/// The film's ease for anything that starts and settles: quick to leave, long to land.
let ease = Bezier(0.3, 0, 0.2, 1)

// MARK: - The beat map
//
//  0.00  bar 10 b4  The kick. Low over a spiral arm, flying in toward two stars. "Never lose a mix that worked".
//  1.43  bar 11 b3  Jot a Transition rises: the app's own sheet. The lens pulls to it; the sky goes to soft discs.
//  2.38  bar 12     The build: a flame set on each beat, 1, 2, 3 and the and of 3.
//  3.81  bar 12 b4  Save, on the beat of air before the drop.
//  4.29  bar 13     The drop: the sheet goes, the gold hop draws Velvet Static to Dovetail and the camera takes it,
//                   then climbs as the map's lines trace out across the galaxy. "Your transitions, mapped".
// 10.00  bar 16     Down to Booth, mid-set: Tidewater playing, Glasshouse up next. "Your next mix, mid-set".
// 11.90  bar 17     The vocal hook: Mixed In. The hop draws gold, the camera takes it, Glasshouse rises into Now.
// 13.81  bar 18     Request: "Satellite", Satellite Hearts, a path of 3 hops. "Find the way to any request".
// 15.71  bar 19     The route lights hop by hop, the camera chasing the light down it.
// 19.52  bar 21     The button: up and away over the route, the sky goes soft; A5's sign-off.
// 21.43  bar 22     The end card, held through the ring-out.
let tSheet = T(11, 2), flameTimes = [T(12), T(12, 1), T(12, 2), T(12, 2.5)], tSave = T(12, 3)
let tBooth = T(16)
let tPick = T(18, 3)
let hopStart = [T(19), T(19, 2), T(20)], hopLen = 0.74
func land(_ k: Int) -> Double { hopStart[k] + hopLen * 0.9 }

// MARK: - The flight's camera

struct FlightCam: Decodable { let t: Double; let pos, f, up: [Double]; let fov, focus, soft: Double }
struct Flight: Decodable { let cams: [FlightCam] }
let flight: Flight = {
    let path = arg("--flight") ?? "build/video/flight.json"
    guard let d = try? Data(contentsOf: URL(fileURLWithPath: path)), let f = try? JSONDecoder().decode(Flight.self, from: d)
    else { fatalError("no flight at \(path): run Tools/video/flight.py") }
    return f
}()
func cam(_ n: Int) -> Cam {
    let c = flight.cams[max(0, min(flight.cams.count - 1, n))]
    return Cam(pos: v3(c.pos), forward: v3(c.f), up: v3(c.up), fov: c.fov)
}
/// How soft the lens is at frame n (0 sharp, 1 pulled all the way to the glass), as Blender rendered it.
func softness(_ n: Int) -> Double { flight.cams[max(0, min(flight.cams.count - 1, n))].soft }

/// A few names to show the map is a library, as its lines light: stars in the lower half of the climb's view,
/// nearest first, spaced, none of them the story's, no name twice.
let mapNames: [(Int, Side)] = {
    let c = cam(Int(7.6 * FPS))
    var picked: [(Int, Side)] = [], rects: [CGRect] = []
    let skip = Set([V, D, TIDE] + ROUTE)
    var used = Set(skip.map(name))
    var cands: [(Double, Int, CGPoint)] = []
    for i in 0..<scene.songs.count where !skip.contains(i) {
        guard let q = c.project(P(i)) else { continue }
        if q.x > 0.12 * Wd && q.x < 0.84 * Wd && q.y > 0.5 * Hd && q.y < 0.82 * Hd { cands.append((q.z, i, CGPoint(x: q.x, y: q.y))) }
    }
    cands.sort { $0.0 < $1.0 }
    for (_, i, p) in cands where picked.count < 3 && !used.contains(name(i)) {
        let w = width(name(i), sf(26 * p1, .medium))
        let side: Side = p.x > 0.55 * Wd ? .left : .right
        let r = side == .right ? CGRect(x: p.x + 24 * p1, y: p.y - 22 * p1, width: w, height: 32 * p1)
                               : CGRect(x: p.x - 24 * p1 - w, y: p.y - 22 * p1, width: w, height: 32 * p1)
        if r.minX < 0.05 * Wd || r.maxX > 0.92 * Wd { continue }
        if rects.contains(where: { $0.insetBy(dx: -60 * p1, dy: -60 * p1).intersects(r) }) { continue }
        picked.append((i, side)); rects.append(r); used.insert(name(i))
    }
    return picked
}()

/// The selection ring on a star, sized to how near it is.
func ringRadius(_ c: Cam, _ i: Int) -> Double {
    guard let q = c.project(P(i)) else { return 20 * p1 }
    return clamp(0.11 * c.focal / q.z, 16 * p1, 46 * p1)
}

// MARK: - Booth, redesigned (docs/design/booth.md): type under the sky, the sky itself is the map

let bx = 0.125 * Wd           // every title's left edge
let bs = bx - 40 * p1         // the star column
let br = 0.885 * Wd           // the trailing edge
let boothRect = CGRect(x: 0, y: Y(930), width: Wd, height: Y(760))
let boothCentre = CGPoint(x: Wd / 2, y: Y(1240))
let tSlide = tMix + 0.3       // Mixed In: the hop draws in the sky (0.3 s), then Up Next rises into Now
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

// Rows, top to bottom.
let rNowLabel = Y(1010), rNow = Y(1068), rNextLabel = Y(1170), rNext = Y(1240), rCues = Y(1318), rHow = Y(1376),
    rNote = Y(1426), rRow = Y(1600)

func boothPage(_ L: Layer, _ t: Double) {
    let out = t - (tReq + 0.04)
    let slide = spring(t - tSlide, response: 0.4, damping: 0.85)
    let gone = ramp(t, tSlide, tSlide + 0.15)                 // what Mixed In takes away
    let newIn = ease(ramp(t, tSlide + 0.22, tSlide + 0.5))     // Glasshouse's Now line
    let playing = 306 + (t - T(16, 0.5))

    // Now: Tidewater, then Glasshouse. The ring marks it, as it does on the map.
    let la = lens(t - T(16, 0.5), out: out, blur: 20 * p1, outTime: 0.26)
    L.focus(alpha: la.alpha, blur: la.blur, scale: la.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        text(c, "Now", bx, rNowLabel, sf(15 * kB, .semibold), ink3)
        let a = 1 - gone
        if a > 0.002 {
            text(c, "≈ \(clock(playing)) / \(clock(382))", br, rNowLabel, sfDigits(18 * kB), boothInk2, a, align: 1)
            boothStar(c, CGPoint(x: bs, y: rNow - 0.35 * 34 * kB), keyColour(tide.key), pt: 10, ring: 1, alpha: a)
            text(c, tide.name, bx, rNow, sf(34 * kB, .bold), boothInk, a)
            facts(c, tide, br, rNow, alpha: a, align: 1)
        }
        if newIn > 0.002 {
            text(c, "≈ \(clock(t - tSlide)) / \(clock(401))", br, rNowLabel, sfDigits(18 * kB), boothInk2, newIn, align: 1)
            facts(c, glass, br, rNow, alpha: newIn, align: 1)
        }
    }

    // Up Next: Glasshouse, where to leave and where to come in, how, the flames, the note in plain words.
    let lb = lens(t - T(16, 1.5), out: out, blur: 20 * p1, outTime: 0.26)
    L.focus(alpha: lb.alpha, blur: lb.blur, scale: lb.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        let a = 1 - gone
        if a > 0.002 {
            text(c, "Up Next", bx, rNextLabel, sf(15 * kB, .semibold), ink3, a)
            facts(c, glass, br, rNextLabel, alpha: a, align: 1)
            // The out cue is gold: Now is within 30 seconds of it, the hop is coming.
            let f = sfDigits(28 * kB, .semibold)
            var x = bx + text(c, "Out 5:22", bx, rCues, f, starGold, a)
            x += text(c, "  →  ", x, rCues, f, boothInk2, a)
            text(c, "In 0:00", x, rCues, f, boothInk, a)
            let hw = text(c, "Blend, 32 bars", bx, rHow, sf(20 * kB), boothInk2, a)
            for k in 0..<4 {
                drawSymbol(c, symbol("flame.fill", 17 * kB, .regular, starGold),
                           centre: CGPoint(x: bx + hw + 22 * kB + Double(k) * 19 * kB, y: rHow - 7 * kB), alpha: a)
            }
            text(c, "Bass swap on the drop, then let the hats run.", bx, rNote, sf(20 * kB), boothInk2, a)
        }
        let size = lerp(42, 34, slide) * kB, ty = lerp(rNext, rNow, slide)
        boothStar(c, CGPoint(x: bs, y: ty - 0.35 * size), keyColour(glass.key), pt: lerp(9, 10, slide),
                  ring: easeOut(ramp(t, tSlide + 0.1, tSlide + 0.45)))
        text(c, glass.name, bx, ty, sf(size, .bold), boothInk)
        let pa = ramp(t, tSlide + 0.12, tSlide + 0.35)
        if pa > 0 {
            let rise = 1 - spring(t - tSlide - 0.12, response: 0.35, damping: 0.85)
            text(c, "Pick what's next", bx, rNext + rise * Y(24), sf(28 * kB), boothInk2, pa)
        }
    }

    // The bottom row: Back, Mixed In, Request. Words and the system's symbols; Mixed In is the one gold word, and its
    // hop is the gold line in the sky above, so nothing has to be drawn round it.
    let lc = lens(t - T(16, 2.5), out: out, blur: 20 * p1, outTime: 0.26)
    L.focus(alpha: lc.alpha, blur: lc.blur, scale: lc.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        let wf = sf(20 * kB, .medium)
        drawSymbol(c, symbol("arrow.uturn.backward", 19 * kB, .medium, boothInk2), centre: CGPoint(x: bs, y: rRow - 7 * kB))
        text(c, "Back", bs + 16 * kB, rRow, wf, boothInk2)
        let rp = 1 - 0.03 * sin(.pi * clamp((t - tReq) / 0.2))
        let rw = width("Request", wf), gx = br - 10 * kB
        c.saveGState()
        c.translateBy(x: gx - rw / 2, y: rRow - 7 * kB); c.scaleBy(x: rp, y: rp); c.translateBy(x: -(gx - rw / 2), y: -(rRow - 7 * kB))
        text(c, "Request", gx - 16 * kB, rRow, wf, boothInk, align: 1)
        drawSymbol(c, symbol("magnifyingglass", 19 * kB, .medium, boothInk), centre: CGPoint(x: gx, y: rRow - 7 * kB))
        c.restoreGState()
        // Pressed on the vocal hook; with no Up Next after it, it rests at 40%.
        let off = ease(ramp(t, tSlide + 0.1, tSlide + 0.35))
        let mp = 1 - 0.035 * sin(.pi * clamp((t - tMix) / 0.2))
        let cx = Wd / 2
        c.saveGState()
        c.translateBy(x: cx, y: rRow - 9 * kB); c.scaleBy(x: mp, y: mp); c.translateBy(x: -cx, y: -(rRow - 9 * kB))
        text(c, "Mixed In", cx, rRow + 1 * kB, sf(23 * kB, .semibold), starGold, 1 - 0.6 * off, align: 0.5)
        c.restoreGState()
    }
}

/// Request: "Satellite" typed on the sixteenths, Satellite Hearts found as it's typed, picked, and the path line:
/// "Path to Satellite Hearts, 3 hops".
let query = "Satellite"
let typedAt = (0..<query.count).map { T(18, 0.75) + Double($0) * sixteenth }
func requestPage(_ L: Layer, _ t: Double) {
    let lf = lens(t - (tReq + 0.25), out: t - T(19, 1), blur: 20 * p1)
    L.focus(alpha: lf.alpha, blur: lf.blur, scale: lf.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        // The field.
        let fy = rNow, ff = sf(28 * kB, .semibold)
        drawSymbol(c, symbol("magnifyingglass", 24 * kB, .medium, boothInk2), centre: CGPoint(x: bs, y: fy - 10 * kB))
        let n = typedAt.filter { t >= $0 }.count
        let tw = text(c, String(query.prefix(n)), bx, fy, ff, boothInk)
        let done = typedAt[typedAt.count - 1] + sixteenth
        let caret = t > tPick ? 0 : (t < done ? 1 : (fmod(t - done, 1) < 0.55 ? 1 : 0))
        if caret > 0 {
            c.setFillColor(starGold.cg()); c.fill(CGRect(x: bx + tw + 3 * p1, y: fy - 24 * kB, width: 2 * kB, height: 30 * kB))
        }
        // The song it found, as the third letter lands.
        let lr = lens(t - typedAt[2], blur: 14 * p1, inTime: 0.4)
        let ry = rNextLabel + Y(36), rowC = CGPoint(x: Wd / 2, y: ry - 8 * kB)
        let press = 1 - 0.03 * sin(.pi * clamp((t - tPick) / 0.2))
        L.focus(alpha: lr.alpha, blur: lr.blur, scale: lr.scale * press, centre: rowC, rect: CGRect(x: 0, y: ry - Y(70), width: Wd, height: Y(100))) {
            let c = L.ctx
            boothShadow(c)
            boothStar(c, CGPoint(x: bs, y: ry - 0.35 * 22 * kB), keyColour(target.key), pt: 9, ring: easeOut(ramp(t, tPick, tPick + 0.35)))
            text(c, target.name, bx, ry, sf(22 * kB, .semibold), boothInk)
            facts(c, target, br, ry, alpha: 1, align: 1)
        }
        // The path line, plain words: the path glyph, "Path to Satellite Hearts, 3 hops".
        let lp = lens(t - (tPick + 0.1), blur: 14 * p1, inTime: 0.45)
        let py = rNext + Y(40)
        L.focus(alpha: lp.alpha, blur: lp.blur, scale: lp.scale, centre: CGPoint(x: Wd / 2, y: py), rect: CGRect(x: 0, y: py - Y(60), width: Wd, height: Y(90))) {
            let c = L.ctx
            boothShadow(c)
            drawSymbol(c, symbol("point.topleft.down.to.point.bottomright.curvepath", 18 * kB, .medium, boothInk2),
                       centre: CGPoint(x: bs, y: py - 7 * kB))
            let f = sf(20 * kB), fb = sf(20 * kB, .semibold)
            var x = bx + text(c, "Path to ", bx, py, f, boothInk2)
            x += text(c, target.name, x, py, fb, boothInk)
            text(c, ", 3 hops", x, py, f, boothInk2)
        }
    }
}

// MARK: - The cut, frame by frame

let skyDir = arg("--sky") ?? "build/video/sky"
var lastSky: CGImage? = nil

func compose(_ layer: Layer, _ n: Int) {
    let t = Double(n) / FPS
    let c = cam(n)
    let ctx = layer.ctx
    // The rendered sky, full frame (a preview's half-size frames are scaled up).
    if let img = loadImage(String(format: "%@/%04d.png", skyDir, n)) ?? lastSky {
        lastSky = img
        drawImage(ctx, img, in: CGRect(x: 0, y: 0, width: Wd, height: Hd))
    } else {
        ctx.setFillColor(CGColor(gray: 0, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: Wd, height: Hd))
    }
    // Under Booth and Request the night goes darker, as Booth's own does (booth.md); the map comes back when the
    // request finds its path. Under the end card, enough for the words.
    let booth = ease(ramp(t, tBooth, tBooth + 0.8)) * (1 - ease(ramp(t, tPick + 0.2, T(19, 1.5))))
    let card = ease(ramp(t, tCard - 0.2, tCard + 0.4))
    let dim = 0.42 * booth + 0.5 * card
    if dim > 0.002 { ctx.setFillColor(CGColor(gray: 0, alpha: dim)); ctx.fill(CGRect(x: 0, y: 0, width: Wd, height: Hd)) }

    if t >= tCard { endCard(layer, t); return }

    // Names on the stars: the saved pair at the drop, a few of the library as the map lights, the route as it's run.
    let pairName = ease(ramp(t, tDrop + 0.1, tDrop + 0.4))
    layer.nameplate(c, V, alpha: pairName * (1 - ease(ramp(t, tDrop + 0.45, tDrop + 0.7))), side: .left, key: true)
    layer.nameplate(c, D, alpha: pairName * (1 - ease(ramp(t, tDrop + 1.2, tDrop + 1.5))), side: .left, key: true)
    let mapOut = 1 - ease(ramp(t, 9.2, 9.7))
    for (k, (i, side)) in mapNames.enumerated() {
        let a0 = 6.6 + 0.35 * Double(k)
        layer.nameplate(c, i, alpha: ease(ramp(t, a0, a0 + 0.5)) * mapOut, size: 26, side: side, ink: 0.82)
    }
    // Now's ring in the sky while Booth is up: Tidewater, then Glasshouse once it's mixed in.
    let bOut = 1 - ease(ramp(t, tReq, tReq + 0.3))
    if t > tBooth && t < tReq + 0.4 {
        let tideRing = ease(ramp(t, T(16, 0.5), T(16, 1.2))) * (1 - ease(ramp(t, tSlide, tSlide + 0.25)))
        layer.ring(c, TIDE, radius: ringRadius(c, TIDE), drawn: ease(ramp(t, T(16, 0.5), T(16, 1.3))), alpha: tideRing * bOut)
        layer.ring(c, GH, radius: ringRadius(c, GH), drawn: ease(ramp(t, tSlide + 0.1, tSlide + 0.6)), alpha: bOut)
    }
    if t > tRoute - 0.2 {
        let gone = 1 - ease(ramp(t, tButton - 0.15, tButton + 0.2))
        layer.nameplate(c, NF, alpha: ease(ramp(t, land(0), land(0) + 0.35)) * (1 - ease(ramp(t, land(1), land(1) + 0.4))), side: .right, key: true)
        layer.nameplate(c, FW, alpha: ease(ramp(t, land(1), land(1) + 0.35)) * (1 - ease(ramp(t, land(2), land(2) + 0.4))), side: .left, key: true)
        layer.nameplate(c, SH, alpha: ease(ramp(t, land(2), land(2) + 0.35)) * gone, side: .right, key: true)
        layer.ring(c, SH, radius: ringRadius(c, SH), drawn: ease(ramp(t, land(2), land(2) + 0.45)), alpha: gone)
    }

    // The app's pieces.
    let sheetIn = spring(t - tSheet, response: 0.55, damping: 0.88)
    let sheetOut = spring(t - tDrop + 0.02, response: 0.45)
    let sheetShown = ease(ramp(t, tSheet, tSheet + 0.25)) * (1 - Bezier(0.4, 0, 1, 1)(ramp(t, tDrop - 0.02, tDrop + 0.28)))
    if t > tSheet && sheetShown > 0.002 {
        // It rises into place; on the drop the camera flies on through it, so it grows past the lens as it goes.
        let sl = lens(t - tSheet, blur: 18 * p1, inTime: 0.45, grow: 0)
        let top = 0.3 * Hd + Y(170) * (1 - sheetIn)
        let grow = 1 + 0.35 * sheetOut
        let r = CGRect(x: (Wd - sheetSize.width) / 2, y: top, width: sheetSize.width, height: sheetSize.height).insetBy(dx: -Y(90), dy: -Y(110))
        layer.focus(alpha: sheetShown, blur: sl.blur + 30 * p1 * sheetOut, scale: grow, centre: CGPoint(x: Wd / 2, y: top + sheetSize.height / 2), rect: r) {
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

let outDir = arg("--out") ?? "build/video/social/frames"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
let from = Int(arg("--from") ?? "0") ?? 0, to = Int(arg("--to") ?? "\(frames)") ?? frames
let every = Int(arg("--every") ?? "1") ?? 1, part = Int(arg("--part") ?? "0") ?? 0
let only: [Int]? = arg("--frames").map { $0.split(separator: ",").compactMap { Int($0) } }

let out8 = UnsafeMutablePointer<UInt8>.allocate(capacity: W * H * 4)
let layer = Layer(out8)
let started = Date()
var count = 0
for n in (only ?? Array(from..<to)) where n % every == part {
    layer.ctx.clear(CGRect(x: 0, y: 0, width: Wd, height: Hd))
    compose(layer, n)
    writePNG(layer.ctx.makeImage()!, String(format: "%@/%04d.png", outDir, n))
    count += 1
}
print(String(format: "part %d: %d frames in %.1fs", part, count, Date().timeIntervalSince(started)))
