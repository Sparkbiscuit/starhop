import StarhopCore
import SwiftUI

/// The line between two songs on a set page (docs/design/rows.md, 2), part of the upper song's list row. It
/// starts under the title column, so it reads as belonging to the pair and not as a row of its own: a small
/// `arrow.down` in `ink2`, then words, 13pt, on the night. No rail, no chips, no button shape.
///
/// - **A saved pair** says how the two relate in words ("Key +1, +0.9%"), a gold star if it's starred, its
///   rating (or its status when it has none), then its technique and the note's first words, one line ending
///   in an ellipsis: "Key +1, +0.9%" beside the rating star, then "Blend, warm-up into the first peak". A tap opens the
///   transition: the sheet on iPhone, the inspector elsewhere, where the line stays selected in `surface3`.
/// - **An unsaved pair** shows the mix check against the set's energy slope at that spot, on two lines
///   always: the band's word ("Should work") with "Save Transition" trailing in `goldText`, a word, and under
///   them the reason in `ink2`, up to two lines, cut at a word ("126 to 128 BPM (+1.6%), 8A to 9A"). With no
///   tempo and no key to go on, the relation's words and Save Transition, on one line. A tap saves the pair
///   as an idea, with a light impact, then opens it.
/// - **When the pair changes** (a song moved above or below it) the old line fades out, then the new one
///   fades in, so no frame shows two lines in one place. A change to the same pair (a rating) shows at once.
/// - At accessibility sizes a saved pair takes two lines: the relation and rating, then the rest; an unsaved
///   pair's reason may take three.
///
/// A saved pair's line is 26pt tall. On touch the button is at least 44pt tall, reaching over the song lines
/// around it without moving anything. VoiceOver reads "Wasted to Ritual. Clash, up 2.7 percent. Rated 3 of
/// 5. Blend." or "... Not saved.", with the action Edit Transition or Save Transition.
struct SetTransitionRow: View {
    /// The upper song's slot ID, for the identifier.
    let itemID: String
    let from: Song
    let to: Song
    /// The saved transition joining the two, if there is one.
    let saved: StarhopCore.Transition?
    /// The set's intended energy change at this spot (`MixCheck.setSlope`), for the mix check.
    var slope: Double = 0

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var positionWidth: CGFloat = SetLayout.positionWidth
    @ScaledMetric(relativeTo: .footnote) private var lineHeight: CGFloat = SetLayout.betweenLine
    /// What the line shows now: `incoming` at once for the same pair, and after a fade for another.
    @State private var shown: Line
    @State private var opacity = 1.0
    @State private var swap: Task<Void, Never>?
    @State private var isPressed = false
    @State private var isHovering = false

    init(itemID: String, from: Song, to: Song, saved: StarhopCore.Transition?, slope: Double = 0) {
        self.itemID = itemID
        self.from = from
        self.to = to
        self.saved = saved
        self.slope = slope
        _shown = State(initialValue: Line(from: from, to: to, transition: saved))
    }

    /// The pair and its saved transition, if any.
    struct Line: Equatable {
        let from: Song
        let to: Song
        let transition: StarhopCore.Transition?

        func isSamePair(as other: Line) -> Bool {
            from.id == other.from.id && to.id == other.to.id
        }
    }

    private var incoming: Line {
        Line(from: from, to: to, transition: saved)
    }

    private var isSelected: Bool {
        guard !app.isCompact, let id = shown.transition?.id else { return false }
        return app.currentTransitionID == id
    }

    /// The least height of the button: 44pt to touch, the line's own on the Mac.
    private var touchHeight: CGFloat {
        #if os(iOS)
        max(44, lineHeight)
        #else
        lineHeight
        #endif
    }

    var body: some View {
        visual
            .frame(maxWidth: .infinity, minHeight: lineHeight, alignment: .leading)
            .background { highlight }
            .overlay { touchTarget }
            .onChange(of: incoming) { old, new in
                update(from: old, to: new)
            }
    }

    // MARK: - The button

    /// What's drawn. The button over it carries the touches and VoiceOver, so this is hidden from both.
    private var visual: some View {
        content(shown)
            .opacity(opacity)
            // The words start at the title column, under the song's title.
            .padding(.leading, SetLayout.titleColumn(positionWidth: positionWidth))
            .foregroundStyle(Color.primary)
            .accessibilityHidden(true)
    }

