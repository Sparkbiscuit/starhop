// Keys and rows without boxes (docs/design/rows.md, 2026-11-28): the set page and the Song page, iPhone.
// Run: swift docs/design/rows-redesign/mocks.swift <covers dir> <outdir>. A mock; the spec is rows.md.
import SwiftUI
import AppKit

func oklch(_ L: Double, _ C: Double, _ hDeg: Double) -> Color {
    let h = hDeg * .pi / 180, a = C * cos(h), b = C * sin(h)
    let l_ = L + 0.3963377774 * a + 0.2158037573 * b, m_ = L - 0.1055613458 * a - 0.0638541728 * b, s_ = L - 0.0894841775 * a - 1.2914855480 * b
    let l = l_*l_*l_, m = m_*m_*m_, s = s_*s_*s_
    func g(_ x: Double) -> Double { let x = max(0, min(1, x)); return x <= 0.0031308 ? 12.92*x : 1.055*pow(x, 1/2.4) - 0.055 }
    return Color(.sRGB, red: g(4.0767416621*l - 3.3077115913*m + 0.2309699292*s), green: g(-1.2684380046*l + 2.6097574011*m - 0.3413193965*s), blue: g(-0.0041960863*l - 0.7034186147*m + 1.7076147010*s))
}
func key(_ c: String) -> Color { let n = Double(c.dropLast())!; var h = (175 - (n - 1) * 30).truncatingRemainder(dividingBy: 360); if h < 0 { h += 360 }; return c.hasSuffix("A") ? oklch(0.74, 0.15, h) : oklch(0.85, 0.115, h) }
let night = Color(red: 6/255, green: 9/255, blue: 17/255)
let ink1 = Color(red: 0xE8/255, green: 0xEC/255, blue: 0xF4/255), ink2 = Color(red: 0xA5/255, green: 0xAB/255, blue: 0xB8/255), ink3 = Color(red: 0x6F/255, green: 0x75/255, blue: 0x81/255)
let gold = Color(red: 0xF7/255, green: 0xB8/255, blue: 0x3D/255)
let covers = CommandLine.arguments[1], out = CommandLine.arguments[2]
func art(_ slug: String, _ d: CGFloat) -> some View {
    Group { if let i = NSImage(contentsOfFile: "\(covers)/\(slug).png") { Image(nsImage: i).resizable() } else { Color.gray } }
        .frame(width: d, height: d).clipShape(RoundedRectangle(cornerRadius: d * 0.12, style: .continuous))
}
/// The new KeyBadge: the code in its key colour, no box. A fixed column so a list of them lines up.
struct KeyCode: View { var code: String; var size: CGFloat = 15; var width: CGFloat = 36
    var body: some View { Text(code).font(.system(size: size, weight: .semibold, design: .monospaced)).foregroundStyle(key(code)).frame(width: width, alignment: .trailing) } }
struct Flames: View { var n: Int; var size: CGFloat = 12
    var body: some View { HStack(spacing: 1.5) { ForEach(0..<n, id: \.self) { _ in Image(systemName: "flame.fill").font(.system(size: size)) } }.foregroundStyle(gold) } }
struct Bar: View { // a nav bar stand-in
    var title: String; var sub: String; var trailing: [String]
    var body: some View {
        HStack {
            Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(ink1).frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.08)))
            VStack(alignment: .leading, spacing: 1) { Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(ink1); Text(sub).font(.system(size: 11)).foregroundStyle(ink2) }
            Spacer()
            ForEach(trailing, id: \.self) { t in Text(t).font(.system(size: 15, weight: .medium)).foregroundStyle(ink1).padding(.horizontal, 14).frame(height: 44).background(Capsule().fill(Color.white.opacity(0.08))) }
        }
    }
}

