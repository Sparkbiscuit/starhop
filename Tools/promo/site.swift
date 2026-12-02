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
    var face: CaptionFace = .starhop
    var body: some View {
        // Redrawn 2026-12-01, late night (promo.md, Status): no phone screen and no status bar, since social shows no
        // phone screens (Nick). The picture is the Star Map's own render (SkyBanner, from the demo store through
        // build/promo/social/banners.txt): the request's route lit, Velvet Static to Tidewater, with only its names,
        // on the app's own sky. The caption sits straight on it; the cover adds the lockup above, where a reel's own
        // text doesn't sit.
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let top = tall ? (h - 1350) / 2 : 0.0   // the 4:5 window inside the cover
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.night))
            // The sky is rendered at 2160 x 4800 with clear night above the constellation (banners.txt), and cropped at
            // half scale so the caption sits in that clear night, never on a star (nothing behind a caption: Nick, twice),
            // with the lit route in the lower half. The cover adds the lockup above and keeps the route clear of a reel's
            // own text at the bottom.
            let crop = tall ? CGRect(x: 0, y: 260, width: 2160, height: 3840) : CGRect(x: 0, y: 640, width: 2160, height: 2700)
            if let sky = loadImage("\(rawRoot)/banner/social-sky.png"), let img = sky.cropping(to: crop) {
                ctx.draw(Image(decorative: img, scale: 1), in: CGRect(origin: .zero, size: size))
            } else {
                drawFarStars(&ctx, size: size, seed: 71, boost: 2.4, density: 1.2)
            }
            drawCaption(&ctx, ["Find the way", "to any request"], size: 88, pro: false, centerX: w / 2, centerY: top + 1350 * (tall ? 0.10 : 0.16), gap: 0, reserveTag: false, face: face)
            if tall {
                drawLogo(&ctx, centre: CGPoint(x: w / 2, y: top / 2 + 10), cap: 30)
            }
        }
    }
}
