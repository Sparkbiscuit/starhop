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
let tDrop = T(13), tMix = T(17), tReq = T(18), tRoute = T(19), tButton = T(21), tOut = 24.9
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
//  2.38  bar 12     The build: the rating's star lit a point on each beat, 1, 2, 3 and the and of 3.
//  3.81  bar 12 b4  Save, on the beat of air before the drop.
//  4.29  bar 13     The drop: the sheet goes and the saved hop lights, Velvet Static to Dovetail, and the light runs
//                   on through the library's saved mixes, a hop every two beats, each leaving on a beat and landing
//                   on the next: Iron Bloom, Overpass, Signal Fire, one key round the wheel each. The camera chases it
//                   low over the arm, each name up as the light lands. "Your transitions, mapped".
//  8.10  bar 15     The camera lifts over the map as its lines trace out across the galaxy.
// 10.00  bar 16     Down to Booth, mid-set: Tidewater playing, Glasshouse up next. "Your next mix, mid-set".
// 11.43  bar 16 b4  The thumb pulls Mixed In's fader against its detent, for a beat.
// 11.90  bar 17     The vocal hook: it snaps over to Mixed In. The hop draws gold, the camera takes it; Mixed In
//                   holds lit, then Glasshouse rises into Now (12.45) and the cap springs home.
// 13.81  bar 18     Request: "Satellite", Satellite Hearts, a path of 3 hops. "Find the way to any request".
// 15.71  bar 19     The route lights hop by hop below the camera as it rises.
// 19.52  bar 21     The button: the logo, plain A, comes into focus where it stays; the badge a beat later. Nothing
//                   moves or changes size (Nick). Held through the ring-out.
let tSheet = T(11, 2), pointTimes = [T(12), T(12, 1), T(12, 2), T(12, 2.5)], tSave = T(12, 3)
let tBooth = T(16)
let tPick = T(18, 3)
let hopStart = [T(19), T(19, 2), T(20)], hopLen = beat
/// The drop's run: the saved hop, then the light on through the library's saved mixes (Tools/video/flight.py).
let chaseStart = [T(13), T(13, 2), T(14), T(14, 2)]
let RUN = ["Velvet Static", "Dovetail", "Iron Bloom", "Overpass", "Signal Fire"].map { n in scene.songs.lastIndex { $0.name == n }! }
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
    let c = cam(Int(9.0 * FPS))
    var picked: [(Int, Side)] = [], rects: [CGRect] = []
    let skip = Set([V, D, TIDE] + ROUTE + RUN)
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

/// Which side of a star its name goes, from where the star is in frame when the name comes up: toward the middle.
func sideAt(_ i: Int, _ t: Double) -> Side {
    guard let q = cam(Int(t * FPS)).project(P(i)) else { return .right }
    return q.x < 0.5 * Wd ? .right : .left
}

/// The selection ring on a star, sized to how near it is.
func ringRadius(_ c: Cam, _ i: Int) -> Double {
    guard let q = c.project(P(i)) else { return 20 * p1 }
    return clamp(0.11 * c.focal / q.z, 16 * p1, 46 * p1)
}

// MARK: - Booth, redesigned (docs/design/booth.md): type under the sky, the sky itself is the map

let br = 0.885 * Wd           // the trailing edge
let boothRect = CGRect(x: 0, y: Y(930), width: Wd, height: Y(810))
let boothCentre = CGPoint(x: Wd / 2, y: Y(1240))
// Mixed In, slow enough to read as what it is (Nick): the thumb pulls the cap for a beat against its resistance, it
// snaps over on the vocal hook as the hop draws gold in the sky, Mixed In holds lit, then Up Next rises into Now and
// the cap springs home under it.
let tDrag = T(16, 3)
let tSlide = tMix + 0.55
let tHome = tSlide + 0.3
let boothShadow = { (c: CGContext) in c.setShadow(offset: CGSize(width: 0, height: -1.5 * p1), blur: 12 * p1, color: CGColor(gray: 0, alpha: 0.6)) }

