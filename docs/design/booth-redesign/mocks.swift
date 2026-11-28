// Booth redesign mocks (docs/design/booth.md, 2026-11-28). Run: swift docs/design/booth-redesign/mocks.swift <outdir>
// Draws the new Booth with SwiftUI at device sizes. A mock, not app code: the engineer builds from booth.md.
import SwiftUI
import AppKit

// MARK: colour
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
func key(_ code: String) -> Color {
    let n = Double(code.dropLast())!, minor = code.hasSuffix("A")
    let h = (175 - (n - 1) * 30).truncatingRemainder(dividingBy: 360)
    return minor ? oklch(0.74, 0.15, h < 0 ? h + 360 : h) : oklch(0.85, 0.115, h < 0 ? h + 360 : h)
}
let ink1 = Color.white, ink2 = Color(red: 0xC9/255, green: 0xCE/255, blue: 0xD8/255), ink3 = Color(red: 0x6F/255, green: 0x75/255, blue: 0x81/255)
let gold = Color(red: 0xF7/255, green: 0xB8/255, blue: 0x3D/255)
let bandGood = Color(red: 0x61/255, green: 0xDA/255, blue: 0x92/255), bandTrick = Color(red: 1, green: 0x90/255, blue: 0x44/255)

// MARK: data
struct Opt { var title: String; var key: String; var bpm: Int; var flames: Int; var band: (String, Color)? = nil; var reason: String = "" }
let inSet = [Opt(title: "Night Ferry", key: "9B", bpm: 124, flames: 3)]
let proven = [Opt(title: "Tidewater", key: "8A", bpm: 124, flames: 2), Opt(title: "Lemonade Lido", key: "7B", bpm: 115, flames: 1)]
let could = [Opt(title: "Gold on Your Collar", key: "9B", bpm: 118, flames: 0, band: ("Needs a trick", bandTrick), reason: "ride the pitch, 122 to 118 BPM"),
             Opt(title: "Copper Sun", key: "7A", bpm: 123, flames: 0, band: ("Should work", bandGood), reason: "122 to 123 BPM, 8B to 7A"),
             Opt(title: "Parking Lot Prom", key: "10B", bpm: 120, flames: 0, band: ("Needs a trick", bandTrick), reason: "pitch it down two semitones")]

// MARK: metrics
struct M {
    var s: CGFloat            // type scale
    var margin: CGFloat
    var gutter: CGFloat       // the star column
    var nowTitle: CGFloat, upTitle: CGFloat, cues: CGFloat, note: CGFloat, optTitle: CGFloat, facts: CGFloat, label: CGFloat
    var noteLines: Int
}

// MARK: parts
struct Star: View { // a star as the Star Map draws it: a dot in the key colour; hollow when untried; ringed when it's Now
    var color: Color; var d: CGFloat; var hollow = false; var ring = false
    var body: some View {
        ZStack {
            if ring { Circle().stroke(ink1, lineWidth: 1.5).frame(width: d * 1.9, height: d * 1.9) }
            if hollow { Circle().stroke(color, lineWidth: max(1.5, d * 0.2)).frame(width: d, height: d) }
            else { Circle().fill(color).frame(width: d, height: d) }
        }.frame(width: d * 2, height: d * 2)
    }
}
struct KeyText: View { var code: String; var size: CGFloat
    var body: some View { Text(code).font(.system(size: size, weight: .semibold, design: .monospaced)).foregroundStyle(key(code)) } }
struct Flames: View { var n: Int; var size: CGFloat
    var body: some View { HStack(spacing: size * 0.12) { ForEach(0..<n, id: \.self) { _ in Image(systemName: "flame.fill").font(.system(size: size * 0.8)) } }.foregroundStyle(gold) } }
struct Label2: View { var t: String; var size: CGFloat
    var body: some View { Text(t).font(.system(size: size, weight: .semibold)).foregroundStyle(ink3) } }

