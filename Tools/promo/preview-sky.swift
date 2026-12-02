// The App Preview v3 ground (Tools/promo/storyboard/board.swift, Place.onSky): the night with the Star Map's own nebula
// (the app's NebulaRenderer, as the store frames and the Header use it), its clouds in a ring of key colours round the
// frame's edge, so they show in the margins and under the caption while the screen covers the middle. Kept dark: a
// white caption sits straight on it with only a faint shadow.
import SwiftUI

struct PreviewSky: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(rect), with: .color(Ink.night))
            drawFarStars(&ctx, size: size, seed: 303, boost: 2.0)
            // Round the wheel, clockwise from the top left: warm over the caption, cool down the sides, pink at the foot.
            let ring: [(Double, Double, String, Double)] = [
                (0.10, 0.05, "4A", 0.8), (0.50, 0.00, "2A", 0.5), (0.92, 0.07, "12A", 0.9), (1.00, 0.30, "11A", 0.7),
                (0.98, 0.55, "10A", 0.7), (0.95, 0.82, "9B", 0.6), (0.55, 1.00, "8A", 0.6), (0.05, 0.92, "7A", 0.6),
                (0.00, 0.62, "6A", 0.6), (0.02, 0.32, "5A", 0.6),
            ]
            drawNebula(&ctx, clouds: skyClouds(ring, unit: size, sigma: w * 0.17, peak: 0.2, seed: 21), in: rect, noisePeriod: w * 0.36)
            drawVignette(&ctx, size: size, strength: 0.3)
        }
    }
}

@MainActor
func renderPreviewSky(_ which: String, out: URL) {
    render("ap-sky") { writePNG(PreviewSky(), points: CGSize(width: 443, height: 960), scale: 2, to: out.appending(path: "ap-sky.png")) }
    // The iPad's preview, 1200 x 1600: the same ring of key colours round a 3:4 frame.
    render("ap-sky-ipad") { writePNG(PreviewSky(), points: CGSize(width: 600, height: 800), scale: 2, to: out.appending(path: "ap-sky-ipad.png")) }
}
