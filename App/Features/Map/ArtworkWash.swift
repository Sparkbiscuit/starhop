import StarhopCore
import SwiftUI

/// The sky takes the song's colour (docs/design/m0-screens.md, Layers and "What makes it magical"): the
/// focus song's artwork, a 60px copy blurred by 90 at 18% on iPhone and 24% on iPad and the Mac, where the
/// wider sky read near black at 18% (gate round 1). Behind the stars. It crossfades on a refocus
/// (`Motion.wash`) and is off with Reduce Transparency. Fixed to the window, not the map.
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
                        .opacity(MapDevice.current == .phone ? 0.18 : 0.24)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .task(id: song.artworkURL) {
            guard let url = ArtworkLoader.url(template: song.artworkURL, points: Self.side, scale: 1) else { return }
            if let cached = ArtworkLoader.shared.cachedImage(for: url) {
                image = cached
            } else if let loaded = await ArtworkLoader.shared.image(for: url), !Task.isCancelled {
                withAnimation(Motion.wash.current) { image = loaded }
            }
        }
    }
}