/// A song's key and BPM as Booth sets them: the code in its key colour, monospaced; the tempo in boothInk2.
@discardableResult
func facts(_ c: CGContext, _ s: Song, _ x: Double, _ y: Double, alpha a: Double, align: Double = 0, size: Double = 20) -> Double {
    let kf = sfDigits(size * kB, .semibold), bf = sfDigits(size * kB)
    let kw = width(s.key, kf), bw = width("\(s.bpm)", bf), gap = 12 * kB, total = kw + gap + bw
    let x0 = x - total * align
    text(c, s.key, x0, y, kf, keyColour(s.key), a)
    text(c, "\(s.bpm)", x0 + kw + gap, y, bf, boothInk2, a)
    return total
}

// Booth v3.1 (docs/design/booth.md): a cue sheet. A time column says what each line is: Now's running position
// over its time left, Up Next's out cue (gold, Now is within 30 s of it) over its in cue. No labels, no dots.
let tc = 0.075 * Wd           // the time column
let bc = tc + 70 * kB         // the content column
let rNow = Y(1048), rNowSub = Y(1090), rNext = Y(1196), rNextSub = Y(1242), rHow = Y(1306), rNote = Y(1356),
    rFader = Y(1520), rRow = Y(1690)

/// Now's mark in the time column: the map's ring round a dot in Now's key colour. It's what says "playing".
func nowRing(_ c: CGContext, _ s: Song, _ a: Double) {
    let p = CGPoint(x: tc + 7.5 * kB, y: rNow - 6 * kB)
    c.saveGState()
    c.setStrokeColor(boothInk.cg(a)); c.setLineWidth(1.3 * kB)
    c.strokeEllipse(in: CGRect(x: p.x - 6.5 * kB, y: p.y - 6.5 * kB, width: 13 * kB, height: 13 * kB))
    c.setFillColor(keyColour(s.key).cg(a)); c.fillEllipse(in: CGRect(x: p.x - 3 * kB, y: p.y - 3 * kB, width: 6 * kB, height: 6 * kB))
    c.restoreGState()
}

