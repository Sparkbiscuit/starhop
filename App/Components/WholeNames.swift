import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// Whole names (docs/design/whole-names.md): a song's title or an artist reads whole or isn't drawn, never
// "…". When a row's text doesn't fit, in this order:
// 1. The facts move first: key, BPM, rating and marks go on a line of their own under the names
//    (`WholeNamesFit`).
// 2. The title wraps at word breaks, with no line cap. A single token wider than the row shrinks to 85%, then
//    breaks between characters, the one break allowed inside a word (`WholeTitle`).
// 3. Secondary text gives way whole: an artist credit wraps to two lines, else it's left out and VoiceOver still
//    reads it (`WholeCredit`); a relation line keeps whole clauses (`RelationWords(wholeClauses:)`,
//    `MixCheckReason`).
// 4. The row grows.

/// Rule 1: the row as it's always been, names beside their facts, while every name in it fits there whole;
/// otherwise the stacked row, the facts on a line of their own under names that wrap. The side-by-side row is
/// taken by its ideal width, so a name in it is never cut: build it from one-line texts, or from `WholeTitle`
/// and `WholeCredit` with `idealLines` where it may take more than one line.
struct WholeNamesFit<Beside: View, Stacked: View>: View {
    private let beside: Beside
    private let stacked: Stacked

    init(@ViewBuilder beside: () -> Beside, @ViewBuilder stacked: () -> Stacked) {
        self.beside = beside()
        self.stacked = stacked()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            beside
            stacked
        }
    }
}

/// Rule 2: a title that wraps at word breaks with no line cap, in the text style's font. A word wider than the
/// width it's offered takes the whole title to 85%, and only then breaks between characters. The row grows.
///
/// Its ideal width, which `WholeNamesFit` and `ViewThatFits` read, is the narrowest that holds it in
/// `idealLines` lines without breaking a word: one line by default, two for a title that may take two beside
/// its facts (Try Next, the transition's header).
struct WholeTitle: View {
    let text: String
    var style: Font.TextStyle = .body
    var weight: Font.Weight = .regular
    var idealLines = 1

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ text: String, style: Font.TextStyle = .body, weight: Font.Weight = .regular, idealLines: Int = 1) {
        self.text = text
        self.style = style
        self.weight = weight
        self.idealLines = idealLines
    }

    var body: some View {
        let full = Font.system(style).weight(weight)
        let small = Font.system(size: WholeText.pointSize(style, dynamicTypeSize) * WholeText.shrink, weight: weight)
        WholeWidthLayout(lines: idealLines) {
            ViewThatFits(in: .horizontal) {
                WordsFit {
                    WholeText.words(text, font: full)
                    WholeText.wrapping(text, font: full)
                }
                WholeText.wrapping(text, font: small)
            }
            WholeText.measure(text, font: full)
            WholeText.words(text, font: full)
            WholeText.lines(idealLines, font: full)
        }
    }
}

/// Rule 3: an artist credit, or a row's other second line, that wraps to `lines` lines at most and is left out
/// entirely when it would need more, or when one of its words is wider than the row; never cut. Given a second
/// wording ("New song by Juno Ardell", then "New song"), that one shows where the first doesn't fit. VoiceOver
/// reads the first wording whether it shows or not. With `lines` nil (the accessibility sizes) it wraps with no
/// cap.
///
/// No `ForEach` in here or in the other whole-name views: SwiftUI's async renderer counts a `ForEach` inside
/// `ViewThatFits` off the main thread, and its main-actor closure stopped the app (Jot's Into list, 2026-12-02).
struct WholeCredit: View {
    let candidates: [String]
    let font: Font
    var lines: Int?
    var idealLines: Int

    init(_ text: String, font: Font, lines: Int? = 2, idealLines: Int = 1) {
        self.init(candidates: [text], font: font, lines: lines, idealLines: idealLines)
    }

    /// One wording or two; a third is never shown.
    init(candidates: [String], font: Font, lines: Int? = 2, idealLines: Int = 1) {
        self.candidates = candidates.isEmpty ? [""] : Array(candidates.prefix(2))
        self.font = font
        self.lines = lines
        self.idealLines = idealLines
    }

    var body: some View {
        let first = candidates[0]
        Group {
            if let lines {
                WholeWidthLayout(lines: idealLines) {
                    LinesCapLayout {
                        ViewThatFits(in: .vertical) {
                            wording(first)
                            if candidates.count > 1 {
                                wording(candidates[1])
                            }
                            // Left out: nothing drawn, and the row loses the line.
                            Color.clear
                                .frame(width: 0, height: 0)
                        }
                        WholeText.lines(lines, font: font)
                    }
                    WholeText.measure(first, font: font)
                    WholeText.words(first, font: font)
                    WholeText.lines(idealLines, font: font)
                }
            } else {
                WholeText.wrapping(first, font: font)
            }
        }
        // One element with the whole first wording, shown or left out.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: first))
        .accessibilityAddTraits(.isStaticText)
    }

    /// A wording, passed over where it would break a word.
    private func wording(_ text: String) -> some View {
        WordsGuard {
            WholeText.words(text, font: font)
            WholeText.wrapping(text, font: font)
        }
    }
}

/// The pieces the whole-name views are built from.
enum WholeText {
    /// How far a title shrinks before it breaks a word.
    static let shrink: CGFloat = 0.85

