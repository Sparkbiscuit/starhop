import SwiftUI

/// What a song's artwork shows until its picture comes, or when it has none (docs/design/desk/2026-11-28-app-audit.md,
/// F): the song's star as the Star Map draws it, a white-hot core running out to its colour in a soft bloom of that
/// colour, in the key's B colour, in a room 28% of the artwork wide (its core at most 20pt, SongStarGlyph), with the
/// Camelot code under it in `ink1` at 14%. With no key, the star alone in `ink2`, and no white middle: nothing is
/// known yet. The caller lays it over the key-colour field.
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

/// A song's star (StarMapRenderer's stars) in a room `diameter` wide: a core of at most 20pt centred in it, white
/// in its middle third and its colour at the rim, in a bloom 2.6 times the room that fades from its colour at 40%.
/// Small hot star, wide soft glow, as the map draws a star you've zoomed to: a core that grew with the art read as
/// a lit ball on the Song page, and with no key as a grey avatar (the gate on group F). Rows' rooms are under
/// 20pt, so there the core is the room. The bloom is added light (plus lighter), as the map's are, so it shows on
/// a field of its own colour; the core's rim is feathered a little. With no colour, a plain `ink2` core with a
/// faint bloom. It takes the room; the bloom spills round it. Under Increase Contrast there's no bloom, as the
/// map draws none.
struct SongStarGlyph: View {
    let color: Color?
    /// The star's room: the frame it takes, and what the bloom is measured from.
    let diameter: CGFloat

    /// The largest core drawn, in points.
    static let largestCore: CGFloat = 20

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let tint = color ?? Color.ink2
        let bloom = diameter * 2.6
        let core = min(diameter, Self.largestCore)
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
                        center: .center, startRadius: 0, endRadius: core / 2
                    ))
                    .frame(width: core, height: core)
            } else {
                Circle()
                    .fill(RadialGradient(
                        stops: [
                            .init(color: tint, location: 0),
                            .init(color: tint, location: 0.9),
                            .init(color: tint.opacity(0), location: 1),
                        ],
                        center: .center, startRadius: 0, endRadius: core / 2
                    ))
                    .frame(width: core, height: core)
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}
