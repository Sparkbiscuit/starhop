import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// Whole names (docs/design/whole-names.md): a song's title or an artist reads whole or isn't drawn, never
// "…". When a row's text doesn't fit, in this order:
// 1. The facts move first: key, BPM, rating and marks go on a line of their own under the names
//    (`WholeNamesFit`, `SongFactsLine`).
// 2. The title wraps at word breaks, with no line cap. A single token wider than the row shrinks to 85%, then
//    breaks between characters, the one break allowed inside a word (`WholeTitle`).
// 3. Secondary text gives way whole: an artist credit wraps to two lines at every size, else it's left out and
//    VoiceOver still reads it (`WholeCredit`); a relation line keeps whole clauses (`RelationWords(wholeClauses:)`,
//    `MixCheckReason`).
// 4. The row grows.
// A stacked row reads in one order at every size: the title, the artists, the facts line, then the relation or the
// reason (the gate, 2026-12-02).

/// A credit a side-by-side row draws, which the row can be measured without when it's left out anyway: a credit
/// that won't fit two lines at the stacked row's width (rule 3) doesn't count against the names beside their facts
/// (the gate, fix 3: Velvet Static's facts went under a short title for a credit nobody saw).
struct WholeCreditCheck {
    let text: String
    let font: Font
    /// What the stacked row takes from the width beside its names (Jot's Clear): the credit is read at the width
    /// it's drawn at there.
    var inset: CGFloat = 0
}

/// Rule 1: the row as it's always been, names beside their facts, while every name it draws fits there whole;
/// otherwise the stacked row, the facts on a line of their own under names that wrap. The side-by-side row is
/// taken by its ideal width, so a name in it is never cut: build it from one-line texts, or from `WholeTitle`
/// and `WholeCredit` with `idealLines` where it may take more than one line.
///
/// `beside` is built once for each set of `credits` it may leave out (the set's indexes), first with none: a credit
/// in the set is drawn with `.wholeIdealWidth(ignored: true)`, and the row is taken without it only where that
/// credit is left out at the stacked width too. At most two credits (the transition's header).
///
/// The rows are offered the width they're drawn at, and a side-by-side row that doesn't fit says it's far too tall,
/// so `ViewThatFits(in: .vertical)` passes it over. No `ForEach` (WholeCredit has why).
struct WholeNamesFit<Beside: View, Stacked: View>: View {
    private let credits: [WholeCreditCheck]
    private let besides: [Beside]
    private let dropSets: [[Int]]
    private let stacked: Stacked

    init(
        credits: [WholeCreditCheck] = [], @ViewBuilder beside: (_ leftOut: Set<Int>) -> Beside,
        @ViewBuilder stacked: () -> Stacked
    ) {
        let credits = Array(credits.prefix(2))
        let sets: [[Int]] = switch credits.count {
        case 0: [[]]
        case 1: [[], [0]]
        default: [[], [0], [1], [0, 1]]
        }
        self.credits = credits
        dropSets = sets
        besides = sets.map { beside(Set($0)) }
        self.stacked = stacked()
    }

    /// A row with no credit to measure without.
    init(@ViewBuilder beside: () -> Beside, @ViewBuilder stacked: () -> Stacked) {
        let row = beside()
        self.init(credits: [], beside: { _ in row }, stacked: stacked)
    }

