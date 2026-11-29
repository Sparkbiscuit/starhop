// Icon alternatives for Nick's pick at the cut (he reads the Rose Window, the shipping icon, as "almost a religious
// symbol", as he did the first Yearly). Each keeps the icon's identity, the key colours, a hop and the night, and
// loses the window, the radial panes and the haloed centre. Drawn with the app's own nebula and stars, as the promo
// is, and written as Icon Composer layers so Xcode's own renderer (ictool) lights them: the Wall (the sky, flat),
// the Window (the hops or the wheel, flat) and the Heart (the stars, Liquid Glass). Tools/icon/alternatives.py
// builds the .icon bundles and the sheets. No hairline spikes on any star: at 29pt four spikes become the
// four-point sparkle, which means "AI feature" now (icon.md).
import SwiftUI
import UniformTypeIdentifiers

/// Round 1 (the hop as a comet, three stars rising on a thin line, the ring of stars tipped) was illustration, not
/// icon: mostly black, thin lines, a scratch on a dark tile at 29pt; the rising line read as a stock chart. Round 2
/// went bold: glossy glass balls on thick pipes (read as a molecule model) and the wheel's rings as tipped glass (a
/// 3D pie chart, or a roulette wheel with its ball). Round 3 keeps round 2's full tile of nebula colour and draws the
/// rest as the Star Map does: the hop as the route's light, each star as the map's white-hot star, round (an
/// eight-pointed radiant gold star is the Star of Bethlehem, part of the church read). Two compositions: the mark's
/// three stars, and one hop.
enum IconAlt: String, CaseIterable {
    case three = "alt-three"   // two hops arching between three stars, key colours to gold
    case one = "alt-one"       // one hop, close: a key star to the gold
    var stars: [(Double, Double, Double, String?)] {   // x, y, radius (fractions of the tile), key or gold
        switch self {
        case .three: [(0.215, 0.735, 0.046, "12A"), (0.455, 0.555, 0.060, "10B"), (0.735, 0.345, 0.098, nil)]
        case .one: [(0.265, 0.705, 0.072, "11A"), (0.715, 0.335, 0.115, nil)]
        }
    }
}

enum IconLayer: String, CaseIterable { case background, middle, front }

/// A star as the Star Map draws its core, round and crisp: white-hot to 30%, the key's colour from 72%.
func drawStarDisc(_ ctx: inout GraphicsContext, at p: CGPoint, r: Double, color: Color) {
    ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .radialGradient(Gradient(stops: [
        .init(color: .white, location: 0), .init(color: .white.opacity(0.96), location: 0.30), .init(color: color, location: 0.72), .init(color: color, location: 1),
    ]), center: p, startRadius: 0, endRadius: r))
}

/// The star's bloom on the sky behind it (the Wall), as the map's star sits in its own light.
func drawHalo(_ ctx: inout GraphicsContext, at p: CGPoint, r: Double, color: Color, alpha: Double) {
    ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .radialGradient(
        Gradient(stops: [.init(color: color.opacity(alpha), location: 0), .init(color: color.opacity(alpha * 0.35), location: 0.3), .init(color: color.opacity(0), location: 1)]),
        center: p, startRadius: 0, endRadius: r))
}

struct IconArt: View {
    var alt: IconAlt
    var layer: IconLayer
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height, full = CGRect(origin: .zero, size: size)
            let stars = alt.stars.map { (CGPoint(x: $0.0 * w, y: $0.1 * h), $0.2 * w, $0.3.map { Key($0).color } ?? Ink.gold) }
            switch layer {
            case .background:
                // The sky in the keys' colours, cool low left to violet behind the gold, filling the tile.
                ctx.fill(Path(full), with: .color(Color(.sRGB, red: 5 / 255, green: 7 / 255, blue: 13 / 255)))
                // More of the wheel than a stock space palette: greens and teals high on the left, blues round the
                // first star, violet behind the gold (its complement), magentas and reds low on the right.
                let clouds = skyClouds([(0.08, 0.12, "3A", 0.8), (0.24, 0.30, "2A", 0.8), (0.06, 0.52, "1A", 0.9), (0.20, 0.88, "12A", 1.0),
                                        (0.40, 0.70, "11A", 1.0), (0.52, 0.48, "10A", 1.0), (0.86, 0.30, "9A", 1.0), (0.58, 0.14, "10A", 0.6),
                                        (0.70, 0.88, "8A", 0.9), (0.94, 0.66, "7A", 0.8), (0.98, 0.94, "6A", 0.6)],
                                       unit: size, sigma: w * 0.115, peak: 0.38, seed: 21)
                drawNebula(&ctx, clouds: clouds, in: full, noisePeriod: w * 0.2)
                drawFarStars(&ctx, size: size, seed: 5, boost: 1.2, density: 0.45)
                for (i, s) in stars.enumerated() { drawHalo(&ctx, at: s.0, r: s.1 * 3.6, color: s.2, alpha: i == stars.count - 1 ? 0.45 : 0.34) }
                drawVignette(&ctx, size: size, strength: 0.35)
            case .middle:
                // Each hop in the route's light (Find a Path's three halo strokes and its taper), arching up.
                let sc = w / 128
                for k in 0..<(stars.count - 1) {
                    let a = stars[k], b = stars[k + 1]
                    if let cv = curve(from: a.0, to: b.0, ra: a.1 + w * 0.012, rb: b.1 + w * 0.014, bend: -0.26, scale: 1) {
                        drawRouteHop(&ctx, cv, from: a.2, to: b.2, scale: sc, haloBoost: 1.6, core: 4.2, arrival: false)
                    }
                }
            case .front:
                for s in stars { drawStarDisc(&ctx, at: s.0, r: s.1, color: s.2) }
            }
        }
    }
}

/// A layer as Icon Composer wants it: 1024, sRGB, with alpha for the Window and the Heart.
@MainActor func writeLayerPNG<V: View>(_ view: V, size: Double, to url: URL) {
    let r = ImageRenderer(content: view.frame(width: size, height: size))
    r.scale = 1
    guard let img = r.cgImage else { fatalError("render failed: \(url.lastPathComponent)") }
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}

@MainActor func renderIconLayers(_ which: String, root: URL) {
    let dir = root.appending(path: "build/icon")
    for alt in IconAlt.allCases where which == "all" || which == "icon" || which == "icon-" + alt.rawValue {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for layer in IconLayer.allCases {
            writeLayerPNG(IconArt(alt: alt, layer: layer), size: 1024, to: dir.appending(path: "\(alt.rawValue)-\(layer.rawValue).png"))
        }
    }
}
