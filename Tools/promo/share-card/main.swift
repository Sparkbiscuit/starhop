// The share card's mock (docs/design/share-card.md): the app's own Star Map, rendered by SkyBanner with the path or
// the set lit, cropped to the card; the type in SF Pro and the key colours as the app sets them; the wordmark as the
// app draws it. 1080 x 1920, the card at 360 x 640 pt and 3 px a point. The app builds the real card; this is the
// picture it's built to.
//
//   swiftc -O -o build/share-card/mock Tools/video/film/kit.swift Tools/video/film/ui.swift \
//       Tools/promo/identity/comet.swift Tools/promo/share-card/main.swift
//   build/share-card/mock Tools/promo/share-card/route.json build/share-card/route-final.png
//
// The skies (build/share-card, not kept): SkyBanner at 2160x3840 through the demo store, with every title but the
// lit ones swapped for an invisible one, so only the path's names show.
//   route-lab.png:  -StarhopSkyBannerScale 5 -StarhopSkyBannerInsets 0.12,0.04,0.12,0.04
//                   -StarhopSkyBannerRoute "Velvet Static|Last Tram Home|Low Orbit|Glasshouse|Tidewater"
//   set-blank2.png: -StarhopSkyBannerScale 4.4 -StarhopSkyBannerInsets 0.02,0.04,0.36,0.04, the set's twelve lit
//                   and every title invisible
//
// card.json: {"sky": png, "crop": [x, y, w, h] in the sky's pixels (past its edge is the night), "title", "subtitle",
// "numbered": bool, "rows": [{"key": "12A", "bpm": 127, "title": "Velvet Static"}], the layout's y values, and
// optionally "band"/"dim" (the chart's fade over the type) and "stops"/"lane" (the nebula's lane, in card pixels).
import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers

struct Row: Decodable { let key: String; let bpm: Int; let title: String }
/// A lit star on the card, in the card's pixels, for the nebula's lane.
struct Stop: Decodable { let x: Double; let y: Double; let key: String }
struct Card: Decodable {
    let sky: String
    let crop: [Double]
    let title: String
    let subtitle: String
    let numbered: Bool
    let rows: [Row]
    /// Baselines: the title's, the list's first row's, the footer's first line's.
    let titleY: Double
    let listY: Double
    let rowPitch: Double
    let rowSize: Double
    let footerY: Double
    /// The chart recedes over the type: [y0, y1, y2, y3] in card pixels, full from y1 to y2, falling to `dim`'s
    /// strengths above y0 and below y3. The app masks the chart layer only; this mock darkens the render.
    let band: [Double]?
    let dim: [Double]?
    /// The route's (or the set's) stars in order, and the lane's strength (1 is the Star Map's own, 0.03 a blob).
    let stops: [Stop]?
    let lane: Double?
}

let card: Card = {
    let data = FileManager.default.contents(atPath: CommandLine.arguments[1])!
    return try! JSONDecoder().decode(Card.self, from: data)
}()
let outPath = CommandLine.arguments[2]

/// The app's key colours on dark (StarhopCore's KeyPaletteTable, darkA and darkB), Camelot 1 first.
let palette: [(a: UInt32, b: UInt32)] = [
    (0x0BC7A6, 0x71E6C9), (0x68C36D, 0x9DE29F), (0xA8B532, 0xCBD77D), (0xD6A20A, 0xF0C871),
    (0xF28E42, 0xFEBE92), (0xFB817A, 0xFFBAB3), (0xF37FB0, 0xFFB5D1), (0xDA87DE, 0xF4B4F7),
    (0xB296FF, 0xD1C4FE), (0x81A8FF, 0xB6CEFF), (0x22B8FB, 0x95D7FF), (0x0DC1D0, 0x61E3F1),
]
func appKeyColour(_ code: String) -> RGB {
    let n = Int(code.dropLast()) ?? 1, b = code.hasSuffix("B")
    let e = palette[(n - 1 + 12) % 12]
    return hex(b ? e.b : e.a)
}

let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.translateBy(x: 0, y: Hd); ctx.scaleBy(x: 1, y: -1)

// The sky: the app's night where the crop runs past the render, then the render.
guard let sky = loadImage(card.sky) else { fatalError("missing \(card.sky)") }
let c = card.crop, k = Wd / c[2]
ctx.setFillColor(hex(0x070910).cg()); ctx.fill(CGRect(x: 0, y: 0, width: Wd, height: Hd))
drawImage(ctx, sky, in: CGRect(x: -c[0] * k, y: -c[1] * k, width: Double(sky.width) * k, height: Double(sky.height) * k))

