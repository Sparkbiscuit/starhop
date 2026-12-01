// Booth v3 mocks (docs/design/booth.md, 2026-11-30). Run: swift docs/design/booth-v3/mocks.swift <outdir>
// Draws Booth with the Star Map as its top band, with SwiftUI at iPhone size. A mock, not app code: the engineer
// builds from booth.md, and the band is the app's own StarMapRenderer, framed on Now and Up Next.
import SwiftUI
import AppKit

// MARK: colour (as booth-redesign/mocks.swift)
func oklch(_ L: Double, _ C: Double, _ hDeg: Double) -> Color {
    let h = hDeg * .pi / 180, a = C * cos(h), b = C * sin(h)
    let l_ = L + 0.3963377774 * a + 0.2158037573 * b
    let m_ = L - 0.1055613458 * a - 0.0638541728 * b
    let s_ = L - 0.0894841775 * a - 1.2914855480 * b
    let l = l_*l_*l_, m = m_*m_*m_, s = s_*s_*s_
    func g(_ x: Double) -> Double { let x = max(0, min(1, x)); return x <= 0.0031308 ? 12.92*x : 1.055*pow(x, 1/2.4) - 0.055 }
    return Color(.sRGB, red: g(4.0767416621*l - 3.3077115913*m + 0.2309699292*s),
                 green: g(-1.2684380046*l + 2.6097574011*m - 0.3413193965*s),
                 blue: g(-0.0041960863*l - 0.7034186147*m + 1.7076147010*s))
}
func hue(_ code: String) -> Double { let n = Double(code.dropLast())!; let h = (175 - (n - 1) * 30).truncatingRemainder(dividingBy: 360); return h < 0 ? h + 360 : h }
func key(_ code: String) -> Color { code.hasSuffix("A") ? oklch(0.74, 0.15, hue(code)) : oklch(0.85, 0.115, hue(code)) }
func keyGlow(_ code: String) -> Color { code.hasSuffix("A") ? oklch(0.86, 0.11, hue(code)) : oklch(0.93, 0.08, hue(code)) }
let ink1 = Color.white, ink2 = Color(red: 0xC9/255, green: 0xCE/255, blue: 0xD8/255), ink3 = Color(red: 0x6F/255, green: 0x75/255, blue: 0x81/255)
let gold = Color(red: 0xF7/255, green: 0xB8/255, blue: 0x3D/255)
let bandGood = Color(red: 0x61/255, green: 0xDA/255, blue: 0x92/255), bandTrick = Color(red: 1, green: 0x90/255, blue: 0x44/255)

// MARK: data (the demo library: Tools/storeshots/demo/make_demo.py)
struct Opt { var title: String; var key: String; var bpm: Int; var flames: Int; var band: (String, Color)? = nil; var reason: String = "" }
let inSet = [Opt(title: "Night Ferry", key: "9B", bpm: 124, flames: 3)]
let proven = [Opt(title: "Low Orbit", key: "10A", bpm: 125, flames: 2), Opt(title: "Golden Mile", key: "7B", bpm: 120, flames: 1)]
let could = [Opt(title: "Maré Alta", key: "9A", bpm: 122, flames: 0, band: ("Should work", bandGood), reason: "124 to 122 BPM, 8A to 9A"),
             Opt(title: "Sundial", key: "8B", bpm: 116, flames: 0, band: ("Needs a trick", bandTrick), reason: "ride the pitch, 124 to 116 BPM")]

/// A star in the band, in map units (the band's own points before the pan).
struct MapStar { var name: String; var key: String; var p: CGPoint; var r: CGFloat = 3.2 }
let field: [MapStar] = {
    // The neighbourhood: a few dozen of the library's other stars, small, as the map draws an unlinked star.
    var rng = SystemRandomNumberGenerator(), out: [MapStar] = []
    var seed: UInt64 = 20261130
    func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 11) / Double(1 << 53) }
    let keys = ["1A", "2A", "3A", "4B", "5A", "6A", "7B", "8B", "9A", "10B", "11A", "12B", "2B", "6B", "10A", "11B"]
    _ = rng.next()
    for i in 0..<46 { out.append(MapStar(name: "", key: keys[i % keys.count], p: CGPoint(x: -120 + next() * 760, y: 30 + next() * 240), r: 1.4 + next() * 1.3)) }
    return out
}()
let night: [MapStar] = [MapStar(name: "Paper Lanterns", key: "8B", p: CGPoint(x: -40, y: 236), r: 3.6),
                        MapStar(name: "Copper Sun", key: "7A", p: CGPoint(x: 52, y: 196), r: 3.8)]
