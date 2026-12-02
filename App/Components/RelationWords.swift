import StarhopCore
import SwiftUI

/// How two songs relate, in words (docs/design/rows.md, 3): the key move and the tempo change joined by
/// ", " in `ink2`, "Same key, +5.2%", "Key +1, +0.9%", "Relative, 0.0%", with U+2212 for minus and "≈"
/// before a tempo from the 30-second preview, which can be off by half or double. No capsule and no tint at
/// any size: the band, where a screen says it, is its own word (`MixCheckSummary`). When a transition plays
/// Into in another key, "⑂ 2B" leads, in that key's colour.
///
/// 13pt (`.footnote`) by default, one line ending in an ellipsis; `wraps` lets it take more lines (a
/// narrow inspector at accessibility sizes), and `wholeClauses` keeps one line of whole clauses instead
/// ("Key +1", then nothing: docs/design/whole-names.md, rule 3). VoiceOver reads one element, "Clash, up 2.7
/// percent".
struct RelationWords: View {
    let from: Song
    let to: Song
    /// Where one line would cut the words short (accessibility sizes), they wrap.
    var wraps: Bool
    /// One line of whole clauses, never "…": the key move and the tempo, then the key move alone, then nothing.
    var wholeClauses = false
    /// The keys the songs are played in for this hop, when a transition plays one in another key
    /// (`Transition.fromKey`, `toKey`): the words compare those, and say the key Into is played in.
    var fromKey: MusicalKey?
    var toKey: MusicalKey?
    var font: Font
    /// Which of the words to draw (`Part`).
    var part: Part = .all

    /// All the words; or, for a line that keeps a mark after the relation's last clause (a set's saved line at
    /// accessibility sizes, where the rating star stays with it as Booth's stays with its last word), the played key
    /// and the clauses before the last ("Key +1,"), or the last clause alone ("≈+0.9%").
    enum Part {
        case all
        case leading
        case last
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        from: Song, to: Song, wraps: Bool = false, wholeClauses: Bool = false, fromKey: MusicalKey? = nil,
        toKey: MusicalKey? = nil, font: Font = .footnote
    ) {
        self.from = from
        self.to = to
        self.wraps = wraps
        self.wholeClauses = wholeClauses
        self.fromKey = fromKey
        self.toKey = toKey
        self.font = font
    }

    /// The pair as a saved transition plays it.
    init(
        from: Song, to: Song, transition: StarhopCore.Transition?, wraps: Bool = false, wholeClauses: Bool = false,
        font: Font = .footnote, part: Part = .all
    ) {
        self.init(
            from: from, to: to, wraps: wraps, wholeClauses: wholeClauses, fromKey: transition?.fromKey,
            toKey: transition?.toKey, font: font
        )
        self.part = part
    }

