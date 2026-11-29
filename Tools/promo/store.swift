// The store screenshots in the final style: visual-system.md's frame (the real screen at 84%, the caption in
// New York Bold, the hop running on across the set) on the promo sky (kit.swift: far stars, the app's nebula, the
// route's light). The sky is one panorama the width of the whole set, cut into frames, so the clouds and the hop
// run on from each frame into the next as you swipe.
import CoreText
import SwiftUI

/// The raw frames from Tools/storeshots/capture.sh. They live in the main checkout's build/, so worktrees find them
/// through PROMO_RAW (run.sh sets it).
let rawRoot = ProcessInfo.processInfo.environment["PROMO_RAW"] ?? "build/storeshots/raw"

struct StoreShot {
    var raw: String            // e.g. "phone/01-sky.png"
    var caption: [String]      // the lines, as screenshots.md breaks them
    var pro: Bool
}

/// The iPhone set's sky, in panorama coordinates (x in frame widths, y in frame heights).
enum StoreSky {
    static let frames = 2
    /// Clouds in the colours of the screens they sit beside: the whole wheel's cool side round the sky, the route's
    /// blues and teals round the route. Placed in the margins and the band above the screens, where they show,
    /// and kept off the captions' middles.
    static let clouds: [(Double, Double, String, Double)] = [
        (-0.04, 0.10, "9A", 1.2), (0.10, 0.30, "10A", 0.9), (-0.02, 0.62, "7A", 0.9), (0.04, 0.90, "6A", 0.7),
        (0.82, 0.08, "10A", 1.1), (0.96, 0.32, "11A", 1.0), (1.02, 0.52, "11A", 1.0), (1.00, 0.80, "10B", 0.8),
        (1.22, 0.30, "12A", 0.8), (1.70, 0.24, "1A", 0.9), (1.98, 0.12, "2A", 0.8), (2.02, 0.56, "12A", 0.9),
        (1.96, 0.86, "9A", 0.8), (0.50, 0.26, "9B", 0.35), (1.50, 0.27, "11B", 0.35),
    ]
    /// The hop: cubic segments (start, control, control, end). Frame 1 starts at its star; each frame's star is
    /// where its line crosses the band between caption and screen.
    static let thread: [[(Double, Double)]] = [
        [(0.28, 0.212), (0.50, 0.150), (0.80, 0.500), (1.00, 0.505)],
        [(1.00, 0.505), (1.20, 0.510), (1.24, 0.200), (1.56, 0.214)],
        [(1.56, 0.214), (1.76, 0.222), (1.84, 0.600), (2.00, 0.620)],
    ]
    static let stars: [(Double, Double)] = [(0.28, 0.212), (1.56, 0.214)]
}

struct StoreFrame: View {
    var index: Int
    var shot: StoreShot
    var face: CaptionFace = .newYorkBold
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height, k = w / 1320  // spec numbers are on the 1320 canvas
            let ox = -Double(index) * w
            func P(_ p: (Double, Double)) -> CGPoint { CGPoint(x: p.0 * w + ox, y: p.1 * h) }
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.night))
            drawFarStars(&ctx, size: size, seed: 200 + UInt64(index), boost: 2.2, density: 1.1)
            // The panorama's clouds, rendered for the whole set and placed so this frame shows its slice.
            let clouds = skyClouds(StoreSky.clouds, unit: size, sigma: w * 0.16, peak: 0.16)
            var pano = ctx
            pano.translateBy(x: ox, y: 0)
            drawNebula(&pano, clouds: clouds, in: CGRect(x: 0, y: 0, width: w * Double(StoreSky.frames), height: h), noisePeriod: w * 0.35)
            // The hop, in the route's light: the three halo strokes and the core, gold.
            var path = Path()
            for seg in StoreSky.thread {
                path.move(to: P(seg[0]))
                path.addCurve(to: P(seg[3]), control1: P(seg[1]), control2: P(seg[2]))
            }
            drawGoldThread(&ctx, path, core: 6 * k)
            // The screen: 84% wide, its top at 24%, the device's corner radius, a hairline edge.
            if let img = loadImage("\(rawRoot)/\(shot.raw)") {
                let sw = w * 0.84, sh = sw * Double(img.height) / Double(img.width)
                drawScreen(&ctx, img, in: CGRect(x: (w - sw) / 2, y: h * 0.24, width: sw, height: sh), radius: 152 * k, edge: 2 * k)
            }
            // The frame's star, over the line, in the app's own drawing.
            for st in StoreSky.stars {
                let p = P(st)
                if p.x > -100 && p.x < w + 100 {
                    drawStar(&ctx, at: p, color: Ink.gold, magnitude: .first, scale: 2.0 * k / 0.914, glow: 1.6)
                }
            }
            // The caption: New York Bold, centred in the top 21%, the Pro tag under it in ink2.
            drawCaption(&ctx, shot.caption, size: 104 * k, pro: shot.pro, centerX: w / 2, centerY: h * 0.21 / 2, gap: 12 * k, face: face)
        }
    }
}

