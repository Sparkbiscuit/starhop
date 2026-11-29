// The site's hero sky and the social pieces, on the promo sky (kit.swift) with the store frame's parts (store.swift).
import SwiftUI

// MARK: The site's hero sky (site/img/sky-wide.png: 2400 × 1250, the chart in the top half, the page fades the rest)

/// The real Star Map (the sky banner, SkyBanner.swift's render of the demo library in plain Links) laid over the
/// promo sky: its clouds sit on the chart's own clusters in their keys' colours, so the nebula reads as the map's,
/// and thin out to the sides and down into the fade.
struct SiteHero: View {
    var preview: Bool   // true draws the page's words over it, as the site sets them, for review only
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.night))
            drawFarStars(&ctx, size: size, seed: 61, boost: 1.8)
            let clouds: [(Double, Double, String, Double)] = [
                (0.37, 0.30, "4A", 0.8), (0.35, 0.18, "3B", 0.6), (0.52, 0.22, "1A", 1.0), (0.50, 0.40, "11A", 1.0),
                (0.50, 0.54, "9A", 1.0), (0.63, 0.46, "8A", 0.9), (0.64, 0.20, "10A", 0.8), (0.42, 0.50, "10A", 0.7),
                (0.16, 0.22, "10A", 0.5), (0.24, 0.48, "9A", 0.4), (0.84, 0.26, "12A", 0.5), (0.78, 0.52, "7A", 0.4),
            ]
            drawNebula(&ctx, clouds: skyClouds(clouds, unit: size, sigma: w * 0.06, peak: 0.15, seed: 9), in: CGRect(origin: .zero, size: size),
                       noisePeriod: w * 0.14)
            if let chart = loadImage("\(rawRoot)/banner/site-sky-wide.png") {
                var c = ctx
                c.blendMode = .screen
                c.draw(Image(decorative: chart, scale: 1), in: CGRect(origin: .zero, size: size))
            }
            drawVignette(&ctx, size: size, strength: 0.5)
            if preview {
                // The page's fade and words (site/index.html's hero), to judge the sky in place.
                ctx.fill(Path(CGRect(x: 0, y: h * 0.45, width: w, height: h * 0.55)), with: .linearGradient(
                    Gradient(colors: [Ink.night.opacity(0), Ink.night.opacity(0.92)]), startPoint: CGPoint(x: 0, y: h * 0.45), endPoint: CGPoint(x: 0, y: h * 0.72)))
                drawCaption(&ctx, ["Your transitions, mapped."], size: 108, pro: false, centerX: w / 2, centerY: h * 0.74, gap: 0, reserveTag: false)
                ctx.draw(Text("Starhop remembers every transition that works and shows you where to go next.")
                            .font(.system(size: 40)).foregroundColor(Ink.ink2), at: CGPoint(x: w / 2, y: h * 0.84))
                ctx.draw(Text("For iPhone, iPad and Mac.").font(.system(size: 40)).foregroundColor(Ink.ink2), at: CGPoint(x: w / 2, y: h * 0.84 + 54))
            }
        }
    }
}

// MARK: Social: a still (1080 × 1350) and its 9:16 cover (1080 × 1920)

/// One post: the route frame, bigger than the store shows it, with the caption and one gold hop. The cover keeps
/// the caption and the screen's top inside the middle 1080 × 1350, which is what a grid shows of a 9:16 cover.
struct SocialPost: View {
    var tall: Bool
    var face: CaptionFace = .newYorkBold
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let top = tall ? (h - 1350) / 2 : 0.0   // the 4:5 window inside the cover
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.night))
            drawFarStars(&ctx, size: size, seed: 71, boost: 2.4, density: 1.2)
            let clouds: [(Double, Double, String, Double)] = [
                (0.02, 0.10, "10A", 1.0), (0.96, 0.08, "12A", 1.0), (1.00, 0.36, "1A", 0.9), (0.00, 0.40, "9A", 0.9),
                (0.04, 0.80, "8A", 0.8), (0.98, 0.78, "11A", 0.9), (0.50, 0.02, "11B", 0.5), (0.50, 1.00, "10A", 0.6),
            ]
            drawNebula(&ctx, clouds: skyClouds(clouds, unit: size, sigma: w * 0.18, peak: 0.17, seed: 13), in: CGRect(origin: .zero, size: size),
                       noisePeriod: w * 0.4)
            let screenTop = top + 1350 * 0.235
            // The hop: in from the left under the caption, a star where it crosses the band, behind the screen and
            // out at the right.
            let star = CGPoint(x: w * 0.30, y: screenTop - 40)
            var path = Path()
            path.move(to: CGPoint(x: -20, y: screenTop + 120))
            path.addCurve(to: star, control1: CGPoint(x: w * 0.10, y: screenTop + 40), control2: CGPoint(x: w * 0.18, y: star.y))
            path.addCurve(to: CGPoint(x: w + 20, y: screenTop + 520), control1: CGPoint(x: w * 0.48, y: star.y), control2: CGPoint(x: w * 0.80, y: screenTop + 420))
            drawGoldThread(&ctx, path, core: 5.5)
            if let img = loadImage("\(rawRoot)/phone/02-route.png") {
                let sw = w * 0.70, sh = sw * Double(img.height) / Double(img.width)
                drawScreen(&ctx, img, in: CGRect(x: (w - sw) / 2, y: screenTop, width: sw, height: sh), radius: 140 * sw / 1109, edge: 2)
            }
            drawStar(&ctx, at: star, color: Ink.gold, magnitude: .first, scale: 2.0, glow: 1.6)
            drawCaption(&ctx, ["Find the way", "to any request"], size: 88, pro: false, centerX: w / 2, centerY: top + 1350 * 0.10, gap: 0, reserveTag: false, face: face)
            if tall {
                // Below the window: the app's name, small, where a reel's own text doesn't sit.
                drawFaced(&ctx, Text("Starhop").font(face.font(52 * face.scale)).tracking(face.tracking * 52 * face.scale).foregroundColor(Ink.ink2), at: CGPoint(x: w / 2, y: top / 2 + 10), smear: face.smear * 52 * face.scale)
            }
        }
    }
}
