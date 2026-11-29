import StarhopCore
import SwiftUI

/// What the two songs have in common, as the Song page's stat strip is built (docs/design/rows.md, 4;
/// desk/2026-11-28-app-audit.md, G): three columns on the night, Key, Tempo and Energy, with no tile and no
/// dividers. Each is the change at 22pt, semibold with aligned digits, in the band colour the relation words
/// use (or `ink1` once the pair is proven, rated, tested or played; energy always `ink1`): "Clash", "+2.7%",
/// "+2". Under it in 13pt `ink2`, the two songs' own values: "10B → 2B", "112 → 115", and "Energy 6 → 8"
/// (energy shows nowhere else on the screen, so its column says what it is). A change with nothing to compare
/// is the strip's en dash (`StatUnknown`), never a "?" (docs/design/usability-1.md, 2), over the values it has
/// ("10B → Unknown"), or the fact's name when neither song has one. VoiceOver reads each column whole with its
/// name ("Tempo, up 2.7 percent. 112 to 115."). At accessibility sizes the three stack, centred, grouped by
/// space. Never glass: it's content, not a control.
struct TransitionFacts: View {
    let from: Song
    let to: Song
    /// Rated, tested or played: the values go neutral.
    let isProven: Bool
    /// The keys the songs are played in for this transition, when one is played in another key.
    var fromKey: MusicalKey?
    var toKey: MusicalKey?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var valueSize: CGFloat = 22
    @ScaledMetric(relativeTo: .title2) private var valueHeight: CGFloat = 28

    var body: some View {
        let items = facts
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 20) {
                    ForEach(items) { column($0) }
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(items) { column($0) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("transition.facts")
    }

    private func column(_ fact: Fact) -> some View {
        StatColumn(
            caption: Text(verbatim: fact.change ?? String(localized: fact.title)).monospacedDigit(),
            source: nil,
            spoken: fact.spoken,
            valueHeight: valueHeight
        ) {
            if fact.isUnknown {
                StatUnknown(size: valueSize)
            } else {
                Text(verbatim: fact.value)
                    .font(.system(size: valueSize, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(fact.tone.map { AnyShapeStyle($0) } ?? AnyShapeStyle(Color.ink1))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .accessibilityIdentifier("transition.fact.\(fact.name)")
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
        /// Nothing to compare: the column shows the strip's en dash, not `value`.
        var isUnknown = false
        /// The band colour; nil is `ink1`.
        let tone: Color?
        /// "10B → 2B", the songs' own values; nil when neither song has one (the column names the fact instead).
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
            value: known ? RelationWords.keyLabel(relation) : Self.unknown,
            isUnknown: !known,
            tone: known && !isProven ? RelationWords.band(relation.score) : nil,
            change: Self.change((fromKey ?? from.effectiveKey).map(KeyName.code), (toKey ?? to.effectiveKey).map(KeyName.code)),
            spoken: known
                // Keys in words ("8A, A minor"), not bare codes, for VoiceOver.
                ? Self.spoken(.key, RelationWords.accessibilityLabel(key: relation, tempo: nil), from: (fromKey ?? from.effectiveKey).map { KeyName.accessibilityLabel($0) }, to: (toKey ?? to.effectiveKey).map { KeyName.accessibilityLabel($0) })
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
            value: relation.map(RelationWords.tempoLabel) ?? Self.unknown,
            isUnknown: relation == nil,
            tone: relation.flatMap { isProven ? nil : RelationWords.band($0.score) },
            change: Self.change(fromBPM, toBPM),
            spoken: relation.map {
                Self.spoken(.tempo, RelationWords.accessibilityLabel(key: noKey, tempo: $0), from: fromBPM, to: toBPM)
            } ?? String(localized: .bpmUnknown)
        )
    }

    private var energyFact: Fact {
        let fromEnergy = from.effectiveEnergy
        let toEnergy = to.effectiveEnergy
        let value: String?
        if let fromEnergy, let toEnergy {
            let delta = toEnergy - fromEnergy
            value = delta > 0 ? "+\(delta)" : delta < 0 ? RelationWords.minus + "\(-delta)" : "0"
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
            // "Energy 6 → 8": the header shows each song's key and BPM, so those columns are anchored, but
            // energy shows nowhere else here (desk/2026-11-28-app-audit.md, the gate on G).
            change: Self.change(fromText, toText).map { String(localized: .transitionFactEnergyChange($0)) },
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