let tide = MapStar(name: "Tidewater", key: "8A", p: CGPoint(x: 150, y: 158), r: 5.2)
let glass = MapStar(name: "Glasshouse", key: "9A", p: CGPoint(x: 290, y: 104), r: 4.6)
let neighbours: [(MapStar, Bool)] = [ // Now's options, as the map draws them: solid if proven, dashed if a guess
    (MapStar(name: "Night Ferry", key: "9B", p: CGPoint(x: 262, y: 226), r: 3.8), false),
    (MapStar(name: "Low Orbit", key: "10A", p: CGPoint(x: 360, y: 168), r: 3.6), false),
    (MapStar(name: "Golden Mile", key: "7B", p: CGPoint(x: 96, y: 92), r: 3.4), false),
    (MapStar(name: "Maré Alta", key: "9A", p: CGPoint(x: 206, y: 54), r: 3.0), true),
    (MapStar(name: "Sundial", key: "8B", p: CGPoint(x: 20, y: 118), r: 3.0), true),
]
// Up Next's own onward lines: where the night can go after it (faint, so the band hints at the next pick).
let beyond: [MapStar] = [MapStar(name: "", key: "10A", p: CGPoint(x: 420, y: 70), r: 3.0), MapStar(name: "", key: "9B", p: CGPoint(x: 400, y: 140), r: 3.0),
                         MapStar(name: "", key: "8A", p: CGPoint(x: 352, y: 34), r: 2.8)]

// MARK: the band: the Star Map, framed on Now and Up Next
struct Curve { var a: CGPoint, c: CGPoint, b: CGPoint
    func at(_ t: CGFloat) -> CGPoint { let u = 1 - t; return CGPoint(x: u*u*a.x + 2*u*t*c.x + t*t*b.x, y: u*u*a.y + 2*u*t*c.y + t*t*b.y) }
    func upTo(_ t: CGFloat) -> Curve { Curve(a: a, c: CGPoint(x: a.x + (c.x - a.x) * t, y: a.y + (c.y - a.y) * t), b: at(t)) }
    var path: Path { var p = Path(); p.move(to: a); p.addQuadCurve(to: b, control: c); return p }
}
/// The map's line: bending 12% of its length to its right, trimmed 3pt off each core.
func mapCurve(_ s: MapStar, _ e: MapStar, off: CGPoint) -> Curve {
    let a = CGPoint(x: s.p.x + off.x, y: s.p.y + off.y), b = CGPoint(x: e.p.x + off.x, y: e.p.y + off.y)
    let dx = b.x - a.x, dy = b.y - a.y
    let c = CGPoint(x: (a.x + b.x) / 2 - dy * 0.12, y: (a.y + b.y) / 2 + dx * 0.12)
    func toward(_ p: CGPoint, _ q: CGPoint, _ d: CGFloat) -> CGPoint { let vx = p.x - q.x, vy = p.y - q.y, l = max(hypot(vx, vy), 1e-6); return CGPoint(x: q.x + vx / l * d, y: q.y + vy / l * d) }
    return Curve(a: toward(c, a, s.r + 3), c: c, b: toward(c, b, e.r + 3))
}
/// Direction as a taper: half the width at the from-star, the full width at the to-star.
func taper(_ k: Curve, _ w: CGFloat) -> Path {
    let n = 16
    var left: [CGPoint] = [], right: [CGPoint] = []
    for i in 0...n {
        let t = CGFloat(i) / CGFloat(n), p = k.at(t), q = k.at(min(1, t + 0.01)), o = k.at(max(0, t - 0.01))
        let dx = q.x - o.x, dy = q.y - o.y, l = max(hypot(dx, dy), 1e-6), hw = w * (0.5 + 0.5 * t) / 2
        left.append(CGPoint(x: p.x - dy / l * hw, y: p.y + dx / l * hw)); right.append(CGPoint(x: p.x + dy / l * hw, y: p.y - dx / l * hw))
    }
    var path = Path(); path.move(to: left[0]); for p in left.dropFirst() { path.addLine(to: p) }
    for p in right.reversed() { path.addLine(to: p) }; path.closeSubpath(); return path
}