// MARK: - The frame's parts, shared with the site and social pieces

/// The hop in the route's light: Find a Path's three halo strokes (14, 9, 5 at 5%, 8%, 12%, lifted half again for
/// a still) and its core, in gold, at `core` wide.
func drawGoldThread(_ ctx: inout GraphicsContext, _ path: Path, core: Double) {
    let s = core / 3.2
    var glow = ctx
    glow.blendMode = .plusLighter
    for (lw, a) in [(14.0, 0.05), (9.0, 0.08), (5.0, 0.12)] {
        glow.stroke(path, with: .color(Ink.gold.opacity(a * 1.5)), style: StrokeStyle(lineWidth: lw * s, lineCap: .round))
    }
    ctx.stroke(path, with: .color(Ink.gold.opacity(0.95)), style: StrokeStyle(lineWidth: core, lineCap: .round))
}

/// A real screen, no device: the screen's own corner radius and a hairline edge, white at 12%.
func drawScreen(_ ctx: inout GraphicsContext, _ img: CGImage, in rect: CGRect, radius: Double, edge: Double) {
    let shape = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
    ctx.fill(shape, with: .color(Ink.night))
    var screen = ctx
    screen.clip(to: shape)
    screen.draw(Image(decorative: img, scale: 1), in: rect)
    ctx.stroke(shape, with: .color(.white.opacity(0.12)), lineWidth: edge)
}

/// The caption: New York Bold in ink1, 1.08 line height, centred on `centerY` as a block that always leaves room
/// for the Pro tag (so frames with and without it line up); the tag in ink2 at 60%.
func drawCaption(_ ctx: inout GraphicsContext, _ lines: [String], size: Double, pro: Bool, centerX: Double, centerY: Double, gap: Double, reserveTag: Bool = true,
                 face: CaptionFace = .newYorkBold) {
    let fs = size * face.scale, lh = fs * face.leading, proSize = fs * 0.6
    let block = Double(lines.count) * lh + (reserveTag ? gap + proSize * 1.1 : 0)
    var y = centerY - block / 2 + lh / 2
    for line in lines {
        let t = Text(line).font(face.font(fs)).tracking(face.tracking * fs).foregroundColor(Ink.ink1)
        drawFaced(&ctx, t, at: CGPoint(x: centerX, y: y), smear: face.smear * fs)
        y += lh
    }
    if pro {
        let t = Text("Pro").font(face.font(proSize)).tracking(face.tracking * proSize).foregroundColor(Ink.ink2)
        drawFaced(&ctx, t, at: CGPoint(x: centerX, y: y - lh / 2 + gap + proSize * 0.55), smear: face.smear * proSize)
    }
}

