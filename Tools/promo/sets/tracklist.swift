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
    // Any line ending: in Swift "\r\n" is one Character, so splitting on "\n" alone misses a Windows line.
    let rows = text.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.hasPrefix("#") && !$0.isEmpty }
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
let ink1 = CGColor(srgbRed: 232 / 255, green: 236 / 255, blue: 244 / 255, alpha: 1)
let ink2 = CGColor(srgbRed: 165 / 255, green: 171 / 255, blue: 184 / 255, alpha: 1)
// The sky, softened and dimmed, so the list reads on it and the picture is still the same night.
let soft: CGImage = {
    let ci = CIImage(cgImage: sky).clampedToExtent().applyingGaussianBlur(sigma: 14 * u).cropped(to: CGRect(x: 0, y: 0, width: Wd, height: Hd))
    return CIContext().createCGImage(ci, from: CGRect(x: 0, y: 0, width: Wd, height: Hd))!
}()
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
let tf = NSFont.systemFont(ofSize: 40 * u, weight: .semibold) as CTFont
/// The title as the sky sets it: one line if it fits, else two broken at the word that evens them out most.
let titleLines: [String] = {
    let t = a[3]
    guard width(t, tf) > Wd - 2 * margin else { return [t] }
    let words = t.split(separator: " ").map(String.init)
    var best = (Double.infinity, wrap(t, tf, Wd - 2 * margin))
    for k in 1..<words.count {
        let x = words[..<k].joined(separator: " "), y = words[k...].joined(separator: " ")
        let w = max(width(x, tf), width(y, tf))
        if w <= Wd - 2 * margin && w < best.0 { best = (w, [x, y]) }
    }
    return best.1
}()
let listTop = top + Double(titleLines.count - 1) * 48 * u + 56 * u

struct Fit { let f: CTFont; let nf: CTFont; let numW: Double; let blocks: [[String]]; let split: Int; let columns: Int }
/// The rows at the largest size from 30 px down to `smallest` that fits, in one column up to 14 rows, else two.
func fit(_ rows: ArraySlice<Row>, smallest: Double) -> Fit? {
    let columns = rows.count > 14 ? 2 : 1
    let colW = (Wd - 2 * margin - Double(columns - 1) * 44 * u) / Double(columns)
    for px in stride(from: 30.0, through: smallest, by: -1.0) {
        let f = NSFont.systemFont(ofSize: px * u, weight: .medium) as CTFont
        let nf = NSFont.monospacedDigitSystemFont(ofSize: px * u, weight: .regular) as CTFont
        let numW = width("00", nf) + 14 * u
        let lead = px * u * 1.22, gapRow = px * u * 0.5
        let blocks = rows.map { wrap($0.title, f, colW - numW) }
        let heights = blocks.map { Double($0.count) * lead + gapRow }
        // Fill down then across: split where the columns' heights are most even.
        var split = blocks.count, tallest = heights.reduce(0, +)
        if columns == 2 {
            tallest = .infinity
            for k in 1..<blocks.count {
                let h = max(heights[..<k].reduce(0, +), heights[k...].reduce(0, +))
                if h < tallest { tallest = h; split = k }
            }
        }
        if listTop + tallest <= bottom { return Fit(f: f, nf: nf, numW: numW, blocks: blocks, split: split, columns: columns) }
    }
    return nil
}
func page(_ fitted: Fit, first: Int, out: String) {
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(soft, in: CGRect(x: 0, y: 0, width: Wd, height: Hd))
    ctx.setFillColor(CGColor(srgbRed: 3 / 255, green: 5 / 255, blue: 11 / 255, alpha: 0.65))
    ctx.fill(CGRect(x: 0, y: 0, width: Wd, height: Hd))
    func draw(_ s: String, _ f: CTFont, _ c: CGColor, x: Double, baseline y: Double) {
        let l = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c]))
        ctx.textPosition = CGPoint(x: x, y: Hd - y)
        CTLineDraw(l, ctx)
    }
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2 * u), blur: 14 * u, color: CGColor(gray: 0, alpha: 0.6))
    for (i, l) in titleLines.enumerated() { draw(l, tf, ink1, x: (Wd - width(l, tf)) / 2, baseline: top - 40 * u + Double(i) * 48 * u) }
    ctx.restoreGState()
    let px = CTFontGetSize(fitted.f), lead = px * 1.22, gapRow = px * 0.5
    let colW = (Wd - 2 * margin - Double(fitted.columns - 1) * 44 * u) / Double(fitted.columns)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -1 * u), blur: 8 * u, color: CGColor(gray: 0, alpha: 0.55))
    var y = listTop + px
    for (i, lines) in fitted.blocks.enumerated() {
        let col = i < fitted.split ? 0 : 1
        if i == fitted.split { y = listTop + px }
        let x = margin + Double(col) * (colW + 44 * u)
        let n = String(format: "%02d", first + i)
        draw(n, fitted.nf, ink2, x: x + width("00", fitted.nf) - width(n, fitted.nf), baseline: y)
        for (j, l) in lines.enumerated() { draw(l, fitted.f, ink1, x: x + fitted.numW, baseline: y + Double(j) * lead) }
        y += Double(lines.count) * lead + gapRow
    }
    ctx.restoreGState()
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print("\(fitted.blocks.count) songs from \(first), \(fitted.columns) column(s), \(Int(px / u)) px: \(out)")
}

// One slide if the whole set fits at 24 px or more; else two or three, split evenly, numbered straight through
// (<out>-1.png, -2.png...). Never under 22 px, never a title cut.
var done = false
for pages in 1...3 where !done {
    let per = Int((Double(songs.count) / Double(pages)).rounded(.up))
    let chunks = stride(from: 0, to: songs.count, by: per).map { songs[$0..<min($0 + per, songs.count)] }
    let fits = chunks.map { fit($0, smallest: pages == 3 ? 22 : 24) }
    guard fits.allSatisfy({ $0 != nil }) else { continue }
    let base = a[4].hasSuffix(".png") ? String(a[4].dropLast(4)) : a[4]
    for (k, (chunk, f)) in zip(chunks, fits).enumerated() {
        page(f!, first: chunk.startIndex + 1, out: pages == 1 ? a[4] : "\(base)-\(k + 1).png")
    }
    done = true
}
if !done { fatalError("the set doesn't fit three slides at 22 px") }