func boothPage(_ L: Layer, _ t: Double) {
    let out = t - (tReq + 0.04)
    let slide = spring(t - tSlide, response: 0.5, damping: 0.85)
    let gone = ramp(t, tSlide, tSlide + 0.25)                 // what Mixed In takes away
    let newIn = ease(ramp(t, tSlide + 0.3, tSlide + 0.6))      // Glasshouse's Now line
    let playing = 307 + (t - T(16, 0.5))

    // Now: Tidewater, then Glasshouse.
    let la = lens(t - T(16, 0.5), out: out, blur: 20 * p1, outTime: 0.26)
    L.focus(alpha: la.alpha, blur: la.blur, scale: la.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        let a = 1 - gone
        if a > 0.002 {
            nowRing(c, tide, a)
            text(c, clock(playing), tc + 20 * kB, rNow, sfDigits(17 * kB, .semibold), boothInk2, a)
            text(c, "−" + clock(382 - playing), tc, rNowSub, sfDigits(14 * kB), ink3, a)
            text(c, tide.name, bc, rNow, sf(26 * kB, .bold), boothInk, a)
            text(c, tide.artist, bc, rNowSub, sf(16 * kB), boothInk2, a)
            facts(c, tide, br, rNow, alpha: a, align: 1, size: 17)
        }
        if newIn > 0.002 {
            nowRing(c, glass, newIn)
            text(c, clock(t - tSlide), tc + 20 * kB, rNow, sfDigits(17 * kB, .semibold), boothInk2, newIn)
            text(c, "−" + clock(408 - (t - tSlide)), tc, rNowSub, sfDigits(14 * kB), ink3, newIn)
            text(c, glass.artist, bc, rNowSub, sf(16 * kB), boothInk2, newIn)
            facts(c, glass, br, rNow, alpha: newIn, align: 1, size: 17)
        }
    }

    // Up Next: at 5:22, Glasshouse; how, its rating's star, and the note as it was typed.
    let lb = lens(t - T(16, 1.5), out: out, blur: 20 * p1, outTime: 0.26)
    L.focus(alpha: lb.alpha, blur: lb.blur, scale: lb.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        let a = 1 - gone
        if a > 0.002 {
            text(c, "5:22", tc, rNext, sfDigits(26 * kB, .semibold), starGold, a)
            text(c, "in 0:00", tc, rNextSub, sfDigits(15 * kB, .medium), boothInk2, a)
            text(c, glass.artist, bc, rNextSub, sf(17 * kB), boothInk2, a)
            facts(c, glass, br, rNextSub, alpha: a, align: 1, size: 17)
            let hw = text(c, "Blend, 32 bars", bc, rHow, sf(20 * kB), boothInk, 0.92 * a)
            let sd = 19.5 * kB
            ratingStar(c, centre: CGPoint(x: bc + hw + 11 * kB + sd / 2, y: rHow - 6.2 * kB), d: sd, lit: [1, 1, 1, 1], alpha: a)
            text(c, "swap bass on the drop, let the hats run", bc, rNote, sfItalic(19 * kB), boothInk2, a)
        }
        let size = lerp(42, 26, slide) * kB, ty = lerp(rNext, rNow, slide)
        text(c, glass.name, bc, ty, sf(size, .bold), boothInk)
        let pa = ramp(t, tSlide + 0.3, tSlide + 0.6)
        if pa > 0 {
            let rise = 1 - spring(t - tSlide - 0.3, response: 0.4, damping: 0.85)
            text(c, "Pick what's next", bc, rNext + rise * Y(24), sf(28 * kB), boothInk2, pa)
        }
    }

    // Mixed In, the crossfader: Now's key at the left, Up Next's at the right. On the vocal hook the cap is drawn
    // across, the track filling gold behind it in step with the hop drawing in the sky; then Up Next rises into Now and
    // the cap glides home under the new Now's key, dimmed, with nothing to mix into. Back and Request under it.
    let lc = lens(t - T(16, 2.5), out: out, blur: 20 * p1, outTime: 0.26)
    L.focus(alpha: lc.alpha, blur: lc.blur, scale: lc.scale, centre: boothCentre, rect: boothRect) {
        let c = L.ctx
        boothShadow(c)
        let x0 = 0.18 * Wd, x1 = Wd - 0.18 * Wd, y = rFader   // inset so the bounce clears the key codes
        // A toggle, not a slider: the thumb pulls the cap halfway against its resistance, then it snaps to the far end
        // on a stiff spring that overshoots; after Mixed In it snaps home the same way. It never rests between.
        // The pull slows as it nears the commit point, as a detent resists, and breaks free on the hook.
        let pull = 0.5 * Bezier(0.35, 0, 0.45, 1)(ramp(t, tDrag, tMix))
        let snap = 0.5 * spring(t - tMix, response: 0.26, damping: 0.5)
        let home = spring(t - tHome, response: 0.26, damping: 0.5)
        // Past either end the cap presses into a soft stop, rubber-banded as a scroll view's edge is (at most 4% of the
        // track), so the bounce reads without the cap leaving the track for the key codes.
        let stop = { (o: Double) -> Double in o <= 0 ? 0 : (1 - 1 / (o * 0.55 / 0.04 + 1)) * 0.04 }
        let raw = t < tHome ? (t < tMix ? pull : 0.5 + snap) : 1 - home
        let p = raw > 1 ? 1 + stop(raw - 1) : raw < 0 ? -stop(-raw) : raw
        let rest = ease(ramp(t, tHome, tHome + 0.35))             // no Up Next: the fader rests dimmed
        c.saveGState()
        c.setLineCap(.butt)
        c.setStrokeColor(ink3.cg(0.55 - 0.3 * rest)); c.setLineWidth(1.5 * kB)
        c.move(to: CGPoint(x: x0, y: y)); c.addLine(to: CGPoint(x: x1, y: y)); c.strokePath()
        c.setStrokeColor(ink3.cg(0.45)); c.setLineWidth(1 * kB)
        for k in [0, 1, 3, 4] {
            let tx = x0 + (x1 - x0) * Double(k) / 4
            c.move(to: CGPoint(x: tx, y: y + 12 * kB)); c.addLine(to: CGPoint(x: tx, y: y + 17 * kB)); c.strokePath()
        }
        // The fill: the hop, gold, as far as the cap has gone (and gone once it's mixed in).
        let fill = (t < tHome ? 1 : 1 - ease(ramp(t, tHome, tHome + 0.25)))
        if p > 0.002 && fill > 0.002 {  // the fill stops at the track's end
            c.setStrokeColor(starGold.cg(fill)); c.setLineWidth(3 * kB); c.setLineCap(.round)
            c.move(to: CGPoint(x: x0, y: y)); c.addLine(to: CGPoint(x: x0 + (x1 - x0) * min(p, 1), y: y)); c.strokePath()
        }
        c.restoreGState()
        let kf = sfDigits(17 * kB, .semibold)
        let swap = ease(ramp(t, tSlide + 0.15, tSlide + 0.45))
        text(c, tide.key, 0.075 * Wd + 6 * kB, y + 6 * kB, kf, keyColour(tide.key), 1 - swap)
        text(c, glass.key, 0.075 * Wd + 6 * kB, y + 6 * kB, kf, keyColour(glass.key), swap)
        text(c, glass.key, Wd - 0.075 * Wd - 6 * kB, y + 6 * kB, kf, keyColour(glass.key), 1 - swap, align: 1)
        // The legend, as a mixer prints one under its fader: it logs the mix, it plays nothing. Gold once it commits.
        let lit = ramp(p, 0.75, 0.95) * (t < tHome ? 1 : 1 - ease(ramp(t, tHome, tHome + 0.3)))
        let lf = sf(15 * kB, .semibold)
        text(c, "Mixed In", Wd / 2, y + 41 * kB, lf, boothInk2, (1 - lit) * (1 - 0.5 * rest), align: 0.5)
        text(c, "Mixed In", Wd / 2, y + 41 * kB, lf, starGold, lit, align: 0.5)
        // The cap: a fader's, with its index line.
        let cx = x0 + (x1 - x0) * p, cw = 30 * kB, ch = 42 * kB
        let cap = CGPath(roundedRect: CGRect(x: cx - cw / 2, y: y - ch / 2, width: cw, height: ch), cornerWidth: 6 * kB, cornerHeight: 6 * kB, transform: nil)
        c.saveGState()
        c.addPath(cap); c.setFillColor(boothInk.cg(0.94 - 0.59 * rest)); c.fillPath()
        c.setFillColor(CGColor(gray: 0, alpha: 0.75)); c.fill(CGRect(x: cx - 1 * kB, y: y - 11 * kB, width: 2 * kB, height: 22 * kB))
        c.restoreGState()
        // Back and Request, words and the system's symbols.
        let wf = sf(19 * kB, .medium)
        drawSymbol(c, symbol("arrow.uturn.backward", 18 * kB, .medium, boothInk2), centre: CGPoint(x: tc + 10 * kB, y: rRow - 7 * kB))
        text(c, "Back", tc + 26 * kB, rRow, wf, boothInk2)
        let rp = 1 - 0.03 * sin(.pi * clamp((t - tReq) / 0.2))
        let rw = width("Request", wf), gx = br - 10 * kB
        c.saveGState()
        c.translateBy(x: gx - rw / 2, y: rRow - 7 * kB); c.scaleBy(x: rp, y: rp); c.translateBy(x: -(gx - rw / 2), y: -(rRow - 7 * kB))
        text(c, "Request", gx - 16 * kB, rRow, wf, boothInk, align: 1)
        drawSymbol(c, symbol("magnifyingglass", 18 * kB, .medium, boothInk), centre: CGPoint(x: gx, y: rRow - 7 * kB))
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
        drawSymbol(c, symbol("magnifyingglass", 24 * kB, .medium, boothInk2), centre: CGPoint(x: tc + 12 * kB, y: fy - 10 * kB))
        let n = typedAt.filter { t >= $0 }.count
        let tw = text(c, String(query.prefix(n)), bc, fy, ff, boothInk)
        let done = typedAt[typedAt.count - 1] + sixteenth
        let caret = t > tPick ? 0 : (t < done ? 1 : (fmod(t - done, 1) < 0.55 ? 1 : 0))
        if caret > 0 {
            c.setFillColor(starGold.cg()); c.fill(CGRect(x: bc + tw + 3 * p1, y: fy - 24 * kB, width: 2 * kB, height: 30 * kB))
        }
        // The song it found, as the third letter lands.
        let lr = lens(t - typedAt[2], blur: 14 * p1, inTime: 0.4)
        let ry = rNext, rowC = CGPoint(x: Wd / 2, y: ry - 8 * kB)
        let press = 1 - 0.03 * sin(.pi * clamp((t - tPick) / 0.2))
        L.focus(alpha: lr.alpha, blur: lr.blur, scale: lr.scale * press, centre: rowC, rect: CGRect(x: 0, y: ry - Y(70), width: Wd, height: Y(100))) {
            let c = L.ctx
            boothShadow(c)
            text(c, target.name, bc, ry, sf(24 * kB, .semibold), boothInk)
            facts(c, target, br, ry, alpha: 1, align: 1)
        }
        // The path line, plain words: the path glyph, "Path to Satellite Hearts, 3 hops".
        let lp = lens(t - (tPick + 0.1), blur: 14 * p1, inTime: 0.45)
        let py = rNext + Y(84)
        L.focus(alpha: lp.alpha, blur: lp.blur, scale: lp.scale, centre: CGPoint(x: Wd / 2, y: py), rect: CGRect(x: 0, y: py - Y(60), width: Wd, height: Y(90))) {
            let c = L.ctx
            boothShadow(c)
            drawSymbol(c, symbol("point.topleft.down.to.point.bottomright.curvepath", 18 * kB, .medium, boothInk2),
                       centre: CGPoint(x: tc + 12 * kB, y: py - 7 * kB))
            let f = sf(20 * kB), fb = sf(20 * kB, .semibold)
            var x = bc + text(c, "Path to ", bc, py, f, boothInk2)
            x += text(c, target.name, x, py, fb, boothInk)
            text(c, ", 3 hops", x, py, f, boothInk2)
        }
    }
}