    /// The text as drawn: every line it needs, at the width it's offered.
    static func wrapping(_ text: String, font: Font) -> some View {
        Text(verbatim: text)
            .font(font)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The text for measuring, never drawn: one line when offered no width, wrapped when offered one.
    static func measure(_ text: String, font: Font) -> some View {
        Text(verbatim: text)
            .font(font)
            .lineLimit(nil)
            .hidden()
            .accessibilityHidden(true)
    }

    /// One word a line, never drawn: as wide as the widest word.
    static func words(_ text: String, font: Font) -> some View {
        Text(verbatim: text.split(whereSeparator: \.isWhitespace).joined(separator: "\n"))
            .font(font)
            .lineLimit(nil)
            .fixedSize()
            .hidden()
            .accessibilityHidden(true)
    }

    /// `count` lines of the font, never drawn: the height a text may take.
    static func lines(_ count: Int, font: Font) -> some View {
        Text(verbatim: Array(repeating: "M", count: max(1, count)).joined(separator: "\n"))
            .font(font)
            .lineLimit(nil)
            .fixedSize()
            .hidden()
            .accessibilityHidden(true)
    }

    /// The text style's size at this Dynamic Type size, for a title drawn at 85%.
    static func pointSize(_ style: Font.TextStyle, _ size: DynamicTypeSize) -> CGFloat {
        #if os(iOS)
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        return UIFont.preferredFont(forTextStyle: uiStyle(style), compatibleWith: traits).pointSize
        #else
        return NSFont.preferredFont(forTextStyle: nsStyle(style)).pointSize
        #endif
    }

    #if os(iOS)
    private static func uiStyle(_ style: Font.TextStyle) -> UIFont.TextStyle {
        switch style {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
    #else
    private static func nsStyle(_ style: Font.TextStyle) -> NSFont.TextStyle {
        switch style {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
    #endif
}

/// Draws its first subview and measures with the rest: the whole text (second), its widest word (third) and
/// `lines` lines of its font (fourth). Offered a width, it's the drawn view at that width, as tall as it needs.
/// Offered none, it's as wide as the narrowest width that holds the whole text in `lines` lines without breaking
/// a word (one line: the text's own width), which is what `ViewThatFits` compares with the room it has.
private struct WholeWidthLayout: Layout {
    let lines: Int

    struct Cache {
        var idealWidth: CGFloat?
    }

    func makeCache(subviews: Subviews) -> Cache {
        Cache()
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache.idealWidth = nil
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.width ?? idealWidth(subviews, cache: &cache)
        return subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let offer = ProposedViewSize(width: bounds.width, height: nil)
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: offer)
        }
    }

    /// The drawn text's own baselines, so a row's facts or rating sit on its first line.
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache
    ) -> CGFloat? {
        bounds.minY + subviews[0].dimensions(in: ProposedViewSize(width: bounds.width, height: nil))[guide]
    }

    private func idealWidth(_ subviews: Subviews, cache: inout Cache) -> CGFloat {
        if let width = cache.idealWidth { return width }
        let whole = subviews[1]
        let oneLine = whole.sizeThatFits(.unspecified).width
        var width = oneLine
        if lines > 1, oneLine > 0 {
            let widest = subviews[2].sizeThatFits(.unspecified).width
            let room = subviews[3].sizeThatFits(.unspecified).height + 0.5
            func fits(_ width: CGFloat) -> Bool {
                whole.sizeThatFits(ProposedViewSize(width: width, height: nil)).height <= room
            }
            // The narrowest width that holds it, to the point: never under the widest word, nor under an even
            // share of the one line.
            var low = max(widest, oneLine / CGFloat(lines)).rounded(.up)
            var high = oneLine.rounded(.up)
            if low < high, !fits(low) {
                while high - low > 1 {
                    let middle = ((low + high) / 2).rounded(.down)
                    if fits(middle) { high = middle } else { low = middle }
                }
                width = high
            } else {
                width = min(low, high)
            }
        }
        cache.idealWidth = width
        return width
    }
}

/// A wrapping text that `ViewThatFits` takes by its widest word: offered no width, it's as wide as that word, so
/// it fits wherever each word fits on a line. The first subview is the word (hidden), the second the text.
private struct WordsFit: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews[0].sizeThatFits(.unspecified).width
        return subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let offer = ProposedViewSize(width: bounds.width, height: nil)
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
        subviews[1].place(at: bounds.origin, anchor: .topLeading, proposal: offer)
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        bounds.minY + subviews[1].dimensions(in: ProposedViewSize(width: bounds.width, height: nil))[guide]
    }
}

/// A wrapping text for `ViewThatFits(in: .vertical)` that won't break a word: offered a width narrower than its
/// widest word (the first subview, hidden), it says it's far too tall, so it's passed over. The second subview
/// is the text.
private struct WordsGuard: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let text = subviews[1].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        if let width = proposal.width, subviews[0].sizeThatFits(.unspecified).width > width + 0.5 {
            return CGSize(width: text.width, height: 100_000)
        }
        return text
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
        subviews[1].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        bounds.minY + subviews[1].dimensions(in: ProposedViewSize(width: bounds.width, height: nil))[guide]
    }
}

/// Offers its first subview (a `ViewThatFits(in: .vertical)` of wordings) the height of the second, a hidden
/// sample of the most lines it may take, and is as tall as the wording that fits.
private struct LinesCapLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(offer(width: proposal.width, subviews: subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: offer(width: bounds.width, subviews: subviews))
        subviews[1].place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        bounds.minY + subviews[0].dimensions(in: offer(width: bounds.width, subviews: subviews))[guide]
    }

    private func offer(width: CGFloat?, subviews: Subviews) -> ProposedViewSize {
        ProposedViewSize(width: width, height: subviews[1].sizeThatFits(.unspecified).height + 1)
    }
}