struct Band: View {
    enum Moment { case planned, mixing(CGFloat), settled }
    var moment: Moment
    var height: CGFloat = 270
    var body: some View {
        Canvas { ctx, size in
            // The frame follows Now: after Mixed In it glides to the new Now.
            let pan: CGFloat = { switch moment { case .planned: 0; case .mixing(let p): p * 0.35; case .settled: 1 } }()
            let focus = CGPoint(x: tide.p.x + (glass.p.x - tide.p.x) * pan, y: tide.p.y + (glass.p.y - tide.p.y) * pan)
            let off = CGPoint(x: (1 - pan) * 0 + pan * (150 - focus.x) + (1 - pan) * (150 - tide.p.x), y: (1 - pan) * (158 - tide.p.y) + pan * (166 - focus.y))
            func P(_ s: MapStar) -> CGPoint { CGPoint(x: s.p.x + off.x, y: s.p.y + off.y) }
            let nowStar = pan > 0.5 ? glass : tide
            var glow = ctx; glow.blendMode = .plusLighter

            // Unlinked stars: 70% size at 60%, all key colour.
            for s in field + beyond {
                let p = P(s), r = s.r * 0.7
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(key(s.key).opacity(0.55)))
            }
            // The night so far: the route language, glowing, in its key colours.
            var trail = night + [tide]
            if case .settled = moment { trail.append(glass) }
            for (i, j) in zip(trail, trail.dropFirst()) {
                let k = mapCurve(i, j, off: off)
                for (w, a) in [(14.0, 0.05), (9.0, 0.08), (5.0, 0.12)] {
                    glow.stroke(k.path, with: .linearGradient(Gradient(colors: [key(i.key).opacity(a), key(j.key).opacity(a)]), startPoint: k.a, endPoint: k.b), style: StrokeStyle(lineWidth: w, lineCap: .round))
                }
                ctx.fill(taper(k, 3.0), with: .linearGradient(Gradient(colors: [key(i.key).opacity(0.9), key(j.key).opacity(0.9)]), startPoint: k.a, endPoint: k.b))
            }
            // Now's options: the map's lines out of Now, quiet, so the planned hop leads.
            let from = nowStar.name == "Tidewater" ? neighbours : beyond.map { ($0, false) }
            for (s, guess) in from {
                let k = mapCurve(nowStar, s, off: off)
                let shade = GraphicsContext.Shading.linearGradient(Gradient(colors: [key(nowStar.key).opacity(0.32), key(s.key).opacity(0.32)]), startPoint: k.a, endPoint: k.b)
                if guess { ctx.stroke(k.path, with: shade, style: StrokeStyle(lineWidth: 1.2, dash: [4, 4])) } else { ctx.fill(taper(k, 1.6), with: shade) }
            }
            // The planned hop, Now to Up Next: a full-strength map line; on Mixed In it draws on in gold.
            if case .settled = moment {} else {
                let k = mapCurve(tide, glass, off: off)
                ctx.fill(taper(k, 2.4), with: .linearGradient(Gradient(colors: [key(tide.key).opacity(0.85), key(glass.key).opacity(0.85)]), startPoint: k.a, endPoint: k.b))
                if case .mixing(let p) = moment {
                    let d = k.upTo(min(1, p))
                    for (w, a) in [(16.0, 0.08), (10.0, 0.14), (5.0, 0.22)] { glow.stroke(d.path, with: .color(gold.opacity(a)), style: StrokeStyle(lineWidth: w, lineCap: .round)) }
                    ctx.fill(taper(d, 3.2), with: .color(gold))
                }
            }
            // The stars that matter: bloom, a white-hot middle through the key's glow to its base.
            var named = night + [tide, glass] + from.map(\.0)
            if nowStar.name == "Glasshouse" { named += neighbours.map(\.0).filter { $0.name == "Night Ferry" || $0.name == "Low Orbit" } }
            for s in named {
                let p = P(s), br = s.r * 7
                glow.fill(Path(ellipseIn: CGRect(x: p.x - br, y: p.y - br, width: 2 * br, height: 2 * br)),
                          with: .radialGradient(Gradient(stops: [.init(color: key(s.key).opacity(0.34), location: 0), .init(color: key(s.key).opacity(0.13), location: 0.25),
                                                                 .init(color: key(s.key).opacity(0.04), location: 0.5), .init(color: key(s.key).opacity(0), location: 1)]),
                                                center: p, startRadius: 0, endRadius: br))
            }
            for s in named {
                let p = P(s), r = s.r * 1.25
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                         with: .radialGradient(Gradient(stops: [.init(color: .white.opacity(0.95), location: 0), .init(color: .white.opacity(0.95), location: 0.3),
                                                                .init(color: keyGlow(s.key), location: 0.7), .init(color: key(s.key), location: 1)]),
                                               center: p, startRadius: 0, endRadius: r))
            }
            // Now wears the selection ring; Up Next is named, Now is named.
            let n = P(nowStar), rr = nowStar.r * 1.25 + 6
            ctx.stroke(Path(ellipseIn: CGRect(x: n.x - rr, y: n.y - rr, width: 2 * rr, height: 2 * rr)), with: .color(.white.opacity(0.9)), lineWidth: 1.2)
            func label(_ s: MapStar, _ dx: CGFloat, _ dy: CGFloat, _ anchor: UnitPoint) {
                ctx.draw(Text(s.name).font(.system(size: 13, weight: .medium)).foregroundColor(ink2), at: CGPoint(x: P(s).x + dx, y: P(s).y + dy), anchor: anchor)
            }
            if nowStar.name == "Tidewater" { label(tide, -2, 17, .top); label(glass, 0, -14, .bottom) } else { label(glass, -2, 17, .top) }
        }
        .frame(height: height)
        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.78), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }
}

