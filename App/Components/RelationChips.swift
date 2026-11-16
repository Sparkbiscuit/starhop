import StarhopCore
import SwiftUI

/// How two songs relate, as small capsules (docs/design/m0-screens.md, Components): the key move ("Same
/// key", "+1", "Relative", "Clash") and the tempo change ("+2.7%", "×2"), in `.caption2.monospaced()`, with
/// U+2212 for minus. Each is coloured by its score: 0.85 and up `bandGood`, 0.55 and up `bandTrick`, lower
/// `bandHard`. A proven pair (rated, tested or played) goes neutral, `ink2` on `surface2`.
struct RelationChips: View {
    let from: Song
    let to: Song
    var proven: Bool
    /// Where the two don't fit side by side (Song's transitions at accessibility sizes), the tempo goes
    /// under the key rather than past the row's edge.
    var wraps: Bool

    init(from: Song, to: Song, proven: Bool, wraps: Bool = false) {
        self.from = from
        self.to = to
        self.proven = proven
        self.wraps = wraps
    }

    var body: some View {
        let key = Camelot.keyRelation(from.effectiveKey, to.effectiveKey)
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
        .accessibilityLabel(Text(verbatim: Self.accessibilityLabel(key: key, tempo: tempo)))
    }

    @ViewBuilder
    private func chips(key: KeyRelation, tempo: TempoRelation?) -> some View {
        if key.kind != .unknown {
            chip(Self.keyLabel(key), score: key.score)
        }
        if let tempo {
            chip(Self.tempoLabel(tempo), score: tempo.score)
        }
    }

    private func chip(_ text: String, score: Double) -> some View {
        let band = Self.band(score)
        return Text(verbatim: text)
            .font(.caption2.monospaced().weight(.medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(proven ? Color.ink2 : band)
            .background(proven ? Color.surface2 : band.opacity(0.14), in: Capsule())
    }

    // MARK: - Words and numbers

    static let minus = "\u{2212}"

    static func band(_ score: Double) -> Color {
        score >= 0.85 ? .bandGood : score >= 0.55 ? .bandTrick : .bandHard
    }

    /// The web's key labels.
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
        case .unknown: "?"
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
