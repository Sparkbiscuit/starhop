import StarhopCore
import SwiftUI

/// The top of the transition editor (docs/design/m1-screens.md, Transition, 1): the two songs side by side,
/// each with its art over its title, artists, key and BPM, and between the arts, at their middle height, the
/// hop: a 3pt line in a gradient from the first song's key colour to the second's, ending in a 6pt dot in
/// the second's colour, dashed while the pair is an idea or heard and solid once tested or played, as the Star
/// Map draws it (docs/design/star-map.md, Status). A mashup shows the merge arrows there instead. Under the
/// line, in a 44pt seam between the two columns, the star.
///
/// At accessibility sizes the two stack, From over To, each full width and centred, with the hop running down
/// between them and the star beside it, so a name never breaks inside a word (desk/2026-11-28-app-audit.md, G).
/// Below them, side by side each title and artist may take two lines; a name that needs more stacks the header
/// the same way, each side wrapping whole (docs/design/whole-names.md).
///
/// The art plays the song's preview, as every artwork does (docs/spec/legal.md: play is one tap away
/// wherever artwork appears); the words under it open the song.
struct TransitionHeader: View {
    let from: Song
    let to: Song
    let kind: TransitionKind
    /// Dashed for an idea or a heard pair, solid once tested or played.
    let status: TransitionStatus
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

    /// The star's column between the two songs, which is also its 44pt target.
    private static let seam: CGFloat = 44
    /// Clear space between an art and the end of the line.
    private static let lineInset: CGFloat = 8

    private var wraps: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        if wraps {
            stacked
        } else {
            // A credit left out in the stacked header doesn't count against the side-by-side one.
            WholeNamesFit(credits: [
                WholeCreditCheck(text: from.display.artists, font: .caption),
                WholeCreditCheck(text: to.display.artists, font: .caption),
            ]) { leftOut in
                SideBySide(seam: Self.seam) {
                    side(from, layout: .beside(leavingOutArtists: leftOut.contains(0)))
                    side(to, layout: .beside(leavingOutArtists: leftOut.contains(1)))
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
                .overlay(alignment: .top) { hop }
                // Just under the line, between the two arts.
                .overlay(alignment: .top) { star.offset(y: artSize / 2) }
            } stacked: {
                stacked
            }
        }
    }

    /// From over To, the hop running down between them.
    private var stacked: some View {
        VStack(spacing: 0) {
            side(from, layout: .stacked)
            stackedHop
            side(to, layout: .stacked)
        }
    }

    // MARK: - A song

    private enum SideLayout {
        /// Half the header: the title and the artists two lines each at most, as `SideBySide` measures them; the
        /// artists not measured where they're left out anyway.
        case beside(leavingOutArtists: Bool)
        /// The header's width: the title whole, the artists in two lines or none.
        case stacked
    }

    private func side(_ song: Song, layout: SideLayout) -> some View {
        VStack(spacing: 8) {
            PreviewButton(song: song, style: .artwork, artSize: artSize)
            Button {
                onOpenSong(song)
            } label: {
                VStack(spacing: 2) {
                    switch layout {
                    case let .beside(leavingOutArtists):
                        WholeTitle(song.display.title, style: .subheadline, weight: .semibold, idealLines: 2)
                            .foregroundStyle(Color.primary)
                        WholeCredit(song.display.artists, font: .caption, idealLines: 2)
                            .foregroundStyle(Color.ink2)
                            .wholeIdealWidth(ignored: leavingOutArtists)
                    case .stacked:
                        WholeTitle(song.display.title, style: .subheadline, weight: .semibold)
                            .foregroundStyle(Color.primary)
                        WholeCredit(song.display.artists, font: .caption)
                            .foregroundStyle(Color.ink2)
                    }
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
            // One element in place of the button drops its trait and press (the 1.1 walk): both back.
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onOpenSong(song) }
            // Voice Control: the title the tile shows.
            .accessibilityInputLabels([Text(verbatim: song.display.title)])
            .accessibilityHint(Text(.playerOpenSongHint))
        }
    }

    @ViewBuilder
    private func facts(_ song: Song) -> some View {
        // A line of words, not a column: the code at its own width, so the pair sits centred.
        KeyBadge(song.effectiveKey, size: .small, songID: song.id, inLine: true)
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
            HopLine(from: keyColor(from), to: keyColor(to), isDashed: status < .tested)
                .frame(width: lineLength, height: 6)
                .offset(y: artSize / 2 - 3)
                .accessibilityHidden(true)
        }
    }

