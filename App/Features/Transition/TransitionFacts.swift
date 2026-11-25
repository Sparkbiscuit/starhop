import StarhopCore
import SwiftUI

/// What the two songs have in common, in three columns (docs/design/m1-screens.md, Transition, 2): Key, Tempo
/// and Energy. Each shows the change as its value, in the band colour the relation chips use (or `.primary`
/// once the pair is proven, rated, tested or played), its name under it, and the two songs' values under
/// that ("10B → 2B"). Built like the Song stat strip: `surface1`, radius 16, hairline dividers, never glass.
/// With no value "Unknown" in `ink2`, never a "?" (docs/design/usability-1.md, 2). At accessibility sizes
/// the three stack.
struct TransitionFacts: View {
    let from: Song
    let to: Song
    /// Rated, tested or played: the values go neutral.
    let isProven: Bool
    /// The keys the songs are played in for this transition, when one is played in another key.
    var fromKey: MusicalKey?
    var toKey: MusicalKey?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let items = facts
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, fact in
                        if index > 0 {
                            Rectangle().fill(Color.hairline).frame(height: 1).padding(.vertical, 12)
                        }
                        FactColumn(fact: fact)
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, fact in
                        if index > 0 {
                            Rectangle()
                                .fill(Color.hairline)
                                .frame(width: 1)
                                .frame(maxHeight: .infinity)
                                .padding(.vertical, 2)
                        }
                        FactColumn(fact: fact)
                    }
                }
                // Ideal heights first, so the hairlines run the tile's full height and no further.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(Color.surface1, in: .rect(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.hairline, lineWidth: 1)
        }
    }

    // MARK: - The three facts

    struct Fact: Identifiable {
        enum Name: Sendable {
            case key
            case tempo
            case energy
        }

        let name: Name
        /// The change: "Clash", "+2.7%", "+2"; "Unknown" when there's nothing to compare.
        let value: String
        /// Nothing to compare: `value` is "Unknown", in `ink2` (art bar rule 15: text people read).
        var isUnknown = false
        let tone: Color?
        /// "10B → 2B", the songs' own values; nil when neither song has one.
        let change: String?
        let spoken: String

        var id: Name { name }

        var title: LocalizedStringResource {
            switch name {
            case .key: .statKey
            case .tempo: .transitionFactTempo
            case .energy: .statEnergy
            }
        }
    }

    private var facts: [Fact] {
        [keyFact, tempoFact, energyFact]
    }

    private var keyFact: Fact {
        let relation = Camelot.keyRelation((fromKey ?? from.effectiveKey), (toKey ?? to.effectiveKey))
        let known = relation.kind != .unknown
        return Fact(
            name: .key,
            value: known ? RelationChips.keyLabel(relation) : Self.unknown,
            isUnknown: !known,
            tone: known && !isProven ? RelationChips.band(relation.score) : nil,
            change: Self.change((fromKey ?? from.effectiveKey).map(KeyName.code), (toKey ?? to.effectiveKey).map(KeyName.code)),
            spoken: known
                // Keys in words ("8A, A minor"), not bare codes, for VoiceOver.
                ? Self.spoken(.key, RelationChips.accessibilityLabel(key: relation, tempo: nil), from: (fromKey ?? from.effectiveKey).map { KeyName.accessibilityLabel($0) }, to: (toKey ?? to.effectiveKey).map { KeyName.accessibilityLabel($0) })
                : String(localized: .keyUnknown)
        )
    }

    private var tempoFact: Fact {
        let relation = Camelot.tempoRelation(from.effectiveBPM, to.effectiveBPM)
        let fromBPM = from.effectiveBPM.map(BPMText.format)
        let toBPM = to.effectiveBPM.map(BPMText.format)
        let noKey = KeyRelation(kind: .unknown, score: 0.5, wheelSteps: nil, changesRing: false)
        return Fact(
            name: .tempo,
            value: relation.map(RelationChips.tempoLabel) ?? Self.unknown,
            isUnknown: relation == nil,
            tone: relation.flatMap { isProven ? nil : RelationChips.band($0.score) },
            change: Self.change(fromBPM, toBPM),
            spoken: relation.map {
                Self.spoken(.tempo, RelationChips.accessibilityLabel(key: noKey, tempo: $0), from: fromBPM, to: toBPM)
            } ?? String(localized: .bpmUnknown)
        )
    }

    private var energyFact: Fact {
        let fromEnergy = from.effectiveEnergy
        let toEnergy = to.effectiveEnergy
        let value: String?
        if let fromEnergy, let toEnergy {
            let delta = toEnergy - fromEnergy
            value = delta > 0 ? "+\(delta)" : delta < 0 ? RelationChips.minus + "\(-delta)" : "0"
        } else {
            value = nil
        }
        let fromText = fromEnergy.map(String.init)
        let toText = toEnergy.map(String.init)
        return Fact(
            name: .energy,
            value: value ?? Self.unknown,
            isUnknown: value == nil,
            tone: nil,
            change: Self.change(fromText, toText),
            spoken: value.map { Self.spoken(.energy, $0, from: fromText, to: toText) } ?? String(localized: .energyUnknown)
        )
    }

    /// "6 → 8", with "Unknown" for the end that has no value; nil when neither has one.
    private static func change(_ from: String?, _ to: String?) -> String? {
        guard from != nil || to != nil else { return nil }
        return String(localized: .transitionFactChange(from ?? unknown, to ?? unknown))
    }

    /// "Unknown": a relation with an end that has no value.
    private static var unknown: String { String(localized: .transitionFactUnknown) }

    /// "Tempo, up 2.7 percent. 112 to 115."
    private static func spoken(_ name: Fact.Name, _ value: String, from: String?, to: String?) -> String {
        let title = switch name {
        case .key: String(localized: .statKey)
        case .tempo: String(localized: .transitionFactTempo)
        case .energy: String(localized: .statEnergy)
        }
        var parts = [title, value]
        if let from, let to { parts.append(String(localized: .transitionFactSpoken(from, to))) }
        return parts.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }
}

/// One column of the tile: the change, what it is, and the two songs' values.
private struct FactColumn: View {
    let fact: TransitionFacts.Fact

    @ScaledMetric(relativeTo: .title3) private var valueHeight: CGFloat = 26

    var body: some View {
        VStack(spacing: 3) {
            Text(verbatim: fact.value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(valueStyle)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(minHeight: valueHeight)
            Text(fact.title)
                .font(.caption)
                .foregroundStyle(Color.ink2)
                .lineLimit(1)
            // A line's height is kept when there's nothing to say, so the three columns match.
            Text(verbatim: fact.change ?? "\u{00A0}")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Color.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: fact.spoken))
    }

    private var valueStyle: AnyShapeStyle {
        if fact.isUnknown { return AnyShapeStyle(Color.ink2) }
        return fact.tone.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary)
    }
}