struct Strip: View { // the night so far: stars on one hop line, Now ringed at the right; End and the clock
    var m: M
    var body: some View {
        HStack(spacing: 14 * m.s) {
            Text("End").font(.system(size: 17 * m.s, weight: .regular)).foregroundStyle(ink2)
            Spacer(minLength: 0)
            ZStack {
                Path { p in p.move(to: CGPoint(x: 6, y: 11 * m.s)); p.addLine(to: CGPoint(x: 120 * m.s, y: 11 * m.s)) }
                    .stroke(ink3, lineWidth: 1)
                HStack(spacing: 0) {
                    ForEach(["9B", "8A", "8B"], id: \.self) { k in
                        Star(color: key(k), d: (k == "8B" ? 9 : 6) * m.s, ring: k == "8B"); if k != "8B" { Spacer(minLength: 0) }
                    }
                }.frame(width: 126 * m.s)
            }.frame(width: 126 * m.s, height: 22 * m.s)
            Text("11:41 PM").font(.system(size: 17 * m.s).monospacedDigit()).foregroundStyle(ink2)
        }
    }
}

struct NowBlock: View {
    var m: M
    var body: some View {
        VStack(alignment: .leading, spacing: 4 * m.s) {
            Label2(t: "Now", size: m.label)
            HStack(alignment: .center, spacing: 0) {
                Star(color: key("8B"), d: 11 * m.s, ring: true).frame(width: m.gutter, alignment: .leading).offset(x: -3 * m.s)
                Text("Paper Lanterns").font(.system(size: m.nowTitle, weight: .bold)).foregroundStyle(ink1).lineLimit(1)
            }
            Text("Elodie Fenwright").font(.system(size: 20 * m.s)).foregroundStyle(ink2).padding(.leading, m.gutter)
            HStack(spacing: 14 * m.s) {
                KeyText(code: "8B", size: m.facts)
                Text("122").font(.system(size: m.facts).monospacedDigit()).foregroundStyle(ink2)
                Spacer()
                Text("≈ 0:12 / 3:34").font(.system(size: m.facts * 0.9).monospacedDigit()).foregroundStyle(ink2)
            }.padding(.leading, m.gutter).padding(.top, 2 * m.s)
        }
    }
}

struct UpNextBlock: View {
    var m: M
    var body: some View {
        VStack(alignment: .leading, spacing: 6 * m.s) {
            HStack(spacing: 12 * m.s) {
                Label2(t: "Up Next", size: m.label)
                Spacer()
                KeyText(code: "7B", size: m.facts)
                Text("120").font(.system(size: m.facts).monospacedDigit()).foregroundStyle(ink2)
            }.padding(.leading, m.gutter)
            HStack(spacing: 0) {
                Star(color: key("7B"), d: 9 * m.s).frame(width: m.gutter, alignment: .leading).offset(x: -1 * m.s)
                Text("Golden Mile").font(.system(size: m.upTitle, weight: .bold)).foregroundStyle(ink1).lineLimit(1)
            }
            Group {
                HStack(spacing: 10 * m.s) {
                    Text("Out 3:12").font(.system(size: m.cues, weight: .semibold).monospacedDigit())
                    Image(systemName: "arrow.right").font(.system(size: m.cues * 0.6, weight: .semibold)).foregroundStyle(ink2)
                    Text("In 0:32").font(.system(size: m.cues, weight: .semibold).monospacedDigit())
                }.foregroundStyle(ink1)
                HStack(spacing: 10 * m.s) {
                    Text("Echo out, 8 bars").font(.system(size: m.note)).foregroundStyle(ink2)
                    Flames(n: 4, size: m.note)
                }
                Text("“drop the vocal before the hook, then ride the filter out for the last eight bars”")
                    .font(.system(size: m.note)).foregroundStyle(ink2).lineLimit(m.noteLines)
            }.padding(.leading, m.gutter)
        }
    }
}

struct OptionRow: View {
    var o: Opt; var m: M; var predicted = false
    var body: some View {
        VStack(alignment: .leading, spacing: 3 * m.s) {
            HStack(spacing: 0) {
                Star(color: key(o.key), d: 7 * m.s, hollow: predicted).frame(width: m.gutter, alignment: .leading)
                Text(o.title).font(.system(size: predicted ? m.optTitle - 2 * m.s : m.optTitle, weight: .semibold))
                    .foregroundStyle(predicted ? ink1.opacity(0.85) : ink1).lineLimit(1)
                Spacer(minLength: 12 * m.s)
                HStack(spacing: 12 * m.s) {
                    KeyText(code: o.key, size: m.facts * 0.9).frame(width: 40 * m.s, alignment: .trailing)
                    Text("\(o.bpm)").font(.system(size: m.facts * 0.9).monospacedDigit()).foregroundStyle(ink2).frame(width: 36 * m.s, alignment: .trailing)
                    Flames(n: o.flames, size: m.facts * 0.85).frame(width: 52 * m.s, alignment: .leading)
                }
            }
            if let b = o.band {
                (Text(b.0).foregroundColor(b.1).fontWeight(.semibold) + Text(": " + o.reason).foregroundColor(ink2))
                    .font(.system(size: 16 * m.s)).lineLimit(1).padding(.leading, m.gutter)
            }
        }.padding(.vertical, (predicted ? 9 : 12) * m.s)
    }
}

