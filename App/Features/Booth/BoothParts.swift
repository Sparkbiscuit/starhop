import StarhopCore
import SwiftUI

/// Now: its star, ringed, in the gutter; the title (40pt bold, 56 on iPad and the Mac); the artists; the
/// key's code and the BPM; and the position estimate ("≈ 2:58 / 3:41"), read by VoiceOver as one element.
/// The estimate is Now's in cue plus the time since Mixed In, so it's hidden for the night's first song;
/// it changes once a second, and that's all that moves here. Type on black: no box round anything.
struct BoothNowBlock: View {
    let song: Song
    let metrics: BoothMetrics
    /// Up Next's out cue, which the estimate counts down to.
    let upNextOut: Double?

    @Environment(BoothModel.self) private var booth
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var lineLimit: Int { dynamicTypeSize.isAccessibilitySize ? 2 : 1 }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let position = shown(booth.position(at: context.date))
            let played = booth.nowPlayedKey
            VStack(alignment: .leading, spacing: metrics.space(4)) {
                BoothLabel(.boothLabelNow, metrics)
                    .padding(.leading, metrics.gutter)
                BoothGutterRow(
                    star: BoothStar(key: played ?? song.effectiveKey, diameter: metrics.star(11), ringed: true),
                    gutter: metrics.gutter, lineSize: metrics.now
                ) {
                    // Shrinks to 85%, then takes a second line, and cuts only after two (three on the
                    // tabletop's standing half, which has the height; at accessibility sizes it's at full size
                    // on up to two lines).
                    if metrics.size == .tabletop || !dynamicTypeSize.isAccessibilitySize {
                        BoothFittedTitle(text: song.display.title, size: metrics.now, lines: metrics.size == .tabletop ? 3 : 2)
                            .foregroundStyle(Color.boothInk)
                    } else {
                        Text(verbatim: song.display.title)
                            .font(.booth(metrics.now, weight: .bold))
                            .foregroundStyle(Color.boothInk)
                            .lineLimit(lineLimit)
                            .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                    }
                }
                Group {
                    Text(verbatim: song.display.artists)
                        .font(.booth(metrics.secondary))
                        .foregroundStyle(Color.boothInk2)
                        .lineLimit(lineLimit)
                    // The key, the BPM and the estimate on one line; at accessibility sizes the estimate goes
                    // under them, since on one line it ran Booth past the screen's right edge (audit
                    // 2026-11-18 night). On the tabletop's standing half it goes under them whenever the line
                    // won't fit.
                    Group {
                        if dynamicTypeSize.isAccessibilitySize {
                            facts(position, played: played, stacked: true)
                        } else if metrics.size == .tabletop {
                            ViewThatFits(in: .horizontal) {
                                facts(position, played: played, stacked: false)
                                facts(position, played: played, stacked: true)
                            }
                        } else {
                            facts(position, played: played, stacked: false)
                        }
                    }
                    .padding(.top, metrics.space(2))
                }
                .padding(.leading, metrics.gutter)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: BoothText.spokenNow(song, playedKey: played, position: position.map(spokenEstimate))))
            .accessibilityIdentifier("booth.now")
        }
    }

    private func facts(_ position: TimeInterval?, played: MusicalKey?, stacked: Bool) -> some View {
        (stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))) {
            HStack(alignment: .firstTextBaseline, spacing: metrics.space(14)) {
                // The key it's playing in: shifted by the transition it came in by (`⑂ 2B`), else its own.
                BoothKeyCode(key: played ?? song.effectiveKey, size: metrics.headFacts, played: played != nil, songID: song.id)
                BoothBPM(bpm: song.effectiveBPM, size: metrics.headFacts)
            }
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
        let small = (size * 0.85).rounded()
        if let split = BoothText.parentheticalSplit(text) {
            ViewThatFits(in: .horizontal) {
                title(text, size)
                    .lineLimit(1)
                title(text, small)
                    .lineLimit(1)
                // Each line whole on its own, so the break falls before the "(".
                VStack(alignment: .leading, spacing: 0) {
                    title(split.head, small)
                        .lineLimit(1)
                    title(split.parenthetical, small)
                        .lineLimit(1)
                }
                wrapped(small)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                title(text, size)
                    .lineLimit(1)
                title(text, small)
                    .lineLimit(1)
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

/// Up Next: the song picked, and how to mix into it, largest first, as type on black (no card). Its label
/// with the key it plays in and the BPM on the right; its star in the gutter (filled for a saved
/// transition, hollow for a guess) and the title (32pt bold); the cues ("Out 3:12 → In 0:32", a missing one
/// left out, and the line with neither); the how (technique, bars, flames); the note in quotes, two lines
/// and the rest a tap away. An untried pick has the band and its reason in place of the flames and note.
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
    /// Whole lines left off the bottom where the column is too short for all of them (iPhone landscape with a
    /// long Now): 1 leaves off the note, 2 the technique and flames as well. The title and the cues always
    /// show, and a tap on the block brings back what's left off (`isNoteExpanded`).
    var dropping = 0
    @Binding var isNoteExpanded: Bool

    @Environment(BoothModel.self) private var booth
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.self) private var environment

    /// Two lines; one in iPhone landscape and on the tabletop's standing half.
    private var noteLines: Int {
        isStanding || metrics.size == .phoneLandscape ? 1 : 2
    }

    var body: some View {
        if dropping > 0 {
            block
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(Motion.standard.current) { isNoteExpanded = true }
                }
        } else {
            block
        }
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
                    if isStanding || !dynamicTypeSize.isAccessibilitySize {
                        BoothFittedTitle(text: song.display.title, size: metrics.upNext)
                            .foregroundStyle(Color.boothInk)
                    } else {
                        Text(verbatim: song.display.title)
                            .font(.booth(metrics.upNext, weight: .bold))
                            .foregroundStyle(Color.boothInk)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize || metrics.isTwoColumns ? 2 : 1)
                            .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                    }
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
                        cues(link, nearing: isNearing(link, at: context.date))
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityIdentifier("booth.upNext")
    }

    /// "Up Next" with the key it plays in and the BPM on the right. Up Next never breaks: in a column too
    /// narrow for the line, the key and BPM go under it. On the tabletop's standing half it's always the one
    /// line, so its label shares Now's baseline (rule 3).
    @ViewBuilder
    private var head: some View {
        let line = HStack(alignment: .firstTextBaseline, spacing: 8) {
            BoothLabel(.boothLabelUpNext, metrics)
                .fixedSize()
            Spacer(minLength: 8)
            headerFacts
        }
        if isStanding {
            line
        } else {
            ViewThatFits(in: .horizontal) {
                line
                VStack(alignment: .leading, spacing: 6) {
                    BoothLabel(.boothLabelUpNext, metrics)
                        .fixedSize()
                    headerFacts
                }
            }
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
    private func isNearing(_ link: BoothPlan.Link, at date: Date) -> Bool {
        guard let out = link.cueOut, let position = booth.position(at: date) else { return false }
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

    /// The technique and bars, then the flames, on one line ("Echo out, 8 bars"), each left out when empty.
    /// An untried pick has the Mix check's band and reason instead, as Could Work's rows say it.
    @ViewBuilder
    private var how: some View {
        if let link {
            let words = howWords(link)
            if !words.isEmpty || link.rating.value > 0 {
                // One line while it fits; at the largest sizes the flames go under the words, which wrap.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: metrics.space(10)) {
                        if !words.isEmpty {
                            howText(words)
                                .fixedSize()
                        }
                        BoothFlames(rating: link.rating.value, size: metrics.note * 0.9)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if !words.isEmpty {
                            howText(words)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        BoothFlames(rating: link.rating.value, size: metrics.note * 0.9)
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
        if let note = link?.notes.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
            if isStanding {
                // One line; a tap on Up Next's row on the flat half shows the rest here, where the note shows
                // once (booth.md, Booth round 2's gate, 1).
                noteText(note)
                    .lineLimit(isNoteExpanded ? nil : 1)
                    .fixedSize(horizontal: false, vertical: isNoteExpanded)
            } else {
                Button {
                    withAnimation(Motion.standard.current) { isNoteExpanded.toggle() }
                } label: {
                    noteText(note)
                        .lineLimit(isNoteExpanded ? nil : noteLines)
                        .multilineTextAlignment(.leading)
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

    private func noteText(_ note: String) -> some View {
        Text(verbatim: "\u{201C}\(note)\u{201D}")
            .font(.booth(metrics.note))
            .foregroundStyle(Color.boothInk2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func howText(_ words: [String]) -> some View {
        Text(verbatim: BoothText.list(words))
            .font(.booth(metrics.note))
            .foregroundStyle(Color.boothInk2)
    }

    private func howWords(_ link: BoothPlan.Link) -> [String] {
        var words: [String] = []
        if let technique = link.technique { words.append(String(localized: Technique.title(technique))) }
        if let bars = link.bars, bars > 0 { words.append(String(localized: .boothBars(bars))) }
        return words
    }

    /// "Up next, Wasted, played in 2B, out at 3 minutes 12 seconds, in at 32 seconds, Echo Out, 8 bars, 4
    /// flames, note: ...".
    private var spoken: String {
        var parts = [String(localized: .boothSpokenUpNext(song.display.title))]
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
            // The how's flames stand a little taller than its words.
            HStack(alignment: .firstTextBaseline, spacing: metrics.space(10)) {
                line(metrics.note)
                BoothFlames(rating: 1, size: metrics.note * 0.9)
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

/// An option: In the Set, Proven or Could Work, as one line of type led by its star (docs/design/booth.md,
/// The look). The title, then the key's code, the BPM and the flames in fixed trailing columns (40, 36 and
/// at least 52pt on iPhone). The flames' column is as wide as the most flames in the list (`flameSlots`), so
/// the key and BPM keep one edge down the list and four flames take their room from the title, which cuts
/// first (rows.md, the rows send-back's reshoot, 4). Mix check's guesses are quieter: a hollow star, a title
/// two smaller at 85%, no flames, and a second line led by the band's word ("Needs a trick: ride the pitch,
/// 126 to 130 BPM"). No card, no rule, no divider: rows are 56pt and grouped by space. Tap and it's Up Next.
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
    /// One line (the tabletop's flat half): title, key, BPM and flames; a guess's band word, with no reason,
    /// under its title.
    var oneLine = false
    /// The most flames any row in this list shows: the flames' column is that wide on every row.
    var flameSlots = 0
    /// It's Up Next, kept in its place among the tabletop's options.
    var isPick = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.self) private var environment

    /// The key the song is played in for this link, else its own.
    private var key: MusicalKey? {
        link?.nextKey ?? song.effectiveKey
    }

    private var titleSize: CGFloat {
        prediction == nil ? metrics.optionTitle : metrics.predictedTitle
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: metrics.space(3)) {
                BoothGutterRow(
                    star: BoothStar(
                        key: key, diameter: metrics.star(7), hollow: prediction != nil, ringed: isKeyed && !isPick,
                        keyRing: isPick, stroke: metrics.hollowStroke
                    ),
                    gutter: metrics.gutter, lineSize: titleSize
                ) {
                    if dynamicTypeSize.isAccessibilitySize {
                        // At accessibility sizes the facts go under the title, so the title has the row: "Saving
                        // Up" had cut to "S…" beside its key, BPM and flames (usability-2 gate, 2).
                        VStack(alignment: .leading, spacing: 6) {
                            title
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                BoothKeyCode(key: key, size: metrics.facts, played: link?.nextKey != nil, songID: song.id)
                                BoothBPM(bpm: song.effectiveBPM, size: metrics.facts)
                                trailing(band: oneLine)
                            }
                        }
                    } else if oneLine, let prediction {
                        // The band's word goes under the title, where a guess's reason goes on the iPad: in the
                        // flames' column "Needs a trick" pushed its row's key and BPM about 25pt left of the
                        // rest, and the title still wins (the reshoot gate's polish 8).
                        VStack(alignment: .leading, spacing: metrics.space(3)) {
                            HStack(alignment: .firstTextBaseline, spacing: metrics.space(12)) {
                                title
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .layoutPriority(-1)
                                columns(band: false)
                            }
                            // The pick's reason line is "Up Next", under all this; the standing half carries its
                            // band and reason.
                            if !isPick {
                                bandWord(prediction)
                            }
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: metrics.space(12)) {
                            Group {
                                if metrics.isTwoColumns {
                                    wrappingTitle
                                } else {
                                    title.lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .layoutPriority(-1)
                            columns(band: oneLine)
                        }
                    }
                }
                if isPick {
                    // Where a guess's reason goes: picking changes a mark, not the list.
                    Text(.boothLabelUpNext)
                        .font(.booth(metrics.reason))
                        .foregroundStyle(Color.boothInk2)
                        .padding(.leading, metrics.gutter)
                } else if !oneLine, let prediction {
                    BoothReasonLine(prediction: prediction, size: metrics.reason)
                        .padding(.leading, metrics.gutter)
                }
            }
            .padding(.vertical, metrics.space(prediction == nil && !isPick ? 8 : 7))
            .frame(maxWidth: .infinity, minHeight: metrics.optionMinHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityAddTraits(.isButton)
        // A combined element drops the button's own action: on the Mac, VoiceOver's press and the
        // accessibility API did nothing (2026-11-18). iOS fell back to a touch at the centre.
        .accessibilityAction { action() }
    }

    private var title: some View {
        titleText(scale: 1)
    }

    private func titleText(scale: CGFloat) -> some View {
        Text(verbatim: song.display.title)
            .font(.booth((titleSize * scale).rounded(), weight: .semibold))
            .foregroundStyle(Color.boothInk.opacity(prediction == nil ? 1 : 0.85))
    }

    /// In two columns a title wraps to a second line before it's cut (booth.md, rulings), and only between its
    /// words: where its widest word doesn't fit the column (open flat landscape's "Lemonad / e Lido"), it
    /// shrinks to 85% first. Narrower still, it breaks where it must.
    private var wrappingTitle: some View {
        ViewThatFits(in: .horizontal) {
            wordWrapped(scale: 1)
            wordWrapped(scale: 0.85)
            titleText(scale: 0.85)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func wordWrapped(scale: CGFloat) -> some View {
        BoothWordWrap {
            // One word a line: as wide as the widest word.
            Text(verbatim: song.display.title.replacingOccurrences(of: " ", with: "\n"))
                .font(.booth((titleSize * scale).rounded(), weight: .semibold))
                .fixedSize()
                .hidden()
                .accessibilityHidden(true)
            titleText(scale: scale)
                .lineLimit(2)
        }
    }

    /// The key, the BPM and the flames in their fixed columns, so they line up down the list. A guess's
    /// flames column stays empty, keeping its width; with `band` (one line) it has the band's word. The
    /// flames' column holds the list's most flames (`flameSlots`, drawn nowhere), at least 52pt: four flames
    /// had pushed their row's key and BPM about 13pt left of the rest.
    private func columns(band: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: metrics.space(12)) {
            BoothKeyCode(key: key, size: metrics.facts, played: link?.nextKey != nil, songID: song.id)
                .frame(minWidth: metrics.length(40), alignment: .trailing)
                .accessibilityIdentifier("booth.option.fact")
            BoothBPM(bpm: song.effectiveBPM, size: metrics.facts)
                .frame(minWidth: metrics.length(36), alignment: .trailing)
                .accessibilityIdentifier("booth.option.fact")
            ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                if flameSlots > 0 {
                    BoothFlames(rating: flameSlots, size: metrics.facts * 0.85)
                        .hidden()
                        .accessibilityHidden(true)
                }
                trailing(band: band)
            }
            .frame(minWidth: metrics.length(52), alignment: .leading)
        }
        .fixedSize()
    }

    @ViewBuilder
    private func trailing(band: Bool) -> some View {
        if let prediction {
            if band {
                bandWord(prediction)
            } else {
                Color.clear.frame(width: 1, height: 1)
            }
        } else {
            BoothFlames(rating: link?.rating.value ?? 0, size: metrics.facts * 0.85)
        }
    }

    /// A guess's band as its word alone, on the tabletop's flat half: "Needs a trick", semibold in its colour.
    private func bandWord(_ prediction: BoothPrediction) -> some View {
        Text(verbatim: prediction.band)
            .font(.booth(metrics.reason, weight: .semibold))
            .foregroundStyle(prediction.bandColor.color)
            .fixedSize()
    }

    private var spoken: String {
        var parts = [song.display.title, song.display.artists, KeyName.accessibilityLabel(key)]
        if let played = link?.nextKey { parts.append(String(localized: .mapSpokenPlayedIn(KeyName.code(played)))) }
        if let bpm = song.effectiveBPM { parts.append(BPMText.accessibilityLabel(bpm)) }
        if let prediction {
            parts += [prediction.band, prediction.reason]
        } else if let link, link.rating.value > 0 {
            parts.append(String(localized: .ratingSpoken(link.rating.value)))
        }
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
            let count = BoothBandLine.clauseCount(prediction)
            ViewThatFits(in: .horizontal) {
                ForEach((1...count).reversed(), id: \.self) { clauses in
                    if clauses > 1 {
                        text(clauses: clauses)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    } else {
                        text(clauses: 1)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
        }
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

/// Mixed In, the hop (docs/design/booth.md, Mixed In): Now's star on the leading end and Up Next's on the
/// trailing end, joined by a gold arc, with "Mixed In" in gold under it. No fill, no border, no shape
/// behind it; the whole field round it is the target. With no Up Next the trailing star is a hollow ring
/// and the arc and words are at 40%. `drawn` is how far the arc has drawn, 0 to 1: Mixed In draws it again
/// from Now's star to Up Next's before Up Next moves into Now.
struct BoothHop: View {
    let from: MusicalKey?
    let to: MusicalKey?
    let hasUpNext: Bool
    /// Up Next is a guess: its star is hollow, as everywhere.
    let untried: Bool
    /// From star to star, on iPhone 112pt in portrait and 130 in landscape.
    let span: CGFloat
    /// The field's least width where the layout wants it wider than the least (the tabletop's column less 24).
    var fieldWidth: CGFloat?
    let metrics: BoothMetrics
    var drawn: Double = 1

    var body: some View {
        let d = metrics.star(9)
        let rise = (22 * metrics.factor).rounded()
        VStack(spacing: metrics.space(8)) {
            ZStack(alignment: .bottom) {
                HopArc()
                    .trim(from: 0, to: drawn)
                    .stroke(Color.starGold, style: StrokeStyle(lineWidth: metrics.arcWidth, lineCap: .round))
                    .frame(width: span - 2 * d, height: rise)
                    .padding(.bottom, d)
                    .opacity(hasUpNext ? 1 : 0.4)
                HStack(spacing: 0) {
                    BoothStar(key: from, diameter: d)
                    Spacer(minLength: 0)
                    if hasUpNext {
                        BoothStar(key: to, diameter: d, hollow: untried, stroke: metrics.hollowStroke)
                    } else {
                        Circle()
                            .strokeBorder(Color.boothInk2, lineWidth: metrics.hollowStroke)
                            .frame(width: d, height: d)
                            .frame(width: d * 2, height: d * 2)
                    }
                }
                .frame(width: span)
            }
            .accessibilityHidden(true)
            Text(.boothMixedIn)
                .font(.booth(metrics.hopText, weight: .semibold))
                .foregroundStyle(Color.starGold)
                .opacity(hasUpNext ? 1 : 0.4)
                .lineLimit(1)
                // At the largest text sizes the word shrinks to the room between Back and Request.
                .minimumScaleFactor(0.6)
        }
        .frame(minWidth: max(metrics.hopField.width, fieldWidth ?? 0), minHeight: metrics.hopField.height)
        .contentShape(Rectangle())
    }
}

/// The hop's arc: from the leading bottom corner to the trailing one, rising to the top between them.
struct HopArc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.9)
        )
        return path
    }
}

/// Mixed In's press: the field lifts to `surface1` for the press only, at 97%. At rest there's nothing
/// behind the hop.
struct BoothHopButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.surface1)
                }
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? Motion.pressScale : 1)
            .animation(Motion.press.animation(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

extension BoothMetrics {
    /// Landscape on iPhone and iPad, the Mac's wide window and the tabletop: titles wrap to a second line
    /// before they're cut (booth.md, rulings).
    var isTwoColumns: Bool {
        size == .phoneLandscape || size == .large || size == .tabletop
    }
}
