import StarhopCore
import SwiftUI

/// Now in Booth (docs/design/booth.md, v3.1), with its running clock and time left in the leading column.
/// On the tabletop monitor it keeps its larger standing layout.
struct BoothNowBlock: View {
    let song: Song
    let metrics: BoothMetrics
    @Environment(BoothModel.self) private var booth
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var lineLimit: Int { dynamicTypeSize.isAccessibilitySize ? 2 : 1 }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let position = shown(booth.position(at: context.date))
            let played = booth.nowPlayedKey
            Group {
                if metrics.size == .tabletop {
                    standing(position, played: played)
                } else {
                    cueSheet(position, played: played)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: BoothText.spokenNow(song, playedKey: played, position: position.map(spokenEstimate))))
            .accessibilityIdentifier("booth.now")
        }
    }

    private func cueSheet(_ position: TimeInterval?, played: MusicalKey?) -> some View {
        VStack(alignment: .leading, spacing: metrics.space(2)) {
            BoothCueRow(width: metrics.timeColumn) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    BoothStar(
                        key: played ?? song.effectiveKey, diameter: metrics.star(6), ringed: true, ringDiameter: metrics.star(13)
                    )
                        .frame(width: metrics.star(15), height: metrics.star(15))
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                    if let position {
                        Text(verbatim: CueTime.format(position))
                            .font(.booth(metrics.cuePosition, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color.boothInk2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                }
            } content: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    BoothFittedTitle(text: song.display.title, size: metrics.now)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !dynamicTypeSize.isAccessibilitySize { keyAndBPM(played) }
                }
            }
            BoothCueRow(width: metrics.timeColumn) {
                if let position, let length {
                    Text(verbatim: "−\(CueTime.format(max(0, length - position)))")
                        .font(.booth(metrics.cueRemaining).monospacedDigit())
                        .foregroundStyle(metrics.labelColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            } content: {
                Text(verbatim: song.display.artists)
                    .font(.booth(metrics.nowArtist))
                    .foregroundStyle(Color.boothInk2)
                    .lineLimit(lineLimit)
            }
            if dynamicTypeSize.isAccessibilitySize {
                keyAndBPM(played)
                    .padding(.leading, metrics.timeColumn)
            }
        }
    }

    private func standing(_ position: TimeInterval?, played: MusicalKey?) -> some View {
        VStack(alignment: .leading, spacing: metrics.space(4)) {
            BoothLabel(.boothLabelNow, metrics)
                .padding(.leading, metrics.gutter)
            BoothGutterRow(
                star: BoothStar(key: played ?? song.effectiveKey, diameter: metrics.star(11), ringed: true),
                gutter: metrics.gutter, lineSize: metrics.now
            ) {
                BoothFittedTitle(text: song.display.title, size: metrics.now, lines: 3)
                    .foregroundStyle(Color.boothInk)
            }
            Group {
                Text(verbatim: song.display.artists)
                    .font(.booth(metrics.secondary))
                    .foregroundStyle(Color.boothInk2)
                    .lineLimit(lineLimit)
                ViewThatFits(in: .horizontal) {
                    facts(position, played: played, stacked: false)
                    facts(position, played: played, stacked: true)
                }
                .padding(.top, metrics.space(2))
            }
            .padding(.leading, metrics.gutter)
        }
    }

    private func keyAndBPM(_ played: MusicalKey?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: metrics.space(12)) {
            BoothKeyCode(key: played ?? song.effectiveKey, size: metrics.headFacts, played: played != nil, songID: song.id)
            BoothBPM(bpm: song.effectiveBPM, size: metrics.headFacts)
        }
        .fixedSize()
    }

    private func facts(_ position: TimeInterval?, played: MusicalKey?, stacked: Bool) -> some View {
        (stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))) {
            keyAndBPM(played)
            if !stacked {
                Spacer(minLength: 8)
            }
            if let position {
                Text(verbatim: estimate(position))
                    .font(.booth((metrics.headFacts * 0.9).rounded()))
                    .monospacedDigit()
                    .foregroundStyle(Color.boothInk2)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }

    private var length: Double? {
        song.durationMs.map { Double($0) / 1000 }
    }

    /// The estimate stops at Now's length, and from 30 seconds past it until the next Mixed In it's left
    /// out: by then the guess is stale (a resumed night read "≈ 1:15:32 / 3:10"; art director, 2026-11-18).
    private func shown(_ position: TimeInterval?) -> TimeInterval? {
        guard let position, let length else { return position }
        return position > length + 30 ? nil : min(position, length)
    }

    private func estimate(_ position: TimeInterval) -> String {
        let now = CueTime.format(position)
        return length.map { "≈ \(now) / \(CueTime.format($0))" } ?? "≈ \(now)"
    }

    private func spokenEstimate(_ position: TimeInterval) -> String {
        let now = BoothText.spokenTime(position)
        if let length { return String(localized: .boothPositionSpoken(now, BoothText.spokenTime(length))) }
        return String(localized: .boothPositionSpokenShort(now))
    }
}

