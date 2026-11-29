import SwiftUI

/// What a song's artwork shows until its picture comes, or when it has none (docs/design/desk/2026-11-28-app-audit.md,
/// F): the song's star as the Star Map draws it, a white-hot core running out to its colour in a soft bloom of that
/// colour, in the key's B colour at 28% of the artwork, with the Camelot code under it in `ink1` at 14%. With no key,
/// the star alone in `ink2`, and no white middle: nothing is known yet. The caller lays it over the key-colour field.
///
/// The code shows only where it's 8pt or more (art 57pt and up: the Song page and the inspector); a row's 48pt
/// art would carry a 6.7pt code, too small to read. Callers leave it off where the art's corner holds a play
/// button and the surface already says the key (rows, the map's cards) and on a set's cover. The app and the
/// widget extension both compile this file, so the Try Next widget draws the same star.
struct ArtworkStar: View {
    /// The key's B colour, or nil with no key.
    let color: Color?
    /// "8A", or nil with no key.
    let code: String?
    /// The artwork's side.
    let size: CGFloat

    /// The smallest code drawn, in points.
    static let smallestCode: CGFloat = 8

    var body: some View {
        let diameter = (size * 0.28).rounded()
        let codeSize = size * 0.14
        let showsCode = code != nil && codeSize >= Self.smallestCode
        VStack(spacing: size * 0.07) {
            SongStarGlyph(color: color, diameter: diameter)
            if showsCode, let code {
                Text(verbatim: code)
                    // KeyBadge's face: SF Pro semibold with monospaced digits.
                    .font(.system(size: codeSize, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.ink1)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        // The pair sits a little above the middle, as a title does on a sleeve; the star alone is centred.
        .offset(y: showsCode ? -size * 0.02 : 0)
        .accessibilityHidden(true)
    }
}

/// A song's star (StarMapRenderer's stars): a core of `diameter`, white in its middle third and its colour at the
/// rim, in a bloom 2.6 times as wide that fades from its colour at 40%. The bloom is added light (plus lighter),
/// as the map's are, so it shows on a field of its own colour; and the core's rim is feathered a little, so at
/// the Song page's size it reads as a light, not a disc. With no colour, a plain `ink2` core with a faint bloom.
/// It takes the core's room; the bloom spills round it. Under Increase Contrast there's no bloom, as the map
/// draws none.
struct SongStarGlyph: View {
    let color: Color?
    let diameter: CGFloat

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let tint = color ?? Color.ink2
        let bloom = diameter * 2.6
        ZStack {
            if contrast != .increased {
                Circle()
                    .fill(RadialGradient(
                        stops: [
                            .init(color: tint.opacity(color == nil ? 0.16 : 0.40), location: 0),
                            .init(color: tint.opacity(color == nil ? 0.06 : 0.16), location: 0.3),
                            .init(color: tint.opacity(color == nil ? 0.02 : 0.045), location: 0.6),
                            .init(color: tint.opacity(0), location: 1),
                        ],
                        center: .center, startRadius: 0, endRadius: bloom / 2
                    ))
                    .frame(width: bloom, height: bloom)
                    .blendMode(.plusLighter)
            }
            if color != nil {
                Circle()
                    .fill(RadialGradient(
                        stops: [
                            .init(color: .white.opacity(0.95), location: 0),
                            .init(color: .white.opacity(0.95), location: 0.3),
                            .init(color: tint, location: 0.7),
                            // The rim's feather.
                            .init(color: tint, location: 0.9),
                            .init(color: tint.opacity(0), location: 1),
                        ],
                        center: .center, startRadius: 0, endRadius: diameter / 2
                    ))
                    .frame(width: diameter, height: diameter)
            } else {
                Circle()
                    .fill(RadialGradient(
                        stops: [
                            .init(color: tint, location: 0),
                            .init(color: tint, location: 0.9),
                            .init(color: tint.opacity(0), location: 1),
                        ],
                        center: .center, startRadius: 0, endRadius: diameter / 2
                    ))
                    .frame(width: diameter, height: diameter)
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}