struct Options: View {
    var m: M; var showInSet = true
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showInSet { Label2(t: "In the Set", size: m.label).padding(.leading, m.gutter).padding(.bottom, 2 * m.s)
                ForEach(inSet.indices, id: \.self) { OptionRow(o: inSet[$0], m: m) } }
            Label2(t: "Proven", size: m.label).padding(.leading, m.gutter).padding(.top, 14 * m.s).padding(.bottom, 2 * m.s)
            ForEach(proven.indices, id: \.self) { OptionRow(o: proven[$0], m: m) }
            Label2(t: "Could Work", size: m.label).padding(.leading, m.gutter).padding(.top, 14 * m.s).padding(.bottom, 2 * m.s)
            ForEach(could.indices, id: \.self) { OptionRow(o: could[$0], m: m, predicted: true) }
        }
    }
}

struct HopArc: Shape { func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.maxY)); p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.midX, y: r.minY - r.height * 0.9)); return p } }

struct MixedIn: View { // the hop: Now's star to Up Next's star on a gold arc, the words under it. The whole field is the button.
    var m: M; var width: CGFloat
    var body: some View {
        VStack(spacing: 8 * m.s) {
            ZStack(alignment: .bottom) {
                HopArc().stroke(gold, style: StrokeStyle(lineWidth: 3 * m.s, lineCap: .round)).frame(width: width - 20 * m.s, height: 22 * m.s).padding(.bottom, 4.5 * m.s)
                HStack { Star(color: key("8B"), d: 9 * m.s); Spacer(); Star(color: key("7B"), d: 9 * m.s) }.frame(width: width)
            }
            Text("Mixed In").font(.system(size: 24 * m.s, weight: .semibold)).foregroundStyle(gold)
        }.frame(width: width + 24 * m.s, height: 84 * m.s).contentShape(Rectangle())
    }
}

struct BottomRow: View {
    var m: M; var arc: CGFloat
    var body: some View {
        HStack(alignment: .center) {
            HStack(spacing: 8 * m.s) { Image(systemName: "arrow.uturn.backward"); Text("Back").fixedSize() }
                .font(.system(size: 20 * m.s, weight: .medium)).foregroundStyle(ink2).frame(minWidth: 88 * m.s, minHeight: 64 * m.s, alignment: .leading)
            Spacer()
            MixedIn(m: m, width: arc)
            Spacer()
            HStack(spacing: 8 * m.s) { Text("Request").fixedSize(); Image(systemName: "magnifyingglass") }
                .font(.system(size: 20 * m.s, weight: .medium)).foregroundStyle(ink1).frame(minWidth: 88 * m.s, minHeight: 64 * m.s, alignment: .trailing)
        }
    }
}

struct Fade: View { var h: CGFloat; var body: some View { LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom).frame(height: h) } }

// MARK: layouts
struct Portrait: View {
    var m = M(s: 1, margin: 16, gutter: 26, nowTitle: 40, upTitle: 32, cues: 28, note: 20, optTitle: 23, facts: 20, label: 15, noteLines: 2)
    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                Strip(m: m).padding(.top, 14)
                NowBlock(m: m).padding(.top, 26)
                UpNextBlock(m: m).padding(.top, 30).fixedSize(horizontal: false, vertical: true)
                Options(m: m).padding(.top, 30).frame(maxHeight: .infinity, alignment: .top).clipped()
            }.padding(.horizontal, m.margin)
            VStack(spacing: 0) { Fade(h: 40); BottomRow(m: m, arc: 112).padding(.horizontal, m.margin).padding(.bottom, 26).background(Color.black) }
        }.frame(width: 402, height: 874).background(Color.black)
    }
}