/// Now's and Up Next's title (docs/design/booth.md, rulings): whole on one line, else at 85% on one line, else
/// at 85% on `lines` lines, so the type shrinks before anything is cut. A title ending in a parenthetical
/// breaks before its "(" when the parenthetical fits on a line ("I Follow Rivers" over "(The Magician
/// Remix)", never "(The" ending the first line).
struct BoothFittedTitle: View {
    let text: String
    let size: CGFloat
    /// The most lines at 85% before it cuts: two, three on the tabletop's standing half.
    var lines = 2

    var body: some View {
        let small = size * 0.85
        if let split = BoothText.parentheticalSplit(text) {
            ViewThatFits(in: .horizontal) {
                title(text, size)
                    .lineLimit(1)
                    .fixedSize()
                title(text, small)
                    .lineLimit(1)
                    .fixedSize()
                // Each line whole on its own, so the break falls before the "(".
                VStack(alignment: .leading, spacing: 0) {
                    title(split.head, small)
                        .lineLimit(1)
                        .fixedSize()
                    title(split.parenthetical, small)
                        .lineLimit(1)
                        .fixedSize()
                }
                wrapped(small)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                title(text, size)
                    .lineLimit(1)
                    .fixedSize()
                title(text, small)
                    .lineLimit(1)
                    .fixedSize()
                wrapped(small)
            }
        }
    }

    private func wrapped(_ size: CGFloat) -> some View {
        title(text, size)
            .lineLimit(lines)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func title(_ words: String, _ size: CGFloat) -> Text {
        Text(verbatim: words)
            .font(.booth(size, weight: .bold))
    }
}

/// Up Next in Booth's cue sheet (docs/design/booth.md, v3.1): when to mix, the song, and how to mix it.
/// The tabletop keeps its standing layout so it can be read from across the desk.
struct BoothUpNextBlock: View {
    let song: Song
    let link: BoothPlan.Link?
    /// The Mix check's band and line for Now into this song, when it isn't a saved transition.
    let untried: BoothPrediction?
    let isOnRoute: Bool
    let metrics: BoothMetrics
    /// On the tabletop's standing half: the note on one line, nothing to tap. The pick's row on the flat
    /// half opens the rest of the note here (`isNoteExpanded`).
    var isStanding = false
    /// Whole lines left off the bottom where the column is too short for all of them: 1 leaves off the
    /// note, 2 the technique and rating as well. The title and the cues always
    /// show, and a tap on the block brings back what's left off (`isNoteExpanded`).
    var dropping = 0
    /// Short landscape opens the optional lines in their own scroll view under the pinned cues.
    var scrollsDetails = false
    @Binding var isNoteExpanded: Bool

    @Environment(BoothModel.self) private var booth
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.self) private var environment

    /// Two lines; one in iPhone landscape and on the tabletop's standing half.
    private var noteLines: Int {
        isStanding || metrics.size == .phoneLandscape ? 1 : 2
    }

    var body: some View {
        Group {
            if scrollsDetails && hasDetails {
                content
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(Motion.standard.current) { isNoteExpanded.toggle() }
                    }
            } else if dropping > 0 {
                content
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(Motion.standard.current) { isNoteExpanded = true }
                    }
            } else {
                content
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityIdentifier("booth.upNext")
    }

