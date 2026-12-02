import StarhopCore
import SwiftUI

/// A key as its code (docs/design/rows.md, 1): the Camelot code in SF Pro semibold with monospaced digits,
/// in the key's own colour, with no fill, stroke or corner around it. Not SF Mono: its slashed zero and
/// seriffed 1 showed only on 10, 11 and 12, so those read as another face beside 2B, 8A and the BPMs
/// (group B's gate, 2026-11-29). Each size keeps a fixed minimum width (scaled with
/// Dynamic Type) and sits on its trailing edge, so a column of codes lines up on its right. No key is never a
/// "?" (docs/design/usability-1.md, 2): the column keeps its width and shows nothing, or a small `ink3`
/// spinner where the code would be while `songID` waits for its key; spoken "Key unknown".
///
/// On a selected row in the accent colour (the Mac's table with the keyboard) the code goes white. Increase
/// Contrast leaves it as it is: every key colour is above 4.5:1 on the night.
///
/// The code keeps the room the badge had, its column's width by the badge's height, and VoiceOver's frame
/// is that room: the text alone was an element 19pt wide, which the audit read as too small a hit region
/// in the iPad's table and in Find a Path (2026-11-28).
struct KeyBadge: View {
    enum Size: Sendable {
        /// 12pt, in a 30pt column: the flow chart, Jot's rows, the route sheet.
        case small
        /// 15pt, in a 38pt column: every song row.
        case regular
        /// 20pt, in a 52pt column.
        case large
        /// 26pt, centred in its column: the Song page's stat strip.
        case stat
    }

    let key: MusicalKey?
    var size: Size = .regular
    /// The song the code is for, so an empty column can say its key is being found.
    var songID: String?
    /// In a line of words rather than a column (the facts under a row's names, the transition's header): the
    /// code at its own width, with no room kept and nothing to line up on (docs/design/whole-names.md, the gate).
    var inLine = false

    init(_ key: MusicalKey?, size: Size = .regular, songID: String? = nil, inLine: Bool = false) {
        self.key = key
        self.size = size
        self.songID = songID
        self.inLine = inLine
    }

    @Environment(\.colorScheme) private var colorScheme
    /// Increased on a selected row in the accent colour (the Mac's table with the keyboard), where the key
    /// colours all but vanished (a light-mode 10B was dark blue on blue), so the code goes white there.
    @Environment(\.backgroundProminence) private var prominence

    @ScaledMetric(relativeTo: .caption) private var smallFont: CGFloat = 12
    @ScaledMetric(relativeTo: .caption) private var smallWidth: CGFloat = 30
    @ScaledMetric(relativeTo: .caption) private var smallHeight: CGFloat = 18
    @ScaledMetric(relativeTo: .subheadline) private var regularFont: CGFloat = 15
    @ScaledMetric(relativeTo: .subheadline) private var regularWidth: CGFloat = 38
    @ScaledMetric(relativeTo: .subheadline) private var regularHeight: CGFloat = 22
    @ScaledMetric(relativeTo: .title3) private var largeFont: CGFloat = 20
    @ScaledMetric(relativeTo: .title3) private var largeWidth: CGFloat = 52
    @ScaledMetric(relativeTo: .title3) private var largeHeight: CGFloat = 30
    @ScaledMetric(relativeTo: .title) private var statFont: CGFloat = 26
    @ScaledMetric(relativeTo: .title) private var statWidth: CGFloat = 52
    @ScaledMetric(relativeTo: .title) private var statHeight: CGFloat = 32

    /// The font, and the room the code keeps: the badge's old width and height (the stat's is its 26pt line).
    private var metrics: (font: CGFloat, width: CGFloat, height: CGFloat) {
        switch size {
        case .small: (smallFont, smallWidth, smallHeight)
        case .regular: (regularFont, regularWidth, regularHeight)
        case .large: (largeFont, largeWidth, largeHeight)
        case .stat: (statFont, statWidth, statHeight)
        }
    }

    /// Trailing, so a column of codes lines up on its right edge; the stat strip's is centred in its column.
    private var alignment: Alignment {
        size == .stat ? .center : inLine ? .leading : .trailing
    }

    /// In a line, the code's own width; with no key yet, room for the spinner when a key is being found, else none.
    private var inLineWidth: CGFloat? {
        key == nil && songID != nil ? metrics.font : nil
    }

    var body: some View {
        let metrics = metrics
        // An empty column is as big as a full one (the room below is wider and taller than "12B" at every
        // size), so nothing moves when a key arrives. It holds no text at all: a "12B" in clear was read by
        // the audit at 1:1, transparent or not (the Library's notice, 2026-11-28). One `Text` either way:
        // built as two branches, the inspector's codes were read as text with nothing accessible behind it.
        Text(verbatim: key.map(KeyName.code) ?? "")
            .font(.system(size: metrics.font, weight: .semibold).monospacedDigit())
            .foregroundStyle(textStyle)
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: inLine ? inLineWidth : metrics.width, minHeight: metrics.height, alignment: alignment)
            .overlay(alignment: alignment) {
                if key == nil, let songID {
                    KeyFindingSpinner(songID: songID, diameter: (metrics.font * 0.8).rounded())
                }
            }
            .contentShape(.accessibility, Rectangle())
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: KeyName.accessibilityLabel(key)))
    }

    private var textStyle: Color {
        guard let key else { return .clear }
        return prominence == .increased ? .white : KeyPalette.color(key, scheme: colorScheme)
    }
}

#if DEBUG
private struct KeyBadgeGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach([KeyBadge.Size.small, .regular, .large, .stat], id: \.self) { size in
                HStack(spacing: 6) {
                    ForEach(PreviewSamples.keys, id: \.self) { key in
                        KeyBadge(key, size: size)
                    }
                    KeyBadge(nil, size: size)
                    KeyBadge(nil, size: size, songID: "preview")
                }
            }
        }
        .padding(20)
        .background(Color.nightNavy)
    }
}

#Preview("Dark") {
    KeyBadgeGallery().preferredColorScheme(.dark)
}

#Preview("Light") {
    KeyBadgeGallery().preferredColorScheme(.light)
}
#endif
