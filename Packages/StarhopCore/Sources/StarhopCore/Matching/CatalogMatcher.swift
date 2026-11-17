import Foundation

/// Picks the catalog song a DJ meant by a line of notes: "wasted tiesto", "spring -ski aggu". A port of the
/// web's `match.ts`, with the same words, weights and thresholds, so a note matches the same song here as it
/// does on the web.
///
/// Every candidate gets a score (`score`): how much of the note its title and artist cover, how much of its
/// title the note covers, and what's wrong with it (a remix or a karaoke version nobody asked for, the wrong
/// artist, an artist whose name is the whole note, how far down the search results it was). `rank` sorts by
/// score and drops repeats, `confidence(of:)` says how sure the top one is, and `artistName(inQuery:among:)`
/// notices a note that names an artist rather than a song.
public enum CatalogMatcher {
    /// What a note says beyond its search text: for "Title - Artist", the two parts
    /// (`ParsedNotes.Reference.titleHint` and `artistHint`).
    public struct Hints: Sendable, Hashable {
        public var title: String?
        public var artist: String?

        public init(title: String? = nil, artist: String? = nil) {
            self.title = title
            self.artist = artist
        }

        public init(_ reference: ParsedNotes.Reference) {
            self.init(title: reference.titleHint, artist: reference.artistHint)
        }
    }

    /// A candidate and its score.
    public struct Scored: Sendable, Hashable {
        public var candidate: CatalogCandidate
        public var score: Double

        public init(candidate: CatalogCandidate, score: Double) {
            self.candidate = candidate
            self.score = score
        }
    }

    /// Words in a title that mark another version of the song. A title with one the note doesn't have loses
    /// points, and a few of them lose a lot.
    static let versionWords: [String] = [
        "remix", "mix", "mixed", "edit", "live", "acoustic", "instrumental", "karaoke", "cover", "sped", "slowed",
        "tribute", "originally", "style", "reprise", "version", "remaster", "demo", "piano", "lullaby", "ringtone",
        "klingelton", "orchestral", "extended", "vip", "bootleg", "flip", "rework", "acapella",
    ]

    /// The version words that are almost never what a DJ wants: sound-alike and altered recordings.
    static let hardPenalty: Set<String> = [
        "karaoke", "tribute", "originally", "style", "ringtone", "klingelton", "lullaby", "piano", "sped", "slowed", "reprise",
    ]

    static let stopWords: Set<String> = ["the", "a", "an", "feat", "ft", "featuring", "and", "with"]

    /// The best score under which a candidate counts as no match at all.
    static let noMatchBelow = 0.5

    // MARK: - Scoring

    /// How well `candidate` matches the note `query`, about 0 to 1.2. `rank` is the candidate's place in the
    /// search results (0 is first); each place costs a little, up to six places.
    public static func score(_ query: String, _ candidate: CatalogCandidate, rank: Int = 0, hints: Hints? = nil) -> Double {
        let queryWords = MatchText.tokens(query).filter { !stopWords.contains($0) }
        if queryWords.isEmpty { return 0 }
        let titleWords = MatchText.tokens(candidate.title).filter { !stopWords.contains($0) }
        let artistWords = MatchText.tokens(candidate.artist).filter { !stopWords.contains($0) }
        let allWords = titleWords + artistWords
        let covered = Double(queryWords.filter { word in allWords.contains { MatchText.tokenMatch(word, $0) } }.count)
            / Double(queryWords.count)
        // The core title is the title without bracketed or dashed version info.
        let coreWords = MatchText.tokens(MatchText.removingDashSuffix(MatchText.removingBrackets(candidate.title)))
            .filter { !stopWords.contains($0) }
        let titleCovered = coreWords.isEmpty
            ? 0
            : Double(coreWords.filter { word in queryWords.contains { MatchText.tokenMatch(word, $0) } }.count) / Double(coreWords.count)
        var score = 0.55 * covered + 0.45 * titleCovered

        let normalizedQuery = MatchText.normalize(query)
        let queryTokens = Set(normalizedQuery.split(separator: " ").map(String.init))
        let titleTokens = Set(MatchText.normalize(candidate.title).split(separator: " ").map(String.init))
        for word in versionWords where titleTokens.contains(word) && !queryTokens.contains(word) {
            score -= hardPenalty.contains(word) ? 0.4 : 0.18
            break
        }

        if let artist = hints?.artist, !artist.isEmpty {
            let hintWords = MatchText.tokens(artist)
            let hit = Double(hintWords.filter { word in artistWords.contains { MatchText.tokenMatch(word, $0) } }.count)
                / Double(max(1, hintWords.count))
            score += hit > 0.5 ? 0.1 : -0.25
        }
        if let title = hints?.title, !title.isEmpty {
            if MatchText.normalize(title) == MatchText.normalize(MatchText.removingBrackets(candidate.title)) { score += 0.08 }
        }
        // A song whose artist is the whole note is probably an artist bookmark, not this song.
        if MatchText.normalize(candidate.artist) == normalizedQuery, titleCovered == 0 { score -= 0.3 }
        score -= Double(min(rank, 6)) * 0.012
        return score
    }

