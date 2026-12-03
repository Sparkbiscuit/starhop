// A famous set's sky, named: the still from Tools/video/blender/sky.py with a few of the set's song names on it, as
// the social cut names its stars (Tools/video/film: SF Pro Medium beside the star, toward the frame's middle, a soft
// shadow, no plate). The first and last songs of the set first, then the route's other stops in order, each only where
// it sits in clear sky: never on a lit arc or a star, never over another name, never near the frame's edge, never cut.
// A name that has no such place isn't drawn. No logo: the post's reply carries Starhop.
//
//   swiftc -O -o build/promo/set-names Tools/promo/sets/names.swift
//   build/promo/set-names <sky.png> <stars.json> <out.png> [max names, default 8]
//   TITLE="Fred again.. at Boiler Room London, 2022" build/promo/set-names ...   (a title line at the top, see below)
//   SUBTITLE="Alexandra Palace, London, 27 Feb 2026" CREDIT="visualized with Starhop" CAPTION="..." ...
//   (under the title: a grey line, a quiet grey credit, then a caption)
// With forks in stars.json (set_sky.py --forks), each fork is named first and wins over the route's other names: its
// song, then each night's next song with the night under it in small grey type. Those may sit on the crate's faint
// threads, never on a lit line. The route's other stops then take what room is left, in grey.
//   FORK_ENDS=featured: only the featured night's next songs are named (the whole sky, where the others won't fit);
//   FORK_ENDS=night: the other nights' next songs show their night alone. STARCLEAR=<px at 1080>: a close-up's wide
//   halos. WHYFORK="<name>": why that fork name found no place.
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
struct Fork: Decodable { struct End: Decodable { let i: Int; let nights: [String] }; let hub: Int; let ends: [End] }
struct Stars: Decodable { let res: [Int]; let route: [Int]; let stars: [Star]; let lines: [Path]?; let forks: [Fork]? }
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
let ink2 = CGColor(srgbRed: 165 / 255, green: 171 / 255, blue: 184 / 255, alpha: 1)
func line(_ s: String, _ f: CTFont = font, _ c: CGColor = ink) -> CTLine { CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c])) }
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
func points(_ kinds: Set<String>?) -> [CGPoint] {
    var out: [CGPoint] = []
    for path in data.lines ?? [] where kinds?.contains(path.kind) ?? true {
        let q = path.pts.map { CGPoint(x: $0[0] * k, y: $0[1] * k) }
        for (p0, p1) in zip(q, q.dropFirst()) {
            let n = max(1, Int((hypot(p1.x - p0.x, p1.y - p0.y) / 3).rounded(.up)))
            for i in 0...n { let t = Double(i) / Double(n); out.append(CGPoint(x: p0.x + (p1.x - p0.x) * t, y: p0.y + (p1.y - p0.y) * t)) }
        }
    }
    return out
}
let linePts = points(nil), litPts = points(["route", "fork"]), trailPts = points(["route", "fork", "trail"])
func onALine(_ r: CGRect) -> Bool { linePts.contains { r.contains($0) } }
func onALitLine(_ r: CGRect) -> Bool { litPts.contains { r.contains($0) } }
func onTheRoute(_ r: CGRect) -> Bool { trailPts.contains { r.contains($0) } }
let forkPts: [CGPoint] = data.stars.compactMap { s in
    guard let x = s.x, Set((data.forks ?? []).flatMap { [$0.hub] + $0.ends.map(\.i) }).contains(s.i) else { return nil }
    return CGPoint(x: x * k, y: s.y! * k)
}
let hasForks = data.forks?.isEmpty == false
// The stars a fork's name may never cover: the route's and the forks'. The crate's own, dimmed under the forks, a name
// may cross as a last resort.
let forkStars = Set((data.forks ?? []).flatMap { [$0.hub] + $0.ends.map(\.i) })
let litStarPts: [CGPoint] = data.stars.compactMap { s in
    guard let x = s.x, s.route != nil || forkStars.contains(s.i) else { return nil }
    return CGPoint(x: x * k, y: s.y! * k)
}
// A close-up's stars wear wide halos: STARCLEAR (pixels at 1080 wide) keeps the words that much further off a star.
let starClear = (Double(ProcessInfo.processInfo.environment["STARCLEAR"] ?? "0") ?? 0) * Double(W) / 1080
var placed: [CGRect] = []
var named: [String] = []