/// The caption's face. New York Bold is visual-system.md's; the rest are the comparison Nick asked for on batch 2
/// ("I don't adore the font on the promo titles"), all Apple's own families, so the store speaks the app's type.
/// `scale` evens out x-heights so faces compare at the same apparent size, not the same point size.
enum CaptionFace: String, CaseIterable {
    case newYorkBold = "ny-bold", newYorkSemibold = "ny-semibold", newYorkRegular = "ny-regular"
    case sfBold = "sf-bold", sfSemibold = "sf-semibold", sfMedium = "sf-medium"
    case roundedSemibold = "rounded-semibold", compactSemibold = "compact-semibold"
    // Nick on the sheets: "take C, but stylize the text to just slightly be more like A". Three ways to carry a
    // little of New York Bold into SF Pro Display Semibold, on SF's own axes (weight, width, optical size). A
    // narrower cut alone (width 91) was tried and dropped: beside C it was hard to tell apart.
    case sfDense = "sf-dense"           // A's density: heavier, set tight
    case sfBlend = "sf-blend"           // all of it, lightly: a little heavier, a touch narrower, with the stress
    case sfContrast = "sf-contrast"     // A's contrast: thick verticals, thin horizontals (a broad nib's stress)
    // Round 3 (Nick: C3 "less jumbled-looking" with "a bit more of the serif-y elements from New York"; then "I like
    // the idea of a custom font"): Starhop Display, drawn for Starhop from nothing (Tools/promo/face), in three cuts
    // that share one skeleton and one nib and differ only in how the stems finish.
    case shFlare = "sh-flare", shWedge = "sh-wedge", shCut = "sh-cut"
    // Round 4 (Nick: none of round 3 "look fantastic"; "make a font that fits our aesthetic without looking weirdly
    // disjointed"): three directions drawn from nothing, each built on one rule (Tools/promo/face/r4.py).
    case r4Orbit = "r4-orbit", r4Vega = "r4-vega", r4Atlas = "r4-atlas"
    // Round 5 (Nick: "None of the 3 title faces are good... D2 is closest to ok, but not there yet"): Vega finished
    // (its joins, the t's foot, the j's tail), then three refinements that each move one thing (Tools/promo/face/r5.py).
    case r5Base = "r5-base", r5Sheared = "r5-sheared", r5RoundA = "r5-round-a", r5Display = "r5-display"
    // Round 6 (Nick: "If all of the round 5 typefaces were combined and also slightly closer to sf pro and ny bold,
    // we could have a winner (but more sf than ny)"): one face, 30% and 60% of the way (Tools/promo/face/r6.py).
    case r6F1 = "r6-f1", r6F2 = "r6-f2"
    // The face, finished (Nick on round 6: "F2 is perfect. Let's carry it forward."): F2 with its whole character
    // set (Tools/promo/face/full.py).
    case starhop = "starhop"

