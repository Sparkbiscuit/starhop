import CoreGraphics
import StarhopCore
import SwiftUI

/// The sky takes the song's colour (docs/design/m0-screens.md, Layers and "What makes it magical"): the
/// focus song's artwork, a 60px copy blurred by 90 at 18% on iPhone and 24% on iPad and the Mac, where the
/// wider sky read near black at 18% (gate round 1). Behind the stars. It crossfades on a refocus
/// (`Motion.wash`) and is off with Reduce Transparency. Fixed to the window, not the map.
///
/// The copy is capped first (`WashCap`), so a light cover can't grey the night: a white one lands about as
/// light as `surface2`, and a dark one is drawn as it is (gate round 2).
struct ArtworkWash: View {
    let song: Song?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            if !reduceTransparency, let song, song.artworkURL != nil {
                WashImage(song: song)
                    .id(song.id)
                    .transition(.opacity)
            }
        }
        .animation(Motion.wash, value: song?.id)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct WashImage: View {
    let song: Song

    @State private var image: CGImage?

    /// The 60px copy, drawn small and blurred there, then scaled up: the same picture as blurring it at full
    /// size by 90, for a fraction of the work.
    private static let side: CGFloat = 60

    @WindowDevice private var device

    /// 18% in a compact window, 24% in a wider one (art bar, departure 5).
    private var washOpacity: Double { device == .phone ? 0.18 : 0.24 }

    var body: some View {
        GeometryReader { proxy in
            let longest = max(proxy.size.width, proxy.size.height, 1)
            let factor = longest / Self.side
            ZStack {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.medium)
                        .aspectRatio(contentMode: .fill)
                        .frame(width: Self.side, height: Self.side)
                        .blur(radius: 90 / factor, opaque: true)
                        .scaleEffect(factor)
                        .opacity(washOpacity)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        // Again when the window's wash opacity changes (an iPhone Duo folded or opened out): the cap is for it.
        .task(id: WashKey(artworkURL: song.artworkURL, opacity: washOpacity)) {
            guard let url = ArtworkLoader.url(template: song.artworkURL, points: Self.side, scale: 1) else { return }
            let opacity = washOpacity
            if let cached = ArtworkLoader.shared.cachedImage(for: url) {
                image = WashCap.capped(cached, opacity: opacity) ?? cached
            } else if let loaded = await ArtworkLoader.shared.image(for: url), !Task.isCancelled {
                let capped = WashCap.capped(loaded, opacity: opacity) ?? loaded
                withAnimation(Motion.wash.current) { image = capped }
            }
        }
    }
}

/// What the wash's copy of a cover is made for: the cover, and the opacity its lightness is capped for.
private struct WashKey: Hashable {
    let artworkURL: String?
    let opacity: Double
}

/// Caps how light the wash's copy of a cover can be. Over `nightNavy` at the wash's opacity, a white cover
/// would lift the sky to a flat grey (Saving Up's did). The blur turns the copy into its neighbourhoods'
/// average colours, so the cap works on those: where a neighbourhood (a quarter of the cover across) is
/// brighter than the cap, its pixels are drawn toward `nightNavy`, keeping their hue, until it's at the
/// cap; the cap is where white lands no lighter than `surface2`. Darker neighbourhoods, so dark covers, and
/// a dark cover's small bright details, are left exactly as they are.
enum WashCap {
    /// `nightNavy` and `surface2`, dark, in 8-bit sRGB.
    private static let navy: (Double, Double, Double) = (6, 9, 17)
    private static let surface2: (Double, Double, Double) = (23, 30, 44)

    /// How far above `nightNavy`'s brightness a pixel may be, at `opacity`: white drawn toward navy just far
    /// enough that, laid over navy at that opacity, no channel ends up lighter than `surface2`.
    static func allowedLift(opacity: Double) -> Double {
        let k = min(
            (surface2.0 - navy.0) / (opacity * (255 - navy.0)),
            (surface2.1 - navy.1) / (opacity * (255 - navy.1)),
            (surface2.2 - navy.2) / (opacity * (255 - navy.2))
        )
        return min(1, k) * (luma(255, 255, 255) - luma(navy.0, navy.1, navy.2))
    }

    /// A copy of `image` whose neighbourhoods are at most `allowedLift(opacity:)` brighter than `nightNavy`,
    /// or nil if it can't be drawn.
    static func capped(_ image: CGImage, opacity: Double) -> CGImage? {
        let width = image.width, height = image.height
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        let lift = allowedLift(opacity: opacity)
        let base = luma(navy.0, navy.1, navy.2)

        // Each pixel's brightness above navy, colour unpremultiplied (covers are opaque; for any that aren't,
        // the colour is what's capped).
        var over = [Double](repeating: 0, count: width * height)
        for p in 0..<(width * height) {
            let i = p * 4
            let alpha = max(Double(pixels[i + 3]) / 255, 1e-6)
            over[p] = luma(Double(pixels[i]) / alpha, Double(pixels[i + 1]) / alpha, Double(pixels[i + 2]) / alpha) - base
        }
        // Its neighbourhood's average, over a square an eighth of the cover either side, from a summed table.
        var sum = [Double](repeating: 0, count: (width + 1) * (height + 1))
        for y in 0..<height {
            var row = 0.0
            for x in 0..<width {
                row += over[y * width + x]
                sum[(y + 1) * (width + 1) + x + 1] = sum[y * (width + 1) + x + 1] + row
            }
        }
        let radius = max(1, min(width, height) / 8)
        for y in 0..<height {
            for x in 0..<width {
                let x0 = max(0, x - radius), x1 = min(width, x + radius + 1)
                let y0 = max(0, y - radius), y1 = min(height, y + radius + 1)
                let total = sum[y1 * (width + 1) + x1] - sum[y0 * (width + 1) + x1] - sum[y1 * (width + 1) + x0]
                    + sum[y0 * (width + 1) + x0]
                let average = total / Double((x1 - x0) * (y1 - y0))
                guard average > lift else { continue }
                let f = lift / average
                let i = (y * width + x) * 4
                let alpha = Double(pixels[i + 3]) / 255
                guard alpha > 0 else { continue }
                let r = Double(pixels[i]) / alpha, g = Double(pixels[i + 1]) / alpha, b = Double(pixels[i + 2]) / alpha
                pixels[i] = channel(navy.0 + (r - navy.0) * f, alpha)
                pixels[i + 1] = channel(navy.1 + (g - navy.1) * f, alpha)
                pixels[i + 2] = channel(navy.2 + (b - navy.2) * f, alpha)
            }
        }
        return context.makeImage()
    }

    private static func luma(_ r: Double, _ g: Double, _ b: Double) -> Double {
        0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    private static func channel(_ value: Double, _ alpha: Double) -> UInt8 {
        UInt8(min(max((value * alpha).rounded(), 0), 255))
    }
}