// MARK: - The drop: through the glass

/// On the drop the camera flies on through the Jot sheet and the first caption, as through a pane between it and the
/// sky. Each grows about the sheet's middle as 1 over its distance, which closes at a constant rate from just before
/// the beat to almost nothing, so it leaves on the beat and only speeds up, reaching ten times its size; summed over
/// the shutter (focusZoom), it streaks outward as it passes the lens. The caption, above the middle, is thrown off
/// the top. Gone in under a third of a second.
let tThrough = tDrop - 0.03, throughLen = 0.3
/// The pane's middle: the frame's centre line, at the sheet's centre once it has risen into place.
let paneMiddle = CGPoint(x: Wd / 2, y: 0.3 * Hd + sheetSize.height / 2)
func through(_ t: Double) -> Through? {
    let shutter = 0.5 / FPS, k = 12
    guard t + shutter / 2 > tThrough else { return nil }
    func scale(_ s: Double) -> Double { 1 / (1 - 0.9 * clamp((s - tThrough) / throughLen)) }
    let scales = (0..<k).map { i in scale(t + shutter * (Double(i) / Double(k - 1) - 0.5)) }
    let u = clamp((t - tThrough) / throughLen)
    return Through(scales: scales, alpha: 1 - smooth(ramp(u, 0.45, 1)), blur: 8 * p1 * u, centre: paneMiddle)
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
    let card = ease(ramp(t, tButton - 0.2, tButton + 0.4))
    let dim = 0.42 * booth + 0.5 * card
    if dim > 0.002 { ctx.setFillColor(CGColor(gray: 0, alpha: dim)); ctx.fill(CGRect(x: 0, y: 0, width: Wd, height: Hd)) }

    // Names on the stars: the run's as the light lands on each, a few of the library as the map lights, the route's.
    for (k, i) in RUN.enumerated() {
        let on = k == 0 ? tDrop + 0.05 : chaseStart[k - 1] + beat * 0.9
        let off = k < chaseStart.count ? chaseStart[k] + 0.5 : T(15, 0.5)
        layer.nameplate(c, i, alpha: ease(ramp(t, on, on + 0.25)) * (1 - ease(ramp(t, off, off + 0.35))), side: sideAt(i, on), key: true)
    }
    let mapOut = 1 - ease(ramp(t, 9.5, 9.9))
    for (k, (i, side)) in mapNames.enumerated() {
        let a0 = 8.4 + 0.3 * Double(k)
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
        layer.nameplate(c, NF, alpha: ease(ramp(t, land(0), land(0) + 0.35)) * (1 - ease(ramp(t, land(1), land(1) + 0.4))), side: sideAt(NF, land(0)), key: true)
        layer.nameplate(c, FW, alpha: ease(ramp(t, land(1), land(1) + 0.35)) * (1 - ease(ramp(t, land(2), land(2) + 0.4))), side: sideAt(FW, land(1)), key: true)
        layer.nameplate(c, SH, alpha: ease(ramp(t, land(2), land(2) + 0.35)) * gone, side: sideAt(SH, land(2)), key: true)
        layer.ring(c, SH, radius: ringRadius(c, SH), drawn: ease(ramp(t, land(2), land(2) + 0.45)), alpha: gone)
    }

    // The app's pieces.
    let sheetIn = spring(t - tSheet, response: 0.55, damping: 0.88)
    let sheetShown = ease(ramp(t, tSheet, tSheet + 0.25))
    if t > tSheet && t < tThrough + throughLen {
        // It rises into place; on the drop the camera flies on through it.
        let sl = lens(t - tSheet, blur: 18 * p1, inTime: 0.45, grow: 0)
        let top = 0.3 * Hd + Y(170) * (1 - sheetIn)
        let r = CGRect(x: (Wd - sheetSize.width) / 2, y: top, width: sheetSize.width, height: sheetSize.height).insetBy(dx: -Y(90), dy: -Y(110))
        if let z = through(t) {
            layer.focusZoom(alpha: sheetShown * z.alpha, blur: sl.blur + z.blur, scales: z.scales, centre: z.centre, rect: r) {
                layer.jotSheet(t, top: top, alpha: 1, points: pointTimes, saved: tSave)
            }
        } else {
            layer.focus(alpha: sheetShown, blur: sl.blur, centre: CGPoint(x: Wd / 2, y: top + sheetSize.height / 2), rect: r) {
                layer.jotSheet(t, top: top, alpha: 1, points: pointTimes, saved: tSave)
            }
        }
    }
    if t > tBooth && t < T(19, 2) { boothPage(layer, t) }
    if t > tReq && t < T(19, 2) { requestPage(layer, t) }
    // The words.
    layer.caption("Never lose a mix that worked", t, 0.08, .infinity, through: through(t))
    layer.caption("Your transitions, mapped", t, T(13, 2), T(15, 3.5))
    layer.caption("Your next mix, mid-set", t, T(16, 0.25), T(17, 3.5))
    layer.caption("Find the way to any request", t, T(18, 0.25), T(20, 3.25))
    if t >= tButton - 0.05 { endCard(layer, t) }
}

