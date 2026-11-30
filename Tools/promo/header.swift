// The product page Header (visual-system.md, The sky banner): the app's own Star Map render of the demo library, the
// route to Tidewater lit and Velvet Static's card, laid over the promo sky, its clouds on the chart's own clusters in
// their keys' colours (as the site's hero does), so the nebula reads as the map's. No text: the store sets the name and
// icon over the bottom 30% and the left 25%, so the clouds thin out there. 5244 × 2950 and 3840 × 1646, each from its
// own render (raw/banner/header.png and header-wide.png, SkyBanner.swift), not cropped from the other.
//
// Search Results (1920 × 1280) is drawn from the 5244 render, not raw/banner/search.png: at 1920 the app shortens
// its labels ("Velvet Sta…"), and the banner's rule is labels in full. The chart is placed for the 3:2 shape (a
// little wider than the frame, hung from the top) and the sky, stars and clouds are drawn for that shape.
import SwiftUI

struct HeaderArt: View {
    enum Shape { case full, wide, search }
    var shape: Shape
    var wide: Bool { shape == .wide }

    /// Where the chart sits in the frame (a share of the width and height): 96% hung from the top edge, so the
    /// nameplate clears the store's bottom 30% (the render's ends at 71%); for the 3:2 frame, 110% of the width.
    var placement: CGRect {
        switch shape {
        case .full, .wide: CGRect(x: 0.02, y: 0, width: 0.96, height: 0.96)
        case .search: CGRect(x: -0.05, y: 0, width: 1.1, height: 1.1 * 1920 / 1280 * 2950 / 5244)
        }
    }

    /// Where the chart's clusters are in each render (a share of the render's width and height) and their keys.
    var clusters: [(Double, Double, String, Double)] {
        guard shape == .search else { return renderClusters }
        // The 5244 render's clusters (a share of the render), moved to where the chart sits in the 3:2 frame.
        let p = placement
        return renderClusters.map { c in (p.minX + c.0 * p.width, p.minY + c.1 * p.height, c.2, c.3) }
    }

    var renderClusters: [(Double, Double, String, Double)] {
        wide ? [
            (0.38, 0.20, "4A", 0.9), (0.39, 0.34, "6A", 0.6), (0.44, 0.10, "2A", 0.7), (0.47, 0.12, "1A", 0.8),
            (0.53, 0.19, "12A", 1.0), (0.50, 0.28, "11A", 1.0), (0.495, 0.36, "10A", 1.0), (0.49, 0.43, "9A", 1.0),
            (0.475, 0.48, "8A", 0.8), (0.44, 0.44, "9A", 0.6), (0.56, 0.10, "12B", 0.6), (0.58, 0.22, "11B", 0.6),
            (0.58, 0.32, "5B", 0.6), (0.57, 0.44, "7B", 0.8),
            // A thin bank either side of the chart, so the wide shape is sky, not a chart in the dark.
            (0.70, 0.22, "1B", 0.35), (0.80, 0.40, "12B", 0.3), (0.29, 0.12, "3A", 0.3),
        ] : [
            (0.27, 0.17, "4A", 0.7), (0.27, 0.30, "6A", 0.6), (0.41, 0.15, "1B", 0.7),
            (0.47, 0.11, "12B", 0.8), (0.535, 0.15, "12A", 1.0), (0.50, 0.27, "11A", 1.0), (0.49, 0.37, "10A", 1.0),
            (0.49, 0.47, "9A", 1.0), (0.465, 0.54, "8A", 0.8), (0.40, 0.42, "10A", 0.7), (0.37, 0.51, "7A", 0.6),
            (0.62, 0.18, "11B", 0.6), (0.65, 0.30, "6B", 0.5), (0.53, 0.42, "9B", 0.6), (0.63, 0.46, "7B", 0.8),
            (0.78, 0.20, "1B", 0.3), (0.82, 0.44, "12B", 0.25),
        ]
    }

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height, rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(rect), with: .color(Ink.night))
            let spread = shape == .search ? 1.1 / 0.96 : 1  // the clouds scale with the chart
            drawFarStars(&ctx, size: size, seed: shape == .wide ? 83 : shape == .search ? 85 : 81, boost: 1.8)
            drawNebula(&ctx, clouds: skyClouds(clusters, unit: size, sigma: w * (wide ? 0.04 : 0.05) * spread, peak: 0.15,
                                               seed: shape == .wide ? 17 : shape == .search ? 13 : 11),
                       in: rect, noisePeriod: w * (wide ? 0.10 : 0.12) * spread)
            // The store's own words go over the bottom 30% and the left quarter: the sky darkens a little there.
            ctx.fill(Path(CGRect(x: 0, y: h * 0.62, width: w, height: h * 0.38)), with: .linearGradient(
                Gradient(colors: [Ink.night.opacity(0), Ink.night.opacity(0.55)]), startPoint: CGPoint(x: 0, y: h * 0.62), endPoint: CGPoint(x: 0, y: h)))
            ctx.fill(Path(CGRect(x: 0, y: 0, width: w * 0.3, height: h)), with: .linearGradient(
                Gradient(colors: [Ink.night.opacity(0.4), Ink.night.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: w * 0.3, y: 0)))
            if let chart = loadImage("\(rawRoot)/banner/\(wide ? "header-wide" : "header").png") {
                let p = placement, at = CGRect(x: w * p.minX, y: h * p.minY, width: w * p.width, height: h * p.height)
                var c = ctx
                c.blendMode = .screen
                c.draw(Image(decorative: chart, scale: 1), in: at)
                // The render's own ground (the night) screens over the margin it no longer covers, so no seam shows.
                var margin = Path(rect); margin.addRect(at)
                c.fill(margin, with: .color(Ink.night), style: FillStyle(eoFill: true))
                // Velvet Static's card stays the app's own opaque glass, not screened into the clouds.
                let px = Double(chart.width) / at.width
                let card = wide ? CGRect(x: 1667, y: 878, width: 653, height: 287) : CGRect(x: 2375, y: 1715, width: 870, height: 383)
                var k = ctx
                k.clip(to: Path(roundedRect: CGRect(x: at.minX + card.minX / px, y: card.minY / px, width: card.width / px, height: card.height / px),
                                cornerRadius: (wide ? 40 : 50) / px))
                k.draw(Image(decorative: chart, scale: 1), in: at)
            }
            drawVignette(&ctx, size: size, strength: 0.45)
        }
    }
}

@MainActor
func renderHeaders(_ which: String, out: URL) {
    render("header-5244") { writePNG(HeaderArt(shape: .full), points: CGSize(width: 2622, height: 1475), scale: 2, to: out.appending(path: "header-5244.png")) }
    render("header-3840") { writePNG(HeaderArt(shape: .wide), points: CGSize(width: 1920, height: 823), scale: 2, to: out.appending(path: "header-3840.png")) }
    render("header-search") { writePNG(HeaderArt(shape: .search), points: CGSize(width: 960, height: 640), scale: 2, to: out.appending(path: "search-results-1920.png")) }
}
