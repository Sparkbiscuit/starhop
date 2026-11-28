import StarhopCore
import SwiftUI

/// NOW: the title (40pt bold, 56 on iPad and the Mac), the artists, the key and BPM, and the position
/// estimate ("≈ 2:58 / 3:41"), read by VoiceOver as one element. The estimate is Now's in cue plus the time
/// since Mixed In, so it's hidden for the night's first song; it changes once a second, and that's all
/// that moves here.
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
            VStack(alignment: .leading, spacing: 4) {
                BoothLabel(.boothLabelNow, metrics)
                if metrics.size == .tabletop {
                    BoothFittedTitle(text: song.display.title, size: metrics.now)
                        .foregroundStyle(Color.boothInk)
                } else {
                    Text(verbatim: song.display.title)
                        .font(.booth(metrics.now, weight: .bold))
                        .foregroundStyle(Color.boothInk)
                        .lineLimit(lineLimit)
                        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                }
                Text(verbatim: song.display.artists)
                    .font(.booth(metrics.secondary))
                    .foregroundStyle(Color.boothInk2)
                    .lineLimit(lineLimit)
                // The key, the BPM and the estimate on one line; at accessibility sizes the estimate goes
                // under them, since on one line it ran Booth past the screen's right edge (audit 2026-11-18
                // night). On the tabletop's standing half it goes under them whenever the line won't fit.
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        facts(position, stacked: true)
                    } else if metrics.size == .tabletop {
                        ViewThatFits(in: .horizontal) {
                            facts(position, stacked: false)
                            facts(position, stacked: true)
                        }
                    } else {
                        facts(position, stacked: false)
                    }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: BoothText.spokenNow(song, playedKey: booth.nowPlayedKey, position: position.map(spokenEstimate))))
            .accessibilityIdentifier("booth.now")
        }
    }

    private func facts(_ position: TimeInterval?, stacked: Bool) -> some View {
        (stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))) {
            HStack(spacing: 12) {
                // The key it's playing in: shifted by the transition it came in by (`⑂ 2B`), else its own.
                let played = booth.nowPlayedKey
                BoothKeyBadge(key: played ?? song.effectiveKey, size: metrics.facts, played: played != nil, songID: song.id)
                    .anchorPreference(key: BoothHopAnchors.self, value: .bounds) { BoothHopAnchors.Value(badge: $0) }
                if let bpm = song.effectiveBPM {
                    Text(verbatim: BPMText.whole(bpm))
                        .font(.booth(metrics.facts, design: .monospaced))
                        .foregroundStyle(Color.boothInk2)
                        .fixedSize()
                }
            }
            if !stacked {
                Spacer(minLength: 8)
            }
            if let position {
                Text(verbatim: estimate(position))
                    .font(.booth(metrics.facts, design: .monospaced))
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

/// A title on the tabletop's standing half (docs/design/booth.md, Tabletop): whole on one line, else at 85%
/// on one line, else at 85% on two, so the type shrinks before anything is cut.
struct BoothFittedTitle: View {
    let text: String
    let size: CGFloat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            title(size)
                .lineLimit(1)
            title((size * 0.85).rounded())
                .lineLimit(1)
            title((size * 0.85).rounded())
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func title(_ size: CGFloat) -> Text {
        Text(verbatim: text)
            .font(.booth(size, weight: .bold))
    }
}

/// The hop line between Now and Up Next (desk 2026-11-17-booth, 35): 2pt, from just under Now's key badge,
/// centred on it, down to Up Next's card edge without a gap, from Now's key colour into Up Next's (the played
/// keys if shifted), as Jot draws its connector. Solid for a saved transition, dashed untried. It fills the
/// frame it's given: `BoothHopAnchors` measures the run.
struct BoothHopLine: View {
    let from: MusicalKey?
    let to: MusicalKey?
    let untried: Bool

    private func color(_ key: MusicalKey?) -> Color {
        key.map { KeyPalette.color($0, scheme: .dark) } ?? .ink3
    }

    var body: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: size.width / 2, y: 0))
            path.addLine(to: CGPoint(x: size.width / 2, y: size.height))
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [color(from), color(to)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            )
            context.stroke(path, with: shading, style: StrokeStyle(lineWidth: 2, dash: untried ? [4, 4] : []))
        }
        .frame(width: 2)
        .accessibilityHidden(true)
    }
}