// The set's title, when TITLE is given: centred, SF Pro Semibold at 1.5 times a name, in the clear sky at the top. It
// goes in first, so the names keep clear of it. It's the first line people read in a feed, so it never moves onto
// a lit arc; with no clear place at the top, it isn't drawn and the run says so.
if let title = ProcessInfo.processInfo.environment["TITLE"], !title.isEmpty {
    let env = ProcessInfo.processInfo.environment
    let tsize = size * 1.5
    let tf = NSFont.systemFont(ofSize: tsize, weight: .semibold) as CTFont
    func tw(_ s: String, _ f: CTFont) -> Double { CTLineGetTypographicBounds(line(s, f), nil, nil, nil) }
    /// One line if it fits the frame inside the margins; else two (or, for the caption, three), broken where the
    /// lines come out most even.
    func balanced(_ text: String, _ f: CTFont, upTo most: Int = 2) -> [String] {
        let room = Double(W) - 2 * margin
        if tw(text, f) <= room { return [text] }
        let words = text.split(separator: " ").map(String.init)
        var best = (Double.infinity, [text])
        for k in 1..<words.count {
            let a = words[..<k].joined(separator: " "), b = words[k...].joined(separator: " ")
            let w = max(tw(a, f), tw(b, f))
            if w < best.0 && (w <= room || most == 2) { best = (w, [a, b]) }
        }
        if best.0 <= room || most < 3 { return best.1 }
        for i in 1..<words.count { for j in (i + 1)..<words.count {
            let parts = [words[..<i], words[i..<j], words[j...]].map { $0.joined(separator: " ") }
            let w = parts.map { tw($0, f) }.max()!
            if w < best.0 { best = (w, parts) }
        } }
        return best.1
    }
    // The block, top down: the title in Semibold at 1.5 times a name; the subtitle in grey at a name's size; the caption
    // a step up from a name, set apart by a line's space. Each line centred.
    struct Row { let text: String; let font: CTFont; let colour: CGColor; let advance: Double }
    var rows: [Row] = balanced(title, tf).map { Row(text: $0, font: tf, colour: ink, advance: tsize * 1.2) }
    if let sub = env["SUBTITLE"], !sub.isEmpty {
        let sf = NSFont.systemFont(ofSize: size * 1.05, weight: .regular) as CTFont
        rows += balanced(sub, sf).enumerated().map { Row(text: $1, font: sf, colour: ink2, advance: size * ($0 == 0 ? 1.55 : 1.3)) }
    }
    // CREDIT: a quiet line under the subtitle, in its grey and size, set a little apart ("visualized with Starhop").
    if let credit = env["CREDIT"], !credit.isEmpty {
        let cf = NSFont.systemFont(ofSize: size * 1.05, weight: .regular) as CTFont
        rows += balanced(credit, cf).enumerated().map { Row(text: $1, font: cf, colour: ink2, advance: size * ($0 == 0 ? 1.75 : 1.3)) }
    }
    if let cap = env["CAPTION"], !cap.isEmpty {
        let cf = NSFont.systemFont(ofSize: size * 1.15, weight: .medium) as CTFont
        rows += balanced(cap, cf, upTo: 3).enumerated().map { Row(text: $1, font: cf, colour: ink, advance: size * ($0 == 0 ? 2.3 : 1.4)) }
    }
    let first = CTFontGetCapHeight(tf)
    var put = false
    // A title alone starts where the first skies had it; a block with a caption starts higher to leave the chart room.
    for frac in stride(from: rows.count > balanced(title, tf).count ? 0.05 : 0.07, through: 0.2, by: 0.005) {
        var parts: [(CTLine, CGPoint)] = []
        var r = CGRect.null
        var y = Double(H) * frac + first
        for (n, row) in rows.enumerated() {
            if n > 0 { y += row.advance }
            let l = line(row.text, row.font, row.colour)
            let o = CGPoint(x: Double(W) / 2 - tw(row.text, row.font) / 2, y: y)
            parts.append((l, o)); r = r.union(inkRect(l, at: o))
        }
        if r.minX < margin || r.maxX > Double(W) - margin { break }
        if starPts.contains(where: { r.insetBy(dx: -pad, dy: -pad).contains($0) }) { continue }
        // With forks (a close-up most of all) the crate's faint threads may run behind it; never a lit line.
        if hasForks ? onTheRoute(r.insetBy(dx: -pad / 2, dy: -pad / 2)) : onALine(r.insetBy(dx: -pad / 2, dy: -pad / 2)) { continue }
        if busy(r.insetBy(dx: -pad, dy: -pad)) > threshold { continue }
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -tsize * 0.06), blur: tsize * 0.45, color: CGColor(gray: 0, alpha: 0.75))
        for (l, o) in parts { ctx.textPosition = CGPoint(x: o.x, y: Double(H) - o.y); CTLineDraw(l, ctx) }
        ctx.restoreGState()
        placed.append(r.insetBy(dx: -pad, dy: -pad))
        put = true
        break
    }
    print(put ? "title: \(rows.map(\.text).joined(separator: " / "))" : "title: no clear place at the top, not drawn")
}