struct TwoColumn: View { // iPhone landscape, iPad landscape and the Mac window
    var w: CGFloat, h: CGFloat, m: M, inset: (top: CGFloat, side: CGFloat, bottom: CGFloat), split: CGFloat, route: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Strip(m: m).padding(.top, inset.top)
            if route {
                HStack(spacing: 10 * m.s) {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").foregroundStyle(ink2)
                    Text("Path to ").foregroundColor(ink2) + Text("Velvet Static").foregroundColor(ink1).fontWeight(.semibold) + Text(", 3 hops, 2 untried").foregroundColor(ink2)
                    Image(systemName: "xmark").font(.system(size: 15 * m.s, weight: .semibold)).foregroundStyle(ink3).padding(.leading, 6 * m.s)
                }.font(.system(size: 17 * m.s)).padding(.top, 10 * m.s).padding(.leading, m.gutter)
            }
            HStack(alignment: .top, spacing: 40 * m.s) {
                VStack(alignment: .leading, spacing: 0) {
                    NowBlock(m: m).padding(.top, 14 * m.s)
                    UpNextBlock(m: m).padding(.top, 18 * m.s).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }.frame(width: (w - 2 * inset.side) * split - 20 * m.s).frame(maxHeight: .infinity, alignment: .top)
                ZStack(alignment: .bottom) {
                    Options(m: m).padding(.top, 20 * m.s).frame(maxHeight: .infinity, alignment: .top).clipped()
                    Fade(h: 36 * m.s)
                }
            }.frame(height: h - inset.top - inset.bottom - 30 * m.s - (route ? 36 * m.s : 0) - 84 * m.s, alignment: .top).clipped()
            HStack(spacing: 40 * m.s) {
                HStack {
                    HStack(spacing: 8 * m.s) { Image(systemName: "arrow.uturn.backward"); Text("Back").fixedSize() }
                        .font(.system(size: 20 * m.s, weight: .medium)).foregroundStyle(ink2).frame(minWidth: 88 * m.s, minHeight: 64 * m.s, alignment: .leading)
                    Spacer()
                    MixedIn(m: m, width: 130 * m.s)
                    Spacer()
                    Color.clear.frame(width: 88 * m.s, height: 1)
                }.frame(width: (w - 2 * inset.side) * split - 20 * m.s)
                HStack {
                    Spacer()
                    HStack(spacing: 8 * m.s) { Text("Request").fixedSize(); Image(systemName: "magnifyingglass") }
                        .font(.system(size: 20 * m.s, weight: .medium)).foregroundStyle(ink1).frame(minWidth: 88 * m.s, minHeight: 64 * m.s, alignment: .trailing)
                }
            }.padding(.bottom, inset.bottom)
        }.padding(.horizontal, inset.side).frame(width: w, height: h).background(Color.black)
    }
}

// MARK: render
@MainActor func save<V: View>(_ v: V, _ name: String, scale: CGFloat, dir: String) {
    let r = ImageRenderer(content: v.environment(\.colorScheme, .dark)); r.scale = scale
    guard let cg = r.cgImage else { print("fail", name); return }
    let rep = NSBitmapImageRep(cgImage: cg)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir + "/" + name))
    print(name, cg.width, cg.height)
}
let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
MainActor.assumeIsolated {
    save(Portrait(), "after-iphone-portrait.png", scale: 3, dir: dir)
    let lm = M(s: 0.82, margin: 16, gutter: 22, nowTitle: 32, upTitle: 27, cues: 24, note: 17, optTitle: 20, facts: 17, label: 13, noteLines: 1)
    save(TwoColumn(w: 874, h: 402, m: lm, inset: (10, 62, 6), split: 0.5, route: false), "after-iphone-landscape.png", scale: 3, dir: dir)
    let im = M(s: 1.25, margin: 24, gutter: 32, nowTitle: 56, upTitle: 44, cues: 36, note: 24, optTitle: 28, facts: 22, label: 16, noteLines: 2)
    save(TwoColumn(w: 1194, h: 834, m: im, inset: (24, 40, 28), split: 0.55, route: true), "after-ipad-landscape.png", scale: 2, dir: dir)
    let mm = M(s: 1.1, margin: 24, gutter: 30, nowTitle: 52, upTitle: 40, cues: 32, note: 22, optTitle: 26, facts: 21, label: 15, noteLines: 2)
    save(TwoColumn(w: 1280, h: 800, m: mm, inset: (40, 40, 24), split: 0.55, route: true), "after-mac-window.png", scale: 2, dir: dir)
}