// MARK: parts (as booth-redesign/mocks.swift)
struct M { var s: CGFloat; var margin: CGFloat; var gutter: CGFloat; var nowTitle: CGFloat; var upTitle: CGFloat; var cues: CGFloat; var note: CGFloat; var optTitle: CGFloat; var facts: CGFloat; var label: CGFloat }
struct Star: View {
    var color: Color; var d: CGFloat; var hollow = false; var ring = false
    var body: some View {
        ZStack {
            if ring { Circle().stroke(ink1, lineWidth: 1.5).frame(width: d * 1.9, height: d * 1.9) }
            if hollow { Circle().stroke(color, lineWidth: max(1.5, d * 0.2)).frame(width: d, height: d) } else { Circle().fill(color).frame(width: d, height: d) }
        }.frame(width: d * 2, height: d * 2)
    }
}
struct KeyText: View { var code: String; var size: CGFloat
    var body: some View { Text(code).font(.system(size: size, weight: .semibold).monospacedDigit()).foregroundStyle(key(code)) } }
struct Flames: View { var n: Int; var size: CGFloat
    var body: some View { HStack(spacing: size * 0.12) { ForEach(0..<n, id: \.self) { _ in Image(systemName: "flame.fill").font(.system(size: size * 0.8)) } }.foregroundStyle(gold) } }
struct Label2: View { var t: String; var size: CGFloat
    var body: some View { Text(t).font(.system(size: size, weight: .semibold)).foregroundStyle(ink3) } }
struct Facts: View { var code: String; var bpm: Int; var size: CGFloat
    var body: some View { HStack(spacing: 12) { KeyText(code: code, size: size); Text("\(bpm)").font(.system(size: size).monospacedDigit()).foregroundStyle(ink2) } } }

struct TopRow: View {
    var body: some View {
        HStack {
            Text("End").font(.system(size: 17)).foregroundStyle(ink2)
            Spacer()
            Text("11:41 PM").font(.system(size: 17).monospacedDigit()).foregroundStyle(ink2)
        }
    }
}

/// Now, compact: the map above already says where it is.
struct NowBlock: View {
    var m: M; var title: String; var artist: String; var code: String; var bpm: Int; var position: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label2(t: "Now", size: m.label).padding(.leading, m.gutter)
            HStack(spacing: 0) {
                Star(color: key(code), d: 9, ring: true).frame(width: m.gutter, alignment: .leading).offset(x: -3)
                Text(title).font(.system(size: m.nowTitle, weight: .bold)).foregroundStyle(ink1).lineLimit(1)
                Spacer(minLength: 12)
                Facts(code: code, bpm: bpm, size: m.facts)
            }
            HStack {
                Text(artist).font(.system(size: 17)).foregroundStyle(ink2)
                Spacer()
                Text(position).font(.system(size: 17).monospacedDigit()).foregroundStyle(ink2)
            }.padding(.leading, m.gutter)
        }
    }
}

/// Up Next, the hero: what you read with your hands busy.
struct UpNextBlock: View {
    var m: M
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Label2(t: "Up Next", size: m.label); Spacer(); Facts(code: "9A", bpm: 124, size: m.facts) }.padding(.leading, m.gutter)
            HStack(spacing: 0) {
                Star(color: key("9A"), d: 10).frame(width: m.gutter, alignment: .leading).offset(x: -2)
                Text("Glasshouse").font(.system(size: m.upTitle, weight: .bold)).foregroundStyle(ink1).lineLimit(1)
            }
            Group {
                HStack(spacing: 10) {
                    Text("Out 5:22").font(.system(size: m.cues, weight: .semibold).monospacedDigit())
                    Image(systemName: "arrow.right").font(.system(size: m.cues * 0.6, weight: .semibold)).foregroundStyle(ink2)
                    Text("In 0:00").font(.system(size: m.cues, weight: .semibold).monospacedDigit())
                }.foregroundStyle(ink1).padding(.top, 2)
                HStack(spacing: 10) { Text("Blend, 32 bars").font(.system(size: m.note)).foregroundStyle(ink2); Flames(n: 4, size: m.note) }
                Text("Bass swap on the drop, then let the hats run.").font(.system(size: m.note)).foregroundStyle(ink2).lineLimit(2)
            }.padding(.leading, m.gutter)
        }
    }
}