// MARK: set page
struct SongLine: View { var pos: String; var slug: String; var title: String; var artist: String; var k: String; var bpm: Int
    var body: some View {
        HStack(spacing: 12) {
            Text(pos).font(.system(size: 13).monospacedDigit()).foregroundStyle(ink3).frame(width: 20, alignment: .leading)
            art(slug, 44)
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(ink1); Text(artist).font(.system(size: 14)).foregroundStyle(ink2) }
            Spacer()
            KeyCode(code: k)
            Text("\(bpm)").font(.system(size: 15).monospacedDigit()).foregroundStyle(ink2).frame(width: 34, alignment: .trailing)
        }.frame(height: 60)
    }
}
struct Between: View { var relation: String; var flames: Int; var how: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(ink3)
            Text(relation).foregroundStyle(ink2)
            Flames(n: flames, size: 11)
            Text(how).foregroundStyle(ink2).lineLimit(1)
            Spacer(minLength: 0)
        }.font(.system(size: 13)).padding(.leading, 32 + 56).frame(height: 26)
    }
}
struct BetweenUnsaved: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(ink3)
            (Text("Should work").foregroundColor(Color(red: 0x61/255, green: 0xDA/255, blue: 0x92/255)).fontWeight(.semibold) + Text(": 125 to 126 BPM, 10A to 10A").foregroundColor(ink2)).lineLimit(1)
            Spacer(minLength: 8)
            Text("Save Transition").fontWeight(.semibold).foregroundStyle(gold)
        }.font(.system(size: 13)).padding(.leading, 32 + 56).frame(height: 26)
    }
}
struct Chart: View { // the flow chart on the night: energy as a line, BPM dashed, each song a star in its key colour
    let keys = ["7B","8B","8B","9B","9A","10A","10A","11A","11B","12B","1B","12B"]
    let e: [CGFloat] = [0.30,0.36,0.45,0.48,0.52,0.58,0.62,0.66,0.70,0.74,0.78,0.72]
    let b: [CGFloat] = [0.20,0.24,0.40,0.46,0.46,0.50,0.52,0.55,0.60,0.62,0.64,0.66]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                HStack(spacing: 5) { Rectangle().fill(ink1).frame(width: 14, height: 2); Text("Energy") }
                HStack(spacing: 5) { Rectangle().fill(ink3).frame(width: 14, height: 1.5); Text("BPM") }
            }.font(.system(size: 12)).foregroundStyle(ink2)
            Canvas { c, s in
                let n = e.count, w = s.width, h = s.height - 16
                func pt(_ i: Int, _ v: CGFloat) -> CGPoint { CGPoint(x: CGFloat(i) / CGFloat(n - 1) * (w - 12) + 6, y: (1 - v) * h) }
                var pb = Path(); pb.move(to: pt(0, b[0])); for i in 1..<n { pb.addLine(to: pt(i, b[i])) }
                c.stroke(pb, with: .color(ink3), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                var pe = Path(); pe.move(to: pt(0, e[0])); for i in 1..<n { pe.addLine(to: pt(i, e[i])) }
                c.stroke(pe, with: .color(ink1.opacity(0.85)), lineWidth: 2)
                for i in 0..<n { let p = CGPoint(x: pt(i, 0).x, y: s.height - 5); c.fill(Path(ellipseIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)), with: .color(key(keys[i]))) }
            }.frame(height: 120)
        }
    }
}
struct SetPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Bar(title: "Friday at Kiln", sub: "12 songs, 1 hr, 11 min", trailing: ["Booth", "Edit"]).padding(.top, 58)
            Chart().padding(.top, 22)
            VStack(alignment: .leading, spacing: 0) {
                SongLine(pos: "01", slug: "lemonade-lido", title: "Lemonade Lido", artist: "Pablo Serrat", k: "7B", bpm: 115)
                Between(relation: "Key +1, +0.9%", flames: 4, how: "Blend, warm-up into the first peak")
                SongLine(pos: "02", slug: "sundial", title: "Sundial", artist: "Etta Moreau", k: "8B", bpm: 116)
                Between(relation: "Same key, +5.2%", flames: 4, how: "Blend")
                SongLine(pos: "03", slug: "paper-lanterns", title: "Paper Lanterns", artist: "Elodie Fenwright", k: "8B", bpm: 122)
                Between(relation: "Key +1, +1.6%", flames: 3, how: "Echo Out")
                SongLine(pos: "04", slug: "night-ferry", title: "Night Ferry", artist: "Oskar Brandvold", k: "9B", bpm: 124)
                Between(relation: "Relative, 0.0%", flames: 4, how: "Blend")
                SongLine(pos: "05", slug: "glasshouse", title: "Glasshouse", artist: "Mara Lindqvoss", k: "9A", bpm: 124)
                Between(relation: "Key +1, +0.8%", flames: 5, how: "Blend, pads first")
                SongLine(pos: "06", slug: "low-orbit", title: "Low Orbit", artist: "Halcyon Tramway", k: "10A", bpm: 125)
                BetweenUnsaved()
                SongLine(pos: "07", slug: "last-tram-home", title: "Last Tram Home", artist: "Neon Vestry", k: "11A", bpm: 126)
            }.padding(.top, 18)
            Spacer(minLength: 0)
        }.padding(.horizontal, 16).frame(width: 402, height: 874, alignment: .top).clipped().background(night)
    }
}

