import StarhopCore
import SwiftUI

/// A song that could come next on a set page, and the transition it has from the set's last song, if any.
struct SetAfterCandidate: Identifiable {
    let song: Song
    /// The saved transition from the last song into this one; nil for a song the mix check suggests.
    let transition: StarhopCore.Transition?
    /// What the mix check says, for a suggested song.
    var mixCheck: MixCheckResult?

    var id: String { song.id }
}

/// What comes next after a set's last song (docs/design/m1-screens.md, "The set page", After): up to six
/// songs, best first. The songs the last song has saved transitions into that aren't in the set come first
/// (the graph's order: rating, then starred, then oldest), then the mix check's suggestions that fit
/// (Should work and Needs a trick, in `MixCheck.shippedRanking`'s order), against the energy the set means
/// to have next. When there are more than six the suggested ones go and the saved ones stay.
enum SetAfterSuggestions {
    static let limit = 6

    @MainActor
    static func candidates(after last: Song, inSet: Set<String>, slope: Double = 0, library: LibraryModel) -> [SetAfterCandidate] {
        var seen = inSet
        var saved: [SetAfterCandidate] = []
        // A mashup is an edge both ways, and a pair can have a mashup and a transition: the best edge wins.
        for edge in library.graph.outEdges(last.id) {
            guard let song = library.song(edge.to), seen.insert(song.id).inserted else { continue }
            saved.append(SetAfterCandidate(song: song, transition: edge.transition))
        }
        let room = max(0, limit - saved.count)
        guard room > 0 else { return Array(saved.prefix(limit)) }
        var context = library.mixContext
        context.energySlope = slope
        let fits = MixCheck.ranked(after: last, among: library.songs, excluding: seen, context: context)
            .lazy
            .filter { $0.result.band.isFit }
            .prefix(room)
            .map { SetAfterCandidate(song: $0.song, transition: nil, mixCheck: $0.result) }
        return saved + fits
    }
}

/// One row of the After list, on the night like the song lines above it, its art in their art column: the
/// art (one tap plays the preview), the title and artists, and either how the last song relates to it in
/// words with its rating (a saved transition) or the mix check's band line (a suggestion).
/// Trailing a 44pt gold plus that adds it to the end of the set, with a light impact.
struct SetAfterRow: View {
    let candidate: SetAfterCandidate
    /// The set's last song, which the words compare against.
    let last: Song
    let setlist: Setlist

    @Environment(LibraryActions.self) private var actions
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var artistSize: CGFloat = 14

    private var song: Song { candidate.song }

    @ViewBuilder
    private var relation: some View {
        if let result = candidate.mixCheck {
            MixCheckSummary(result: result, from: last, to: song)
        } else {
            saved
        }
    }

    @ViewBuilder
    private var saved: some View {
        RelationWords(from: last, to: song, transition: candidate.transition, wraps: dynamicTypeSize.isAccessibilitySize)
        if let transition = candidate.transition {
            RatingStarMark(transition.rating.value)
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            PreviewButton(song: song, style: .artwork, artSize: SetLayout.songArt, isListRow: true)
            VStack(alignment: .leading, spacing: 2) {
                // One line each; at accessibility sizes the names wrap and the row grows with them.
                Text(verbatim: song.display.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                Text(verbatim: song.display.artists)
                    .font(.system(size: artistSize))
                    .setSecondaryText()
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                Group {
                    if candidate.mixCheck != nil {
                        relation
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { relation }
                            VStack(alignment: .leading, spacing: 4) { relation }
                        }
                    }
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // One stop for the song and how it mixes, not one for each line and chip; Add stays its own.
            .accessibilityElement(children: .combine)
            Button {
                Haptics.lightImpact()
                actions.addSongs([song.id], toSet: setlist.id)
            } label: {
                Image(systemName: "plus.circle")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(Color.goldText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(.setAfterAdd(song.display.title)))
            .accessibilityIdentifier("set.after.add.\(song.id)")
        }
        .frame(minHeight: 64)
    }
}
