// A famous set's tracklist slide (docs/marketing/playbook/skies.md: slide 2 of the Instagram carousel): the set's songs
// in order, numbered, in the film's type, straight on a dimmed, softened crop of the same sky. Every title whole: one
// too wide for its column wraps under itself, never "…". One column up to 14 songs, else two, filled down then across.
// The type steps down from 30 to 22 px (at 1080 wide) until the list fits above the bottom margin; if it still doesn't,
// the run fails rather than cut a song.
//
//   swiftc -O -o build/promo/set-tracklist Tools/promo/sets/tracklist.swift
//   build/promo/set-tracklist <sky.png> <crate json> "<title>" <out.png> [set csv]
// With the set's CSV (make_set.py's input), a row's version column is added in brackets ("Lights Out (DnB edit)"), so
// an edit the set played reads as itself; the sky keeps one star per song.
import AppKit
import CoreImage
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let a = CommandLine.arguments
guard a.count == 5 || a.count == 6 else { fatalError("usage: set-tracklist <sky.png> <crate json> <title> <out.png> [set csv]") }
guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil),
      let sky = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("no sky") }
struct Crate: Decodable {
    struct Track: Decodable { let id: String; let title: String; let artist: String? }
    struct Item: Decodable { let trackId: String }
    struct SetList: Decodable { let items: [Item] }
    let tracks: [Track]
    let sets: [SetList]
}
let crate = try! JSONDecoder().decode(Crate.self, from: Data(contentsOf: URL(fileURLWithPath: a[2])))
let byID = Dictionary(uniqueKeysWithValues: crate.tracks.map { ($0.id, $0) })
var titles = crate.sets[0].items.compactMap { byID[$0.trackId]?.title }
/// The CSV's rows in order: each row's version, from the header's column names (quoted fields handled).
func csvVersions(_ path: String) -> [String] {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return [] }
    func fields(_ line: String) -> [String] {
        var out: [String] = [], cur = "", quoted = false
        for ch in line {
            if ch == "\"" { quoted.toggle() } else if ch == "," && !quoted { out.append(cur); cur = "" } else { cur.append(ch) }
        }
        out.append(cur)
        return out
    }
    let rows = text.split(separator: "\n").map(String.init).filter { !$0.hasPrefix("#") && !$0.isEmpty }
    guard let header = rows.first.map(fields), let v = header.firstIndex(of: "version") else { return [] }
    return rows.dropFirst().map { let f = fields($0); return v < f.count ? f[v].trimmingCharacters(in: .whitespaces) : "" }
}
if a.count == 6 {
    let versions = csvVersions(a[5])
    if versions.count == titles.count {
        titles = zip(titles, versions).map { $1.isEmpty ? $0 : "\($0) (\($1))" }
    } else {
        print("the CSV has \(versions.count) rows and the set \(titles.count): versions left off")
    }
}
struct Row { let title: String }
let songs = titles.map(Row.init)
let W = sky.width, H = sky.height, Wd = Double(W), Hd = Double(H), u = Wd / 1080
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: sRGB,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

// The sky, softened and dimmed to 35%, so the list reads on it and the picture is still the same night.
let ci = CIImage(cgImage: sky).clampedToExtent().applyingGaussianBlur(sigma: 14 * u).cropped(to: CGRect(x: 0, y: 0, width: Wd, height: Hd))
let soft = CIContext().createCGImage(ci, from: CGRect(x: 0, y: 0, width: Wd, height: Hd))!
ctx.draw(soft, in: CGRect(x: 0, y: 0, width: Wd, height: Hd))
ctx.setFillColor(CGColor(srgbRed: 3 / 255, green: 5 / 255, blue: 11 / 255, alpha: 0.65))
ctx.fill(CGRect(x: 0, y: 0, width: Wd, height: Hd))