    @ViewBuilder
    private var content: some View {
        if isStanding {
            block
        } else if let out = link?.cueOut {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                cueSheet(out: out, nearing: isNearing(out, at: context.date))
            }
        } else {
            cueSheet(out: nil, nearing: false)
        }
    }

    private func cueSheet(out: Double?, nearing: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BoothCueRow(width: metrics.timeColumn) {
                if let out {
                    Text(verbatim: CueTime.format(out))
                        .font(.booth(metrics.cueOut, weight: .semibold).monospacedDigit())
                        .foregroundStyle(nearing ? Color.starGold : Color.boothInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            } content: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if dynamicTypeSize.isAccessibilitySize {
                        Text(verbatim: song.display.title)
                            .font(.booth(metrics.cueUpNext, weight: .bold))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        BoothFittedTitle(text: song.display.title, size: metrics.cueUpNext)
                    }
                    if isOnRoute {
                        Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                            .font(.booth(metrics.headFacts, weight: .semibold))
                            .foregroundStyle(Color.boothInk2)
                    }
                }
                .foregroundStyle(Color.boothInk)
            }
            BoothCueRow(width: metrics.timeColumn) {
                if out != nil, let into = link?.cueIn {
                    Text(.boothCueSheetIn(CueTime.format(into)))
                        .font(.booth(metrics.cueIn, weight: .medium).monospacedDigit())
                        .foregroundStyle(Color.boothInk2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            } content: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: song.display.artists)
                        .font(.booth(metrics.nextArtist))
                        .foregroundStyle(Color.boothInk2)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    Spacer(minLength: 0)
                    if !dynamicTypeSize.isAccessibilitySize { headerFacts }
                }
            }
            .padding(.top, metrics.space(2))
            VStack(alignment: .leading, spacing: 0) {
                if dynamicTypeSize.isAccessibilitySize { headerFacts }
                if scrollsDetails {
                    if isNoteExpanded, hasDetails {
                        scrollingDetails
                            .padding(.top, metrics.space(6))
                    }
                } else {
                    if dropping < 2 {
                        how.padding(.top, metrics.space(12))
                    }
                    if dropping < 1 {
                        note.padding(.top, metrics.space(6))
                    }
                }
            }
            .padding(.leading, metrics.timeColumn)
        }
    }

    private var hasDetails: Bool {
        guard let link else { return true }
        return link.technique != nil || (link.bars ?? 0) > 0 || link.rating.value > 0
            || !link.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The technique and note move inside the leading column. Draw only whole lines at its edges so
    /// nothing is cut against the fader (docs/design/booth.md, the long-title and v3.1 gates).
    private var scrollingDetails: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: metrics.space(6)) {
                how
                    .visualEffect { content, proxy in
                        let visible = proxy.boothVisibleLines
                        let fits = visible.map { $0.lowerBound <= 0 && $0.upperBound >= proxy.size.height }
                        return content.opacity(fits == false ? 0 : 1)
                    }
                if let note = link?.notes, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    BoothScrollingNote(text: noteText(note))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: metrics.shortDetailsHeight)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }

    private var block: some View {
        VStack(alignment: .leading, spacing: metrics.space(6)) {
            head
                .padding(.leading, metrics.gutter)
            BoothGutterRow(
                star: BoothStar(
                    key: link?.nextKey ?? song.effectiveKey, diameter: metrics.star(9),
                    hollow: link == nil, stroke: metrics.hollowStroke
                ),
                gutter: metrics.gutter, lineSize: metrics.upNext
            ) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    BoothFittedTitle(text: song.display.title, size: metrics.upNext)
                        .foregroundStyle(Color.boothInk)
                    if isOnRoute {
                        Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                            .font(.booth(metrics.headFacts, weight: .semibold))
                            .foregroundStyle(Color.boothInk2)
                    }
                }
            }
            Group {
                if let link, link.cueOut != nil || link.cueIn != nil {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        cues(link, nearing: link.cueOut.map { isNearing($0, at: context.date) } ?? false)
                    }
                }
                if dropping < 2 {
                    how
                }
                if dropping < 1 {
                    note
                }
            }
            .padding(.leading, metrics.gutter)
        }
    }

    private var head: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            BoothLabel(.boothLabelUpNext, metrics)
                .fixedSize()
            Spacer(minLength: 8)
            headerFacts
        }
    }

    /// The two facts the hop turns on, as its row showed them a tap ago: the key it plays in (the fork when
    /// the transition shifts it) and the BPM. The 2026-11-24 walk: a pick lost both.
    private var headerFacts: some View {
        HStack(alignment: .firstTextBaseline, spacing: metrics.space(12)) {
            BoothKeyCode(
                key: link?.nextKey ?? song.effectiveKey, size: metrics.headFacts,
                played: link?.nextKey != nil, songID: song.id
            )
            BoothBPM(bpm: song.effectiveBPM, size: metrics.headFacts)
        }
    }

    /// Within 30 seconds of the out cue (by the position estimate), the out cue turns gold: the hop is
    /// coming. With no out cue, or no estimate, nothing does.
    private func isNearing(_ out: Double, at date: Date) -> Bool {
        guard let position = booth.position(at: date) else { return false }
        return position >= out - 30
    }

    /// "Out 3:12 → In 0:32"; a missing cue is left out ("In 0:32" alone), never a guessed time.
    /// On one line while it fits; otherwise (the largest text sizes) Out above In, each whole.
    private func cues(_ link: BoothPlan.Link, nearing: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: metrics.space(12)) {
                if let out = link.cueOut {
                    cue(.boothCueOut(CueTime.format(out)), gold: nearing)
                }
                if link.cueOut != nil, link.cueIn != nil {
                    Image(systemName: "arrow.right")
                        .font(.booth(metrics.cues * 0.6, weight: .semibold))
                        .foregroundStyle(Color.boothInk2)
                }
                if let into = link.cueIn {
                    cue(.boothCueIn(CueTime.format(into)), gold: false)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                if let out = link.cueOut {
                    cue(.boothCueOut(CueTime.format(out)), gold: nearing)
                }
                if let into = link.cueIn {
                    cue(.boothCueIn(CueTime.format(into)), gold: false)
                }
            }
        }
        .lineLimit(1)
    }

    private func cue(_ text: LocalizedStringResource, gold: Bool) -> some View {
        Text(text)
            .font(.booth(metrics.cues, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(gold ? Color.starGold : Color.boothInk)
    }

    /// The technique and bars, then the rating, on one line ("Echo out, 8 bars"), each left out when empty.
    /// An untried pick has the Mix check's band and reason instead, as Could Work's rows say it.
    @ViewBuilder
    private var how: some View {
        if let link {
            let words = howWords(link)
            if !words.isEmpty || link.rating.value > 0 {
                // One line while it fits; at the largest sizes the rating goes under the words, which wrap.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: metrics.space(11)) {
                        if !words.isEmpty {
                            howText(words)
                                .fixedSize()
                        }
                        BoothRatingMark(
                            rating: link.rating.value, width: metrics.upNextRatingWidth, lineSize: metrics.note
                        )
                    }
                    // Past one line the words break between themselves, and the star stays on the last
                    // one: it had dropped onto a line of its own under "Echo Out, 8 bars" at AX3 (the art
                    // director's gate, 2026-12-02).
                    BoothWordFlow(space: BoothWordFlow.space(fontSize: metrics.note)) {
                        let text = BoothText.list(words).split(separator: " ").map(String.init)
                        // The words before the last, each from `howWord`, which isn't on the main actor: this sits
                        // in a `ViewThatFits`, whose children SwiftUI's async renderer resolves off the main thread,
                        // and a `ForEach` there runs its content from that thread. A main-actor closure stopped Jot
                        // on it (2026-12-02; WholeCredit has the story); this one takes everything it needs.
                        ForEach(
                            text.dropLast().enumerated().map { HowWord(id: $0.offset, text: $0.element, size: metrics.note) },
                            content: Self.howWord
                        )
                        HStack(alignment: .firstTextBaseline, spacing: metrics.space(11)) {
                            if let last = text.last {
                                howText([last])
                            }
                            BoothRatingMark(
                                rating: link.rating.value, width: metrics.upNextRatingWidth, lineSize: metrics.note
                            )
                        }
                    }
                }
            }
        } else if let untried {
            BoothReasonLine(prediction: untried, size: metrics.note)
        } else {
            Text(.boothUntried)
                .font(.booth(metrics.note))
                .foregroundStyle(Color.boothInk2)
        }
    }

    @ViewBuilder
    private var note: some View {
        if let note = link?.notes, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if isStanding {
                // One line; a tap on Up Next's row on the flat half shows the rest here, where the note shows
                // once (booth.md, Booth round 2's gate, 1).
                noteText(note)
                    .lineLimit(isNoteExpanded ? nil : 1)
                    .fixedSize(horizontal: false, vertical: isNoteExpanded)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Button {
                    withAnimation(Motion.standard.current) { isNoteExpanded.toggle() }
                } label: {
                    noteText(note)
                        .lineLimit(isNoteExpanded ? nil : noteLines)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // A one-line note is a 44pt target too: the button reaches 12pt above and below
                        // the words, and the layout doesn't move for it.
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -12)
            }
        }
    }

    private func noteText(_ note: String) -> Text {
        Text(verbatim: note)
            .font(.booth(metrics.noteItalic).italic())
            .foregroundStyle(Color.boothInk2)
    }

    private func howText(_ words: [String]) -> some View {
        Text(verbatim: BoothText.list(words))
            .font(.booth(metrics.note))
            .foregroundStyle(Color.boothInk.opacity(0.92))
    }

    /// One of the technique's and bars' words where they flow past a line: its place among them, the word, and the
    /// type's size.
    struct HowWord: Identifiable, Hashable, Sendable {
        let id: Int
        let text: String
        let size: CGFloat
    }

    /// A word as `howText` sets it, made from the word alone and off the main actor, so the async renderer can call
    /// it from its own thread.
    nonisolated private static func howWord(_ word: HowWord) -> some View {
        Text(verbatim: BoothText.list([word.text]))
            .font(.booth(word.size))
            .foregroundStyle(Color.boothInk.opacity(0.92))
    }

    private func howWords(_ link: BoothPlan.Link) -> [String] {
        var words: [String] = []
        if let technique = link.technique { words.append(String(localized: Technique.title(technique))) }
        if let bars = link.bars, bars > 0 { words.append(String(localized: .boothBars(bars))) }
        return words
    }

    /// "Up next, Wasted, played in 2B, out at 3 minutes 12 seconds, in at 32 seconds, Echo Out, 8 bars,
    /// Rated 4 of 5, note: ...".
    private var spoken: String {
        var parts = [String(localized: .boothSpokenUpNext(song.display.title)), song.display.artists]
        if isOnRoute { parts.append(String(localized: .boothRouteMark)) }
        if link?.nextKey == nil { parts.append(KeyName.accessibilityLabel(song.effectiveKey)) }
        if let bpm = song.effectiveBPM { parts.append(BPMText.accessibilityLabel(bpm)) }
        guard let link else {
            parts.append(String(localized: .boothUntried))
            if let untried { parts += [untried.band, untried.reason] }
            return parts.joined(separator: ", ")
        }
        if let played = link.nextKey { parts.append(String(localized: .mapSpokenPlayedIn(KeyName.code(played)))) }
        if let out = link.cueOut { parts.append(String(localized: .boothSpokenOutAt(BoothText.spokenTime(out)))) }
        if let into = link.cueIn { parts.append(String(localized: .boothSpokenInAt(BoothText.spokenTime(into)))) }
        parts += howWords(link)
        if link.rating.value > 0 { parts.append(String(localized: .ratingSpoken(link.rating.value))) }
        let note = link.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty { parts.append(String(localized: .boothSpokenNote(note))) }
        return parts.joined(separator: ", ")
    }
}

