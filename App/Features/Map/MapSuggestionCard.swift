import StarhopCore
import SwiftUI

/// A ghost card (docs/design/usability-1.md, 7): beside a lonely song's "Add Next…" or "Add Before…", a
/// song the mix check suggests, so the card has somewhere to go. A tap saves the transition and opens it,
/// as picking that song in the Song Picker would.
///
/// It reads as a suggestion, not a song on the map: a node card's size and corners, but no fill, no key
/// rail and no line to it, the add slot's dashed edge (it's a button, art bar rule 11), the art dimmed and
/// the title in `ink2`. Where a node card has its artists, it says the mix check's verdict in its band's
/// colour ("Should work", "Needs a trick: pitch"); the key and tempo sit where a node card's do (under the
/// names top to bottom, trailing left to right), so every song shows both in the same place. Fixed sizes
/// scaled by the zoom, as the map's cards are. With a pointer over it the edge turns `ink2` and it fills
/// `surface1` at 50%, as the add slot does.
struct MapSuggestionCard: View {
    let song: Song
    let result: MixCheckResult
    let axis: MapAxis
    /// The node card's art at zoom 1 (`MapMetrics.nodeArt`).
    let nodeArt: CGFloat
    /// A node card's tempo size: 12pt, 13 on the iPad's wider sky.
    let detailSize: CGFloat
    let zoom: CGFloat
    let size: CGSize
    /// False in the frozen copy of an old tree: it takes no touch or pointer.
    let isLive: Bool
    let action: () -> Void

    @State private var isHovering = false

    /// The art dims to this, so the card reads fainter than the songs on the map.
    static let artOpacity = 0.5

    /// Left to right the art is the node card's, inset 8 all round (concentric); top to bottom it's 44, so
    /// the verdict beside it has room to name its trick.
    private var art: CGFloat { (axis == .vertical ? 44 : nodeArt) * zoom }

    var body: some View {
        let z = zoom
        let shape = RoundedRectangle(cornerRadius: 16 * z, style: .continuous)
        Button(action: action) {
            HStack(spacing: 8 * z) {
                MapArtwork(song: song, size: art, requestSize: art, cornerRadius: 8 * z)
                    .opacity(Self.artOpacity)
                switch axis {
                case .vertical:
                    VStack(alignment: .leading, spacing: 3 * z) {
                        names
                        facts(vertical: true)
                    }
                    Spacer(minLength: 0)
                case .horizontal:
                    names
                    Spacer(minLength: 0)
                    facts(vertical: false)
                }
            }
            .padding(.horizontal, 8 * z)
            // Everything in the card is a shade down from a node card's: `.primary` (the tempo) is ink2 here.
            .foregroundStyle(Color.ink2)
            .frame(width: size.width, height: size.height)
            .background(Color.surface1.opacity(isHovering ? 0.5 : 0), in: shape)
            .overlay {
                shape.strokeBorder(
                    isHovering ? Color.ink2 : Color.ink3,
                    style: StrokeStyle(lineWidth: 1.5 * z, dash: [5 * z, 4 * z])
                )
            }
            .contentShape(shape)
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { isHovering = isLive && $0 }
        .animation(Motion.standard, value: isHovering)
        .allowsHitTesting(isLive)
    }

    /// The title, one line, and the verdict under it in its band's colour.
    private var names: some View {
        VStack(alignment: .leading, spacing: 2 * zoom) {
            Text(verbatim: song.display.title)
                .font(.system(size: 15 * zoom, weight: .semibold))
                .foregroundStyle(Color.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .allowsTightening(true)
            if let band = MixCheckText.band(result) {
                Text(band)
                    .font(.system(size: detailSize * zoom, weight: .semibold))
                    .foregroundStyle(MixCheckText.color(result.band))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
    }

    /// The key and the tempo, as a node card has them.
    @ViewBuilder
    private func facts(vertical: Bool) -> some View {
        if vertical {
            HStack(spacing: 5 * zoom) {
                MapKeyBadge(key: song.effectiveKey, size: .small, scale: zoom)
                MapBPM(bpm: song.effectiveBPM, prominent: false, scale: zoom, compactSize: detailSize)
            }
            .fixedSize()
        } else {
            VStack(alignment: .trailing, spacing: 3 * zoom) {
                MapKeyBadge(key: song.effectiveKey, size: .small, scale: zoom)
                MapBPM(bpm: song.effectiveBPM, prominent: false, scale: zoom, compactSize: detailSize)
            }
            .fixedSize()
        }
    }
}
