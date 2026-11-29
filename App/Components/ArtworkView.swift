import StarhopCore
import SwiftUI

/// Album artwork at a square size (docs/design/m0-screens.md, Components). The template's `{w}x{h}` is
/// filled at the size × display scale, rounded up to the next 100px, through `ArtworkLoader`. Until it
/// arrives, a gradient in the song's key colour with the song's star on it (`ArtworkPlaceholder`); the art
/// fades in over 0.2s. Corners are 18% of the size, as in rows, unless the caller passes its own radius
/// (concentric with a card).
struct ArtworkView: View {
    let template: String?
    let size: CGFloat
    let key: MusicalKey?
    var cornerRadius: CGFloat?
    /// Whether the placeholder's star carries its code: off where the art's corner holds a play button and
    /// the surface says the key in its own words (the rows), and in a set's mosaic, which is no one song.
    var showsCode: Bool

    init(template: String?, size: CGFloat, key: MusicalKey?, cornerRadius: CGFloat? = nil, showsCode: Bool = true) {
        self.template = template
        self.size = size
        self.key = key
        self.cornerRadius = cornerRadius
        self.showsCode = showsCode
    }

    @Environment(\.displayScale) private var displayScale
    @State private var loaded: Loaded?

    private struct Loaded: Equatable {
        let url: URL
        let image: CGImage
    }

    private var url: URL? {
        ArtworkLoader.url(template: template, points: size, scale: displayScale)
    }

    var body: some View {
        let url = url
        let image = loaded.flatMap { $0.url == url ? $0.image : nil } ?? url.flatMap(ArtworkLoader.shared.cachedImage)
        // The placeholder only while there's no picture: under one, it showed its note through the cover
        // whenever the art was drawn at part opacity (gate round 3).
        ZStack {
            if let image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .transition(.opacity)
            } else {
                ArtworkPlaceholder(key: key, size: size, showsCode: showsCode)
                    .transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? size * 0.18, style: .continuous))
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url, ArtworkLoader.shared.cachedImage(for: url) == nil else { return }
            guard let image = await ArtworkLoader.shared.image(for: url), !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                loaded = Loaded(url: url, image: image)
            }
        }
    }
}

/// What an artwork shows until it loads, or when there's none: the key-colour field, and on it the song's
/// star in the key's B colour with its code under it (`ArtworkStar`; docs/design/desk/2026-11-28-app-audit.md,
/// F). Not every music app's note: the star is the one the Star Map draws for the song. No key: the star
/// alone, in `ink2`, on a neutral field.
struct ArtworkPlaceholder: View {
    let key: MusicalKey?
    let size: CGFloat
    /// The code under the star, where the size allows (`ArtworkStar`).
    var showsCode = true

    var body: some View {
        let tint = key.map(KeyPalette.base) ?? Color.ink3
        ZStack {
            Color.surface2
            LinearGradient(
                colors: [tint.opacity(0.55), tint.opacity(0.18)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            ArtworkStar(color: key.map(KeyPalette.starColor), code: showsCode ? key.map(KeyName.code) : nil, size: size)
        }
    }
}

#if DEBUG
private struct ArtworkGallery: View {
    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(template: nil, size: 120, key: PreviewSamples.keys[0])
            ArtworkView(template: nil, size: 96, key: PreviewSamples.keys[1])
            ArtworkView(template: nil, size: 64, key: PreviewSamples.keys[3])
            ArtworkView(template: nil, size: 48, key: nil)
            ArtworkView(template: nil, size: 48, key: PreviewSamples.keys[5])
            ArtworkView(template: nil, size: 32, key: PreviewSamples.keys[6])
        }
        .padding(20)
        .background(Color.nightNavy)
    }
}

#Preview("Dark") {
    ArtworkGallery().preferredColorScheme(.dark)
}

#Preview("Light") {
    ArtworkGallery().preferredColorScheme(.light)
}
#endif
