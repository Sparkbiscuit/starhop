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

    /// Scores this close are about as good as each other: Now's genre may reorder them.
    public static let scoreBand = 0.02

    /// Apple Music's results for Request (`CatalogMatcher.rank(_:_:hints:)`, best first), with Now's genre
    /// as a tiebreaker. Unlike Into's `rank(_:_:hints:context:)`, the text leads: a band starts at a result
    /// and holds the matches scoring within `scoreBand` of it, and only inside a band do Now's family, then
    /// unknown genres, then other families reorder. A sound-alike (tribute, karaoke) never rises above a
    /// result that isn't one, and a non-match is never lifted. With no context it's `ranked` as it is.
    public static func rerank(_ ranked: [CatalogMatcher.Scored], context: IntoContext) -> [CatalogMatcher.Scored] {
        guard !context.isEmpty, ranked.count > 1 else { return ranked }
        var result: [CatalogMatcher.Scored] = []
        var index = 0
        while index < ranked.count {
            let top = ranked[index]
            var end = index + 1
            if top.score >= CatalogMatcher.noMatchBelow {
                while end < ranked.count, ranked[end].score >= CatalogMatcher.noMatchBelow,
                      top.score - ranked[end].score <= scoreBand { end += 1 }
            }
            let band = ranked[index..<end].enumerated().map { offset, scored in
                (offset: offset, scored: scored, soundAlike: isSoundAlike(scored.candidate),
                 fit: CatalogMatcher.fit(scored.candidate, context))
            }
            result += band.sorted { a, b in
                if a.soundAlike != b.soundAlike { return !a.soundAlike }
                if a.fit != b.fit { return a.fit < b.fit }
                return a.offset < b.offset
            }
            .map(\.scored)
            index = end
        }
        return result
    }

    /// A tribute, karaoke or lullaby recording: the matcher's hard-penalty words in the title or the artist.
    static func isSoundAlike(_ candidate: CatalogCandidate) -> Bool {
        let title = Set(MatchText.normalize(candidate.title).split(separator: " ").map(String.init))
        let artist = Set(MatchText.normalize(candidate.artist).split(separator: " ").map(String.init))
        return !title.isDisjoint(with: CatalogMatcher.hardPenalty) || !artist.isDisjoint(with: CatalogMatcher.soundAlikeArtistWords)
    }

    /// Where a song stands against Now's families: the same three groups as Into's results.
    static func fit(_ song: Song, _ context: IntoContext) -> CatalogMatcher.Fit {
        let families = GenreFamily.families(of: song.genres + song.tags)
        if families.isEmpty { return .unknown }
        return families.isDisjoint(with: context.families) ? .otherFamily : .sameFamily
    }
}
