import SwiftUI

/// One way songs come in, as a line of type on the night (docs/design/path-and-add.md, Add Songs; rows.md 6):
/// the way's glyph in `goldText` in its own column, the title semibold `ink1` with its line in `ink2` under it,
/// and a `chevron.right` trailing. No card, no capsule, no fill: the rows are grouped by space. The whole row is
/// the button; pressed (or under the pointer), `ink1` at 6% sits behind it at radius 12, as a list row
/// highlights. That highlight reaches `bleed` past the column on each side, so the glyphs and the titles keep
/// to the column's own edges.
///
/// Add Songs, the Map's and the Library's empty states (`AddChoices`) and onboarding's page 4 (`OnboardingBring`)
/// all list the ways with it, fed by `OnboardingWayIn`, so there's one way to show the ways in, everywhere.
///
/// - iPhone and iPad: at least 64pt tall, the glyph 20pt medium in a 30pt column, the title 17, the line 14 and
///   the chevron 13, all growing with Dynamic Type (the line wraps, the chevron stays trailing). The glyph and
///   the chevron stop growing a little past the largest standard size, so at accessibility sizes the words
///   keep the width, and they sit on the title's first line.
/// - Mac: at least 52pt, the glyph 17pt, the title `.body` and the line `.subheadline`.
/// - Without its line (`showsLine` false: the empty Map's and Library's ways in on a sideways iPhone, art-gaps 19):
///   the glyph, the title and the chevron, 48pt tall, and the line is the row's VoiceOver hint instead.
struct WayInRow: View {
    let way: OnboardingWayIn
    /// The button's accessibility identifier.
    let identifier: String
    /// A read under way from this row (Import from djay): a spinner where the glyph was.
    var isWorking = false
    /// A line under the row, aligned with the title: djay's non-affiliation line.
    var footnote: LocalizedStringResource?
    /// The way's line under its title. Without it the row is 48pt tall, and VoiceOver reads the line as the
    /// row's hint.
    var showsLine = true
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.dynamicTypeSize) private var typeSize

    #if os(macOS)
    @ScaledMetric(relativeTo: .body) private var scaledGlyph: CGFloat = 17
    @ScaledMetric(relativeTo: .body) private var scaledColumn: CGFloat = 26
    @ScaledMetric(relativeTo: .body) private var scaledChevron: CGFloat = 11
    private static let baseGap: CGFloat = 12
    private static let minHeight: CGFloat = 52
    private var lineFont: Font { .subheadline }
    private var footnoteFont: Font { .footnote }
    #else
    @ScaledMetric(relativeTo: .body) private var scaledGlyph: CGFloat = 20
    @ScaledMetric(relativeTo: .body) private var scaledColumn: CGFloat = 30
    @ScaledMetric(relativeTo: .body) private var scaledChevron: CGFloat = 13
    @ScaledMetric(relativeTo: .subheadline) private var lineSize: CGFloat = 14
    @ScaledMetric(relativeTo: .caption) private var footnoteSize: CGFloat = 12
    private static let baseGap: CGFloat = 14
    private static let minHeight: CGFloat = 64
    private var lineFont: Font { .system(size: lineSize) }
    private var footnoteFont: Font { .system(size: footnoteSize) }
    #endif

    // The glyph and the chevron grow with the text up to a point, so at accessibility sizes the words keep
    // the width: grown with it, the glyph column took a third of the phone and "Transition" broke in two.
    private var glyphSize: CGFloat { min(scaledGlyph, 28) }
    private var glyphColumn: CGFloat { min(scaledColumn, 36) }
    private var chevronSize: CGFloat { min(scaledChevron, 18) }
    private var gap: CGFloat { typeSize.isAccessibilitySize ? 12 : Self.baseGap }

    /// At accessibility sizes the glyph and the chevron sit on the title's first line, not in the middle of
    /// a tall block of wrapped words.
    private var rowAlignment: VerticalAlignment {
        typeSize.isAccessibilitySize ? .firstTextBaseline : .center
    }

    /// How far the pressed highlight reaches past the column on each side.
    static let bleed: CGFloat = 12

    /// A row without its line: 48pt, so six fit beside the welcome on a sideways iPhone (art-gaps 19). Its
    /// padding is 6 a side, so the title still sits in 48 at the largest standard size, `.xxxLarge`.
    private static let lineFreeHeight: CGFloat = 48

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: action) {
                HStack(alignment: rowAlignment, spacing: gap) {
                    glyph
                        .frame(width: glyphColumn)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(way.title)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.ink1)
                        if showsLine {
                            Text(way.subtitle)
                                .font(lineFont)
                                .foregroundStyle(Color.ink2)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.system(size: chevronSize, weight: .semibold))
                        .foregroundStyle(contrast == .increased ? Color.ink2 : Color.ink3)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, showsLine ? 10 : 6)
                .padding(.horizontal, Self.bleed)
                .frame(maxWidth: .infinity, minHeight: showsLine ? Self.minHeight : Self.lineFreeHeight, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(WayInRowStyle())
            // The button is the column plus the bleed; the column's layout sees only the column.
            .padding(.horizontal, -Self.bleed)
            // A way that can't be taken now (a read under way) waits dimmed; the one reading stays bright.
            .opacity(isEnabled || isWorking ? 1 : 0.4)
            .animation(Motion.standard.animation(reduceMotion: reduceMotion), value: isEnabled)
            .accessibilityElement(children: .combine)
            // Voice Control answers to the title ("tap Paste Notes"), not the title and its line.
            .accessibilityInputLabels([Text(way.title)])
            .modifier(LineAsHint(line: showsLine ? nil : way.subtitle))
            .accessibilityIdentifier(identifier)
            if let footnote {
                Text(footnote)
                    .font(footnoteFont)
                    .foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, glyphColumn + gap)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var glyph: some View {
        ZStack {
            if isWorking {
                ProgressView()
                    .controlSize(.small)
                    .transition(.opacity)
            } else if way.glyph == Image.hopSymbolName {
                // The hop is an image, not a symbol: sized to sit as the symbols' glyphs do.
                Image.symbol(way.glyph)
                    .resizable()
                    .scaledToFit()
                    .frame(width: glyphSize * 1.15, height: glyphSize * 1.15)
                    .foregroundStyle(Color.goldText)
                    .transition(.opacity)
            } else {
                Image(systemName: way.glyph)
                    .font(.system(size: glyphSize, weight: .medium))
                    .foregroundStyle(Color.goldText)
                    .transition(.opacity)
            }
        }
        .animation(Motion.standard.animation(reduceMotion: reduceMotion), value: isWorking)
        .accessibilityHidden(true)
    }
}