    /// The hop at accessibility sizes: down from the first song to the second, centred, with the star beside it
    /// in the seam's 44pt.
    private var stackedHop: some View {
        HStack(spacing: 0) {
            Color.clear
                .frame(width: Self.seam, height: 1)
            Group {
                if kind == .mashup {
                    Image(systemName: "arrow.triangle.merge")
                        .font(.system(size: 17))
                        .foregroundStyle(Color.ink2)
                        .accessibilityLabel(Text(.mapStatusMashup))
                } else {
                    HopLine(from: keyColor(from), to: keyColor(to), isDashed: status < .tested, axis: .vertical)
                        .frame(width: 6, height: Self.stackedHopLength)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: Self.seam)
            star
        }
        .padding(.vertical, 10)
    }

    /// The hop's length when it runs down between the stacked songs.
    private static let stackedHopLength: CGFloat = 44

    private func keyColor(_ song: Song) -> Color {
        song.effectiveKey.map(KeyPalette.base) ?? Color.ink3
    }

    // MARK: - The star

    private var star: some View {
        Button {
            Haptics.selection()
            if !reduceMotion { starBounces += 1 }
            onToggleStar()
        } label: {
            // A favourite is a heart, never gold: the star means the rating and nothing else (the art director,
            // 2026-12-01, after the Nick pass found two gold stars on one transition).
            Image(systemName: isStarred ? "heart.fill" : "heart")
                .font(.system(size: 22))
                .foregroundStyle(isStarred ? Color.ink1 : Color.ink2)
                .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
                .symbolEffect(.bounce, options: .nonRepeating, value: starBounces)
                .frame(width: Self.seam, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .animation(Motion.standard, value: isStarred)
        .accessibilityLabel(Text(.commandStar))
        .accessibilityAddTraits(isStarred ? [.isToggle, .isSelected] : .isToggle)
        .help(Text(.commandStar))
        .accessibilityIdentifier("transition.star")
    }
}

/// The two songs side by side in equal columns with the seam between them, top-aligned. Its ideal width is two
/// of the wider side's ideal and the seam, so `ViewThatFits` takes it only where both sides fit their half.
private struct SideBySide: Layout {
    let seam: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let column = column(proposal.width, subviews: subviews)
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0
        return CGSize(width: proposal.width ?? column * 2 + seam, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = column(bounds.width, subviews: subviews)
        for (index, subview) in subviews.enumerated() {
            let x = bounds.minX + CGFloat(index) * (column + seam)
            subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: column, height: nil))
        }
    }

    private func column(_ width: CGFloat?, subviews: Subviews) -> CGFloat {
        guard let width else { return subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0 }
        return max(0, (width - seam) / 2)
    }
}

/// The hop between the two songs: a 3pt line shading from the first key's colour to the second's, with a 6pt
/// dot in the second's at its end. Round caps when solid; dashed [4, 4] with butt caps for an idea or a heard
/// pair, the map's own dash. Across, left to right, beside each other; down, top to bottom, when the songs stack.
private struct HopLine: View {
    let from: Color
    let to: Color
    let isDashed: Bool
    var axis: Axis = .horizontal

    var body: some View {
        thickness
            .overlay(alignment: axis == .horizontal ? .trailing : .bottom) {
                Circle()
                    .fill(to)
                    .frame(width: 6, height: 6)
            }
    }

    /// The line at 3pt, centred across the frame's other dimension.
    @ViewBuilder
    private var thickness: some View {
        switch axis {
        case .horizontal: line.frame(height: 3).frame(maxHeight: .infinity)
        case .vertical: line.frame(width: 3).frame(maxWidth: .infinity)
        }
    }

    private var gradient: LinearGradient {
        axis == .horizontal
            ? LinearGradient(colors: [from, to], startPoint: .leading, endPoint: .trailing)
            : LinearGradient(colors: [from, to], startPoint: .top, endPoint: .bottom)
    }

    @ViewBuilder
    private var line: some View {
        if isDashed {
            HopPath(axis: axis)
                // Short of the dot, so the last dash never runs into it.
                .stroke(gradient, style: StrokeStyle(lineWidth: 3, lineCap: .butt, dash: [4, 4]))
                .padding(axis == .horizontal ? .trailing : .bottom, 6)
        } else {
            Capsule().fill(gradient)
        }
    }
}

/// A straight line through the middle of its frame: leading edge to trailing, or top to bottom.
private struct HopPath: Shape {
    var axis: Axis = .horizontal

    func path(in rect: CGRect) -> Path {
        Path { path in
            switch axis {
            case .horizontal:
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            case .vertical:
                path.move(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            }
        }
    }
}