/// Where the hop line runs: Now's key badge and Up Next's card publish their bounds, and the stack that holds
/// both draws the line between them (`BoothScreen.playing`).
struct BoothHopAnchors: PreferenceKey {
    struct Value {
        var badge: Anchor<CGRect>?
        var card: Anchor<CGRect>?
    }

    static var defaultValue: Value { Value() }

    static func reduce(value: inout Value, nextValue: () -> Value) {
        let next = nextValue()
        if let badge = next.badge { value.badge = badge }
        if let card = next.card { value.card = card }
    }
}

/// UP NEXT: the song picked, and how to mix into it, largest first. The title (32pt bold) with `⑂ key` when
/// the transition plays it shifted; the cues ("Out 3:12 → In 0:32", a missing one left out, and the line
/// with neither); the how (technique, bars, flames); the note in quotes, two lines
/// and the rest a tap away. An untried pick says so in place of the flames and note. The card is
/// `surface2`, so it reads as chosen.
struct BoothUpNextCard: View {
    let song: Song
    let link: BoothPlan.Link?
    /// The Mix check's band and line for Now into this song, when it isn't a saved transition.
    let untried: BoothPrediction?
    let isOnRoute: Bool
    let metrics: BoothMetrics
    /// On the tabletop's standing half: no card, the note on one line, nothing to tap.
    var isStanding = false
    @Binding var isNoteExpanded: Bool