    /// `surface3` behind the words while the line is selected or pressed, and under the pointer on the Mac:
    /// a state, never a resting box.
    private var highlight: some View {
        let opacity = isSelected || isPressed ? 1.0 : isHovering ? 0.6 : 0
        return RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.surface3.opacity(opacity))
            .padding(.leading, SetLayout.titleColumn(positionWidth: positionWidth) - 8)
            .padding(.trailing, -8)
            .padding(.vertical, 1)
            .animation(Motion.standard, value: opacity)
    }

    /// The whole line, as one button, at least `touchHeight` tall. It sits over the line (the line's own
    /// size sets the row's) and reports its press to the highlight under the line.
    private var touchTarget: some View {
        let line = shown
        return Button(action: activate) {
            Rectangle()
                .fill(Color.clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(SetBetweenButtonStyle(isPressed: $isPressed))
        .frame(minHeight: touchHeight)
        .onHover { isHovering = $0 }
        .accessibilityLabel(Text(verbatim: spokenLabel(line)))
        // The line shows no name of its own, so Voice Control calls it by what it does.
        .accessibilityInputLabels([Text(line.transition == nil ? .setBetweenSave : .commandEditTransition)])
        // The iPad's selected line is a surface3 fill; VoiceOver hears it too.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("set.between.\(itemID)")
        .accessibilityAction(named: Text(line.transition == nil ? .setBetweenSave : .commandEditTransition), activate)
        .contextMenu {
            Button(action: activate) {
                SetLabel(
                    line.transition == nil ? .setBetweenSave : .commandEditTransition,
                    line.transition == nil ? "plus" : "slider.horizontal.3"
                )
            }
        }
    }

    private func activate() {
        if let transition = shown.transition {
            app.editTransition(transition.id)
        } else if app.proGate.allowsTransition(from: shown.from.id, to: shown.to.id),
                  let created = actions.addTransition(from: shown.from.id, to: shown.to.id) {
            Haptics.lightImpact()
            app.editTransition(created.id)
        }
    }

    // MARK: - Content

    /// What the mix check says about an unsaved pair; nil for a saved one, and when it has nothing to go on.
    private func mixCheck(_ line: Line) -> MixCheckResult? {
        guard line.transition == nil else { return nil }
        var context = library.mixContext
        context.energySlope = slope
        let result = MixCheck.check(from: line.from, to: line.to, context: context)
        return result.band == .unknown || result.band == .proven ? nil : result
    }

    @ViewBuilder
    private func content(_ line: Line) -> some View {
        if let result = mixCheck(line) {
            unsaved(result, line: line)
        } else if dynamicTypeSize.isAccessibilitySize {
            stackedContent(line)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                arrow
                words(line)
                    .layoutPriority(3)
                if let transition = line.transition {
                    marks(transition)
                    if let how = Self.how(transition) {
                        Text(verbatim: how)
                            .font(.footnote)
                            .setSecondaryText()
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 0)
                } else {
                    Spacer(minLength: 8)
                    save
                        .layoutPriority(3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// An unsaved pair the mix check has words for, two lines always, so every unsaved pair reads as one kind
    /// (rows.md, the rows gate's fix 1). First the band's word, semibold in its colour with no colon, and Save
    /// Transition trailing on its baseline; under it, from the band word's leading edge to the trailing
    /// margin, the reason in `ink2`, up to two lines (three at accessibility sizes), cut at a word. Where the
    /// band word and Save Transition don't share a line (the largest sizes), Save Transition goes under the
    /// word.
    private func unsaved(_ result: MixCheckResult, line: Line) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            arrow
            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        bandWord(result)
                        Spacer(minLength: 8)
                        save
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        bandWord(result)
                        save
                    }
                }
                let reason = Self.sentence(MixCheckText.reason(result, from: line.from, to: line.to))
                if !reason.isEmpty {
                    WordCutText(text: reason, lines: large ? 3 : 2, font: .footnote)
                        .setSecondaryText()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.vertical, large ? 4 : 3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Should work", "Needs a trick": the band alone, semibold in its colour.
    @ViewBuilder
    private func bandWord(_ result: MixCheckResult) -> some View {
        if let word = MixCheckText.bandWord(result) {
            Text(word)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MixCheckText.color(result.band))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
        }
    }

    /// The reason on a line of its own starts as a sentence does: "Ride the pitch, 112 to 118 BPM".
    private static func sentence(_ words: String) -> String {
        words.prefix(1).uppercased() + words.dropFirst()
    }

    /// Accessibility sizes: the relation and rating, then the technique and note, or Save Transition, on a
    /// line of their own. Whatever doesn't fit wraps rather than run past the screen's edge (the M1 gate: at
    /// AX5 a chip ran off the edge and the list centred the too-wide row).
    private func stackedContent(_ line: Line) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            arrow
            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        words(line, wraps: true)
                        if let transition = line.transition { marks(transition) }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        words(line, wraps: true)
                        if let transition = line.transition { marks(transition) }
                    }
                }
                if let transition = line.transition {
                    if let how = Self.how(transition) {
                        Text(verbatim: how)
                            .font(.footnote)
                            .setSecondaryText()
                            .lineLimit(2)
                    }
                } else {
                    save
                }
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The small down arrow the line starts with: from the song above to the one below.
    private var arrow: some View {
        // 11pt at the default size, growing with the words beside it. `ink2`: the audit failed `ink3`'s
        // contrast on it (art bar rule 15).
        Image(systemName: "arrow.down")
            .font(.footnote.weight(.semibold))
            .imageScale(.small)
            .foregroundStyle(Color.ink2)
    }

    private func words(_ line: Line, wraps: Bool = false) -> some View {
        RelationWords(from: line.from, to: line.to, transition: line.transition, wraps: wraps)
    }

    /// "Blend, warm-up into the first peak": the technique and the note's first line, as one phrase.
    private static func how(_ transition: StarhopCore.Transition) -> String? {
        let parts = [
            transition.technique.map { String(localized: Technique.title($0)) },
            firstLine(of: transition.notes),
        ].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// The mashup's glyph and word, the star, then the rating or status.
    @ViewBuilder
    private func marks(_ transition: StarhopCore.Transition) -> some View {
        if transition.kind == .mashup {
            // With its word, as on the Song page and in Jot: alone the merge mark read as a stray character
            // (desk 2026-11-17-whole-app, Mac addendum).
            HStack(spacing: 2) {
                Image(systemName: "arrow.triangle.merge")
                Text(.transitionKindMashup)
            }
            .font(.footnote)
            .setSecondaryText()
            .lineLimit(1)
            .fixedSize()
            .layoutPriority(3)
        }
        if transition.starred {
            // A favourite's heart, not gold: the star is the rating's alone.
            Image(systemName: "heart.fill")
                .font(.system(size: 10))
                .foregroundStyle(Color.ink2)
                .layoutPriority(3)
        }
        if transition.rating.value > 0 {
            RatingStarMark(transition.rating.value)
                .fixedSize()
                .layoutPriority(3)
        } else {
            status(transition)
                .layoutPriority(3)
        }
    }

    /// The status's glyph and word, for an unrated transition: a bulb for an idea, an ear for one heard
    /// out, the word alone for the rest.
    private func status(_ transition: StarhopCore.Transition) -> some View {
        HStack(spacing: 3) {
            switch transition.status {
            case .idea: Image(systemName: "lightbulb")
            case .heard: Image(systemName: "ear")
            case .tested, .played: EmptyView()
            }
            Text(verbatim: MapText.status(transition))
        }
        .font(.footnote)
        .setSecondaryText()
        .lineLimit(1)
        .fixedSize()
    }

    /// "Save Transition": a word in `goldText`, not a button shape (the line's 44pt button is the target).
    /// At accessibility sizes it may wrap rather than run off the screen (the M1 gate's AX5 shot).
    private var save: some View {
        Text(.setBetweenSave)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.goldText)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
    }

    /// The first non-empty line of a note, trimmed.
    private static func firstLine(of notes: String) -> String? {
        notes.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
    }

    // MARK: - Changing

    /// The same pair changed (a rating, a note): show it now. Another pair (a song moved above or below this
    /// line): the old line fades out, then the new one fades in.
    private func update(from old: Line, to new: Line) {
        swap?.cancel()
        guard !old.isSamePair(as: new) else {
            shown = new
            opacity = 1
            return
        }
        swap = Task { @MainActor in
            withAnimation(.easeOut(duration: 0.1)) { opacity = 0 }
            try? await Task.sleep(for: .milliseconds(110))
            guard !Task.isCancelled else { return }
            shown = incoming
            withAnimation(Motion.standard.current) { opacity = 1 }
        }
    }

    /// "Wasted to Ritual. Clash, up 2.7 percent. Rated 3 of 5. Blend.", or for an unsaved pair "Wasted to
    /// Ritual. Hard. 112 to 115 BPM (+2.7%), 10B to 2B, energy up two. Not saved."
    private func spokenLabel(_ line: Line) -> String {
        var parts = [String(localized: .setBetweenSpoken(line.from.display.title, line.to.display.title))]
        if let result = mixCheck(line) {
            parts.append(MixCheckText.spoken(result, from: line.from, to: line.to))
        } else {
            let relation = RelationWords.accessibilityLabel(
                key: Camelot.keyRelation(line.from.effectiveKey, line.to.effectiveKey),
                tempo: Camelot.tempoRelation(line.from.effectiveBPM, line.to.effectiveBPM)
            )
            if !relation.isEmpty { parts.append(relation.prefix(1).uppercased() + relation.dropFirst()) }
        }
        if let transition = line.transition {
            if transition.kind == .mashup { parts.append(String(localized: .transitionKindMashup)) }
            if transition.starred { parts.append(String(localized: .transitionStarred)) }
            if transition.rating.value > 0 {
                parts.append(String(localized: .ratingSpoken(transition.rating.value)))
            } else {
                parts.append(MapText.status(transition))
            }
            if let technique = transition.technique { parts.append(String(localized: Technique.title(technique))) }
        } else {
            parts.append(String(localized: .setBetweenNotSaved))
        }
        return parts.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }
}

/// Words that end at a word, never inside one: all of them when they fit in `lines` lines at the width
/// offered, else as many whole words as fit, then an ellipsis ("Should work: 112 to 1…" was cut mid-number;
/// rows.md, the rows gate's fix 1). As tall as the lines it takes.
private struct WordCutText: View {
    let text: String
    let lines: Int
    let font: Font

    var body: some View {
        LinesHigh {
            // The longest that fits in the height offered, which is `lines` lines.
            ViewThatFits(in: .vertical) {
                ForEach(Self.cuts(of: text), id: \.self) { cut in
                    Text(verbatim: cut)
                        .font(font)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // The height `lines` lines take in this type; drawn nowhere.
            Text(verbatim: Array(repeating: "M", count: max(1, lines)).joined(separator: "\n"))
                .font(font)
                .hidden()
                .accessibilityHidden(true)
        }
    }

    /// The whole text, then each shorter run of whole words with an ellipsis, down to the first word. A cut
    /// drops the comma or colon it would end on.
    static func cuts(of text: String) -> [String] {
        let words = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard words.count > 1 else { return [text] }
        var cuts = [text]
        for count in stride(from: words.count - 1, through: 1, by: -1) {
            var cut = words.prefix(count).joined(separator: " ")
            while let last = cut.last, ",;:".contains(last) { cut.removeLast() }
            cuts.append(cut + "\u{2026}")
        }
        return cuts
    }
}

/// Offers its first subview the height of its second (which is hidden), at the width it's offered, and takes
/// the first's size: how `WordCutText` asks its `ViewThatFits` for a number of lines.
private struct LinesHigh: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        return subviews[0].sizeThatFits(offer(width: proposal.width, subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: offer(width: bounds.width, subviews))
        subviews[1].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    private func offer(width: CGFloat?, _ subviews: Subviews) -> ProposedViewSize {
        let limit = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        // A point's grace, so lines that fit exactly aren't refused for a rounding.
        return ProposedViewSize(width: width, height: limit + 1)
    }
}

/// The between line's button: invisible. It tells the line under it when it's pressed.
private struct SetBetweenButtonStyle: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, pressed in
                isPressed = pressed
            }
    }
}