private extension GeometryProxy {
    /// The scroll window's vertical bounds in the row's own coordinates.
    var boothVisibleLines: ClosedRange<CGFloat>? {
        let scroll = NamedCoordinateSpace.scrollView(axis: .vertical)
        guard let bounds = bounds(of: scroll) else { return nil }
        let top = -frame(in: scroll).minY
        return top...(top + bounds.height)
    }
}

/// The full note is readable in short landscape without drawing a partial line at the scroll edge.
private struct BoothScrollingNote: View {
    let text: Text
    @State private var visible: ClosedRange<CGFloat>?

    var body: some View {
        text
            .textRenderer(WholeLines(visible: visible))
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: ClosedRange<CGFloat>?.self, of: { $0.boothVisibleLines }) {
                visible = $0
            }
    }

    private struct WholeLines: TextRenderer {
        let visible: ClosedRange<CGFloat>?

        func draw(layout: Text.Layout, in context: inout GraphicsContext) {
            guard let visible else { return }
            for line in layout {
                let bounds = line.typographicBounds.rect
                if visible.contains(bounds.minY), visible.contains(bounds.maxY) {
                    context.draw(line)
                }
            }
        }
    }
}

/// The room a full Up Next takes on the tabletop's standing half, drawn nowhere: its head, a one-line title,
/// the cues, the how and a one-line note, at the current text size. The standing half keeps this much height
/// whether or not there's an Up Next, so Now stays where it is as Up Next comes and goes (booth.md, the
/// reshoot gate's fix 2). Its first baseline is the head's, as Up Next's is.
struct BoothUpNextRoom: View {
    let metrics: BoothMetrics

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(6)) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                BoothLabel(.boothLabelUpNext, metrics)
                line(metrics.headFacts, .semibold, digits: true)
            }
            line(metrics.upNext, .bold)
            line(metrics.cues, .semibold)
            HStack(alignment: .firstTextBaseline, spacing: metrics.space(11)) {
                line(metrics.note)
                BoothRatingMark(rating: 1, width: metrics.upNextRatingWidth, lineSize: metrics.note)
            }
            line(metrics.note)
        }
        .hidden()
        .accessibilityHidden(true)
    }

    /// - Parameter digits: the head's key and BPM line, in their face (SF Pro with monospaced digits, as
    ///   `BoothKeyCode` and `BoothBPM`).
    private func line(_ size: CGFloat, _ weight: Font.Weight = .regular, digits: Bool = false) -> some View {
        Text(verbatim: "Mg")
            .font(digits ? .booth(size, weight: weight).monospacedDigit() : .booth(size, weight: weight))
    }
}