    var body: some View {
        let key = Camelot.keyRelation(fromKey ?? from.effectiveKey, toKey ?? to.effectiveKey)
        let tempo = Camelot.tempoRelation(from.effectiveBPM, to.effectiveBPM)
        let all = Self.clauses(key: key, tempo: tempo, estimate: tempoIsEstimate)
        let clauses = switch part {
        case .all: all
        case .leading: Array(all.dropLast())
        case .last: Array(all.suffix(1))
        }
        // The clauses before the last end in the comma that joined them to it.
        let words = clauses.joined(separator: ", ") + (part == .leading && !clauses.isEmpty ? "," : "")
        // At accessibility sizes "⑂ 2B" takes its own line above the words, which would otherwise wrap a
        // word to a line beside it (the set page at AX5).
        let layout = dynamicTypeSize.isAccessibilitySize && wraps
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        layout {
            if let played = playedKey, part != .last {
                // "⑂ 2B": Into is played in another key for this hop, in that key's colour; the tuning fork
                // means "played in" everywhere (desk 2026-11-17-keys).
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Image(systemName: "tuningfork")
                        .imageScale(.small)
                    // SF Pro with the line's monospaced digits, as KeyBadge: not SF Mono (rows.md, 1).
                    Text(verbatim: KeyName.code(played))
                }
                .fontWeight(.semibold)
                .foregroundStyle(KeyPalette.color(played, scheme: colorScheme))
                .fixedSize()
            }
            if !words.isEmpty {
                if wholeClauses && !wraps {
                    // Every clause, then the first alone, then nothing. No `ForEach`: the async renderer counts
                    // one inside `ViewThatFits` off the main thread (WholeCredit has the story).
                    let fits = Self.wholeCandidates(clauses)
                    ViewThatFits(in: .horizontal) {
                        if let longest = fits.first {
                            oneLine(longest)
                        }
                        if fits.count > 1 {
                            oneLine(fits[1])
                        }
                        Color.clear
                            .frame(width: 0, height: 0)
                    }
                    .foregroundStyle(Color.ink2)
                } else {
                    Text(verbatim: words)
                        .foregroundStyle(Color.ink2)
                        .lineLimit(wraps ? nil : 1)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: wraps)
                }
            }
        }
        .font(font.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenLabel(key: key, tempo: tempo)))
        // Words to read, not a control.
        .accessibilityAddTraits(.isStaticText)
    }

    private func oneLine(_ words: String) -> some View {
        Text(verbatim: words)
            .lineLimit(1)
            .fixedSize()
    }

    /// The key Into is played in for this hop, when it isn't its own.
    private var playedKey: MusicalKey? {
        guard let toKey, toKey != to.effectiveKey else { return nil }
        return toKey
    }

    /// Whether either song's tempo is only the preview's estimate (no override, no better source).
    private var tempoIsEstimate: Bool {
        [from, to].contains { $0.bpmOverride == nil && $0.bpm?.source == .previewEstimate }
    }

    /// The words, with the played key first when there is one ("Wasted played in 2B").
    private func spokenLabel(key: KeyRelation, tempo: TempoRelation?) -> String {
        var relation = Self.accessibilityLabel(key: key, tempo: tempo)
        if tempo != nil, tempoIsEstimate { relation += ", " + String(localized: .statSourceEstimate) }
        guard let played = playedKey else { return relation }
        let words = String(localized: .relationSpokenPlayedIn(to.display.title, KeyName.code(played)))
        return relation.isEmpty ? words : words + ", " + relation
    }

    // MARK: - Words and numbers

    static let minus = "\u{2212}"

    /// "Key +1, ≈+0.9%": the key move, then the tempo, each left out when it isn't known.
    static func words(key: KeyRelation, tempo: TempoRelation?, estimate: Bool) -> String {
        clauses(key: key, tempo: tempo, estimate: estimate).joined(separator: ", ")
    }

    /// The words' clauses, "Key +1" and "≈+0.9%".
    static func clauses(key: KeyRelation, tempo: TempoRelation?, estimate: Bool) -> [String] {
        var parts: [String] = []
        if key.kind != .unknown { parts.append(chipKeyLabel(key)) }
        if let tempo { parts.append((estimate ? "≈" : "") + tempoWords(tempo)) }
        return parts
    }

    /// What one line may keep, longest first, as Try Next's reasons keep theirs (ReasonClauseSelection): every
    /// clause, then the first alone (two at most, as there are two clauses). Nothing is the caller's last resort.
    static func wholeCandidates(_ clauses: [String]) -> [String] {
        ReasonClauseSelection.candidates(reasons: clauses, basis: [])
            .map { $0.joined(separator: ", ") }
            .filter { !$0.isEmpty }
    }

    /// The words for a pair as the songs are, for measuring (the map's line labels).
    static func words(from: Song, to: Song, transition: StarhopCore.Transition?) -> String {
        clauses(from: from, to: to, transition: transition).joined(separator: ", ")
    }

    /// The words' clauses for a pair as the songs are: "Key +1" and "≈+0.9%".
    static func clauses(from: Song, to: Song, transition: StarhopCore.Transition?) -> [String] {
        let key = Camelot.keyRelation(transition?.fromKey ?? from.effectiveKey, transition?.toKey ?? to.effectiveKey)
        let tempo = Camelot.tempoRelation(from.effectiveBPM, to.effectiveBPM)
        let estimate = [from, to].contains { $0.bpmOverride == nil && $0.bpm?.source == .previewEstimate }
        return clauses(key: key, tempo: tempo, estimate: estimate)
    }

    static func band(_ score: Double) -> Color {
        score >= 0.85 ? .bandGood : score >= 0.55 ? .bandTrick : .bandHard
    }

    /// The key move in words: a step says it's the key's, "Key +1", as the energy says "Energy +1"
    /// (usability-2, 7); two bare "+1"s had meant different things. The named relations stay words. The
    /// transition's facts keep `keyLabel`, since their row is already called Key.
    static func chipKeyLabel(_ relation: KeyRelation) -> String {
        switch relation.kind {
        case .up1, .down1, .boost2, .drop2, .lift7, .drop7:
            String(localized: .relationKeyStep(keyLabel(relation)))
        case .same, .relative, .diagonal, .clash, .unknown:
            keyLabel(relation)
        }
    }

    static func keyLabel(_ relation: KeyRelation) -> String {
        switch relation.kind {
        case .same: String(localized: .relationSameKey)
        case .relative: String(localized: .relationRelative)
        case .diagonal: String(localized: .relationDiagonal)
        case .clash: String(localized: .relationClash)
        case .up1: "+1"
        case .down1: minus + "1"
        case .boost2: "+2"
        case .drop2: minus + "2"
        case .lift7: "+7"
        case .drop7: minus + "7"
        case .unknown: String(localized: .transitionFactUnknown)
        }
    }

    /// "+2.7%", "−12%", "±0.0%", with " ×2" or " ½" for double or half time.
    static func tempoLabel(_ relation: TempoRelation) -> String {
        let sign = switch relation.direction {
        case .up: "+"
        case .down: minus
        case .level: "±"
        }
        return sign + percent(relation) + "%" + multiple(relation)
    }

    /// In a sentence a level tempo needs no sign: "Relative, 0.0%".
    static func tempoWords(_ relation: TempoRelation) -> String {
        let sign = switch relation.direction {
        case .up: "+"
        case .down: minus
        case .level: ""
        }
        return sign + percent(relation) + "%" + multiple(relation)
    }

    private static func multiple(_ relation: TempoRelation) -> String {
        switch relation.multiplier {
        case .single: ""
        case .double: " ×2"
        case .half: " ½"
        }
    }

    private static func percent(_ relation: TempoRelation) -> String {
        relation.pct.magnitude.formatted(.number.precision(.fractionLength(relation.labelFractionDigits)).grouping(.never))
    }

    /// "Clash, up 2.7 percent".
    static func accessibilityLabel(key: KeyRelation, tempo: TempoRelation?) -> String {
        var parts: [String] = []
        switch key.kind {
        case .unknown:
            break
        case .up1: parts.append(String(localized: .relationSpokenUp(1)))
        case .boost2: parts.append(String(localized: .relationSpokenUp(2)))
        case .lift7: parts.append(String(localized: .relationSpokenUp(7)))
        case .down1: parts.append(String(localized: .relationSpokenDown(1)))
        case .drop2: parts.append(String(localized: .relationSpokenDown(2)))
        case .drop7: parts.append(String(localized: .relationSpokenDown(7)))
        case .same, .relative, .diagonal, .clash: parts.append(keyLabel(key))
        }
        if let tempo {
            let amount = percent(tempo)
            var spoken = switch tempo.direction {
            case .up: String(localized: .tempoSpokenUp(amount))
            case .down: String(localized: .tempoSpokenDown(amount))
            case .level: String(localized: .tempoSpokenLevel)
            }
            switch tempo.multiplier {
            case .single: break
            case .double: spoken += ", " + String(localized: .tempoSpokenDouble)
            case .half: spoken += ", " + String(localized: .tempoSpokenHalf)
            }
            parts.append(spoken)
        }
        return parts.joined(separator: ", ")
    }
}

#if DEBUG
private struct RelationWordsGallery: View {
    var body: some View {
        let songs = PreviewSamples.songs
        VStack(alignment: .leading, spacing: 10) {
            RelationWords(from: songs[0], to: songs[1])
            RelationWords(from: songs[1], to: songs[2])
            RelationWords(from: songs[0], to: songs[3])
            RelationWords(from: songs[0], to: songs[1], toKey: songs[2].effectiveKey)
        }
        .padding(20)
        .background(Color.nightNavy)
    }
}

#Preview("Dark") {
    RelationWordsGallery().preferredColorScheme(.dark)
}

#Preview("Light") {
    RelationWordsGallery().preferredColorScheme(.light)
}
#endif
