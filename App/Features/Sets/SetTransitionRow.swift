import StarhopCore
import SwiftUI

/// The line between two songs on a set page (docs/design/rows.md, 2), part of the upper song's list row. It
/// starts under the title column, so it reads as belonging to the pair and not as a row of its own: a small
/// `arrow.down` in `ink2`, then words, 13pt, on the night. No rail, no chips, no button shape.
///
/// - **A saved pair** says how the two relate in words ("Key +1, +0.9%"), a gold star if it's starred, its
///   rating (or its status when it has none), then its technique and the note's first words, on one line:
///   "Key +1, +0.9%" beside the rating star, then "Blend, warm-up into the first peak". Those two give way whole
///   from the end: the note to a whole word and "…" while two words are left, then out, then the technique
///   (`SavedLineEnd`). A tap opens the transition: the sheet on iPhone, the inspector elsewhere, where the line
///   stays selected in `surface3`.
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
            // One element with no children, then hidden: hidden alone left the line's own elements (its arrow,
            // "Light Bulb", the relation, the rating, "In G♭") for VoiceOver to read after the button had said
            // it all (the 1.1 walk, iOS 27.2).
            .accessibilityElement(children: .ignore)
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
                    if let endings = Self.endings(transition) {
                        SavedLineEnd(candidates: endings, lines: 1)
                            .font(.footnote)
                            .setSecondaryText()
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

    /// The band's word and Save Transition lead the row, with up to two lines of whole reason clauses
    /// below them (three at accessibility sizes).
    /// Save Transition goes under the band word when the two no longer fit side by side.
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
                let clauses = MixCheckText.reasonClauses(result, from: line.from, to: line.to)
                if !clauses.all.isEmpty {
                    MixCheckReason(clauses: clauses, lines: large ? 3 : 2)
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
                .lineLimit(nil)
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
        }
    }

    /// Accessibility sizes: the relation and rating, then the technique and note, or Save Transition, on a
    /// line of their own. Whatever doesn't fit wraps rather than run past the screen's edge (the M1 gate: at
    /// AX5 a chip ran off the edge and the list centred the too-wide row).
    ///
    /// The rating star stays with the relation's last clause, as Booth's stays with its last word (rows.md, the gate
    /// after nickfix-c; it had sat on the first line, beside the played key: "⑂ 2B ★" over "Clash, ≈+1.6%"). So the
    /// marks follow the relation's last line, the first of these that fits:
    /// - the relation on one line, then the marks ("Clash, ≈+1.6% ★", under "⑂ 2B" when it's played in another key);
    /// - the clauses before the last on a line ("Key +1,"), then the last clause and the marks ("≈+1.6% ★");
    /// - last, where even the last clause and the star won't share a line (AX5's narrow column), the marks under the
    ///   relation, as before; never a clause broken inside itself to keep them.
    private func stackedContent(_ line: Line) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            arrow
            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        words(line, wraps: true)
                        if let transition = line.transition { marks(transition) }
                    }
                    if RelationWords.clauses(from: line.from, to: line.to, transition: line.transition).count > 1 {
                        VStack(alignment: .leading, spacing: 2) {
                            words(line, wraps: true, part: .leading)
                            HStack(alignment: .lastTextBaseline, spacing: 8) {
                                words(line, wraps: true, part: .last)
                                if let transition = line.transition { marks(transition) }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        words(line, wraps: true)
                        if let transition = line.transition { marks(transition) }
                    }
                }
                if let transition = line.transition {
                    if let endings = Self.endings(transition) {
                        SavedLineEnd(candidates: endings, lines: 2)
                            .font(.footnote)
                            .setSecondaryText()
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

    private func words(_ line: Line, wraps: Bool = false, part: RelationWords.Part = .all) -> some View {
        RelationWords(from: line.from, to: line.to, transition: line.transition, wraps: wraps, part: part)
    }

    /// "Blend, warm-up into the first peak": the technique and the note's first line, as one phrase, then what it
    /// gives way to, longest first (`SavedLineParts`: "Blend, warm-up into…", down to "Blend", then nothing); nil when
    /// the transition has neither.
    private static func endings(_ transition: StarhopCore.Transition) -> [String]? {
        let candidates = SavedLineParts.candidates(
            fact: transition.technique.map { String(localized: Technique.title($0)) },
            note: firstLine(of: transition.notes)
        )
        return candidates.count > 1 ? candidates : nil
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

/// The technique and the note after a saved line's relation and rating (docs/design/rows.md, The saved line at large
/// sizes): the first of `candidates` (`SavedLineParts`, longest first, ending in nothing) that fits in `lines` lines at
/// the width it's offered, so the parts give way whole from the end. At xxxLarge "In G♭" had been cut to "I".
/// One line takes the first whose whole width fits, keeping the line's baseline; more take the first whose wrapped
/// height fits (`MixCheckReasonHeight`).
///
/// No `ForEach`: every candidate's text is made here and chained into nested two-child `ViewThatFits`, as
/// `MixCheckReason` does (it has why).
private struct SavedLineEnd: View {
    let candidates: [String]
    let lines: Int

    var body: some View {
        if lines <= 1 {
            Self.firstThatFits(candidates[...], in: .horizontal)
        } else {
            MixCheckReasonHeight {
                Self.firstThatFits(candidates[...], in: .vertical)
                Text(verbatim: Array(repeating: "M", count: lines).joined(separator: "\n"))
                    .fixedSize()
                    .hidden()
                    .accessibilityHidden(true)
            }
            .lineLimit(nil)
        }
    }

    /// The first text, with the rest behind it: nested, two-child `ViewThatFits` take the first that fits along `axis`,
    /// and the last when none does.
    private static func firstThatFits(_ texts: ArraySlice<String>, in axis: Axis.Set) -> AnyView {
        guard let first = texts.first else { return AnyView(EmptyView()) }
        let candidate = axis == .horizontal
            ? AnyView(Text(verbatim: first).lineLimit(1).fixedSize())
            : AnyView(Text(verbatim: first).fixedSize(horizontal: false, vertical: true))
        guard texts.count > 1 else { return candidate }
        let rest = firstThatFits(texts.dropFirst(), in: axis)
        return AnyView(ViewThatFits(in: axis) {
            candidate
            rest
        })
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