    /// The candidates best first, each scored for its place in the results as given, with repeats dropped: a
    /// second song with the same title, artist and length (to four seconds) is the same recording.
    public static func rank(_ query: String, _ candidates: [CatalogCandidate], hints: Hints? = nil) -> [Scored] {
        let scored = candidates.enumerated().map { index, candidate in
            (index: index, scored: Scored(candidate: candidate, score: score(query, candidate, rank: index, hints: hints)))
        }
        // Equal scores keep the order the catalog gave.
        let ordered = scored.sorted { a, b in
            a.scored.score != b.scored.score ? a.scored.score > b.scored.score : a.index < b.index
        }
        var seen: Set<String> = []
        return ordered.compactMap { entry in
            let candidate = entry.scored.candidate
            var key = MatchText.normalize(candidate.title + " " + candidate.artist)
            if let duration = candidate.durationMs, duration != 0 {
                key += String(Int((Double(duration) / 4000).rounded(.toNearestOrAwayFromZero)))
            }
            return seen.insert(key).inserted ? entry.scored : nil
        }
    }

    /// How sure the best candidate is: `.exact` for a clear winner, `.check` when someone should look, and
    /// nil (the web's "none") when there's nothing, or nothing good. Several songs with one title (a
    /// one-word note like "3am") always need a look.
    public static func confidence(of ranked: [Scored]) -> SongOrigin.MatchConfidence? {
        guard let first = ranked.first, first.score >= noMatchBelow else { return nil }
        let top = first.score
        let second = ranked.count > 1 ? ranked[1].score : 0
        if top >= 0.88, top - second >= 0.08 { return .exact }
        if top >= 0.95, second < 0.9 { return .exact }
        return .check
    }

    /// The artist's name when `query` names an artist rather than a song ("Ikkimel", "Ski Aggu"): at least
    /// two of the candidates are by an artist with that name in it and none of the first three has it in its
    /// title. Nil for a note that's a song.
    public static func artistName(inQuery query: String, among candidates: [CatalogCandidate]) -> String? {
        let normalizedQuery = MatchText.normalize(query)
        let hits = candidates.filter { candidate in
            let artist = MatchText.normalize(candidate.artist)
            return MatchText.contains(MatchText.removingAnd(from: artist), normalizedQuery) || artist == normalizedQuery
        }
        guard hits.count >= 2,
              !candidates.prefix(3).contains(where: { MatchText.contains(MatchText.normalize($0.title), normalizedQuery) })
        else { return nil }
        if let exact = candidates.first(where: { MatchText.normalize($0.artist) == normalizedQuery }) {
            return exact.artist
        }
        // The first name of a credit like "A, B" or "A & B".
        let first = hits[0].artist.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "," || $0 == "&" })[0]
        return first.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