struct PickNext: View {
    var m: M
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label2(t: "Up Next", size: m.label).padding(.leading, m.gutter)
            Text("Pick what's next").font(.system(size: 28)).foregroundStyle(ink2).padding(.leading, m.gutter)
        }
    }
}

struct OptionRow: View {
    var o: Opt; var m: M; var predicted = false
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 0) {
                Star(color: key(o.key), d: 7, hollow: predicted).frame(width: m.gutter, alignment: .leading)
                Text(o.title).font(.system(size: predicted ? m.optTitle - 2 : m.optTitle, weight: .semibold)).foregroundStyle(predicted ? ink1.opacity(0.85) : ink1).lineLimit(1)
                Spacer(minLength: 12)
                HStack(spacing: 12) {
                    KeyText(code: o.key, size: 18).frame(width: 40, alignment: .trailing)
                    Text("\(o.bpm)").font(.system(size: 18).monospacedDigit()).foregroundStyle(ink2).frame(width: 36, alignment: .trailing)
                    Flames(n: o.flames, size: 17).frame(width: 52, alignment: .leading)
                }
            }
            if let b = o.band {
                (Text(b.0).foregroundColor(b.1).fontWeight(.semibold) + Text(": " + o.reason).foregroundColor(ink2)).font(.system(size: 16)).lineLimit(1).padding(.leading, m.gutter)
            }
        }.padding(.vertical, predicted ? 9 : 11)
    }
}

struct Options: View {
    var m: M; var rows: [(String, [Opt], Bool)]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows.indices, id: \.self) { g in
                Label2(t: rows[g].0, size: m.label).padding(.leading, m.gutter).padding(.top, g == 0 ? 0 : 14).padding(.bottom, 2)
                ForEach(rows[g].1.indices, id: \.self) { OptionRow(o: rows[g].1[$0], m: m, predicted: rows[g].2) }
            }
        }
    }
}

/// Back, Mixed In, Request: three words. Mixed In is the one gold word, and the band above draws its hop.
struct BottomRow: View {
    var enabled = true
    var body: some View {
        HStack {
            HStack(spacing: 8) { Image(systemName: "arrow.uturn.backward"); Text("Back").fixedSize() }
                .font(.system(size: 20, weight: .medium)).foregroundStyle(ink2).frame(minWidth: 88, minHeight: 64, alignment: .leading)
            Spacer()
            Text("Mixed In").font(.system(size: 26, weight: .semibold)).foregroundStyle(gold.opacity(enabled ? 1 : 0.4))
                .frame(width: 150, height: 84).contentShape(Rectangle())
            Spacer()
            HStack(spacing: 8) { Text("Request").fixedSize(); Image(systemName: "magnifyingglass") }
                .font(.system(size: 20, weight: .medium)).foregroundStyle(ink1).frame(minWidth: 88, minHeight: 64, alignment: .trailing)
        }
    }
}

struct Fade: View { var h: CGFloat; var body: some View { LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom).frame(height: h) } }

// MARK: iPhone portrait
let pm = M(s: 1, margin: 16, gutter: 26, nowTitle: 26, upTitle: 40, cues: 28, note: 20, optTitle: 23, facts: 18, label: 15)

struct Portrait: View {
    var moment: Band.Moment = .planned
    var body: some View {
        let settled: Bool = { if case .settled = moment { return true }; return false }()
        ZStack(alignment: .top) {
            Band(moment: moment).frame(width: 402)
            ZStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    TopRow().padding(.top, 14)
                    Spacer().frame(height: 200)
                    if settled {
                        NowBlock(m: pm, title: "Glasshouse", artist: "Mara Lindqvoss", code: "9A", bpm: 124, position: "≈ 0:04 / 6:48")
                        PickNext(m: pm).padding(.top, 26)
                        Options(m: pm, rows: [("In the Set", [Opt(title: "Night Ferry", key: "9B", bpm: 124, flames: 3)], false),
                                              ("Proven", [Opt(title: "Low Orbit", key: "10A", bpm: 125, flames: 3), Opt(title: "Tidewater", key: "8A", bpm: 124, flames: 2)], false),
                                              ("Could Work", [Opt(title: "Kalimba Rain", key: "10A", bpm: 123, flames: 0, band: ("Should work", bandGood), reason: "124 to 123 BPM, 9A to 10A")], true)])
                            .padding(.top, 28).frame(maxHeight: .infinity, alignment: .top).clipped()
                    } else {
                        NowBlock(m: pm, title: "Tidewater", artist: "Juno Ardell", code: "8A", bpm: 124, position: "≈ 5:07 / 6:22")
                        UpNextBlock(m: pm).padding(.top, 24).fixedSize(horizontal: false, vertical: true)
                        Options(m: pm, rows: [("In the Set", inSet, false), ("Proven", proven, false), ("Could Work", could, true)])
                            .padding(.top, 28).frame(maxHeight: .infinity, alignment: .top).clipped()
                    }
                }.padding(.horizontal, pm.margin).frame(width: 402, height: 874, alignment: .top).clipped()
                VStack(spacing: 0) { Fade(h: 40); BottomRow(enabled: !settled).padding(.horizontal, pm.margin).padding(.bottom, 22).background(Color.black) }
            }.frame(width: 402, height: 874)
        }.frame(width: 402, height: 874).background(Color.black)
    }
}