    var body: some View {
        WholeFitCap {
            ViewThatFits(in: .vertical) {
                guarded(0)
                if besides.count > 1 {
                    guarded(1)
                }
                if besides.count > 2 {
                    guarded(2)
                    guarded(3)
                }
                stacked
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The side-by-side row leaving out `dropSets[index]`, with what it needs to measure each left-out credit.
    private func guarded(_ index: Int) -> some View {
        let dropped = dropSets[index].map { credits[$0] }
        return BesideGuard(insets: dropped.map(\.inset)) {
            besides[index]
            if let first = dropped.first {
                WholeText.measure(first.text, font: first.font)
                WholeText.words(first.text, font: first.font)
                WholeText.lines(2, font: first.font)
            }
            if dropped.count > 1 {
                WholeText.measure(dropped[1].text, font: dropped[1].font)
                WholeText.words(dropped[1].text, font: dropped[1].font)
                WholeText.lines(2, font: dropped[1].font)
            }
        }
    }
}

extension View {
    /// A credit in a side-by-side row that's measured without it (`WholeNamesFit`): no width of its own when the
    /// row asks for its ideal width.
    func wholeIdealWidth(ignored: Bool) -> some View {
        IdealWidthIgnored(isActive: ignored) { self }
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
/// reads the first wording whether it shows or not. Two lines at every size: a larger text size never shows more of
/// a credit than the default does (the gate, 2026-12-02).
///
/// No `ForEach` in here or in the other whole-name views: SwiftUI's async renderer counts a `ForEach` inside
/// `ViewThatFits` off the main thread, and its main-actor closure stopped the app (Jot's Into list, 2026-12-02).
struct WholeCredit: View {
    let candidates: [String]
    let font: Font
    var lines: Int
    var idealLines: Int

    init(_ text: String, font: Font, lines: Int = 2, idealLines: Int = 1) {
        self.init(candidates: [text], font: font, lines: lines, idealLines: idealLines)
    }

    /// One wording or two; a third is never shown.
    init(candidates: [String], font: Font, lines: Int = 2, idealLines: Int = 1) {
        self.candidates = candidates.isEmpty ? [""] : Array(candidates.prefix(2))
        self.font = font
        self.lines = lines
        self.idealLines = idealLines
    }

    var body: some View {
        let first = candidates[0]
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

/// Offers its one subview, `WholeNamesFit`'s `ViewThatFits(in: .vertical)`, the width it's given and room to be as tall
/// as it needs, and is as big as the row it takes.
private struct WholeFitCap: Layout {
    private static let room: CGFloat = 50_000

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: Self.room))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: Self.room))
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        bounds.minY + subviews[0].dimensions(in: ProposedViewSize(width: bounds.width, height: Self.room))[guide]
    }
}

/// A side-by-side row (first subview), offered a width: its own height where it fits, else far too tall. It fits
/// where its ideal width does and each credit it leaves out (three hidden subviews each: the text, its widest word
/// and two lines of its font) is left out at the stacked width too.
private struct BesideGuard: Layout {
    let insets: [CGFloat]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let row = subviews[0]
        let size = row.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        guard let width = proposal.width, width.isFinite else { return size }
        return fits(width, subviews: subviews) ? size : CGSize(width: size.width, height: 100_000)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        for subview in subviews.dropFirst() {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
        }
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        bounds.minY + subviews[0].dimensions(in: ProposedViewSize(width: bounds.width, height: nil))[guide]
    }

    private func fits(_ width: CGFloat, subviews: Subviews) -> Bool {
        guard subviews[0].sizeThatFits(.unspecified).width <= width + 0.5 else { return false }
        for (index, inset) in insets.enumerated() {
            let base = 1 + 3 * index
            guard subviews.count > base + 2 else { return false }
            let room = width - inset
            let wordTooWide = subviews[base + 1].sizeThatFits(.unspecified).width > room + 0.5
            let tooTall = subviews[base].sizeThatFits(ProposedViewSize(width: room, height: nil)).height
                > subviews[base + 2].sizeThatFits(.unspecified).height + 0.5
            // Shown in the stacked row, so the side-by-side row must show it too.
            if !wordTooWide && !tooTall { return false }
        }
        return true
    }
}

/// Its one subview, with no width of its own when asked for its ideal size (`wholeIdealWidth(ignored:)`).
private struct IdealWidthIgnored: Layout {
    let isActive: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return isActive && proposal.width == nil ? CGSize(width: 0, height: size.height) : size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        bounds.minY + subviews[0].dimensions(in: ProposedViewSize(width: bounds.width, height: nil))[guide]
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
