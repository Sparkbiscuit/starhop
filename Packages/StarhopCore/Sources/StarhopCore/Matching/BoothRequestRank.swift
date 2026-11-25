import Foundation

/// Booth's Request search with the kind of music on Now as a tiebreaker (the same idea as Into's, `IntoContext`).
///
/// How well the text matches comes first: `GoToSongSearch` sorts the library's matches into tiers (the exact
/// title, a title that starts with it, a word that starts with it, ...), and a guest names the song, so the
/// exact title always leads. The genre only reorders songs inside one tier, Now's family first, then songs
/// whose genre says nothing (neutral, not last), then other families; each group keeps the order it came in.
/// With no context, or a query that reads as a key or a tempo (those lead the list by key or BPM, not by
/// name), the order is exactly the search's.
public enum BoothRequestRank {
    /// `songs` (`GoToSongSearch.results`, best first) for `query`, genre as the tiebreaker inside a tier.
    public static func rerank(_ songs: [Song], query: String, context: IntoContext) -> [Song] {
        guard !context.isEmpty, songs.count > 1 else { return songs }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.count >= 2, Camelot.parseKey(q) != nil { return songs }
        if Double(q.replacingOccurrences(of: ",", with: ".")) != nil { return songs }
        let folded = GoToSongSearch.normalized(q)
        let keyed = songs.enumerated().map { index, song in
            (
                index: index, song: song,
                tier: GoToSongSearch.tier(of: song, query: q, folded: folded)?.rawValue ?? Int.max,
                fit: fit(song, context)
            )
        }
        return keyed.sorted { a, b in
            if a.tier != b.tier { return a.tier < b.tier }
            if a.fit != b.fit { return a.fit < b.fit }
            return a.index < b.index
        }
        .map(\.song)
    }

    /// Where a song stands against Now's families: the same three groups as Into's results.
    static func fit(_ song: Song, _ context: IntoContext) -> CatalogMatcher.Fit {
        let families = GenreFamily.families(of: song.genres + song.tags)
        if families.isEmpty { return .unknown }
        return families.isDisjoint(with: context.families) ? .otherFamily : .sameFamily
    }
}
