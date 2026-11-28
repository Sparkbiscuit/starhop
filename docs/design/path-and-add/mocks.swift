// Find a Path and Add Songs without template furniture (docs/design/path-and-add.md, 2026-11-28).
// Run: swift docs/design/path-and-add/mocks.swift Tools/storeshots/demo/covers <outdir>. A mock; the spec is path-and-add.md.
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
let good = Color(red: 0x61/255, green: 0xDA/255, blue: 0x92/255)
struct Flames: View { var n: Int; var size: CGFloat = 11
    var body: some View { HStack(spacing: 1.5) { ForEach(0..<n, id: \.self) { _ in Image(systemName: "flame.fill").font(.system(size: size)) } }.foregroundStyle(gold) } }
struct GlassButton: View { var glyph: String; var color: Color = ink1
    var body: some View { Image(systemName: glyph).font(.system(size: 17, weight: .semibold)).foregroundStyle(color).frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.08))) } }

// MARK: Find a Path
let gutter: CGFloat = 26
/// A piece of the path's line in the gutter: key colour into key colour, solid for a saved link, dashed for a new one.
struct Segment: View { var from: Color; var to: Color; var dashed: Bool
    var body: some View {
        Canvas { c, s in
            var p = Path(); p.move(to: CGPoint(x: s.width / 2, y: 0)); p.addLine(to: CGPoint(x: s.width / 2, y: s.height))
            c.stroke(p, with: .linearGradient(Gradient(colors: [from, to]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height)),
                     style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: dashed ? [3, 5] : []))
        }.frame(width: gutter)
    }
}
struct PathStar: View { var k: String; var end: Bool
    var body: some View {
        ZStack {
            if end { Circle().strokeBorder(ink1.opacity(0.9), lineWidth: 1.5).frame(width: 22, height: 22) }
            Circle().fill(key(k)).frame(width: end ? 12 : 10, height: end ? 12 : 10).shadow(color: key(k).opacity(0.9), radius: 5)
        }.frame(width: gutter, height: 24)
    }
}
struct PathSong: View { var end: String? = nil; var title: String; var artist: String; var k: String; var bpm: Int
    var above: (Color, Bool)? = nil; var below: (Color, Bool)? = nil
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                VStack(spacing: 0) {
                    if let a = above { Segment(from: a.0, to: key(k), dashed: a.1) } else { Color.clear.frame(width: gutter) }
                    if let b = below { Segment(from: key(k), to: b.0, dashed: b.1) } else { Color.clear.frame(width: gutter) }
                }
                PathStar(k: k, end: end != nil)
            }.frame(width: gutter)
            VStack(alignment: .leading, spacing: 2) {
                if let end { Text(end.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(0.8).foregroundStyle(ink2) }
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(ink1)
                Text(artist).font(.system(size: 14)).foregroundStyle(ink2)
            }
            Spacer(minLength: 8)
            KeyCode(code: k)
            Text("\(bpm)").font(.system(size: 15).monospacedDigit()).foregroundStyle(ink2).frame(width: 34, alignment: .trailing)
        }.frame(height: end == nil ? 62 : 72)
    }
}
struct PathHop: View { var a: String; var b: String; var saved: Bool; var words: String; var flames: Int = 0
    var body: some View {
        HStack(spacing: 12) {
            Segment(from: key(a), to: key(b), dashed: !saved)
            if saved {
                HStack(spacing: 6) { Text(words).foregroundStyle(ink2); Flames(n: flames) }
            } else {
                (Text("Should work").foregroundColor(good).fontWeight(.semibold) + Text(", \(words)").foregroundColor(ink2))
            }
            Spacer(minLength: 8)
            if !saved { Text("Jot").fontWeight(.semibold).foregroundStyle(gold).frame(minWidth: 44, minHeight: 44) }
        }.font(.system(size: 13)).frame(height: 40)
    }
}
struct BetweenWords: View { var chosen = "3"
    var body: some View {
        HStack(spacing: 0) {
            Text("Songs between").font(.system(size: 13)).foregroundStyle(ink2).padding(.trailing, 10)
            ForEach(["Any", "1", "2", "3", "4"], id: \.self) { w in
                Text(w).font(.system(size: 15, weight: w == chosen ? .semibold : .regular)).foregroundStyle(w == chosen ? ink1 : ink2)
                    .overlay(alignment: .bottom) { if w == chosen { Rectangle().fill(ink1).frame(height: 2).offset(y: 5) } }
                    .frame(minWidth: 28, minHeight: 44)
            }
            Spacer(minLength: 8)
            Text("Another Path").font(.system(size: 15, weight: .semibold)).foregroundStyle(gold)
        }
    }
}
struct PathBody: View {
    var body: some View {
        VStack(spacing: 0) {
            PathSong(end: "From", title: "Paper Lanterns", artist: "Elodie Fenwright", k: "8B", bpm: 122, below: (key("9B"), false))
            PathHop(a: "8B", b: "9B", saved: true, words: "Key +1, +1.6%", flames: 3)
            PathSong(title: "Night Ferry", artist: "Oskar Brandvold", k: "9B", bpm: 124, above: (key("8B"), false), below: (key("9A"), false))
            PathHop(a: "9B", b: "9A", saved: true, words: "Relative, 0.0%", flames: 4)
            PathSong(title: "Glasshouse", artist: "Mara Lindqvoss", k: "9A", bpm: 124, above: (key("9B"), false), below: (key("10A"), true))
            PathHop(a: "9A", b: "10A", saved: false, words: "key +1, +0.8%")
            PathSong(title: "Low Orbit", artist: "Halcyon Tramway", k: "10A", bpm: 125, above: (key("9A"), true), below: (key("11A"), true))
            PathHop(a: "10A", b: "11A", saved: false, words: "key +1, +0.8%")
            PathSong(end: "To", title: "Last Tram Home", artist: "Neon Vestry", k: "11A", bpm: 126, above: (key("10A"), true))
        }
    }
}
struct SaveAsChain: View {
    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) { Image(systemName: "link").font(.system(size: 17, weight: .semibold)); Text("Save as Chain").font(.system(size: 17, weight: .semibold)) }.foregroundStyle(gold)
            Text("5 songs, Paper Lanterns to Last Tram Home").font(.system(size: 13)).foregroundStyle(ink2)
        }.frame(maxWidth: .infinity, minHeight: 64)
    }
}
struct PathPhone: View {
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Find a Path").font(.system(size: 17, weight: .semibold)).foregroundStyle(ink1)
                HStack { GlassButton(glyph: "xmark"); Spacer(); GlassButton(glyph: "point.topleft.down.to.point.bottomright.curvepath", color: gold) }
            }.padding(.top, 62)
            BetweenWords().padding(.top, 14)
            PathBody().padding(.top, 18)
            Spacer(minLength: 0)
            SaveAsChain().padding(.bottom, 30)
        }.padding(.horizontal, 16).frame(width: 402, height: 874, alignment: .top).clipped()
        .background(Color(red: 0x0E/255, green: 0x14/255, blue: 0x20/255).opacity(0.0)).background(night)
    }
}

