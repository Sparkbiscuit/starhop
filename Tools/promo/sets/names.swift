// A famous set's sky, named: the still from Tools/video/blender/sky.py with a few of the set's song names on it, as
// the social cut names its stars (Tools/video/film: SF Pro Medium beside the star, toward the frame's middle, a soft
// shadow, no plate). The first and last songs of the set first, then the route's other stops in order, each only where
// it sits in clear sky: never on a lit arc or a star, never over another name, never near the frame's edge, never cut.
// A name that has no such place isn't drawn. No logo: the post's reply carries Starhop.
//
//   swiftc -O -o build/promo/set-names Tools/promo/sets/names.swift
//   build/promo/set-names <sky.png> <stars.json> <out.png> [max names, default 8]
//   TITLE="Fred again.. at Boiler Room London, 2022" build/promo/set-names ...   (a title line at the top, see below)
import AppKit
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let a = CommandLine.arguments
guard a.count >= 4 else { fatalError("usage: set-names <sky.png> <stars.json> <out.png> [max]") }
let maxNames = a.count > 4 ? Int(a[4]) ?? 40 : 40
guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil),
      let sky = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("no sky at \(a[1])") }
struct Star: Decodable { let i: Int; let name: String; let key: String; let route: Int?; let x: Double?; let y: Double? }
struct Path: Decodable { let kind: String; let pts: [[Double]] }
struct Stars: Decodable { let res: [Int]; let route: [Int]; let stars: [Star]; let lines: [Path]? }
let data = try! JSONDecoder().decode(Stars.self, from: Data(contentsOf: URL(fileURLWithPath: a[2])))
let W = sky.width, H = sky.height
let k = Double(W) / Double(data.res[0])          // stars.json is in the still's pixels; the sky may be a preview
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: sRGB,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.draw(sky, in: CGRect(x: 0, y: 0, width: W, height: H))
// The sky's brightness, to find clear places (y-down rows from the bitmap).
let buf = ctx.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
func lum(_ x: Int, _ y: Int) -> Double {
    let p = (y * W + x) * 4
    return (0.2126 * Double(buf[p]) + 0.7152 * Double(buf[p + 1]) + 0.0722 * Double(buf[p + 2])) / 255
}
/// How busy a rect of the sky is: its brightest tenth (an arc or a star inside it shows here).
func busy(_ r: CGRect) -> Double {
    var v: [Double] = []
    let x0 = max(0, Int(r.minX)), x1 = min(W - 1, Int(r.maxX)), y0 = max(0, Int(r.minY)), y1 = min(H - 1, Int(r.maxY))
    guard x1 > x0, y1 > y0 else { return 1 }
    for y in stride(from: y0, through: y1, by: 3) { for x in stride(from: x0, through: x1, by: 3) { v.append(lum(x, y)) } }
    v.sort()
    return v[Int(Double(v.count) * 0.9)]
}

let size = 27.0 * Double(W) / 1080                // the film's 26 at 1080 wide, a point up for a still
let font = NSFont.systemFont(ofSize: size, weight: .medium) as CTFont
// The route's other stops a step smaller, so more of them find room (Nick: "more song names if we can fit them");
// never under 24 at 1080 wide, about 9 pt on a phone's feed.
let small = NSFont.systemFont(ofSize: size * 0.89, weight: .medium) as CTFont
let ink = CGColor(srgbRed: 232 / 255, green: 236 / 255, blue: 244 / 255, alpha: 1)
func line(_ s: String, _ f: CTFont = font) -> CTLine { CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: ink])) }
/// A name's ways to be set: one line, or two broken at a word (before a parenthesis first: "Danielle / (smile on my
/// face)"), the second line under the first, both aligned as the placement is.
func layouts(_ name: String) -> [[String]] {
    var out: [[String]] = [[name]]
    let words = name.split(separator: " ").map(String.init)
    guard words.count > 1 else { return out }
    if let p = words.firstIndex(where: { $0.hasPrefix("(") }), p > 0 {
        // A name with a bracketed part breaks only before it: never inside the brackets.
        out.append([words[..<p].joined(separator: " "), words[p...].joined(separator: " ")])
        return out
    }
    var best: [String]?, bestD = Int.max
    for i in 1..<words.count {
        let a = words[..<i].joined(separator: " "), b = words[i...].joined(separator: " ")
        if abs(a.count - b.count) < bestD { bestD = abs(a.count - b.count); best = [a, b] }
    }
    if let b = best, !out.contains(b) { out.append(b) }
    return out
}
/// The name's ink box (combining marks included) with its baseline at `origin`, y-down.
func inkRect(_ l: CTLine, at o: CGPoint) -> CGRect {
    ctx.textPosition = .zero                     // the bounds are measured from the context's text position
    let b = CTLineGetImageBounds(l, ctx)
    return CGRect(x: o.x + b.minX, y: o.y - b.maxY, width: b.width, height: b.height)
}