// MARK: - The sign-off and the end card

let badge: CGImage? = loadImage("build/video/badge-black.png")

/// The logo: the wordmark Nick picked on 2026-12-01 (docs/design/wordmark.md, round 5b): the r's arm thinning into
/// the h and turning gold, the comet leaving the h's far side in stardust, its star over the o. It's drawn by
/// Tools/promo/identity/comet.swift, as the sheets draw it. LOGO=A draws plain A, for comparison.
let logoPlain = ProcessInfo.processInfo.environment["LOGO"] == "A"
/// The comet's shot. Nick, 2026-12-01: "the star shooting off the R and settling into its final position with a speed
/// ramp down akin to a sort of time stop effect ... to have a bit of dynamic energy whilst still freezing mid-air". The
/// gold comes up the r's arm in 0.15 s as the logo sharpens; then the star leaves from behind the h, fast, streaked,
/// and brakes on an exponential (shotK) to rest over shotLen, sharp and still for the rest of the card.
let tShot = tButton + 0.28, shotLen = 1.1, shotK = 6.5
func shot(_ t: Double) -> (progress: Double, blur: Double, charge: Double) {
    let charge = smooth(ramp(t, tShot - 0.15, tShot))
    guard t > tShot else { return (0, 0, charge) }
    let x = clamp((t - tShot) / shotLen)
    let p = (1 - exp(-shotK * x)) / (1 - exp(-shotK))
    let blur = x >= 1 ? 0 : clamp(exp(-shotK * x) / (1 - exp(-shotK)) - 0.03)
    return (p, blur, charge)
}
func drawLogo(_ ctx: CGContext, centre c: CGPoint, cap: Double, t: Double = .infinity) {
    guard !logoPlain else { _ = drawPlainA(ctx, centre: c, cap: cap, line: true); return }
    let g = lockup(centre: c, cap: cap, line: true)
    drawImage(ctx, logoIcon, in: g.icon)
    ctx.saveGState()
    ctx.translateBy(x: g.name.x, y: g.name.y); ctx.scaleBy(x: g.k, y: -g.k)
    // The grain is sized in points on the sheets; here a point is a pixel at the 1080 frame's scale.
    let m = shot(t)
    drawCometMark(ctx, logoMark, k: g.k * 1080 / Wd, ink: cometNight, progress: m.progress, blur: m.blur, charge: m.charge)
    ctx.restoreGState()
    fillUnits(ctx, logoLine.path, at: g.lineAt, k: g.lineK, white, 0.78)
}

