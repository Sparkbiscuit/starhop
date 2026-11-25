import StarhopCore
import SwiftUI

/// A key as a badge in its own colour (docs/design/m0-screens.md, Components): the Camelot code in
/// monospaced semibold, key-colour text on a fill of the key colour, with a stroke. Heights and minimum
/// widths are fixed per size (and scale with Dynamic Type), so a column of badges lines up. No key is never
/// a "?" (docs/design/usability-1.md, 2): the badge's shape filled in `surface2`, with no outline (an
/// `ink3` one in Increase Contrast) and nothing inside, or a small `ink3` spinner while `songID` waits to be analysed; spoken "Key unknown".
struct KeyBadge: View {
    enum Size: Sendable {
        case small
        case regular
        case large
    }

    let key: MusicalKey?
    var size: Size = .regular
    /// The song the badge is for, so an empty one can say its key is being found.
    var songID: String?

    init(_ key: MusicalKey?, size: Size = .regular, songID: String? = nil) {
        self.key = key
        self.size = size
        self.songID = songID
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    /// Increased on a selected row in the accent colour (the Mac's table with the keyboard), where the key
    /// colours all but vanished (a light-mode 10B was dark blue on blue), so the badge goes white there.
    @Environment(\.backgroundProminence) private var prominence

    private var onAccent: Bool { prominence == .increased }
    @Environment(\.keyBadgeOnSelection) private var onSelection

    @ScaledMetric(relativeTo: .caption2) private var smallHeight: CGFloat = 18
    @ScaledMetric(relativeTo: .caption2) private var smallWidth: CGFloat = 30
    @ScaledMetric(relativeTo: .caption2) private var smallFont: CGFloat = 11
    @ScaledMetric(relativeTo: .footnote) private var regularHeight: CGFloat = 22
    @ScaledMetric(relativeTo: .footnote) private var regularWidth: CGFloat = 38
    @ScaledMetric(relativeTo: .footnote) private var regularFont: CGFloat = 13
    @ScaledMetric(relativeTo: .title3) private var largeHeight: CGFloat = 30
    @ScaledMetric(relativeTo: .title3) private var largeWidth: CGFloat = 52
    @ScaledMetric(relativeTo: .title3) private var largeFont: CGFloat = 17

    private var metrics: (height: CGFloat, width: CGFloat, font: CGFloat) {
        switch size {
        case .small: (smallHeight, smallWidth, smallFont)
        case .regular: (regularHeight, regularWidth, regularFont)
        case .large: (largeHeight, largeWidth, largeFont)
        }
    }

    private let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)

    var body: some View {
        let metrics = metrics
        Group {
            if let key {
                Text(verbatim: KeyName.code(key))
                    .font(.system(size: metrics.font, weight: .semibold, design: .monospaced))
                    .foregroundStyle(textStyle)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, metrics.height * 0.28)
                    .frame(minWidth: metrics.width)
                    .frame(height: metrics.height)
                    .background(fill, in: shape)
                    .overlay(shape.strokeBorder(stroke, lineWidth: 1))
            } else {
                fill
                    .clipShape(shape)
                    .frame(width: metrics.width, height: metrics.height)
                    .overlay(shape.strokeBorder(stroke, style: EmptyKeyBadge.outline))
                    .overlay {
                        if let songID { KeyFindingSpinner(songID: songID, diameter: metrics.height * 0.6) }
                    }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: KeyName.accessibilityLabel(key)))
    }

    private var textStyle: Color {
        if onAccent { return key == nil ? .white.opacity(0.75) : .white }
        guard let key else { return .ink2 }
        return KeyPalette.color(key, scheme: colorScheme)
    }

    private var fill: Color {
        guard let key else { return onAccent ? .white.opacity(0.08) : EmptyKeyBadge.fill }
        if onAccent { return .white.opacity(0.18) }
        // A lighter wash on a selected dark row, so the key's text keeps 4.5:1 over the row's `surface3`.
        if onSelection, colorScheme == .dark { return KeyPalette.base(key).opacity(0.10) }
        return KeyPalette.base(key).opacity(KeyPalette.fillOpacity(colorScheme))
    }

    private var stroke: Color {
        if onAccent { return .white.opacity(contrast == .increased ? 0.8 : 0.5) }
        // No outline on an empty badge: outlined, it read as a checkbox, or an empty field at the Song page's size.
        guard let key else { return contrast == .increased ? .ink3 : .clear }
        return KeyPalette.base(key).opacity(KeyPalette.strokeOpacity(highContrast: contrast == .increased))
    }
}

extension EmptyKeyBadge {
    /// The empty badge is a blank chip among the coloured ones, filled and not outlined: hollow, it read
    /// as a checkbox in a row (Nick pass, 504 dry run).
    static let fill = Color.surface2
}

extension EnvironmentValues {
    /// The badge sits on a selected table row (`surface3`), where its fill is lighter.
    @Entry var keyBadgeOnSelection = false
}

#if DEBUG
private struct KeyBadgeGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach([KeyBadge.Size.small, .regular, .large], id: \.self) { size in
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