/// An option in Booth's cue sheet (docs/design/booth.md, v3.1). The set's song carries a tag, a proven mix
/// carries its rating, and a guess carries its band under the title. Tap a row to choose Up Next.
///
/// On the tabletop's flat half Up Next stays in its place in its group (`isPick`): its star wears a ring in
/// its key colour and "Up Next" is its reason line, in `boothInk2` (booth.md, Booth round 2's gate, 1).
struct BoothOptionRow: View {
    let song: Song
    let link: BoothPlan.Link?
    let prediction: BoothPrediction?
    let metrics: BoothMetrics
    /// The Mac's arrow keys are on it: its star wears the selection ring.
    let isKeyed: Bool
    /// The set's next slot carries "set" in the time column.
    var isSet = false
    /// It's Up Next, kept in its place among the tabletop's options.
    var isPick = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    /// The key the song is played in for this link, else its own.
    private var key: MusicalKey? {
        link?.nextKey ?? song.effectiveKey
    }

    private var titleSize: CGFloat {
        prediction == nil ? metrics.optionTitle : metrics.predictedTitle
    }

    var body: some View {
        Button(action: action) {
            Group {
                if hasCompactLeading {
                    // In two columns the options don't share an edge with the cue sheet, so their leading
                    // column is only as wide as "set" plus 8pt, and the title keeps the width (booth.md,
                    // v3.1's fixes, the recheck). Every row reserves it, so the rows share one left edge.
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(.boothCueSheetSet)
                            .font(.booth(metrics.cueIn, weight: .medium))
                            .hidden()
                            .overlay(alignment: .leading) { timeMark }
                            .padding(.trailing, 8)
                        VStack(alignment: .leading, spacing: metrics.space(3)) {
                            rowContent
                            secondLine(inset: 0)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: metrics.space(3)) {
                        BoothCueRow(width: optionInset, reservesEmptyTime: metrics.size != .tabletop) {
                            timeMark
                        } content: {
                            rowContent
                        }
                        secondLine(inset: optionInset)
                    }
                }
            }
            .padding(.vertical, metrics.space(4))
            .frame(maxWidth: .infinity, minHeight: metrics.optionMinHeight(guess: prediction != nil), alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        // Voice Control answers to the title the option shows.
        .accessibilityInputLabels([Text(verbatim: song.display.title)])
        .accessibilityAddTraits(.isButton)
        // A combined element drops the button's own action: on the Mac, VoiceOver's press and the
        // accessibility API did nothing (2026-11-18). iOS fell back to a touch at the centre.
        .accessibilityAction { action() }
    }

    private var hasCompactLeading: Bool { metrics.isTwoColumns && metrics.size != .tabletop }

    /// The time column's mark: the star of the keyed row or the tabletop's pick, else "set" on the set's slot.
    @ViewBuilder
    private var timeMark: some View {
        if isKeyed || isPick {
            // The pick stays in its place on the tabletop. Keyboard focus uses the same
            // clear mark without adding a star to every option.
            BoothStar(key: key, diameter: metrics.star(7), ringed: isKeyed && !isPick, keyRing: isPick)
        } else if isSet {
            Text(.boothCueSheetSet)
                .font(.booth(metrics.cueIn, weight: .medium))
                .foregroundStyle(metrics.labelColor)
        }
    }

    @ViewBuilder
    private var rowContent: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // At accessibility sizes the facts go under the title, so the title has the row: "Saving
            // Up" had cut to "S…" beside its key, BPM and rating (usability-2 gate, 2).
            VStack(alignment: .leading, spacing: 6) {
                title
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    BoothKeyCode(key: key, size: metrics.facts, played: link?.nextKey != nil, songID: song.id)
                    BoothBPM(bpm: song.effectiveBPM, size: metrics.facts)
                    ratingMark
                }
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Group {
                    if metrics.isTwoColumns {
                        wrappingTitle
                    } else {
                        oneLineTitle
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
                Spacer(minLength: metrics.space(10))
                columns
            }
        }
    }

    /// Under the title: the pick's "Up Next" on the tabletop, else a guess's band word.
    @ViewBuilder
    private func secondLine(inset: CGFloat) -> some View {
        if isPick {
            // Where a guess's reason goes: picking changes a mark, not the list. The standing half
            // carries the pick's band and reason.
            Text(.boothLabelUpNext)
                .font(.booth(metrics.reason))
                .foregroundStyle(Color.boothInk2)
                .padding(.leading, inset)
        } else if let prediction {
            bandWord(prediction)
                .padding(.leading, inset)
        }
    }

    private var optionInset: CGFloat {
        metrics.size == .tabletop ? metrics.gutter : metrics.timeColumn
    }

    private var title: some View {
        titleText(scale: 1)
    }

    private func titleText(scale: CGFloat) -> some View {
        Text(verbatim: song.display.title)
            .font(.booth(titleSize * scale, weight: .semibold))
            .foregroundStyle(Color.boothInk.opacity(prediction == nil ? 1 : 0.7))
    }

    /// One column (iPhone portrait): one line at full size, then at 85%, then the cut, so the rows stay one
    /// line and the list scans (booth.md, v3.1's fixes, the recheck).
    private var oneLineTitle: some View {
        ViewThatFits(in: .horizontal) {
            titleText(scale: 1).lineLimit(1).fixedSize()
            titleText(scale: 0.85).lineLimit(1).fixedSize()
            titleText(scale: 0.85).lineLimit(1)
        }
    }

    /// Two columns: one line at full size, then at 85%, then two lines at 85% broken at words. A title never
    /// breaks inside a word: where its widest word doesn't fit at 85%, it scales down to 70% instead (booth.md,
    /// v3.1's fixes, the recheck). The tabletop keeps its word-wrapping layout first.
    private var wrappingTitle: some View {
        ViewThatFits(in: .horizontal) {
            if metrics.size == .tabletop {
                wordWrapped(scale: 1)
            } else {
                titleText(scale: 1).lineLimit(1).fixedSize()
                titleText(scale: 0.85).lineLimit(1).fixedSize()
            }
            wordWrapped(scale: 0.85)
            wordWrapped(scale: 0.78)
            wordWrapped(scale: 0.7)
            titleText(scale: 0.7)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func wordWrapped(scale: CGFloat) -> some View {
        BoothWordWrap {
            // One word a line: as wide as the widest word.
            Text(verbatim: song.display.title.replacingOccurrences(of: " ", with: "\n"))
                .font(.booth(titleSize * scale, weight: .semibold))
                .fixedSize()
                .hidden()
                .accessibilityHidden(true)
            titleText(scale: scale)
                .lineLimit(2)
        }
    }

    /// The key, BPM and rating in their fixed columns, so they line up down the list. Every row
    /// reserves the rating column's width.
    private var columns: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            BoothKeyCode(key: key, size: metrics.facts, played: link?.nextKey != nil, songID: song.id)
                .frame(minWidth: metrics.length(40), alignment: .trailing)
                .accessibilityIdentifier("booth.option.fact")
            BoothBPM(bpm: song.effectiveBPM, size: metrics.facts)
                .frame(minWidth: metrics.length(40), alignment: .trailing)
                .accessibilityIdentifier("booth.option.fact")
            ratingMark
                .frame(minWidth: metrics.length(metrics.size == .tabletop ? 30 : 52), alignment: .trailing)
        }
        .fixedSize()
    }

    /// The link's rating star.
    @ViewBuilder
    private var ratingMark: some View {
        BoothRatingMark(rating: link?.rating.value ?? 0, width: metrics.optionRatingWidth, lineSize: metrics.facts)
    }

    /// The band on the second line. Picking the guess moves its reason to Up Next.
    private func bandWord(_ prediction: BoothPrediction) -> some View {
        Text(verbatim: prediction.band.lowercased(with: locale))
            .font(.booth(metrics.cueIn, weight: .semibold))
            .foregroundStyle(prediction.bandColor.color)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
    }

    private var spoken: String {
        var parts = [song.display.title, song.display.artists, KeyName.accessibilityLabel(key)]
        if let played = link?.nextKey { parts.append(String(localized: .mapSpokenPlayedIn(KeyName.code(played)))) }
        if let bpm = song.effectiveBPM { parts.append(BPMText.accessibilityLabel(bpm)) }
        if let prediction {
            parts.append(prediction.band)
        } else if let link, link.rating.value > 0 {
            parts.append(String(localized: .ratingSpoken(link.rating.value)))
        }
        if isSet { parts.append(String(localized: .boothCueSheetSet)) }
        if isPick { parts.append(String(localized: .boothLabelUpNext)) }
        return parts.joined(separator: ", ")
    }
}

/// A wrapping title that ViewThatFits takes by its widest word rather than its one-line width, so it fits
/// wherever each word fits on a line. The first subview is that word (hidden), the second the title.
private struct BoothWordWrap: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widest = subviews[0].sizeThatFits(.unspecified).width
        let text = subviews[1].sizeThatFits(ProposedViewSize(width: proposal.width ?? widest, height: nil))
        return CGSize(width: proposal.width == nil ? widest : text.width, height: text.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: .unspecified)
        subviews[1].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    /// The title's own baselines, so the row's key and BPM sit on its first line.
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        bounds.minY + subviews[1].dimensions(in: ProposedViewSize(width: bounds.width, height: nil))[guide]
    }
}