let margin = 0.06 * Double(W), gap = 0.022 * Double(W), pad = 0.018 * Double(W)
let threshold = Double(ProcessInfo.processInfo.environment["CLEAR"] ?? "0.42") ?? 0.42
let starPts: [CGPoint] = data.stars.compactMap { s in s.x.map { CGPoint(x: $0 * k, y: s.y! * k) } }
// The lines, as points every few pixels along each curve: a name may not lie on any of them.
let linePts: [CGPoint] = {
    var out: [CGPoint] = []
    for path in data.lines ?? [] {
        let q = path.pts.map { CGPoint(x: $0[0] * k, y: $0[1] * k) }
        for (p0, p1) in zip(q, q.dropFirst()) {
            let n = max(1, Int((hypot(p1.x - p0.x, p1.y - p0.y) / 3).rounded(.up)))
            for i in 0...n { let t = Double(i) / Double(n); out.append(CGPoint(x: p0.x + (p1.x - p0.x) * t, y: p0.y + (p1.y - p0.y) * t)) }
        }
    }
    return out
}()
func onALine(_ r: CGRect) -> Bool { linePts.contains { r.contains($0) } }
var placed: [CGRect] = []
var named: [String] = []

// The set's title, when TITLE is given: centred, SF Pro Semibold at 1.5 times a name, in the clear sky at the top. It
// goes in first, so the names keep clear of it. It's the first line people read in a feed, so it never moves onto
// a lit arc; with no clear place at the top, it isn't drawn and the run says so.
if let title = ProcessInfo.processInfo.environment["TITLE"], !title.isEmpty {
    let tsize = size * 1.5
    let tf = NSFont.systemFont(ofSize: tsize, weight: .semibold) as CTFont
    func tline(_ s: String) -> CTLine { CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: tf, .foregroundColor: ink])) }
    func tw(_ s: String) -> Double { CTLineGetTypographicBounds(tline(s), nil, nil, nil) }
    // One line if it fits the frame inside the margins; else two, broken at the word that evens them out most.
    var lines = [title]
    if tw(title) > Double(W) - 2 * margin {
        let words = title.split(separator: " ").map(String.init)
        var best = (Double.infinity, [title])
        for k in 1..<words.count {
            let a = words[..<k].joined(separator: " "), b = words[k...].joined(separator: " ")
            let w = max(tw(a), tw(b))
            if w < best.0 { best = (w, [a, b]) }
        }
        lines = best.1
    }
    let cap = CTFontGetCapHeight(tf), lead = tsize * 1.2
    var put = false
    for frac in stride(from: 0.07, through: 0.2, by: 0.005) {
        var parts: [(CTLine, CGPoint)] = []
        var r = CGRect.null
        for (n, l) in lines.enumerated() {
            let o = CGPoint(x: Double(W) / 2 - tw(l) / 2, y: Double(H) * frac + cap + lead * Double(n))
            parts.append((tline(l), o)); r = r.union(inkRect(tline(l), at: o))
        }
        if r.minX < margin || r.maxX > Double(W) - margin { break }
        if starPts.contains(where: { r.insetBy(dx: -pad, dy: -pad).contains($0) }) { continue }
        if onALine(r.insetBy(dx: -pad / 2, dy: -pad / 2)) { continue }
        if busy(r.insetBy(dx: -pad, dy: -pad)) > threshold { continue }
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -tsize * 0.06), blur: tsize * 0.45, color: CGColor(gray: 0, alpha: 0.75))
        for (l, o) in parts { ctx.textPosition = CGPoint(x: o.x, y: Double(H) - o.y); CTLineDraw(l, ctx) }
        ctx.restoreGState()
        placed.append(r.insetBy(dx: -pad, dy: -pad))
        put = true
        break
    }
    print(put ? "title: \(title)" : "title: no clear place at the top, not drawn")
}
// The order: the set's first and last songs, then its other stops in the set's order.
let routeStars = data.stars.filter { $0.route != nil && $0.x != nil }.sorted { $0.route! < $1.route! }
var order: [Star] = []
if let f = routeStars.first { order.append(f) }
if let l = routeStars.last, l.i != routeStars.first?.i { order.append(l) }
order += routeStars.dropFirst().dropLast()
for s in order where named.count < maxNames {
    if named.contains(s.name) { continue }
    let p = CGPoint(x: s.x! * k, y: s.y! * k)
    let isEnd = s.route == 0 || s.route == routeStars.last?.route
    let f = isEnd ? font : small
    let fsize = CTFontGetSize(f)
    let cap = CTFontGetCapHeight(f), lead = fsize * 1.18
    let toRight = p.x < Double(W) / 2
    var best: (Double, [(CTLine, CGPoint)], CGRect)?
    var why: [String] = []
    for lines in layouts(s.name) {
        let ls = lines.map { line($0, f) }
        let ws = ls.map { CTLineGetTypographicBounds($0, nil, nil, nil) }
        let w = ws.max()!, h = cap + lead * Double(lines.count - 1)
        // Beside the star toward the middle, then away; above and below; and the four diagonals.
        let d = gap * 0.7
        let boxes: [(Double, Double, String)] = [
            (toRight ? p.x + gap : p.x - gap - w, p.y - h / 2, toRight ? "l" : "r"),
            (toRight ? p.x - gap - w : p.x + gap, p.y - h / 2, toRight ? "r" : "l"),
            (p.x - w / 2, p.y - gap - h, "c"), (p.x - w / 2, p.y + gap, "c"),
            (p.x + d, p.y - d - h, "l"), (p.x - d - w, p.y - d - h, "r"),
            (p.x + d, p.y + d, "l"), (p.x - d - w, p.y + d, "r"),
        ]
        for (x0, y0, align) in boxes {
            var parts: [(CTLine, CGPoint)] = []
            var r = CGRect.null
            for (j, l) in ls.enumerated() {
                let x = align == "l" ? x0 : align == "r" ? x0 + w - ws[j] : x0 + (w - ws[j]) / 2
                let o = CGPoint(x: x, y: y0 + cap + lead * Double(j))
                parts.append((l, o)); r = r.union(inkRect(l, at: o))
            }
            if r.minX < margin || r.maxX > Double(W) - margin || r.minY < margin || r.maxY > Double(H) - margin { why.append("edge"); continue }
            if placed.contains(where: { $0.insetBy(dx: -pad, dy: -pad).intersects(r) }) { why.append("name"); continue }
            // No other star under the words (its own sits beside them, outside the box).
            if starPts.contains(where: { r.insetBy(dx: -pad / 3, dy: -pad / 3).contains($0) }) { why.append("star"); continue }
            if onALine(r.insetBy(dx: -pad / 4, dy: -pad / 4)) { why.append("line"); continue }
            let b = busy(r.insetBy(dx: -pad / 3, dy: -pad / 3))
            // The set's first and last songs are its anchors: they may sit on a little more light than the rest.
            if b > threshold * (isEnd ? 1.35 : 1.0) { why.append(String(format: "busy %.2f", b)); continue }
            // One line before two; then the clearest.
            let score = b + (lines.count > 1 ? 0.08 : 0)
            if best == nil || score < best!.0 { best = (score, parts, r) }
        }
    }
    if ProcessInfo.processInfo.environment["WHY"] != nil { print("\(s.name): \(best == nil ? Set(why).sorted().joined(separator: ", ") : "placed")") }
    guard let (_, parts, r) = best else { continue }
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -fsize * 0.06), blur: fsize * 0.45, color: CGColor(gray: 0, alpha: 0.75))
    for (l, o) in parts {
        ctx.textPosition = CGPoint(x: o.x, y: Double(H) - o.y)
        CTLineDraw(l, ctx)
    }
    ctx.restoreGState()
    placed.append(r)
    named.append(s.name)
}
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[3]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
print("named \(named.count) of \(routeStars.count): \(named.joined(separator: " · "))")