    var label: String {
        switch self {
        case .newYorkBold: "New York Bold (now)"
        case .newYorkSemibold: "New York Semibold"
        case .newYorkRegular: "New York Regular"
        case .sfBold: "SF Pro Display Bold"
        case .sfSemibold: "SF Pro Display Semibold"
        case .sfMedium: "SF Pro Display Medium"
        case .roundedSemibold: "SF Pro Rounded Semibold"
        case .compactSemibold: "SF Compact Display Semibold"
        case .sfDense: "C, denser"
        case .sfBlend: "C, all three, lightly"
        case .sfContrast: "C, with New York's contrast"
        case .shFlare: "Starhop Display, Flare"
        case .shWedge: "Starhop Display, Wedge"
        case .shCut: "Starhop Display, Cut"
        case .r4Orbit: "Orbit"
        case .r4Vega: "Vega"
        case .r4Atlas: "Atlas"
        case .r5Base: "Vega, finished"
        case .r5Sheared: "Sheared"
        case .r5RoundA: "Round a"
        case .r5Display: "Display"
        case .r6F1: "Combined, 30% to SF"
        case .r6F2: "Combined, 60% to SF"
        case .starhop: "Starhop Semibold"
        }
    }
    var scale: Double {
        switch self {
        case .newYorkBold, .newYorkSemibold, .newYorkRegular: 1.0
        case .shFlare, .shWedge, .shCut: 0.97   // its x-height sits between the two
        // Matched to New York Bold's x-height (about 0.495 em): each face's own x-height sets it.
        case .r4Orbit: 0.99
        case .r4Vega, .r5Base, .r5Sheared, .r5RoundA, .r5Display, .r6F1, .r6F2, .starhop: 0.952
        case .r4Atlas: 1.03
        default: 0.94   // SF's x-height is taller than New York's
        }
    }
    var leading: Double {
        switch self {
        case .sfDense: 1.0
        case .sfBlend: 1.03
        case .shFlare, .shWedge, .shCut: 1.04
        case .r4Orbit, .r4Vega, .r4Atlas, .r5Base, .r5Sheared, .r5RoundA, .r5Display, .r6F1, .r6F2, .starhop: 1.04
        default: 1.08
        }
    }
    /// A horizontal smear, in ems: drawn several times across this distance, a stem gains it and a horizontal stroke
    /// doesn't, which gives a sans New York's vertical stress. The tracking gives most of it back between letters.
    var smear: Double { self == .sfContrast ? 0.03 : self == .sfBlend ? 0.026 : 0 }
    var tracking: Double {
        switch self {
        case .newYorkBold, .newYorkSemibold, .newYorkRegular: -0.005
        case .sfDense: -0.024
        case .sfBlend: -0.018 + 0.026 * 0.75
        case .sfContrast: -0.012 + 0.03 * 0.75
        case .shFlare, .shWedge, .shCut: 0     // spaced and kerned for display in the font itself
        case .r4Orbit, .r4Vega, .r4Atlas, .r5Base, .r5Sheared, .r5RoundA, .r5Display, .r6F1, .r6F2, .starhop: 0
        default: -0.012
        }
    }
    func font(_ s: Double) -> Font {
        switch self {
        case .newYorkBold: .system(size: s, weight: .bold, design: .serif)
        case .newYorkSemibold: .system(size: s, weight: .semibold, design: .serif)
        case .newYorkRegular: .system(size: s, weight: .regular, design: .serif)
        case .sfBold: .system(size: s, weight: .bold)
        case .sfSemibold: .system(size: s, weight: .semibold)
        case .sfMedium: .system(size: s, weight: .medium)
        case .roundedSemibold: .system(size: s, weight: .semibold, design: .rounded)
        case .compactSemibold: compactFont(s, name: ".SFCompact-Semibold")
        case .sfDense: sfVariable(s, weight: 690, width: 100)
        case .sfBlend: sfVariable(s, weight: 560, width: 94)
        case .sfContrast: sfVariable(s, weight: 500, width: 97)
        case .shFlare: starhopFont(s, style: "Flare")
        case .shWedge: starhopFont(s, style: "Wedge")
        case .shCut: starhopFont(s, style: "Cut")
        case .r4Orbit: starhopRoundFont(s, "Orbit")
        case .r4Vega: starhopRoundFont(s, "Vega")
        case .r4Atlas: starhopRoundFont(s, "Atlas")
        case .r5Base: starhopRoundFont(s, "Base", round: 5)
        case .r5Sheared: starhopRoundFont(s, "Sheared", round: 5)
        case .r5RoundA: starhopRoundFont(s, "RoundA", round: 5)
        case .r5Display: starhopRoundFont(s, "Display", round: 5)
        case .r6F1: starhopRoundFont(s, "F1", round: 6)
        case .r6F2: starhopRoundFont(s, "F2", round: 6)
        case .starhop: starhopFaceFont(s)
        }
    }
}

/// SF Pro at any point on its axes (weight: Semibold is 590, Bold 700; width 100 is normal; optical size 96 is the
/// Display cut at its tightest), from the system font's own descriptor.
func sfVariable(_ size: Double, weight: Double, width: Double, opsz: Double = 96) -> Font {
    var d = CTFontCopyFontDescriptor(CTFontCreateUIFontForLanguage(.system, size, nil)!)
    d = CTFontDescriptorCreateCopyWithVariation(d, 2003265652 as CFNumber, weight)   // 'wght'
    d = CTFontDescriptorCreateCopyWithVariation(d, 2003072104 as CFNumber, width)    // 'wdth'
    d = CTFontDescriptorCreateCopyWithVariation(d, 1869640570 as CFNumber, opsz)     // 'opsz'
    return Font(CTFontCreateWithFontDescriptor(d, size, nil))
}

