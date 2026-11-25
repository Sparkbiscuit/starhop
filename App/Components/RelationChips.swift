import StarhopCore
import SwiftUI

/// How two songs relate, as small capsules (docs/design/m0-screens.md, Components): the key move ("Same
/// key", "+1", "Relative", "Clash") and the tempo change ("+2.7%", "×2"), in `.caption2` semibold with aligned digits, with
/// U+2212 for minus. Each is coloured by its score: 0.85 and up `bandGood`, 0.55 and up `bandTrick`, lower
/// `bandHard`. A proven pair (rated, tested or played) goes neutral, `ink2` on `surface2`.
struct RelationChips: View {
    let from: Song
    let to: Song
    var proven: Bool
    /// Where the two don't fit side by side (Song's transitions at accessibility sizes), the tempo goes
    /// under the key rather than past the row's edge.
    var wraps: Bool
    /// The keys the songs are played in for this hop, when a transition plays one in another key
    /// (`Transition.fromKey`, `toKey`): the chips compare those, and a chip says the key Into is played in.
    var fromKey: MusicalKey?
    var toKey: MusicalKey?

    init(from: Song, to: Song, proven: Bool, wraps: Bool = false, fromKey: MusicalKey? = nil, toKey: MusicalKey? = nil) {
        self.from = from
        self.to = to
        self.proven = proven
        self.wraps = wraps
        self.fromKey = fromKey
        self.toKey = toKey
    }

    /// The pair as a saved transition plays it.
    init(from: Song, to: Song, transition: StarhopCore.Transition?, proven: Bool, wraps: Bool = false) {
        self.init(
            from: from, to: to, proven: proven, wraps: wraps, fromKey: transition?.fromKey, toKey: transition?.toKey
        )
    }

    var body: some View {
        let key = Camelot.keyRelation(fromKey ?? from.effectiveKey, toKey ?? to.effectiveKey)
        let tempo = Camelot.tempoRelation(from.effectiveBPM, to.effectiveBPM)
        Group {
            if wraps {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) { chips(key: key, tempo: tempo) }
                    VStack(alignment: .leading, spacing: 4) { chips(key: key, tempo: tempo) }
                }
            } else {
                HStack(spacing: 4) { chips(key: key, tempo: tempo) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenLabel(key: key, tempo: tempo)))
        // Words to read, not a control: without the trait the audit took the 17pt-high chips for something
        // to tap and found their hit area too small (Find a Path, the set page).
        .accessibilityAddTraits(.isStaticText)
    }

    @ViewBuilder
    private func chips(key: KeyRelation, tempo: TempoRelation?) -> some View {
        if let toKey, toKey != to.effectiveKey {
            // "⑂ 2B": Into is played in another key for this hop, in that key's colour; the tuning fork means
            // "played in" everywhere (desk 2026-11-17-keys).
            HStack(spacing: 2) {
                Image(systemName: "tuningfork")
                Text(verbatim: KeyName.code(toKey))
            }
                .font(.caption2.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .foregroundStyle(KeyPalette.color(toKey, scheme: .dark))
                .background(KeyPalette.color(toKey, scheme: .dark).opacity(0.16), in: Capsule())
        }
        if key.kind != .unknown {
            chip(Self.chipKeyLabel(key), score: key.score)
        }
        if let tempo {
            // A tempo from the 30-second preview can be off by half or double, so a guess says so ("≈") and a
            // hard verdict drawn from one stays quiet: a confident red "−30% ½" from a guess cost more than it
            // told (the 2026-11-24 walk). Good and trick keep their colour.
            if tempoIsEstimate {
                chip("≈" + Self.tempoLabel(tempo), score: tempo.score, quiet: tempo.score < 0.55)
            } else {
                chip(Self.tempoLabel(tempo), score: tempo.score)
            }
        }
    }

    /// Whether either song's tempo is only the preview's estimate (no override, no better source).
    private var tempoIsEstimate: Bool {
        [from, to].contains { $0.bpmOverride == nil && $0.bpm?.source == .previewEstimate }
    }

    private func chip(_ text: String, score: Double, quiet: Bool = false) -> some View {
        let band = Self.band(score)
        let isQuiet = proven || quiet
        return Text(verbatim: text)
            .font(.caption2.weight(.semibold).monospacedDigit())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(isQuiet ? Color.ink2 : band)
            .background(isQuiet ? Color.surface2 : band.opacity(0.14), in: Capsule())
    }

    /// The chips as words, with the played key first when there is one ("Wasted played in 2B").
    private func spokenLabel(key: KeyRelation, tempo: TempoRelation?) -> String {
        var relation = Self.accessibilityLabel(key: key, tempo: tempo)
        if tempo != nil, tempoIsEstimate { relation += ", " + String(localized: .statSourceEstimate) }
        guard let toKey, toKey != to.effectiveKey else { return relation }
        let played = String(localized: .relationSpokenPlayedIn(to.display.title, KeyName.code(toKey)))
        return relation.isEmpty ? played : played + ", " + relation
    }

    // MARK: - Words and numbers

    static let minus = "\u{2212}"

    static func band(_ score: Double) -> Color {
        score >= 0.85 ? .bandGood : score >= 0.55 ? .bandTrick : .bandHard
    }

    /// The web's key labels.
    /// A chip's key: a step says it's the key's, "Key +1", as the energy chip says "Energy +1"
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
        let multiple = switch relation.multiplier {
        case .single: ""
        case .double: " ×2"
        case .half: " ½"
        }
        return sign + percent(relation) + "%" + multiple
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
private struct RelationChipsGallery: View {
    var body: some View {
        let songs = PreviewSamples.songs
        VStack(alignment: .leading, spacing: 10) {
            RelationChips(from: songs[0], to: songs[1], proven: false)
            RelationChips(from: songs[1], to: songs[2], proven: false)
            RelationChips(from: songs[0], to: songs[3], proven: false)
            RelationChips(from: songs[0], to: songs[1], proven: true)
        }
        .padding(20)
        .background(Color.nightNavy)
    }
}

#Preview("Dark") {
    RelationChipsGallery().preferredColorScheme(.dark)
}

#Preview("Light") {
    RelationChipsGallery().preferredColorScheme(.light)
}
#endif
