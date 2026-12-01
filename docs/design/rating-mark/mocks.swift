// Rating mark candidates, to replace the flames (2026-11-30). Run: swift docs/design/rating-mark/mocks.swift <outdir>
// Nick: "the flames are quite AI/vibecode-coded everywhere they appear, including in the video". A mock, not app code.
import SwiftUI
import AppKit

let ink1 = Color.white, ink2 = Color(red: 0xC9/255, green: 0xCE/255, blue: 0xD8/255), ink3 = Color(red: 0x6F/255, green: 0x75/255, blue: 0x81/255)
let gold = Color(red: 0xF7/255, green: 0xB8/255, blue: 0x3D/255)
let navy = Color(red: 0x0B/255, green: 0x10/255, blue: 0x1E/255)

enum Mark: CaseIterable { case flames, tally, meter, pips, numeral
    var name: String { switch self { case .flames: "Today: flames"; case .tally: "A. Tally"; case .meter: "B. Meter"; case .pips: "C. Pips"; case .numeral: "D. Numeral" } }
}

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

/// The mark at a cap height `h`: `n` of 5 lit in gold; with `empty`, the unlit ones show (the input).
struct RatingMark: View {
    var mark: Mark; var n: Int; var h: CGFloat; var empty = false; var lit: Color = gold
    var body: some View {
        switch mark {
        case .flames:
            HStack(spacing: h * 0.08) {
                ForEach(0..<(empty ? 5 : n), id: \.self) { i in
                    Image(systemName: i < n ? "flame.fill" : "flame").font(.system(size: h, weight: .semibold)).foregroundStyle(i < n ? lit : ink3)
                }
            }
        case .tally where empty:
            // The input: a finger-wide slot a point, four upright strokes and the gate's diagonal on its own.
            let w = max(1.4, h * 0.14)
            HStack(spacing: 0) {
                ForEach(0..<5, id: \.self) { i in
                    // Unset is a different shape, not only a different colour: a dot where the stroke's foot will be.
                    Group {
                        if i < n { Stroke(slant: i == 4 ? 0.7 : 0.05).fill(lit).frame(width: w, height: h) }
                        else { Circle().fill(ink3).frame(width: w * 1.6, height: w * 1.6).frame(height: h, alignment: .bottom) }
                    }.frame(width: 44, alignment: .center)
                }
            }.padding(.leading, -22 + w / 2)
        case .tally:
            // A jotted tally: a stroke per point; five is the gate, four crossed by the fifth.
            let w = max(1.4, h * 0.14), pitch = h * 0.42
            ZStack(alignment: .leading) {
                HStack(spacing: pitch - w) {
                    ForEach(0..<(empty ? 4 : min(n, 4)), id: \.self) { i in
                        Stroke().fill(i < n ? lit : ink3.opacity(0.55)).frame(width: w, height: h)
                    }
                }
                if n == 5 || empty {
                    Stroke(slant: 1.7).fill(n == 5 ? lit : ink3.opacity(0.55)).frame(width: w, height: h * 0.62).offset(x: (pitch * 3 + w) / 2 - w / 2)
                }
            }.frame(width: pitch * 3 + w + h * 0.25, height: h, alignment: .leading)
        case .meter:
            // A channel meter on its side: five segments, lit from the left.
            HStack(spacing: h * 0.14) {
                ForEach(0..<5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: h * 0.06).fill(i < n ? lit : ink3.opacity(empty ? 0.45 : 0.28)).frame(width: h * 0.5, height: h * 0.26)
                }
            }.frame(height: h)
        case .pips:
            HStack(spacing: h * 0.22) {
                ForEach(0..<5, id: \.self) { i in
                    Circle().fill(i < n ? lit : ink3.opacity(empty ? 0.45 : 0.28)).frame(width: h * 0.36, height: h * 0.36)
                }
            }.frame(height: h)
        case .numeral:
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("\(n)").font(.system(size: h * 1.15, weight: .semibold).monospacedDigit()).foregroundStyle(lit)
                Text("/5").font(.system(size: h * 0.8, weight: .medium).monospacedDigit()).foregroundStyle(ink3)
            }
        }
    }
}

/// A transition row as the song page lists them, the mark in the trailing column.
struct Row: View {
    var mark: Mark; var title: String; var code: String; var codeColour: Color; var bpm: Int; var n: Int
    var body: some View {
        HStack(spacing: 0) {
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(ink1)
            Spacer(minLength: 10)
            Text(code).font(.system(size: 15, weight: .semibold).monospacedDigit()).foregroundStyle(codeColour).frame(width: 34, alignment: .trailing)
            Text("\(bpm)").font(.system(size: 15).monospacedDigit()).foregroundStyle(ink2).frame(width: 40, alignment: .trailing)
            RatingMark(mark: mark, n: n, h: 12).frame(width: 66, alignment: .trailing)
        }.frame(height: 40)
    }
}

struct Column: View {
    var mark: Mark
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(mark.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(mark == .flames ? ink3 : ink1).padding(.bottom, 14)
            // The input, as Jot a Transition and the editor set it.
            Text("How it went").font(.system(size: 13, weight: .medium)).foregroundStyle(ink3).padding(.bottom, 6)
            RatingMark(mark: mark, n: 4, h: 26, empty: true).frame(height: 44, alignment: .leading).padding(.bottom, 18)
            Text("Saved transitions").font(.system(size: 13, weight: .medium)).foregroundStyle(ink3)
            Row(mark: mark, title: "Glasshouse", code: "9A", codeColour: Color(red: 0.72, green: 0.62, blue: 1), bpm: 124, n: 5)
            Row(mark: mark, title: "Low Orbit", code: "10A", codeColour: Color(red: 0.45, green: 0.66, blue: 1), bpm: 125, n: 3)
            Row(mark: mark, title: "Golden Mile", code: "7B", codeColour: Color(red: 1, green: 0.62, blue: 0.78), bpm: 120, n: 1)
            Text("On the map's edge label").font(.system(size: 13, weight: .medium)).foregroundStyle(ink3).padding(.top, 14).padding(.bottom, 6)
            HStack(spacing: 6) {
                Text("Night Ferry").font(.system(size: 11, weight: .semibold)).foregroundStyle(ink2)
                if mark == .flames { HStack(spacing: 2) { Image(systemName: "flame.fill").font(.system(size: 10)).foregroundStyle(gold); Text("3").font(.system(size: 11, weight: .semibold)).foregroundStyle(ink2) } }
                else { RatingMark(mark: mark, n: 3, h: 9) }
            }
            Text("Every value, list size").font(.system(size: 13, weight: .medium)).foregroundStyle(ink3).padding(.top, 16).padding(.bottom, 6)
            VStack(alignment: .leading, spacing: 8) { ForEach(1...5, id: \.self) { RatingMark(mark: mark, n: $0, h: 12) } }
        }.padding(22).frame(width: 300, alignment: .topLeading)
    }
}

struct Sheet: View {
    var body: some View {
        HStack(alignment: .top, spacing: 0) { ForEach(Mark.allCases, id: \.self) { Column(mark: $0) } }.background(navy)
    }
}

@MainActor func save<V: View>(_ v: V, _ name: String, scale: CGFloat, dir: String) {
    let r = ImageRenderer(content: v.environment(\.colorScheme, .dark)); r.scale = scale
    guard let cg = r.cgImage else { print("fail", name); return }
    try! NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir + "/" + name))
    print(name, cg.width, cg.height)
}
let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
MainActor.assumeIsolated { save(Sheet(), "candidates.png", scale: 2, dir: dir) }
