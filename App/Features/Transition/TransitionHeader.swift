import StarhopCore
import SwiftUI

/// The top of the transition editor (docs/design/m1-screens.md, Transition, 1): the two songs side by side,
/// each with its art over its title, artists, key and BPM, and between the arts, at their middle height, the
/// hop: a 3pt line in a gradient from the first song's key colour to the second's, ending in a 6pt dot in
/// the second's colour. A mashup shows the merge arrows there instead. Under the line, in a 44pt seam
/// between the two columns, the star.
///
/// The art plays the song's preview, as every artwork does (docs/spec/legal.md: play is one tap away
/// wherever artwork appears); the words under it open the song.
struct TransitionHeader: View {
    let from: Song
    let to: Song
    let kind: TransitionKind
    /// 88 in the sheet, 64 in the inspector.
    let artSize: CGFloat
    let isStarred: Bool
    let onToggleStar: () -> Void
    let onOpenSong: (Song) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The row's width, for the hop's length: it runs from one art's inner edge to the other's.
    @State private var rowWidth: CGFloat = 0
    @State private var starBounces = 0
    @State private var starTaps = 0

    /// The star's column between the two songs, which is also its 44pt target.
    private static let seam: CGFloat = 44
    /// Clear space between an art and the end of the line.
    private static let lineInset: CGFloat = 8

    private var wraps: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            side(from)
                .frame(maxWidth: .infinity)
            Color.clear
                .frame(width: Self.seam, height: 1)
            side(to)
                .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
        .overlay(alignment: .top) { hop }
        .overlay(alignment: .top) { star }
    }

    // MARK: - A song

    private func side(_ song: Song) -> some View {
        VStack(spacing: 8) {
            PreviewButton(song: song, style: .artwork, artSize: artSize)
            Button {
                onOpenSong(song)
            } label: {
                VStack(spacing: 2) {
                    Text(verbatim: song.display.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(wraps ? nil : 1)
                    Text(verbatim: song.display.artists)
                        .font(.caption)
                        .foregroundStyle(Color.ink2)
                        .lineLimit(wraps ? nil : 1)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) { facts(song) }
                        VStack(spacing: 4) { facts(song) }
                    }
                    .padding(.top, 3)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken(song)))
            .accessibilityHint(Text(.playerOpenSongHint))
        }
    }

    @ViewBuilder
    private func facts(_ song: Song) -> some View {
        KeyBadge(song.effectiveKey, size: .small)
        BPMText(song.effectiveBPM)
            .font(.caption.monospacedDigit())
    }

    /// "Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM."
    private func spoken(_ song: Song) -> String {
        [
            song.display.title + ", " + song.display.artists,
            KeyName.accessibilityLabel(song.effectiveKey),
            BPMText.accessibilityLabel(song.effectiveBPM),
        ]
        .map { $0.hasSuffix(".") ? $0 : $0 + "." }
        .joined(separator: " ")
    }

    // MARK: - The hop

    /// The line from the art's inner edge to the other's: the gap between the two arts (half a column less
    /// the art, on each side, plus the seam), less a margin at each end.
    private var lineLength: CGFloat {
        let column = max(0, (rowWidth - Self.seam) / 2)
        return max(0, column + Self.seam - artSize - 2 * Self.lineInset)
    }

    @ViewBuilder
    private var hop: some View {
        if kind == .mashup {
            Image(systemName: "arrow.triangle.merge")
                .font(.system(size: 17))
                .foregroundStyle(Color.ink2)
                .offset(y: artSize / 2 - 10)
                .accessibilityLabel(Text(.mapStatusMashup))
        } else {
            HopLine(from: keyColor(from), to: keyColor(to))
                .frame(width: lineLength, height: 6)
                .offset(y: artSize / 2 - 3)
                .accessibilityHidden(true)
        }
    }

    private func keyColor(_ song: Song) -> Color {
        song.effectiveKey.map(KeyPalette.base) ?? Color.ink3
    }

    // MARK: - The star

    private var star: some View {
        Button {
            starTaps += 1
            if !reduceMotion { starBounces += 1 }
            onToggleStar()
        } label: {
            Image(systemName: isStarred ? "star.fill" : "star")
                .font(.system(size: 22))
                .foregroundStyle(isStarred ? Color.starGold : Color.ink2)
                .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
                .symbolEffect(.bounce, options: .nonRepeating, value: starBounces)
                .frame(width: Self.seam, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        // Just under the line, between the two arts.
        .offset(y: artSize / 2)
        .animation(Motion.standard, value: isStarred)
        .sensoryFeedback(.selection, trigger: starTaps)
        .accessibilityLabel(Text(.commandStar))
        .accessibilityAddTraits(isStarred ? [.isToggle, .isSelected] : .isToggle)
        .help(Text(.commandStar))
        .accessibilityIdentifier("transition.star")
    }
}

/// The hop between the two songs: a 3pt line with round caps, shading from the first key's colour to the
/// second's, and a 6pt dot in the second's at its end.
private struct HopLine: View {
    let from: Color
    let to: Color

    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [from, to], startPoint: .leading, endPoint: .trailing))
            .frame(height: 3)
            .frame(maxHeight: .infinity)
            .overlay(alignment: .trailing) {
                Circle()
                    .fill(to)
                    .frame(width: 6, height: 6)
            }
    }
}