// The chart falls back into the night over the title and the list, so the type sits on sky, not on stars.
if let b = card.band, let d = card.dim {
    let night = hex(0x070910)
    let cols = [night.cg(d[0]), night.cg(d[0]), night.cg(0), night.cg(0), night.cg(d[1]), night.cg(d[1])] as CFArray
    let locs: [CGFloat] = [0, b[0] / Hd, b[1] / Hd, b[2] / Hd, b[3] / Hd, 1].map { CGFloat($0) }
    let g = CGGradient(colorsSpace: sRGB, colors: cols, locations: locs)!
    ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: Hd), options: [])
}

// The nebula's lane (nebula-moments 2): soft blobs of the keys' colours along each hop, added to the sky, so the
// path rides on its own cloud.
if let st = card.stops, st.count > 1 {
    let strength = card.lane ?? 1
    let sigma = 60.0, step = 40.0
    ctx.saveGState(); ctx.setBlendMode(.plusLighter)
    for i in 0..<(st.count - 1) {
        let a = st[i], b = st[i + 1]
        let ca = appKeyColour(a.key), cb = appKeyColour(b.key)
        let len = hypot(b.x - a.x, b.y - a.y), n = max(1, Int(len / step))
        for j in 0...n {
            if j == n && i < st.count - 2 { continue }
            let t = Double(j) / Double(n)
            let col = mix(ca, cb, t), x = lerp(a.x, b.x, t), y = lerp(a.y, b.y, t)
            let p = 0.03 * strength
            let g = CGGradient(colorsSpace: sRGB, colors: [col.cg(p), col.cg(p * 0.61), col.cg(p * 0.14), col.cg(0)] as CFArray,
                               locations: [0, 0.33, 0.66, 1])!
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: x, y: y), startRadius: 0,
                                   endCenter: CGPoint(x: x, y: y), endRadius: sigma * 3, options: [])
        }
    }
    ctx.restoreGState()
}

// Type on the sky with the faint shadow the captions take, nothing behind it (Nick, twice).
func shadowed(_ draw: () -> Void) {
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 3), blur: 14, color: CGColor(gray: 0, alpha: 0.55))
    draw()
    ctx.restoreGState()
}
let m = 66.0   // 22 pt

shadowed {
    text(ctx, card.title, m, card.titleY, sf(72, .bold), white)
    text(ctx, card.subtitle, m, card.titleY + 66, sf(45), ink2)
}

// The list: key code in its colour, the title, the BPM at the trailing edge; a set's slot numbers lead, as the set
// page sets them.
let rs = card.rowSize
let numW = card.numbered ? rs * 1.55 : 0, keyW = rs * 2.45
shadowed {
    for (i, r) in card.rows.enumerated() {
        let y = card.listY + Double(i) * card.rowPitch
        if card.numbered {
            text(ctx, String(format: "%02d", i + 1), m, y, sfDigits(rs * 0.82), ink3)
        }
        text(ctx, r.key, m + numW, y, sf(rs, .semibold), appKeyColour(r.key))
        let bpm = "\(r.bpm)"
        let bw = width(bpm, sfDigits(rs))
        var t = r.title
        let maxW = Wd - m - (m + numW + keyW) - bw - rs
        while width(t, sf(rs, .semibold)) > maxW && t.count > 2 { t = String(t.dropLast(2)) + "…" }
        text(ctx, t, m + numW + keyW, y, sf(rs, .semibold), white)
        text(ctx, bpm, Wd - m, y, sfDigits(rs), ink2, align: 1)
    }
}

// "Made with" and the wordmark on one baseline (the app's StarhopWordmark, cap 11 pt), the store under it.
let cap = 33.0, wk = cap / 700
shadowed {
    let lead = text(ctx, "Made with", m, card.footerY, sf(42), ink2)
    ctx.saveGState()
    ctx.translateBy(x: m + lead + 14 - 10 * wk, y: card.footerY); ctx.scaleBy(x: wk, y: -wk)
    drawCometMark(ctx, logoMark, k: wk, ink: cometNight)
    ctx.restoreGState()
    text(ctx, "Free on the App Store", m, card.footerY + 54, sf(39), ink3)
}

let img = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: outPath) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, img, nil)
CGImageDestinationFinalize(dest)
print("wrote \(outPath)")