// The forks, before anything else on the chart: each song, then each night's next song with the night under it.
// A fork's names may sit on the crate's faint threads (never on a lit line) and a little further out than a route
// name, and on a little more light; a name that still finds no place is reported, so the slide isn't sent short.
let fork = NSFont.systemFont(ofSize: size * 0.95, weight: .medium) as CTFont
let night = NSFont.systemFont(ofSize: size * 0.85, weight: .regular) as CTFont
// The song a fork leaves from, a weight up from its next songs.
let hubFont = NSFont.systemFont(ofSize: size, weight: .semibold) as CTFont
var unplaced: [String] = [], nightOnly: [String] = []
func place(_ s: Star, rows: [[(String, CTFont, CGColor)]], loose: Bool) -> Bool {
    let p = CGPoint(x: s.x! * k, y: s.y! * k)
    let toRight = p.x < Double(W) / 2
    var best: (Double, [(CTLine, CGPoint)], CGRect)?
    // Clear sky first; then over the crate's faint threads; then over the dimmed route. Never a lit line.
    for stage in (loose ? [0, 1, 2, 3, 4] : [0]) where best == nil {
    for lines in rows {
        let ls = lines.map { line($0.0, $0.1, $0.2) }
        let ws = ls.map { CTLineGetTypographicBounds($0, nil, nil, nil) }
        let w = ws.max()!
        let cap = CTFontGetCapHeight(lines[0].1)
        // Each line's baseline under the last: a name's leading, a little more before the night.
        var ys: [Double] = [0]
        for j in lines.indices.dropFirst() {
            ys.append(ys[j - 1] + CTFontGetSize(lines[j].1) * (lines[j].2 == ink2 ? 1.32 : 1.18))
        }
        let h = cap + ys.last!
        for (m, step) in (loose ? (stage >= 3 ? [1.0, 1.6, 2.3] : [1.0, 1.6]) : [1.0]).enumerated() {
            let g = gap * step, d = gap * 0.7 * step
            var boxes: [(Double, Double, String)] = [
                (toRight ? p.x + g : p.x - g - w, p.y - h / 2, toRight ? "l" : "r"),
                (toRight ? p.x - g - w : p.x + g, p.y - h / 2, toRight ? "r" : "l"),
                (p.x - w / 2, p.y - g - h, "c"), (p.x - w / 2, p.y + g, "c"),
                (p.x + d, p.y - d - h, "l"), (p.x - d - w, p.y - d - h, "r"),
                (p.x + d, p.y + d, "l"), (p.x - d - w, p.y + d, "r"),
            ]
            // A fork's name in a crowd also tries every 22.5 degrees round its star, its near edge the same distance off.
            if stage >= 2 {
                for n in 0..<16 {
                    let t = Double(n) * .pi / 8, cx = cos(t), cy = sin(t)
                    let mx = p.x + cx * g + (cx > 0.2 ? 0 : cx < -0.2 ? -w : -w / 2 + cx * w / 2)
                    let my = p.y + cy * g + (cy > 0.2 ? 0 : cy < -0.2 ? -h : -h / 2 + cy * h / 2)
                    boxes.append((mx, my, cx > 0.2 ? "l" : cx < -0.2 ? "r" : "c"))
                }
            }
            for (x0, y0, align) in boxes {
                var parts: [(CTLine, CGPoint)] = []
                var r = CGRect.null
                for (j, l) in ls.enumerated() {
                    let x = align == "l" ? x0 : align == "r" ? x0 + w - ws[j] : x0 + (w - ws[j]) / 2
                    let o = CGPoint(x: x, y: y0 + cap + ys[j])
                    parts.append((l, o)); r = r.union(inkRect(l, at: o))
                }
                let dbg = ProcessInfo.processInfo.environment["WHYFORK"] == s.name
                func no(_ w: String) { if dbg { print("  \(s.name) s\(stage) m\(m) \(lines.count)L @\(Int(x0)),\(Int(y0)): \(w)") } }
                if r.minX < margin || r.maxX > Double(W) - margin || r.minY < margin || r.maxY > Double(H) - margin { no("edge"); continue }
                if placed.contains(where: { $0.insetBy(dx: -pad, dy: -pad).intersects(r) }) { no("name"); continue }
                // Stage 4, the last: in a crowd of the route's dimmed stars, only the forks' own stars stay clear.
                if (stage < 3 ? starPts : stage == 3 ? litStarPts : forkPts).contains(where: { r.insetBy(dx: -pad / 3 - starClear, dy: -pad / 3 - starClear).contains($0) }) { no("star"); continue }
                let lr = r.insetBy(dx: -pad / 4, dy: -pad / 4)
                if stage == 0 ? onALine(lr) : stage == 1 ? onTheRoute(lr) : onALitLine(lr) { no("line"); continue }
                let b = busy(r.insetBy(dx: -pad / 3, dy: -pad / 3))
                // Last resort, a fork's name may sit on the core's haze; its shadow carries it.
                if b > threshold * (loose ? (stage >= 3 ? 1.85 : 1.35) : 1.0) { no(String(format: "busy %.2f", b)); continue }
                // A fork's name sits nearer its own star than any other fork's, so it can't be read as another's.
                if loose {
                    func dist(_ q: CGPoint) -> Double { hypot(max(r.minX - q.x, 0, q.x - r.maxX), max(r.minY - q.y, 0, q.y - r.maxY)) }
                    let own = dist(p)
                    if forkPts.contains(where: { $0 != p && dist($0) < own + gap * 0.5 }) { no("nearer another fork"); continue }
                }
                // Nearest first, one line before two, then the clearest.
                let score = b + (lines.count > (lines.last!.2 == ink2 ? 2 : 1) ? 0.08 : 0) + Double(m) * 0.12
                if best == nil || score < best!.0 { best = (score, parts, r) }
            }
        }
    }
    }
    guard let (_, parts, r) = best else { return false }
    ctx.saveGState()
    let fsize = CTFontGetSize(rows[0][0].1)
    ctx.setShadow(offset: CGSize(width: 0, height: -fsize * 0.06), blur: fsize * 0.45, color: CGColor(gray: 0, alpha: 0.75))
    for (l, o) in parts { ctx.textPosition = CGPoint(x: o.x, y: Double(H) - o.y); CTLineDraw(l, ctx) }
    ctx.restoreGState()
    placed.append(r)
    named.append(s.name)
    return true
}
if let forks = data.forks, !forks.isEmpty {
    let byIndex = Dictionary(uniqueKeysWithValues: data.stars.map { ($0.i, $0) })
    func label(_ i: Int, nights: [String]?) {
        guard let s = byIndex[i], s.x != nil, !named.contains(s.name) else { return }
        let f = nights == nil ? hubFont : fork
        var rows = layouts(s.name).map { $0.map { ($0, f, ink) } }
        // With FORK_ENDS=featured the caption says which night the named endings are; the night line would only repeat it.
        if let nights, ProcessInfo.processInfo.environment["FORK_ENDS"] != "featured" {
            let n = nights.count > 1 ? nights.dropLast().joined(separator: ", ") + " and " + nights.last! : nights[0]
            rows = rows.map { $0 + [(n, night, ink2)] }
        }
        // FORK_ENDS=featured: on the whole sky only the featured night's next songs are named (they carry the story);
        // the other nights' lines stay lit, unnamed, and the close-up names them all. FORK_ENDS=night names their night.
        let featured = data.forks!.first!.ends.first!.nights.first!
        if let nights, !nights.contains(featured), ProcessInfo.processInfo.environment["FORK_ENDS"] == "featured" { return }
        if let nights, !nights.contains(featured), ProcessInfo.processInfo.environment["FORK_ENDS"] == "night" {
            let n = nights.count > 1 ? nights.dropLast().joined(separator: ", ") + " and " + nights.last! : nights[0]
            if place(s, rows: [[(n, fork, ink2)]], loose: true) { named.removeLast(); nightOnly.append(s.name) } else { unplaced.append(s.name) }
            return
        }
        if place(s, rows: rows, loose: true) { return }
        unplaced.append(s.name)
    }
    // The songs first, then the featured night's next songs, then the other nights'.
    for f in forks { label(f.hub, nights: nil) }
    for f in forks { if let e = f.ends.first { label(e.i, nights: e.nights) } }
    for f in forks { for e in f.ends.dropFirst() { label(e.i, nights: e.nights) } }
    print(unplaced.isEmpty ? "forks: every name placed" : "forks: NOT PLACED: \(unplaced.joined(separator: ", "))")
    if !nightOnly.isEmpty { print("forks: the night only: \(nightOnly.joined(separator: ", "))") }
}
let others = data.forks?.isEmpty == false ? ink2 : ink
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
        let ls = lines.map { line($0, f, others) }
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