/// A row that doesn't show its line still says it: VoiceOver reads it as the row's hint. A row that shows it gets
/// no hint, so it reads as it always has.
private struct LineAsHint: ViewModifier {
    let line: LocalizedStringResource?

    func body(content: Content) -> some View {
        if let line {
            content.accessibilityHint(Text(line))
        } else {
            content
        }
    }
}

/// A way's highlight: `ink1` at 6% behind it at radius 12 while it's pressed or under the pointer, and
/// nothing otherwise.
private struct WayInRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        WayInRowChrome(configuration: configuration)
    }
}

private struct WayInRowChrome: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    private var isLit: Bool {
        isEnabled && (configuration.isPressed || isHovering)
    }

    var body: some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.ink1.opacity(isLit ? 0.06 : 0))
            }
            .onHover { isHovering = $0 }
            .animation(Motion.press.animation(reduceMotion: reduceMotion), value: isLit)
    }
}

#if DEBUG
#Preview("Ways") {
    VStack(alignment: .leading, spacing: 0) {
        ForEach(OnboardingWayIn.allCases, id: \.self) { way in
            WayInRow(way: way, identifier: way.rawValue, footnote: way == .djay ? .importHomeDjayNotAffiliated : nil) {}
        }
    }
    .frame(width: 420)
    .padding(40)
    .background(Color.nightNavy)
    .preferredColorScheme(.dark)
}
#endif