/// The Mixed In moment, as a strip of the band: the hop draws on in gold, then the frame glides on to the new Now.
struct MomentStrip: View {
    var body: some View {
        HStack(spacing: 12) {
            ForEach([Band.Moment.planned, .mixing(0.55), .mixing(1), .settled].indices, id: \.self) { i in
                let m = [Band.Moment.planned, .mixing(0.55), .mixing(1), .settled][i]
                VStack(spacing: 10) {
                    Band(moment: m, height: 270).frame(width: 402).background(Color.black).clipShape(Rectangle())
                    Text(["Up Next picked", "Mixed In: the hop draws, 0.15 s", "0.3 s", "Settled: the night's line"][i])
                        .font(.system(size: 15, weight: .medium)).foregroundStyle(ink2)
                }
            }
        }.padding(24).background(Color(white: 0.06))
    }
}

// MARK: - v3.1 (2026-11-30, second pass): a cue sheet, a crossfader, the tally
// Nick on v3: "booth looks better but the captions and 'mixed in'" still read stereotypically AI, and "the flames
// are quite AI/vibecode-coded everywhere they appear". So: no grey label over every block (a time column says what's
// playing and when to go), Mixed In is a crossfader you drag from Now's key to Up Next's, and ratings are a tally.

/// A tally stroke: a pen line, even in width, round at both ends, leaning `slant` of its height forward.
struct Stroke: Shape {
    var slant: CGFloat = 0.05
    func path(in r: CGRect) -> Path {
        let w = r.width
        var line = Path()
        line.move(to: CGPoint(x: r.midX - r.height * slant / 2, y: r.maxY - w / 2))
        line.addLine(to: CGPoint(x: r.midX + r.height * slant / 2, y: r.minY + w / 2))
        return line.strokedPath(StrokeStyle(lineWidth: w, lineCap: .round))
    }
}
/// The rating as a jotted tally: a stroke a point, and five is the gate (docs/design/rating-mark.md).
struct Tally: View {
    var n: Int; var h: CGFloat; var lit: Color = gold
    var body: some View {
        let w = max(1.4, h * 0.14), pitch = h * 0.42
        ZStack(alignment: .leading) {
            HStack(spacing: pitch - w) { ForEach(0..<min(n, 4), id: \.self) { _ in Stroke().fill(lit).frame(width: w, height: h) } }
            if n == 5 { Stroke(slant: 1.7).fill(lit).frame(width: w, height: h * 0.62).offset(x: (pitch * 3 + w) / 2 - w / 2) }
        }.frame(width: pitch * 3 + w + h * 0.25, height: h, alignment: .leading)
    }
}

let timeCol: CGFloat = 70
let mono = { (size: CGFloat, w: Font.Weight) in Font.system(size: size, weight: w).monospacedDigit() }

/// One line of the cue sheet: the time column, then the content.
struct Cue<T: View, C: View>: View {
    var time: T; var content: C
    init(@ViewBuilder time: () -> T, @ViewBuilder content: () -> C) { self.time = time(); self.content = content() }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) { time.frame(width: timeCol, alignment: .leading); content }
    }
}

struct OptLine: View {
    var o: Opt; var guess = false; var tag = ""
    var body: some View {
        Cue {
            Text(tag).font(.system(size: 15, weight: .medium)).foregroundStyle(ink3)
        } content: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(o.title).font(.system(size: guess ? 21 : 23, weight: .semibold)).foregroundStyle(guess ? ink1.opacity(0.7) : ink1).lineLimit(1)
                    Spacer(minLength: 10)
                    KeyText(code: o.key, size: 18).frame(width: 40, alignment: .trailing)
                    Text("\(o.bpm)").font(mono(18, .regular)).foregroundStyle(ink2).frame(width: 40, alignment: .trailing)
                    Tally(n: o.flames, h: 15).frame(width: 52, alignment: .trailing)
                }
                // A guess says how it would go, in its band's colour, where a proven mix shows its tally.
                if let b = o.band { Text(b.0.lowercased()).font(.system(size: 15, weight: .semibold)).foregroundStyle(b.1) }
            }
        }.frame(height: guess ? 58 : 50)
    }
}