// MARK: Song page
struct Stat: View { var value: AnyView; var label: String; var source: String? = nil
    var body: some View {
        VStack(spacing: 3) { value.frame(height: 32); Text(label).font(.system(size: 13)).foregroundStyle(ink2); if let s = source { Text(s).font(.system(size: 11)).foregroundStyle(ink2) } }
            .frame(maxWidth: .infinity, alignment: .top)
    }
}
struct Action: View { var glyph: String; var title: String; var goldGlyph = true
    var body: some View {
        VStack(spacing: 6) { Image(systemName: glyph).font(.system(size: 20, weight: .medium)).foregroundStyle(goldGlyph ? gold : ink1); Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(ink1) }
            .frame(maxWidth: .infinity, minHeight: 56)
    }
}
struct MixRow: View { var slug: String; var title: String; var artist: String; var k: String; var bpm: Int; var rel: String; var flames: Int
    var body: some View {
        HStack(spacing: 12) {
            art(slug, 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(ink1)
                Text(artist).font(.system(size: 14)).foregroundStyle(ink2)
                Text(rel).font(.system(size: 13)).foregroundStyle(ink2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 8) { KeyCode(code: k); Text("\(bpm)").font(.system(size: 15).monospacedDigit()).foregroundStyle(ink2).frame(width: 34, alignment: .trailing) }
                Flames(n: flames)
            }
        }.padding(.vertical, 9)
    }
}
struct SongPage: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack { Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(ink1).frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.08))); Spacer()
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(gold).frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.08))) }.padding(.top, 58)
            art("glasshouse", 200).padding(.top, 4)
            Text("Glasshouse").font(.system(size: 24, weight: .bold)).foregroundStyle(ink1).padding(.top, 16)
            Text("Mara Lindqvoss").font(.system(size: 17)).foregroundStyle(ink2).padding(.top, 2)
            Text("Glasshouse, 2026").font(.system(size: 13)).foregroundStyle(ink3)
            HStack(spacing: 0) {
                Action(glyph: "play.fill", title: "Preview")
                Action(glyph: "point.topleft.down.to.point.bottomright.curvepath", title: "Show in Star Map")
                Action(glyph: "music.note", title: "Apple Music")
            }.padding(.top, 18)
            HStack(alignment: .top, spacing: 0) {
                Stat(value: AnyView(KeyCode(code: "9A", size: 26, width: 52).frame(width: 52, alignment: .center)), label: "E minor")
                Stat(value: AnyView(Text("124").font(.system(size: 26, weight: .semibold).monospacedDigit()).foregroundStyle(ink1)), label: "BPM")
                Stat(value: AnyView(HStack(alignment: .lastTextBaseline, spacing: 4) { Text("6").font(.system(size: 26, weight: .semibold).monospacedDigit()).foregroundStyle(ink1)
                    HStack(alignment: .bottom, spacing: 2) { ForEach(0..<10, id: \.self) { i in RoundedRectangle(cornerRadius: 1).fill(i < 6 ? ink1 : ink3.opacity(0.5)).frame(width: 2.5, height: 5 + CGFloat(i) * 1.2) } } }), label: "Energy")
                Stat(value: AnyView(Text("6:41").font(.system(size: 26, weight: .semibold).monospacedDigit()).foregroundStyle(ink1)), label: "Length", source: "From your files")
            }.padding(.top, 22)
            Text("All estimates from the preview").font(.system(size: 12)).foregroundStyle(ink3).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14)
            VStack(alignment: .leading, spacing: 0) {
                Text("Mixes Into").font(.system(size: 20, weight: .bold)).foregroundStyle(ink1) + Text("  2").font(.system(size: 20)).foregroundColor(ink3)
                MixRow(slug: "low-orbit", title: "Low Orbit", artist: "Halcyon Tramway", k: "10A", bpm: 125, rel: "Key +1, +0.8%", flames: 5)
                MixRow(slug: "night-ferry", title: "Night Ferry", artist: "Oskar Brandvold", k: "9B", bpm: 124, rel: "Relative, 0.0%", flames: 4)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 22)
            Spacer(minLength: 0)
        }.padding(.horizontal, 16).frame(width: 402, height: 874, alignment: .top).clipped().background(night)
    }
}

@MainActor func save<V: View>(_ v: V, _ name: String) {
    let r = ImageRenderer(content: v.environment(\.colorScheme, .dark)); r.scale = 3
    let rep = NSBitmapImageRep(cgImage: r.cgImage!); try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out + "/" + name)); print(name)
}
MainActor.assumeIsolated { save(SetPage(), "after-set-page.png"); save(SongPage(), "after-song-page.png") }
