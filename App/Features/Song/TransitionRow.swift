import StarhopCore
import SwiftUI

/// A saved transition on the Song screen (docs/design/m0-screens.md, Components, TransitionRow): the other
/// song's art (it previews), title and artists, its key badge and BPM, how the two relate (RelationChips),
/// and the flames at the trailing edge, a gold star before them when it's starred. An idea shows a bulb and
/// "Idea", one heard out shows an ear, a mashup the merge arrows.
///
/// Tapping it opens the transition, to rate and edit it (docs/design/m1-screens.md, call 1): the sheet on
/// iPhone, the inspector elsewhere. The art still previews, and the other song is one step away in the
/// context menu (Edit Transition, Show Song, Show on Map, Play Preview), which VoiceOver gets as actions.
struct TransitionRow: View {
    enum Direction: Sendable {
        /// "Mixes Into": this song, then the other.
        case into
        /// "Comes From": the other, then this song.
        case from
    }

    let transition: StarhopCore.Transition
    let other: Song
    let direction: Direction

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewPlayer.self) private var player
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
            app.editTransition(transition.id)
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
        // The row's own action is Edit Transition; the other song is a named action away.
        .accessibilityAction(named: Text(.mapShowSong)) { app.showSong(other.id) }
        .accessibilityAction(named: Text(.commandShowOnMap)) { app.showOnMap(other.id) }
        .contextMenu { menu }
        .overlay(alignment: .topLeading) {
            PreviewButton(song: other, style: .artwork, artSize: 44)
                .padding(.top, 6)
        }
    }

    /// Edit Transition, then the other song: Show Song, Show on Map, Play Preview.
    @ViewBuilder
    private var menu: some View {
        Button {
            app.editTransition(transition.id)
        } label: {
            Label { Text(.commandEditTransition) } icon: { Image(systemName: "pencil") }
        }
        Button {
            app.showSong(other.id)
        } label: {
            Label { Text(.mapShowSong) } icon: { Image(systemName: "music.note") }
        }
        Button {
            app.showOnMap(other.id)
        } label: {
            Label { Text(.commandShowOnMap) } icon: { Image.symbol(AppSection.map.systemImage) }
        }
        Button {
            player.toggle(other)
        } label: {
            let playing = player.isPlaying(other.id)
            Label {
                Text(player.toggleLabel(for: other, playing: playing))
            } icon: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
            }
        }
        .disabled(!player.canPlay(other))
    }

    private var regular: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: 8) {
                Text(verbatim: other.display.title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SongRowFacts(song: other)
            }
            Text(verbatim: other.display.artists)
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(1)
            HStack(spacing: 8) {
                chips
                marks
                Spacer(minLength: 4)
                starAndFlames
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
            SongRowFacts(song: other)
            // The chips, marks and flames don't shrink, so where a row is too narrow for them side by side
            // (the 360pt inspector at AX5) they go one under the other rather than pushing the whole
            // inspector past its edges.
            chips(wrapping: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    marks
                    starAndFlames
                }
                VStack(alignment: .leading, spacing: 6) {
                    marks
                    starAndFlames
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var chips: some View {
        chips(wrapping: false)
    }

    /// A starred transition's gold star (10pt) before its flames. VoiceOver hears it in the row's label.
    private var starAndFlames: some View {
        HStack(spacing: 4) {
            if transition.starred {
                Image(systemName: "star.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.starGold)
                    .accessibilityHidden(true)
            }
            Flames(transition.rating.value)
        }
    }

    @ViewBuilder
    private func chips(wrapping: Bool) -> some View {
        if let this {
            switch direction {
            case .into: RelationChips(from: this, to: other, transition: transition, proven: isProven, wraps: wrapping)
            case .from: RelationChips(from: other, to: this, transition: transition, proven: isProven, wraps: wrapping)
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
        if transition.starred { parts.append(String(localized: .transitionStarred)) }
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
                    // With its word, as Jot has it: alone at caption size the merge mark read as a stray
                    // character (desk 2026-11-17-whole-app, Mac addendum).
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.triangle.merge")
                        Text(.transitionKindMashup)
                    }
                    .accessibilityElement(children: .ignore)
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