// MARK: Add Songs
struct Way: Identifiable { let id: String; let glyph: String; let line: String }
let ways = [Way(id: "Jot a Transition", glyph: "square.and.pencil", line: "Start with one mix you know."),
            Way(id: "Add from Apple Music…", glyph: "music.note.list", line: "A playlist’s songs, with BPM and key."),
            Way(id: "Paste Notes…", glyph: "note.text", line: "Lines like “Song A > Song B” become transitions."),
            Way(id: "Import a File…", glyph: "doc", line: "rekordbox, a CSV, a backup or music files.")]
let djay = Way(id: "Import from djay…", glyph: "dial.medium", line: "Your djay library and what you’ve played.")
struct WayRow: View { var way: Way
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: way.glyph).font(.system(size: 20, weight: .medium)).foregroundStyle(gold).frame(width: 30)
            VStack(alignment: .leading, spacing: 3) { Text(way.id).font(.system(size: 17, weight: .semibold)).foregroundStyle(ink1); Text(way.line).font(.system(size: 14)).foregroundStyle(ink2) }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(ink3)
        }.frame(height: 64)
    }
}
struct WaysColumn: View { var mac = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(ways) { WayRow(way: $0) }
            if mac { WayRow(way: djay); Text("Starhop isn’t affiliated with djay or Algoriddim.").font(.system(size: 12)).foregroundStyle(ink2).padding(.leading, 44) }
            HStack(spacing: 10) { Image(systemName: "tray.and.arrow.down").font(.system(size: 15)); Text("Or drop a file anywhere in this window.").font(.system(size: 14)) }
                .foregroundStyle(ink2).frame(maxWidth: .infinity).padding(.top, 36)
        }.frame(width: 420)
    }
}
struct Sidebar: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach([("point.topleft.down.to.point.bottomright.curvepath", "Star Map", ""), ("music.note.list", "Library", "32"), ("lightbulb", "Ideas", "7"), ("plus.circle", "Add Songs", "")], id: \.1) { g, t, n in
                HStack(spacing: 10) { Image(systemName: g).foregroundStyle(gold).frame(width: 22); Text(t).foregroundStyle(ink1); Spacer(); Text(n).foregroundStyle(ink2) }
                    .font(.system(size: 15)).padding(.horizontal, 10).frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: 10).fill(t == "Add Songs" ? Color.white.opacity(0.10) : .clear))
            }
            Text("Sets").font(.system(size: 13, weight: .semibold)).foregroundStyle(ink2).padding(.top, 18).padding(.leading, 10)
            HStack(spacing: 10) { Image(systemName: "square.grid.2x2").foregroundStyle(gold).frame(width: 22); Text("All Sets").foregroundStyle(ink1) }.font(.system(size: 15)).padding(.horizontal, 10).frame(height: 36)
            Spacer()
        }.padding(.top, 70).padding(.horizontal, 10).frame(width: 300)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(red: 0x0E/255, green: 0x14/255, blue: 0x20/255))).padding(8)
    }
}
struct AddSongsIPad: View {
    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            VStack(spacing: 0) {
                Text("Add Songs").font(.system(size: 17, weight: .semibold)).foregroundStyle(ink1).padding(.top, 30)
                Spacer().frame(height: 300)
                WaysColumn()
                Spacer()
            }.frame(maxWidth: .infinity)
        }.frame(width: 834, height: 1210).background(night)
    }
}
struct AddSongsMac: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("Add Songs").font(.system(size: 15, weight: .semibold)).foregroundStyle(ink1).padding(.leading, 28); Spacer() }.frame(height: 52)
            Spacer().frame(height: 150)
            WaysColumn(mac: true)
            Spacer()
        }.frame(width: 980, height: 800).background(night)
    }
}

@MainActor func save<V: View>(_ v: V, _ name: String, _ scale: CGFloat) {
    let r = ImageRenderer(content: v.environment(\.colorScheme, .dark)); r.scale = scale
    let rep = NSBitmapImageRep(cgImage: r.cgImage!); try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out + "/" + name)); print(name)
}
MainActor.assumeIsolated {
    save(PathPhone(), "after-path-iphone.png", 3)
    save(AddSongsIPad(), "after-add-songs-ipad.png", 2)
    save(AddSongsMac(), "after-add-songs-mac.png", 2)
}