/// A guess's band and reason, on Could Work's rows and an untried Up Next: one line ending at a whole clause
/// ("ride the pitch, 126 to 130 BPM (+3.2%)"), not mid-word ("…(+3.2%), 2…"); the first clause alone
/// truncates if it must. Two lines at accessibility sizes.
///
/// No `ForEach`: SwiftUI's async renderer resolves a `ViewThatFits`'s children during layout, off the main thread, and
/// a `ForEach` there runs its main-actor content closure from that thread, which stopped the app (Jot's Into list,
/// 2026-12-02; WholeCredit has the story). Each line is made here in `body`, on the main actor, and chained into nested
/// two-child `ViewThatFits` (`firstThatFits`), as MixCheckReason does.
struct BoothReasonLine: View {
    let prediction: BoothPrediction
    let size: CGFloat

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.self) private var environment

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            text(clauses: nil)
                .lineLimit(2)
                .truncationMode(.tail)
        } else {
            // Every clause, then one fewer, down to the first alone, which truncates if it must.
            let count = BoothBandLine.clauseCount(prediction)
            let lines: [AnyView] = (1...count).reversed().map { clauses in
                if clauses > 1 {
                    AnyView(text(clauses: clauses)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false))
                } else {
                    AnyView(text(clauses: 1)
                        .lineLimit(1)
                        .truncationMode(.tail))
                }
            }
            Self.firstThatFits(lines[...])
        }
    }

    /// The first line, with the rest behind it: a `ViewThatFits` of two takes the first where it fits the width and
    /// otherwise the second, so nested they take the first that fits and the last when none does, as one
    /// `ViewThatFits` over them all would.
    private static func firstThatFits(_ lines: ArraySlice<AnyView>) -> AnyView {
        guard let first = lines.first else { return AnyView(EmptyView()) }
        guard lines.count > 1 else { return first }
        let rest = firstThatFits(lines.dropFirst())
        return AnyView(ViewThatFits(in: .horizontal) {
            first
            rest
        })
    }

    private func text(clauses: Int?) -> some View {
        Text(BoothBandLine.text(prediction, clauses: clauses, size: size, in: environment))
            .font(.booth(size))
            .foregroundStyle(Color.boothInk2)
    }
}

