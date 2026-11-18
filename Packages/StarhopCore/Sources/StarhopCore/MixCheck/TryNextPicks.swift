import Foundation

/// The pairs the Try Next widget steps through, one a day (docs/design/widgets.md, Afternoon rulings, b):
/// the Song page's own Try Next (`MixCheck.ranked`, a fitting band, not already a transition), taken from
/// the songs used most, Should work first, then Needs a trick, then Worth a try, with no song twice.
public enum TryNextPicks {
    /// One untried pair and what the mix check says about it.
    public struct Pick: Sendable {
        public let from: Song
        public let into: Song
        public let result: MixCheckResult
    }

    /// The bands in the order they're taken: every Should work pair before any Needs a trick.
    static let bands: [MixBand] = [.shouldWork, .needsTrick, .worthATry]

    /// How many of the most-used songs a pair can start from, so a big library stays quick to pick from.
    public static let sourceLimit = 60

    /// Up to `limit` pairs from `songs`. Songs are taken as a pair's first song in order of use (how many
    /// transitions they're in, then title, then ID); each one's best untried pair in the current band is
    /// taken while neither song is in an earlier pair. A pair is untried when the first song has no
    /// transition into the second (`graph`), as on the Song page.
    public static func picks(
        songs: [Song], graph: TransitionGraph, context: MixCheck.Context, limit: Int = 7
    ) -> [Pick] {
        guard limit > 0 else { return [] }
        let live = songs.filter { !$0.isDeleted }
        let sources = live
            .map { song in
                let degree = graph.degree(of: song.id)
                return (song: song, uses: degree.outgoing + degree.incoming)
            }
            .sorted { a, b in
                if a.uses != b.uses { return a.uses > b.uses }
                if a.song.title != b.song.title { return a.song.title < b.song.title }
                return a.song.id < b.song.id
            }
            .prefix(sourceLimit)
            .map(\.song)

        // Each source's fitting, untried pairs, best first, worked out once for every band.
        var ranked: [String: [MixSuggestion]] = [:]
        func candidates(for song: Song) -> [MixSuggestion] {
            if let known = ranked[song.id] { return known }
            let tried = Set(graph.outEdges(song.id).map(\.to))
            let fits = MixCheck.ranked(after: song, among: live, excluding: tried, context: context)
                .filter { $0.result.band.isFit }
            ranked[song.id] = fits
            return fits
        }

        var picks: [Pick] = []
        var used: Set<String> = []
        for band in bands {
            for source in sources where !used.contains(source.id) {
                guard let best = candidates(for: source).first(where: { suggestion in
                    suggestion.result.band == band && !used.contains(suggestion.song.id)
                }) else { continue }
                picks.append(Pick(from: source, into: best.song, result: best.result))
                used.insert(source.id)
                used.insert(best.song.id)
                if picks.count == limit { return picks }
            }
        }
        return picks
    }
}
