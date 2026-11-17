import StarhopCore
import SwiftUI

/// A song that could come next on a set page, and the transition it has from the set's last song, if any.
struct SetAfterCandidate: Identifiable {
    let song: Song
    /// The saved transition from the last song into this one; nil for a song that only fits by key and tempo.
    let transition: StarhopCore.Transition?

    var id: String { song.id }
}

/// What comes next after a set's last song (docs/design/m1-screens.md, "The set page", After): up to six
/// songs, best first. The songs the last song has saved transitions into that aren't in the set come first
/// (the graph's order: rating, then starred, then oldest), then songs that fit it (`compatScore` 0.7 and up,
/// the best fit first). When there are more than six the fit ones go and the saved ones stay.
enum SetAfterSuggestions {
    static let limit = 6
    static let fitThreshold = 0.7

    @MainActor
    static func candidates(after last: Song, inSet: Set<String>, library: LibraryModel) -> [SetAfterCandidate] {
        var seen = inSet
        var saved: [SetAfterCandidate] = []
        // A mashup is an edge both ways, and a pair can have a mashup and a transition: the best edge wins.
        for edge in library.graph.outEdges(last.id) {
            guard let song = library.song(edge.to), seen.insert(song.id).inserted else { continue }
            saved.append(SetAfterCandidate(song: song, transition: edge.transition))
        }
        let room = max(0, limit - saved.count)
        guard room > 0 else { return Array(saved.prefix(limit)) }
        let fits = library.songs
            .filter { !seen.contains($0.id) && ($0.effectiveKey != nil || $0.effectiveBPM != nil) }
            .map { (song: $0, score: NextSongRanking.score($0, relativeTo: last, direction: .next)) }
            .filter { $0.score >= fitThreshold }
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                if lhs.song.title != rhs.song.title { return lhs.song.title < rhs.song.title }
                return lhs.song.id < rhs.song.id
            }
            .prefix(room)
            .map { SetAfterCandidate(song: $0.song, transition: nil) }
        return saved + fits
    }
}

/// One row of the After list: the art (one tap plays the preview), the title and artists, how the last
/// song relates to it (RelationChips, neutral once the transition is proven) and its flames if it's saved.
/// Trailing a 44pt gold plus that adds it to the end of the set, with a light impact.
struct SetAfterRow: View {
    let candidate: SetAfterCandidate
    /// The set's last song, which the chips compare against.
    let last: Song
    let setlist: Setlist

    @Environment(LibraryActions.self) private var actions
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var addedTick = 0

    private var song: Song { candidate.song }

    @ViewBuilder
    private var relation: some View {
        RelationChips(from: last, to: song, proven: candidate.transition.map(MapText.isProven) ?? false)
        if let transition = candidate.transition {
            Flames(transition.rating.value)
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            PreviewButton(song: song, style: .artwork, artSize: 40)
            VStack(alignment: .leading, spacing: 2) {
                // One line each; at accessibility sizes the names wrap and the row grows with them.
                Text(verbatim: song.display.title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                Text(verbatim: song.display.artists)
                    .font(.subheadline)
                    .setSecondaryText()
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { relation }
                    VStack(alignment: .leading, spacing: 4) { relation }
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                addedTick += 1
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
        .sensoryFeedback(.impact(weight: .light), trigger: addedTick)
    }
}