/// A guess's line: the band's word in its colour, semibold, a colon, then the reason in `boothInk2`. No
/// capsule, no tint.
enum BoothBandLine {
    /// The band's colour is resolved in the row's own environment (Booth is dark), so the text carries the
    /// colour drawn: an asset colour inside an attributed string read as its light variant to the
    /// accessibility audit, a false contrast failure (8.2:1 on screen).
    /// - Parameter clauses: how many of the reason's comma-separated clauses to keep; nil keeps them all.
    static func text(
        _ prediction: BoothPrediction, clauses: Int? = nil, size: CGFloat, in environment: EnvironmentValues
    ) -> AttributedString {
        var band = AttributedString(prediction.band)
        band.foregroundColor = Color(prediction.bandColor.color.resolve(in: environment))
        band.font = .booth(size, weight: .semibold)
        // Both runs carry their colour: a run without one read to the audit as the default label colour.
        let kept = clauses.map { self.clauses(prediction).prefix($0).joined(separator: Self.separator) }
        var reason = AttributedString(": " + (kept ?? prediction.reason))
        reason.foregroundColor = Color(Color.boothInk2.resolve(in: environment))
        return band + reason
    }

    private static let separator = ", "

    private static func clauses(_ prediction: BoothPrediction) -> [String] {
        prediction.reason.components(separatedBy: separator)
    }

    static func clauseCount(_ prediction: BoothPrediction) -> Int {
        max(1, clauses(prediction).count)
    }
}

extension BoothMetrics {
    /// Landscape on iPhone and iPad, the Mac's wide window and the tabletop: titles wrap to a second line
    /// before they're cut (booth.md, rulings).
    var isTwoColumns: Bool {
        size == .phoneLandscape || size == .large || size == .tabletop
    }
}