    @Environment(BoothModel.self) private var booth
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 16, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // UP NEXT never breaks: in a column too narrow for the line, the key and BPM go under it.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    BoothLabel(.boothLabelUpNext, metrics, onCard: true)
                        .fixedSize()
                    Spacer(minLength: 8)
                    headerFacts
                }
                VStack(alignment: .leading, spacing: 6) {
                    BoothLabel(.boothLabelUpNext, metrics, onCard: true)
                        .fixedSize()
                    headerFacts
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if isStanding {
                    BoothFittedTitle(text: song.display.title, size: metrics.upNext)
                        .foregroundStyle(Color.boothInk)
                } else {
                    Text(verbatim: song.display.title)
                        .font(.booth(metrics.upNext, weight: .bold))
                        .foregroundStyle(Color.boothInk)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                }
                if isOnRoute {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                        .font(.booth(metrics.facts, weight: .semibold))
                        .foregroundStyle(Color.boothInk2)
                }
            }
            if let link, link.cueOut != nil || link.cueIn != nil {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    cues(link, nearing: isNearing(link, at: context.date))
                }
            }
            how
            if let note = link?.notes.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty, isStanding {
                // The rest of it is a tap away on the flat half's Up Next card.
                Text(verbatim: "\u{201C}\(note)\u{201D}")
                    .font(.booth(metrics.note))
                    .foregroundStyle(Color.boothInk2)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if let note = link?.notes.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                Button {
                    withAnimation(Motion.standard.current) { isNoteExpanded.toggle() }
                } label: {
                    Text(verbatim: "\u{201C}\(note)\u{201D}")
                        .font(.booth(metrics.note))
                        .foregroundStyle(Color.boothInk2)
                        .lineLimit(isNoteExpanded ? nil : 2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(isStanding ? 0 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isStanding ? Color.clear : Color.surface2, in: shape)
        .overlay { shape.strokeBorder(isStanding ? Color.clear : Color.surface3, lineWidth: metrics.border) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityIdentifier("booth.upNext")
    }

    /// The two facts the hop turns on, as its row showed them a tap ago: the key it plays in (the fork when
    /// the transition shifts it) and the BPM. The 2026-11-24 walk: a pick lost both.
    private var headerFacts: some View {
        HStack(spacing: 8) {
            BoothKeyBadge(
                key: link?.nextKey ?? song.effectiveKey, size: metrics.label * 1.3,
                played: link?.nextKey != nil, songID: song.id
            )
            if let bpm = song.effectiveBPM {
                Text(verbatim: BPMText.whole(bpm))
                    .font(.booth(metrics.label * 1.3, design: .monospaced))
                    .foregroundStyle(Color.boothInk2)
                    .fixedSize()
            }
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
            HStack(spacing: 14) {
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

    /// The technique, bars and flames on one line, each left out when empty; "Untried" for a pick that
    /// isn't a saved transition.
    @ViewBuilder
    private var how: some View {
        if let link {
            let words = howWords(link)
            if !words.isEmpty || link.rating.value > 0 {
                // One line while it fits; at the largest sizes the flames go under the words, which wrap.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        if !words.isEmpty {
                            howText(words)
                                .fixedSize()
                        }
                        BoothFlames(rating: link.rating.value, size: metrics.reason)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if !words.isEmpty {
                            howText(words)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        BoothFlames(rating: link.rating.value, size: metrics.reason)
                    }
                }
            }
        } else {
            // Untried: the Mix check's band and its line in place of flames and note.
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text(.boothUntried)
                        .font(.booth(metrics.reason, weight: .medium))
                        .foregroundStyle(Color.boothInk2)
                    if let untried {
                        BoothBandCapsule(prediction: untried, metrics: metrics)
                    }
                }
                if let untried {
                    Text(verbatim: untried.reason)
                        .font(.booth(metrics.reason))
                        .foregroundStyle(Color.boothInk2)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .truncationMode(.tail)
                }
            }
        }
    }

    private func howText(_ words: [String]) -> some View {
        Text(verbatim: words.joined(separator: " · "))
            .font(.booth(metrics.reason, weight: .medium))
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

/// An option: In the Set, Proven or Could Work. A card at least 72pt tall with a 2pt rule down its left:
/// solid in the key colour for your own links, dashed in the band's colour for Mix check's guesses, which
/// are quieter (a smaller title at 85%, no flames, and a second line led by the band's word: "Needs a
/// trick: ride the pitch, 126 to 130 BPM…"). Tap and it's Up Next.
struct BoothOptionCard: View {
    let song: Song
    let link: BoothPlan.Link?
    let prediction: BoothPrediction?
    let metrics: BoothMetrics
    /// The Mac's arrow keys are on it.
    let isKeyed: Bool
    /// One line (the tabletop's flat half): title, key, BPM, and the flames or the band's word, 60pt tall.
    var oneLine = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.self) private var environment

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 16, style: .continuous) }

    private func reasonText(_ prediction: BoothPrediction, clauses: Int?) -> some View {
        Text(BoothBandLine.text(prediction, clauses: clauses, metrics: metrics, in: environment))
            .font(.booth(metrics.reason))
            .foregroundStyle(Color.boothInk2)
    }

    /// The key the song is played in for this link, else its own.
    private var key: MusicalKey? {
        link?.nextKey ?? song.effectiveKey
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                rule
                VStack(alignment: .leading, spacing: 4) {
                    // At accessibility sizes the facts go under the title, so the title has the row: "Saving Up"
                    // had cut to "S…" beside its key, BPM and flames (usability-2 gate, 2).
                    let titleRow = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                        : AnyLayout(HStackLayout(spacing: 10))
                    titleRow {
                        Text(verbatim: song.display.title)
                            .font(.booth(prediction == nil ? metrics.optionTitle : metrics.predictedTitle, weight: .semibold))
                            .foregroundStyle(Color.boothInk.opacity(prediction == nil ? 1 : 0.85))
                            // At accessibility sizes titles wrap to two lines rather than truncate.
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(
                                minWidth: oneLine && !dynamicTypeSize.isAccessibilitySize ? metrics.optionTitle * 3.5 : nil,
                                maxWidth: .infinity, alignment: .leading
                            )
                            // One line: the facts take their room first and the title what's left, which is
                            // never less than a few letters.
                            .layoutPriority(oneLine ? -1 : 0)
                        if oneLine {
                            // The flames or the band go before the BPM, and the BPM before the key, so a
                            // narrow card never runs off its column.
                            ViewThatFits(in: .horizontal) {
                                facts(bpm: true, extra: true)
                                facts(bpm: true, extra: false)
                                facts(bpm: false, extra: false)
                            }
                        } else {
                            facts(bpm: true, extra: true)
                        }
                    }
                    if !oneLine, let prediction {
                        // The band's word leads the line, so the title row is title, key and BPM and the
                        // title gets the room (usability-2, 8, addendum): "Saving Up" had cut to "Saving…".
                        // On one line it ends at a whole clause ("ride the pitch, 126 to 130 BPM (+3.2%)"),
                        // not mid-word ("…(+3.2%), 2…"); the first clause alone truncates if it must.
                        if dynamicTypeSize.isAccessibilitySize {
                            reasonText(prediction, clauses: nil)
                                .lineLimit(2)
                                .truncationMode(.tail)
                        } else {
                            let count = BoothBandLine.clauseCount(prediction)
                            ViewThatFits(in: .horizontal) {
                                ForEach((1...count).reversed(), id: \.self) { clauses in
                                    if clauses > 1 {
                                        reasonText(prediction, clauses: clauses)
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                    } else {
                                        reasonText(prediction, clauses: 1)
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, oneLine ? 6 : 10)
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, minHeight: metrics.optionMinHeight, alignment: .leading)
            .background(Color.surface1, in: shape)
            .overlay { shape.strokeBorder(isKeyed ? Color.boothInk2 : Color.surface3, lineWidth: isKeyed ? 2 : metrics.border) }
            .contentShape(shape)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityAddTraits(.isButton)
        // A combined element drops the button's own action: on the Mac, VoiceOver's press and the
        // accessibility API did nothing (2026-11-18). iOS fell back to a touch at the centre.
        .accessibilityAction { action() }
    }

    /// The key, the BPM, and the flames (or, on one line, the band's word).
    private func facts(bpm showsBPM: Bool, extra: Bool) -> some View {
        HStack(spacing: 10) {
            BoothKeyBadge(key: key, size: metrics.facts, played: link?.nextKey != nil, songID: song.id)
            if showsBPM, let bpm = song.effectiveBPM {
                Text(verbatim: BPMText.whole(bpm))
                    .font(.booth(metrics.facts, design: .monospaced))
                    .foregroundStyle(Color.boothInk2)
                    .fixedSize()
            }
            if extra, prediction == nil, let link {
                BoothFlames(rating: link.rating.value, size: metrics.facts * 0.85)
            }
            if extra, oneLine, let prediction {
                BoothBandCapsule(prediction: prediction, metrics: metrics)
            }
        }
    }

    /// Solid in the key colour for a proven link, dashed in the band's colour for a prediction.
    private var rule: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 1, y: 0))
            path.addLine(to: CGPoint(x: 1, y: size.height))
            if let prediction {
                context.stroke(path, with: .color(prediction.bandColor.color), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
            } else {
                context.stroke(path, with: .color(key.map { KeyPalette.color($0, scheme: .dark) } ?? .ink3), lineWidth: 2)
            }
        }
        .frame(width: 2)
        .padding(.vertical, 12)
        .padding(.leading, 12)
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
        return parts.joined(separator: ", ")
    }
}

/// A Could Work card's second line: the band's word in its colour, semibold, a colon, then the reason in
/// `boothInk2`.
enum BoothBandLine {
    /// The band's colour is resolved in the card's own environment (Booth is dark), so the text carries the
    /// colour drawn: an asset colour inside an attributed string read as its light variant to the
    /// accessibility audit, a false contrast failure (8.2:1 on screen).
    /// - Parameter clauses: how many of the reason's comma-separated clauses to keep; nil keeps them all.
    static func text(
        _ prediction: BoothPrediction, clauses: Int? = nil, metrics: BoothMetrics, in environment: EnvironmentValues
    ) -> AttributedString {
        var band = AttributedString(prediction.band)
        band.foregroundColor = Color(prediction.bandColor.color.resolve(in: environment))
        band.font = .booth(metrics.reason, weight: .semibold)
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

/// The Mix check's band word as a capsule: 15pt semibold in the band's colour on a 16% tint ("Should work",
/// "Needs a trick", "Hard").
struct BoothBandCapsule: View {
    let prediction: BoothPrediction
    let metrics: BoothMetrics

    var body: some View {
        Text(verbatim: prediction.band)
            .font(.booth((15 * metrics.scale).rounded(), weight: .semibold))
            .foregroundStyle(prediction.bandColor.color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(prediction.bandColor.color.opacity(0.16), in: Capsule())
            .fixedSize()
    }
}
