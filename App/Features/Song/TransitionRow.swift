import StarhopCore
import SwiftUI

/// A saved transition on the Song screen (docs/design/m0-screens.md, Components, TransitionRow): the other
/// song's art (it previews), title and artists, its key badge and BPM, how the two relate (RelationChips),
/// and the flames at the trailing edge. An idea shows a bulb and "Idea", one heard out shows an ear, a
/// mashup the merge arrows. Tapping it opens the other song: pushed on iPhone, in the inspector elsewhere.
struct TransitionRow: View {
    enum Direction: Sendable {
        /// "Mixes into": this song, then the other.
        case into
        /// "Comes from": the other, then this song.
        case from
    }

    let transition: StarhopCore.Transition
    let other: Song
    let direction: Direction

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var bpmColumn: CGFloat = 40

    /// The song whose page this is: the transition's other end.
    private var this: Song? {
        library.song(transition.from == other.id ? transition.to : transition.from)
    }

    /// Rated, tested or played: the chips go neutral.
    private var isProven: Bool {
        transition.rating.value > 0 || transition.status >= .tested
    }

    var body: some View {
        // The whole row is the button, so it highlights end to end; the art is its own button on top, where
        // the row leaves it room.
        Button {
            app.showSong(other.id)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Color.clear
                    .frame(width: 44, height: 44)
                    .padding(.top, 2)
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        stacked
                    } else {
                        regular
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            // The row keeps its own colours rather than the button's tint.
            .foregroundStyle(Color.primary)
        }
        // Read as the map reads a card: who first, then the key, tempo and the line's facts.
        .accessibilityLabel(Text(verbatim: spokenLabel))
        .overlay(alignment: .topLeading) {
            PreviewButton(song: other, style: .artwork, artSize: 44)
                .padding(.top, 6)
        }
    }

    private var regular: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: 8) {
                Text(verbatim: other.display.title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                KeyBadge(other.effectiveKey, size: .small)
                BPMText(other.effectiveBPM)
                    .font(.subheadline)
                    .frame(minWidth: bpmColumn, alignment: .trailing)
            }
            Text(verbatim: other.display.artists)
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(1)
            HStack(spacing: 8) {
                chips
                marks
                Spacer(minLength: 4)
                Flames(transition.rating.value)
            }
            .padding(.top, 3)
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: other.display.title)
                .font(.body)
                .foregroundStyle(.primary)
            Text(verbatim: other.display.artists)
                .font(.subheadline)
                .foregroundStyle(.ink2)
            HStack(spacing: 12) {
                KeyBadge(other.effectiveKey, size: .small)
                BPMText(other.effectiveBPM)
                    .font(.subheadline)
            }
            // The chips, marks and flames don't shrink, so where a row is too narrow for them side by side
            // (the 360pt inspector at AX5) they go one under the other rather than pushing the whole
            // inspector past its edges.
            chips(wrapping: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    marks
                    Flames(transition.rating.value)
                }
                VStack(alignment: .leading, spacing: 6) {
                    marks
                    Flames(transition.rating.value)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var chips: some View {
        chips(wrapping: false)
    }

    @ViewBuilder
    private func chips(wrapping: Bool) -> some View {
        if let this {
            switch direction {
            case .into: RelationChips(from: this, to: other, proven: isProven, wraps: wrapping)
            case .from: RelationChips(from: other, to: this, proven: isProven, wraps: wrapping)
            }
        }
    }

    /// "Ritual, Tiësto, Jonas Blue & Rita Ora. 2B, F sharp major. 115 BPM. Idea. Clash, up 2.7 percent."
    private var spokenLabel: String {
        var parts = [
            other.display.title + ", " + other.display.artists,
            KeyName.accessibilityLabel(other.effectiveKey),
            BPMText.accessibilityLabel(other.effectiveBPM),
        ]
        if transition.kind == .mashup { parts.append(String(localized: .transitionKindMashup)) }
        parts.append(MapText.status(transition))
        if transition.rating.value > 0 { parts.append(String(localized: .ratingSpoken(transition.rating.value))) }
        if let this {
            let (from, to) = direction == .into ? (this, other) : (other, this)
            let relation = RelationChips.accessibilityLabel(
                key: Camelot.keyRelation(from.effectiveKey, to.effectiveKey),
                tempo: Camelot.tempoRelation(from.effectiveBPM, to.effectiveBPM)
            )
            if !relation.isEmpty { parts.append(relation.prefix(1).uppercased() + relation.dropFirst()) }
        }
        return parts.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }

    /// Idea, heard and mashup, as shapes with words for VoiceOver (colour never works alone).
    @ViewBuilder
    private var marks: some View {
        let isIdea = transition.status == .idea
        let isHeard = transition.status == .heard
        let isMashup = transition.kind == .mashup
        if isIdea || isHeard || isMashup {
            HStack(spacing: 6) {
                if isMashup {
                    Image(systemName: "arrow.triangle.merge")
                        .accessibilityLabel(Text(.transitionKindMashup))
                }
                if isHeard {
                    Image(systemName: "ear")
                        .accessibilityLabel(Text(.transitionStatusHeard))
                }
                if isIdea {
                    HStack(spacing: 2) {
                        Image(systemName: "lightbulb")
                        Text(.transitionStatusIdea)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(.transitionStatusIdea))
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.ink2)
            .lineLimit(1)
            .fixedSize()
        }
    }
}