/// Mixed In as a crossfader: Now's key at the left, Up Next's at the right; drag the cap across and the hop draws
/// gold behind it (and in the map above, in step). Past 85% it's mixed in; short of that it springs back.
struct Crossfader: View {
    var from: String; var to: String?; var p: CGFloat
    var body: some View {
        GeometryReader { g in
            let x0: CGFloat = 62, x1 = g.size.width - 62, y: CGFloat = 30, x = x0 + (x1 - x0) * p
            ZStack(alignment: .topLeading) {
                Path { q in q.move(to: CGPoint(x: x0, y: y)); q.addLine(to: CGPoint(x: x1, y: y)) }.stroke(ink3.opacity(to == nil ? 0.25 : 0.55), lineWidth: 1.5)
                ForEach([0.0, 0.25, 0.75, 1.0], id: \.self) { t in
                    let tx = x0 + (x1 - x0) * t
                    Path { q in q.move(to: CGPoint(x: tx, y: y + 12)); q.addLine(to: CGPoint(x: tx, y: y + 17)) }.stroke(ink3.opacity(0.45), lineWidth: 1)
                }
                // The legend, as a mixer prints one under its fader: what the fader does. Gold past the commit point.
                Text("Mixed In").font(.system(size: 15, weight: .semibold)).foregroundStyle(to == nil ? ink3.opacity(0.5) : (p >= 0.85 ? gold : ink2))
                    .position(x: (x0 + x1) / 2, y: y + 36)
                if p > 0 { Path { q in q.move(to: CGPoint(x: x0, y: y)); q.addLine(to: CGPoint(x: x, y: y)) }.stroke(gold, style: StrokeStyle(lineWidth: 3, lineCap: .round)) }
                KeyText(code: from, size: 17).position(x: 30, y: y)
                if let to { KeyText(code: to, size: 17).position(x: g.size.width - 30, y: y) }
                // The cap: a fader's, with its index line.
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(ink1.opacity(to == nil ? 0.35 : 0.94)).frame(width: 30, height: 42)
                    Rectangle().fill(Color.black.opacity(0.75)).frame(width: 2, height: 22)
                }.position(x: x, y: y)
            }
        }.frame(height: 88)
    }
}

/// Now's mark in the time column: the map's ring round a dot in Now's key colour. It's what says "playing".
struct NowRing: View { var code: String
    var body: some View { ZStack { Circle().stroke(ink1, lineWidth: 1.3).frame(width: 13, height: 13); Circle().fill(key(code)).frame(width: 6, height: 6) }.frame(width: 15, height: 15) } }

