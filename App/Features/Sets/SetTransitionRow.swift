import StarhopCore
import SwiftUI

/// The line between two songs on a set page (docs/design/m1-screens.md, "The set page"), part of the upper
/// song's list row. The rail carries on from the song above as a 3pt gradient from its key colour to the
/// next song's, so the page's rails make one unbroken line that changes colour as it goes down. That's the
/// set page's signature.
///
/// - **A saved pair** shows how the two relate (neutral chips once the transition is proven), a star if it's
///   starred, its flames (or its status when it has none), its technique and the first line of its note.
///   One line, always. A tap opens the transition: the sheet on iPhone, the inspector elsewhere, where the
///   line stays selected in `surface3`.
/// - **An unsaved pair** shows the mix check: its band ("Should work") with, trailing, "Save Transition", and
///   under them the one line of reasons ("126 to 128 BPM (+1.6%), 8A to 9A, energy up one"), against the
///   set's energy slope at that spot. With no tempo and no key to go on, the chips instead. A tap saves the
///   pair as an idea, with a light impact, then opens it.
/// - **When the pair changes** (a song moved above or below it) the old line fades out, then the new one
///   fades in, so no frame shows two lines in one place. A change to the same pair (a rating) shows at once.
/// - At accessibility sizes the chips go on one line and the star, flames and technique under them; the note
///   drops.
///
/// 32pt tall, 26 on the Mac. On touch the button is 44pt tall, reaching 6pt over the song lines around it
/// without moving anything. VoiceOver reads "Wasted to Ritual. Clash, up 2.7 percent. Rated 3 of 5. Blend."
/// or "... Not saved.", with the action Edit Transition or Save Transition.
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
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .subheadline) private var positionWidth: CGFloat = SetLayout.positionWidth
    @ScaledMetric(relativeTo: .caption) private var lineHeight: CGFloat = SetLayout.betweenLine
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

    private var railTop: Color {
        SetKeyColor.rail(shown.from.effectiveKey, highContrast: contrast == .increased)
    }

    private var railBottom: Color {
        SetKeyColor.rail(shown.to.effectiveKey, highContrast: contrast == .increased)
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
        HStack(spacing: 0) {
            // The rail carries on from the song above: this song's colour to the next song's.
            LinearGradient(colors: [railTop, railBottom], startPoint: .top, endPoint: .bottom)
                .frame(width: SetLayout.railWidth)
                .accessibilityHidden(true)
            visual
                .frame(maxWidth: .infinity, minHeight: lineHeight, alignment: .leading)
                .background { highlight }
                .overlay { touchTarget }
        }
        .onChange(of: incoming) { old, new in
            update(from: old, to: new)
        }
    }

    // MARK: - The button

    /// What's drawn. The button over it carries the touches and VoiceOver, so this is hidden from both.
    private var visual: some View {
        HStack(spacing: 0) {
            // The content starts at the title column, under the song's title.
            Color.clear
                .frame(width: SetLayout.railGap + positionWidth + SetLayout.positionGap + SetLayout.songArt + SetLayout.artGap)
            content(shown)
                .opacity(opacity)
        }
        .foregroundStyle(Color.primary)
        .accessibilityHidden(true)
    }

    /// `surface3` behind the line while it's selected or pressed, and under the pointer on the Mac.
    private var highlight: some View {
        let opacity = isSelected || isPressed ? 1.0 : isHovering ? 0.6 : 0
        return RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.surface3.opacity(opacity))
            .padding(.vertical, 2)
            .padding(.trailing, -8)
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
        if dynamicTypeSize.isAccessibilitySize {
            stackedContent(line)
        } else if let result = mixCheck(line) {
            // The band and Save Transition on one line, the reasons under them.
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    MixBandBadge(result: result)
                        .layoutPriority(2)
                    Spacer(minLength: 4)
                    save
                        .layoutPriority(3)
                }
                MixCheckReason(line: MixCheckText.line(result, from: line.from, to: line.to))
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 8) {
                chips(line)
                    .layoutPriority(3)
                if let transition = line.transition {
                    details(transition)
                } else {
                    Spacer(minLength: 4)
                    save
                        .layoutPriority(3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Chips on one line where they fit, the rest under them. At accessibility sizes the chips stack when
    /// two don't fit side by side, so the row never grows wider than the screen (the M1 gate: at AX5 the
    /// "-11%" chip ran off the edge and the list centred the too-wide row, pulling the rail off its margin).
    private func stackedContent(_ line: Line) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let result = mixCheck(line) {
                MixCheckSummary(result: result, from: line.from, to: line.to)
            } else {
                chips(line, wraps: dynamicTypeSize.isAccessibilitySize)
            }
            if let transition = line.transition {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { marks(transition) }
                    VStack(alignment: .leading, spacing: 4) { marks(transition) }
                }
            } else {
                save
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chips(_ line: Line, wraps: Bool = false) -> some View {
        RelationChips(
            from: line.from, to: line.to, transition: line.transition,
            proven: line.transition.map(MapText.isProven) ?? false, wraps: wraps
        )
    }

    /// The star, the flames or the status, the technique, and the note's first line, when they fit.
    @ViewBuilder
    private func details(_ transition: StarhopCore.Transition) -> some View {
        marks(transition)
        if let technique = transition.technique {
            Text(Technique.title(technique))
                .font(.caption)
                .setSecondaryText()
                .lineLimit(1)
                .layoutPriority(1)
        }
        if let note = Self.firstLine(of: transition.notes) {
            Text(verbatim: note)
                .font(.caption)
                .setSecondaryText()
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(0)
        }
    }

    /// The mashup arrows, the star, then flames, or the status when there are none (and, at accessibility
    /// sizes, the technique, which has no room beside them).
    @ViewBuilder
    private func marks(_ transition: StarhopCore.Transition) -> some View {
        if transition.kind == .mashup {
            // With its word, as on the Song page and in Jot: alone the merge mark read as a stray character
            // (desk 2026-11-17-whole-app, Mac addendum).
            HStack(spacing: 2) {
                Image(systemName: "arrow.triangle.merge")
                Text(.transitionKindMashup)
            }
            .font(.caption.weight(.medium))
            .setSecondaryText()
            .lineLimit(1)
            .fixedSize()
            .layoutPriority(3)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(.transitionKindMashup))
        }
        if transition.starred {
            Image(systemName: "star.fill")
                .font(.system(size: 10))
                .foregroundStyle(.starGold)
                .layoutPriority(3)
        }
        if transition.rating.value > 0 {
            Flames(transition.rating.value)
                .layoutPriority(3)
        } else {
            status(transition)
                .layoutPriority(3)
        }
        if dynamicTypeSize.isAccessibilitySize, let technique = transition.technique {
            Text(Technique.title(technique))
                .font(.caption)
                .setSecondaryText()
        }
    }

    /// The status's glyph and word, for a transition with no flames: a bulb for an idea, an ear for one heard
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
        .font(.caption.weight(.medium))
        .setSecondaryText()
        .lineLimit(1)
        .fixedSize()
    }

    /// "+ Save Transition" on one line; at accessibility sizes it may wrap rather than run off the screen
    /// (the M1 gate's AX5 shot: "Save Transiti").
    private var save: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Image(systemName: "plus")
            Text(.setBetweenSave)
        }
        .font(.caption.weight(.semibold))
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
            let relation = RelationChips.accessibilityLabel(
                key: Camelot.keyRelation(line.from.effectiveKey, line.to.effectiveKey),
                tempo: Camelot.tempoRelation(line.from.effectiveBPM, line.to.effectiveBPM)
            )
            if !relation.isEmpty { parts.append(relation.prefix(1).uppercased() + relation.dropFirst()) }
        }
        if let transition = line.transition {
            if transition.kind == .mashup { parts.append(String(localized: .transitionKindMashup)) }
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