let ink1 = CGColor(srgbRed: 232 / 255, green: 236 / 255, blue: 244 / 255, alpha: 1)
let ink2 = CGColor(srgbRed: 165 / 255, green: 171 / 255, blue: 184 / 255, alpha: 1)
func draw(_ s: String, _ f: CTFont, _ c: CGColor, x: Double, baseline y: Double) {
    let l = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c]))
    ctx.textPosition = CGPoint(x: x, y: Hd - y)
    CTLineDraw(l, ctx)
}
func width(_ s: String, _ f: CTFont) -> Double {
    CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: f])), nil, nil, nil)
}
/// Words into lines no wider than `w`; a single word wider than `w` stands alone (never cut).
func wrap(_ s: String, _ f: CTFont, _ w: Double) -> [String] {
    var out: [String] = [], cur = ""
    for word in s.split(separator: " ").map(String.init) {
        let t = cur.isEmpty ? word : cur + " " + word
        if width(t, f) <= w || cur.isEmpty { cur = t } else { out.append(cur); cur = word }
    }
    if !cur.isEmpty { out.append(cur) }
    return out
}

let margin = 72 * u, top = 150 * u, bottom = Hd - 96 * u
// The title, as on the sky.
let tf = NSFont.systemFont(ofSize: 40 * u, weight: .semibold) as CTFont
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -2 * u), blur: 14 * u, color: CGColor(gray: 0, alpha: 0.6))
let titleLines = wrap(a[3], tf, Wd - 2 * margin)
for (i, l) in titleLines.enumerated() { draw(l, tf, ink1, x: (Wd - width(l, tf)) / 2, baseline: top - 40 * u + Double(i) * 48 * u) }
ctx.restoreGState()
let listTop = top + Double(titleLines.count - 1) * 48 * u + 56 * u

let columns = songs.count > 14 ? 2 : 1
let gutter = 44 * u
let colW = (Wd - 2 * margin - Double(columns - 1) * gutter) / Double(columns)
var fitted: (CTFont, CTFont, Double, [[String]])?
for px in stride(from: 30.0, through: 22.0, by: -1.0) {
    let f = NSFont.systemFont(ofSize: px * u, weight: .medium) as CTFont
    let nf = NSFont.monospacedDigitSystemFont(ofSize: px * u, weight: .regular) as CTFont
    let numW = width("00", nf) + 14 * u
    let lead = px * u * 1.22, gapRow = px * u * 0.5
    let blocks = songs.map { wrap($0.title, f, colW - numW) }
    // Fill down then across: split where the columns' heights are most even.
    let heights = blocks.map { Double($0.count) * lead + gapRow }
    var split = blocks.count
    if columns == 2 {
        var best = Double.infinity
        for k in 1..<blocks.count {
            let h = max(heights[..<k].reduce(0, +), heights[k...].reduce(0, +))
            if h < best { best = h; split = k }
        }
    }
    let tallest = columns == 2 ? max(heights[..<split].reduce(0, +), heights[split...].reduce(0, +)) : heights.reduce(0, +)
    if listTop + tallest <= bottom { fitted = (f, nf, numW, blocks); break }
}
guard let (f, nf, numW, blocks) = fitted else { fatalError("the list doesn't fit at 22 px: split it across two slides") }
let px = CTFontGetSize(f), lead = px * 1.22, gapRow = px * 0.5
let heights = blocks.map { Double($0.count) * lead + gapRow }
var split = blocks.count
if columns == 2 {
    var best = Double.infinity
    for k in 1..<blocks.count {
        let h = max(heights[..<k].reduce(0, +), heights[k...].reduce(0, +))
        if h < best { best = h; split = k }
    }
}
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -1 * u), blur: 8 * u, color: CGColor(gray: 0, alpha: 0.55))
var y = listTop + px
for (i, lines) in blocks.enumerated() {
    let col = i < split ? 0 : 1
    if i == split { y = listTop + px }
    let x = margin + Double(col) * (colW + gutter)
    let n = String(format: "%02d", i + 1)
    draw(n, nf, ink2, x: x + width("00", nf) - width(n, nf), baseline: y)
    for (j, l) in lines.enumerated() { draw(l, f, ink1, x: x + numW, baseline: y + Double(j) * lead) }
    y += Double(lines.count) * lead + gapRow
}
ctx.restoreGState()
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[4]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
print("\(songs.count) songs, \(columns) column(s), \(Int(px / u)) px: \(a[4])")