/// The end card, from the G minor button to the end: plain A with its line comes into focus on the button, Apple's
/// badge a beat later, then the price line, each where it stays. Nothing moves or changes size (Nick, 2026-12-01: no
/// A5 in motion, and the logo mustn't get smaller and shift up). Held through the ring-out, black by the end.
func endCard(_ L: Layer, _ t: Double) {
    let ctx = L.ctx
    let fade = 1 - smooth(ramp(t, tOut - 0.45, tOut))
    let cx = Wd / 2, midY = Hd * 0.42
    let cap = Wd * 0.07
    let bh = Hd * 0.045, air = bh * 0.8, under = air + bh * 1.5 + bh * 0.36
    let ih = lockup(centre: .zero, cap: cap, line: true).icon.height
    let c = CGPoint(x: cx, y: midY - (ih + under) / 2 + ih / 2)
    let at = lockup(centre: c, cap: cap, line: true)
    ctx.saveGState(); ctx.setAlpha(fade); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    let l0 = lens(t - tButton + 0.02, blur: 20 * p1, inTime: 0.4, grow: 0)
    let logoRect = CGRect(x: at.icon.minX - Y(40), y: at.icon.minY - Y(40), width: Wd - 2 * (at.icon.minX - Y(40)), height: at.icon.height + Y(80))
    L.focus(alpha: l0.alpha, blur: l0.blur, centre: c, rect: logoRect) { drawLogo(L.ctx, centre: c, cap: cap, t: t) }
    let top = at.icon.maxY + air
    if let b = badge {
        let bw = bh * 119.66407 / 40
        let l = lens(t - tButton - beat, blur: 12 * p1, inTime: 0.35, grow: 0)
        L.focus(alpha: l.alpha, blur: l.blur, centre: CGPoint(x: cx, y: top + bh / 2), rect: CGRect(x: cx - bw / 2, y: top, width: bw, height: bh)) {
            drawImage(L.ctx, b, in: CGRect(x: cx - bw / 2, y: top, width: bw, height: bh))
        }
    }
    let l2 = lens(t - tButton - beat - 0.18, blur: 12 * p1, inTime: 0.35, grow: 0)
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