struct CueSheet: View {
    enum State { case planned, dragging(CGFloat), mixed }
    var state: State
    var body: some View {
        let mixed: Bool = { if case .mixed = state { return true }; return false }()
        let p: CGFloat = { if case .dragging(let v) = state { return v }; return 0 }()
        let moment: Band.Moment = mixed ? .settled : (p > 0 ? .mixing(min(1, p / 0.85)) : .planned)
        ZStack(alignment: .top) {
            Band(moment: moment).frame(width: 402)
            VStack(alignment: .leading, spacing: 0) {
                TopRow().padding(.top, 14)
                Spacer().frame(height: 206)
                if !mixed {
                    // Now: where it is, and how long it has left.
                    Cue { HStack(spacing: 5) { NowRing(code: "8A").alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }; Text("5:07").font(mono(17, .semibold)).foregroundStyle(ink2) } } content: {
                        HStack(alignment: .firstTextBaseline) { Text("Tidewater").font(.system(size: 24, weight: .bold)).foregroundStyle(ink1); Spacer(); Facts(code: "8A", bpm: 124, size: 17) }
                    }
                    Cue { Text("−1:15").font(mono(14, .regular)).foregroundStyle(ink3) } content: { Text("Juno Ardell").font(.system(size: 16)).foregroundStyle(ink2) }.padding(.top, 2)
                    // Up Next: when to go, and how.
                    Cue { Text("5:22").font(mono(26, .semibold)).foregroundStyle(gold) } content: {
                        Text("Glasshouse").font(.system(size: 40, weight: .bold)).foregroundStyle(ink1).lineLimit(1)
                    }.padding(.top, 26)
                    Cue { Text("in 0:00").font(mono(15, .medium)).foregroundStyle(ink2) } content: {
                        HStack(alignment: .firstTextBaseline) { Text("Mara Lindqvoss").font(.system(size: 17)).foregroundStyle(ink2); Spacer(); Facts(code: "9A", bpm: 124, size: 17) }
                    }.padding(.top, 2)
                    Cue { Text("") } content: {
                        HStack(alignment: .center, spacing: 12) { Text("Blend, 32 bars").font(.system(size: 20)).foregroundStyle(ink1.opacity(0.92)); Tally(n: 4, h: 18) }
                    }.padding(.top, 12)
                    Cue { Text("") } content: {
                        // The user's own words: italic, so a note never reads as a title.
                        Text("swap bass on the drop, let the hats run").font(.system(size: 19).italic()).foregroundStyle(ink2).lineLimit(2)
                    }.padding(.top, 6)
                    VStack(alignment: .leading, spacing: 0) {
                        OptLine(o: inSet[0], tag: "set")
                        ForEach(proven.indices, id: \.self) { OptLine(o: proven[$0]) }
                        ForEach(could.indices, id: \.self) { OptLine(o: could[$0], guess: true) }
                    }.padding(.top, 26).frame(maxHeight: .infinity, alignment: .top).clipped()
                } else {
                    Cue { HStack(spacing: 5) { NowRing(code: "9A").alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }; Text("0:04").font(mono(17, .semibold)).foregroundStyle(ink2) } } content: {
                        HStack(alignment: .firstTextBaseline) { Text("Glasshouse").font(.system(size: 24, weight: .bold)).foregroundStyle(ink1); Spacer(); Facts(code: "9A", bpm: 124, size: 17) }
                    }
                    Cue { Text("−6:44").font(mono(14, .regular)).foregroundStyle(ink3) } content: { Text("Mara Lindqvoss").font(.system(size: 16)).foregroundStyle(ink2) }.padding(.top, 2)
                    Cue { Text("") } content: { Text("Pick what's next").font(.system(size: 28)).foregroundStyle(ink2) }.padding(.top, 26)
                    VStack(alignment: .leading, spacing: 0) {
                        OptLine(o: Opt(title: "Night Ferry", key: "9B", bpm: 124, flames: 3), tag: "set")
                        OptLine(o: Opt(title: "Low Orbit", key: "10A", bpm: 125, flames: 5))
                        OptLine(o: Opt(title: "Tidewater", key: "8A", bpm: 124, flames: 2))
                        OptLine(o: Opt(title: "Kalimba Rain", key: "10A", bpm: 123, flames: 0, band: ("Should work", bandGood)), guess: true)
                        OptLine(o: Opt(title: "Sundial", key: "8B", bpm: 116, flames: 0, band: ("Needs a trick", bandTrick)), guess: true)
                    }.padding(.top, 30).frame(maxHeight: .infinity, alignment: .top).clipped()
                }
            }.padding(.horizontal, 16).frame(width: 402, height: 874, alignment: .top).clipped()
            VStack(spacing: 0) {
                Spacer()
                Fade(h: 36)
                VStack(spacing: 4) {
                    Crossfader(from: mixed ? "9A" : "8A", to: mixed ? nil : "9A", p: p)
                    HStack {
                        HStack(spacing: 8) { Image(systemName: "arrow.uturn.backward"); Text("Back") }.font(.system(size: 19, weight: .medium)).foregroundStyle(ink2)
                        Spacer()
                        HStack(spacing: 8) { Text("Request"); Image(systemName: "magnifyingglass") }.font(.system(size: 19, weight: .medium)).foregroundStyle(ink1)
                    }.frame(height: 52).padding(.horizontal, 16)
                }.padding(.bottom, 16).background(Color.black)
            }.frame(width: 402, height: 874)
        }.frame(width: 402, height: 874).background(Color.black)
    }
}

// MARK: render
@MainActor func save<V: View>(_ v: V, _ name: String, scale: CGFloat, dir: String) {
    let r = ImageRenderer(content: v.environment(\.colorScheme, .dark)); r.scale = scale
    guard let cg = r.cgImage else { print("fail", name); return }
    try! NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir + "/" + name))
    print(name, cg.width, cg.height)
}
let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
MainActor.assumeIsolated {
    save(Portrait(moment: .planned), "iphone-portrait.png", scale: 3, dir: dir)
    save(Portrait(moment: .settled), "iphone-portrait-after-mixed-in.png", scale: 3, dir: dir)
    save(MomentStrip(), "mixed-in-moment.png", scale: 2, dir: dir)
    save(CueSheet(state: .planned), "v31-iphone-portrait.png", scale: 3, dir: dir)
    save(CueSheet(state: .dragging(0.55)), "v31-iphone-portrait-mixing.png", scale: 3, dir: dir)
    save(CueSheet(state: .mixed), "v31-iphone-portrait-after-mixed-in.png", scale: 3, dir: dir)
}