/// Starhop Display (Tools/promo/face), from its built OTF in the repo.
func starhopFont(_ size: Double, style: String) -> Font {
    let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appending(path: "Tools/promo/face/fonts/StarhopDisplay-\(style).otf")
    let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] ?? []
    guard let d = descs.first else { fatalError("Starhop Display \(style) isn't built: run Tools/promo/face/build.sh") }
    return Font(CTFontCreateWithFontDescriptor(d, size, nil))
}

/// Round 4's directions and round 5's refinements (Tools/promo/face/build.sh --r4, --r5), from their built OTFs in
/// the repo.
func starhopRoundFont(_ size: Double, _ name: String, round: Int = 4) -> Font {
    let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appending(path: "Tools/promo/face/fonts/r\(round)/StarhopR\(round)-\(name).otf")
    let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] ?? []
    guard let d = descs.first else { fatalError("Round \(round)'s \(name) isn't built: run Tools/promo/face/build.sh --r\(round)") }
    return Font(CTFontCreateWithFontDescriptor(d, size, nil))
}

/// Starhop Semibold, the finished face (Tools/promo/face/build.sh --full), from its built OTF in the repo.
func starhopFaceFont(_ size: Double) -> Font {
    let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appending(path: "Tools/promo/face/fonts/Starhop-Semibold.otf")
    let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] ?? []
    guard let d = descs.first else { fatalError("Starhop Semibold isn't built: run Tools/promo/face/build.sh --full") }
    return Font(CTFontCreateWithFontDescriptor(d, size, nil))
}

/// Text drawn once, or for a face with a smear, drawn across the smear in small steps (centred on the point).
func drawFaced(_ ctx: inout GraphicsContext, _ t: Text, at p: CGPoint, smear: Double, anchor: UnitPoint = .center) {
    guard smear > 0.5 else { ctx.draw(t, at: p, anchor: anchor); return }
    let steps = max(2, Int(smear.rounded(.up)) * 2)
    let resolved = ctx.resolve(t)
    for k in 0...steps {
        ctx.draw(resolved, at: CGPoint(x: p.x - smear / 2 + smear * Double(k) / Double(steps), y: p.y), anchor: anchor)
    }
}

/// SF Compact isn't reachable through `.system`; it's loaded from the system's own file at its display size.
func compactFont(_ size: Double, name: String) -> Font {
    let url = URL(fileURLWithPath: "/System/Library/Fonts/SFCompact.ttf")
    let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] ?? []
    guard let d = descs.first(where: { (CTFontDescriptorCopyAttribute($0, kCTFontNameAttribute) as? String) == name }) else { return .system(size: size, weight: .semibold) }
    let display = CTFontDescriptorCreateCopyWithVariation(d, 1869640570 as CFNumber, 20)   // 'opsz': the Display cut
    return Font(CTFontCreateWithFontDescriptor(display, size, nil))
}

/// Clouds from a list of (x, y, key, strength) in fractions of `unit`.
func skyClouds(_ list: [(Double, Double, String, Double)], unit: CGSize, sigma: Double, peak: Double, seed: UInt64 = 0) -> [Cloud] {
    list.flatMap { c -> [Cloud] in
        cloudsAround([(CGPoint(x: c.0 * unit.width, y: c.1 * unit.height), Key(c.2))], sigma: sigma, peak: peak * c.3, satellites: 3, spread: 1.5,
                     seed: seed &+ UInt64(abs(Int(c.0 * 1000 + c.1 * 100))))
    }
}

let storeShots: [StoreShot] = [
    StoreShot(raw: "phone/01-sky.png", caption: ["Your transitions,", "mapped"], pro: false),
    StoreShot(raw: "phone/02-route.png", caption: ["Find the way", "to any request"], pro: true),
]
