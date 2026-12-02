import StarhopCore
import SwiftUI

/// A saved transition on the Song screen (docs/design/rows.md, 4), on the night with no card, border or
/// divider: the other song's art (44pt; it previews), its title (17 semibold) over its artists (14, `ink2`),
/// then how the two relate in words (13, `ink2`); trailing, its key's code and BPM on one line and the
/// the rating under them, a gold star before it when it's starred. An idea keeps its bulb and "Idea", one
/// heard out its ear, a mashup the merge arrows and "Mashup", before the words. 9pt above and below.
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
    @Environment(\.isSampleSky) private var isSampleSky
    @ScaledMetric(relativeTo: .subheadline) private var artistSize: CGFloat = 14

    /// The song whose page this is: the transition's other end.
    private var this: Song? {
        library.song(transition.from == other.id ? transition.to : transition.from)
    }

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        // The whole row is the button, so it highlights end to end; the art is its own button on top, where
        // the row leaves it room.
        Button {
            app.editTransition(transition.id)
        } label: {
            HStack(alignment: stacked ? .top : .center, spacing: 12) {
                Color.clear
                    .frame(width: 44, height: 44)
                Group {
                    if stacked {
                        column(accessibilitySize: true)
                    } else {
                        // As it's always been while the names fit beside the key, BPM and rating; else the
                        // facts go under names that wrap (docs/design/whole-names.md). A credit left out under
                        // the names is left out beside them too, and doesn't count against them.
                        WholeNamesFit(credits: [WholeCreditCheck(text: other.display.artists, font: .system(size: artistSize))]) { leftOut in
                            regular(leavingOutArtists: leftOut.contains(0))
                        } stacked: {
                            column(accessibilitySize: false)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
            // The row keeps its own colours rather than the button's tint.
            .foregroundStyle(Color.primary)
        }
        // Read as the map reads a card: who first, then the key, tempo and the line's facts.
        .accessibilityLabel(Text(verbatim: spokenLabel))
        // Voice Control answers to the title the row shows.
        .accessibilityInputLabels([Text(verbatim: other.display.title)])
        // The row's own action is Edit Transition; the other song is a named action away.
        .accessibilityAction(named: Text(.mapShowSong)) { app.showSong(other.id) }
        .accessibilityAction(named: Text(.commandShowOnMap)) { app.showOnMap(other.id) }
        .contextMenu { menu }
        .overlay(alignment: stacked ? .topLeading : .leading) {
            PreviewButton(song: other, style: .artwork, artSize: 44, isListRow: true)
                .padding(.top, stacked ? 9 : 0)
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
        // Not drawn for a song that can't play in the sample sky (its songs have no previews).
        if !isSampleSky || player.canPlay(other) {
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
    }

    /// The names and the words, then the key, BPM and rating trailing.
    private func regular(leavingOutArtists: Bool) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: other.display.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                WholeCredit(other.display.artists, font: .system(size: artistSize))
                    .foregroundStyle(.ink2)
                    .wholeIdealWidth(ignored: leavingOutArtists)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    marks
                    words(wrapping: false)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 6) {
                SongRowFacts(song: other)
                starAndRating
            }
            .fixedSize()
        }
    }

    /// One column, in the order every row reads (the gate, 2026-12-02): the title whole, the artists in two lines
    /// or none, the key, BPM and rating as a line of words, then the marks and the words in whole clauses. At
    /// accessibility sizes the words wrap rather than cut, so nothing pushes the inspector past its edges (the
    /// 360pt inspector at AX5).
    private func column(accessibilitySize: Bool) -> some View {
        VStack(alignment: .leading, spacing: accessibilitySize ? 6 : 2) {
            WholeTitle(other.display.title, weight: .semibold)
                .foregroundStyle(.primary)
            WholeCredit(other.display.artists, font: .system(size: artistSize))
                .foregroundStyle(.ink2)
            // The rating beside the key and BPM while the line holds all three, else on its own line under them: the
            // BPM is never cut ("1…"). At AX5 in the iPad's 360 pt inspector a favourite's line has about 14 pt to
            // spare, less with Bold Text (the 1.1 code review). Two fixed children, no ForEach (docs/lessons.md).
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    SongFactsLine(song: other)
                        .fixedSize()
                    starAndRating
                }
                VStack(alignment: .leading, spacing: accessibilitySize ? 6 : 2) {
                    SongFactsLine(song: other)
                        .fixedSize()
                    starAndRating
                }
            }
            .padding(.top, accessibilitySize ? 0 : 2)
            if accessibilitySize {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        marks
                        words(wrapping: true)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        marks
                        words(wrapping: true)
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    marks
                    words(wrapping: false, wholeClauses: true)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// A favourite's heart (10pt, ink2) before its rating. VoiceOver hears it in the row's label.
    private var starAndRating: some View {
        HStack(spacing: 4) {
            if transition.starred {
                Image(systemName: "heart.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.ink2)
                    .accessibilityHidden(true)
            }
            RatingStarMark(transition.rating.value)
        }
    }

    @ViewBuilder
    private func words(wrapping: Bool, wholeClauses: Bool = false) -> some View {
        if let this {
            switch direction {
            case .into:
                RelationWords(from: this, to: other, transition: transition, wraps: wrapping, wholeClauses: wholeClauses)
            case .from:
                RelationWords(from: other, to: this, transition: transition, wraps: wrapping, wholeClauses: wholeClauses)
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
            let relation = RelationWords.accessibilityLabel(
                key: Camelot.keyRelation(from.effectiveKey, to.effectiveKey),
                tempo: Camelot.tempoRelation(from.effectiveBPM, to.effectiveBPM)
            )
            if !relation.isEmpty { parts.append(relation.prefix(1).uppercased() + relation.dropFirst()) }
        }
        return parts.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }

    /// Idea, heard and mashup, as glyphs with words (colour never works alone), in `ink2`.
    @ViewBuilder
    private var marks: some View {
        let isIdea = transition.status == .idea
        let isHeard = transition.status == .heard
        let isMashup = transition.kind == .mashup
        if isIdea || isHeard || isMashup {
            HStack(spacing: 6) {
                if isMashup {
                    // With its word, as Jot has it: alone the merge mark read as a stray character (desk
                    // 2026-11-17-whole-app, Mac addendum).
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
            .font(.footnote)
            .foregroundStyle(.ink2)
            .lineLimit(1)
            .fixedSize()
        }
    }
}
