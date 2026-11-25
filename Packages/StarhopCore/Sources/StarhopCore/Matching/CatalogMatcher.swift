import Foundation

/// Picks the catalog song a DJ meant by a line of notes: "wasted tiesto", "spring -ski aggu". A port of the
/// web's `match.ts`, with the same words, weights and thresholds, so a note matches the same song here as it
/// does on the web.
///
/// Every candidate gets a score (`score`): how much of the note its title and artist cover, how much of its
/// title the note covers, and what's wrong with it (a remix or a karaoke version nobody asked for, the wrong
/// artist, an artist whose name is the whole note, how far down the search results it was). `rank` sorts by
/// score and drops repeats, `confidence(of:query:)` says how sure the top one is (and `doubt(of:query:)` why
/// it needs a look), and `artistName(inQuery:among:)` notices a note that names an artist rather than a song.
public enum CatalogMatcher {
    /// What a note says beyond its search text: for "Title - Artist", the two parts
    /// (`ParsedNotes.Reference.titleHint` and `artistHint`).
    public struct Hints: Sendable, Hashable {
        public var title: String?
        public var artist: String?
        /// True when the two are the sides of a typed "A - B" line, which may be artist first
        /// (`ParsedNotes.Reference.hintsMayBeReversed`). Known fields (tags, a CSV row) are never read reversed.
        public var mayBeReversed: Bool

        public init(title: String? = nil, artist: String? = nil, mayBeReversed: Bool = false) {
            self.title = title
            self.artist = artist
            self.mayBeReversed = mayBeReversed
        }

        public init(_ reference: ParsedNotes.Reference) {
            self.init(title: reference.titleHint, artist: reference.artistHint, mayBeReversed: reference.hintsMayBeReversed)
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

    /// Words in an artist's name that mark a sound-alike act (karaoke, tribute and lullaby acts, "renditions"):
    /// the same sound-alike words the title list charges for, found in the artist as well, since those acts
    /// often keep the title as it is. Charged as `hardPenalty` is, and not when the note has the word.
    static let soundAlikeArtistWords: Set<String> = [
        "karaoke", "tribute", "tributes", "lullaby", "lullabies", "rendition", "renditions", "covers",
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
        // "Original Mix" and "Original Version" name the song as released, not another version of it, so the
        // "mix" and "version" in them cost nothing.
        let isOriginal = titleTokens.contains("original")
        for word in versionWords where titleTokens.contains(word) && !queryTokens.contains(word) {
            if isOriginal, word == "mix" || word == "version" { continue }
            score -= hardPenalty.contains(word) ? 0.4 : 0.18
            break
        }
        // A sound-alike act is charged as a sound-alike title is, whatever it calls the song.
        let artistTokens = Set(MatchText.normalize(candidate.artist).split(separator: " ").map(String.init))
        if !artistTokens.isDisjoint(with: soundAlikeArtistWords.subtracting(queryTokens)) { score -= 0.4 }

        if let hints { score += hintScore(hints, candidate: candidate, artistWords: artistWords) }
        // A song whose artist is the whole note is probably an artist bookmark, not this song.
        if MatchText.normalize(candidate.artist) == normalizedQuery, titleCovered == 0 { score -= 0.3 }
        score -= Double(min(rank, 6)) * 0.012
        return score
    }

    /// What a note's "Title - Artist" says about `candidate`: +0.1 when the artist side names its artist and
    /// -0.25 when it doesn't, and +0.08 when the title side is its title (brackets aside).
    ///
    /// A typed line's dash doesn't say which side is which, and a tracklist puts the artist first ("FISHER -
    /// Losing It"). Read only as written, every artist-first line charged the right song for a wrong artist
    /// and came up "Check this one" (the art director's paste, 2026-11-24). So a line that may be reversed
    /// (`Hints.mayBeReversed`) is also read the other way, and that reading counts only when both halves
    /// fit: the first side names the candidate's artist and the second is its title. Half a fit lifts
    /// nothing: "Iron Maiden - Metallica" isn't Iron Maiden's "Iron Maiden". The reversed fit is worth
    /// 0.15, a little under the 0.18 of a fit as written, so a line that fits two songs, one each way round
    /// ("Wasted - Tiesto": Tiësto's "Wasted", or a song called "Tiesto" by an act called Wasted), leads with
    /// the order it was written in, and neither is sure. Known fields are only read as written.
    static func hintScore(_ hints: Hints, candidate: CatalogCandidate, artistWords: [String]) -> Double {
        let coreTitle = MatchText.normalize(MatchText.removingBrackets(candidate.title))
        var asWritten = 0.0
        if let artist = hints.artist, !artist.isEmpty { asWritten += namesArtist(artist, artistWords: artistWords) ? 0.1 : -0.25 }
        if let title = hints.title, !title.isEmpty, MatchText.normalize(title) == coreTitle { asWritten += 0.08 }
        guard hints.mayBeReversed,
              let first = hints.title, !first.isEmpty, let second = hints.artist, !second.isEmpty,
              namesArtist(first, artistWords: artistWords), MatchText.normalize(second) == coreTitle
        else { return asWritten }
        return max(asWritten, 0.15)
    }

    /// Words that join the acts of a credit ("A feat. B", "A & B", "A x B", "A vs B"): not names.
    static let creditJoiners: Set<String> = ["feat", "ft", "featuring", "with", "and", "x", "vs"]

    /// Whether a note's artist names the act whose name is `artistWords` (its words, stop words aside):
    /// - more than half the note's words (stop words and joining words aside) are the act's, or
    /// - the note's first act, before a joining word or comma, is that act: the catalog keeps a featured
    ///   artist in the title, so "Daft Punk feat. Pharrell Williams" names Daft Punk's "Get Lucky (feat. …)".
    ///
    /// Stop words used to count against a match, so "The Chainsmokers" was half a miss for The Chainsmokers.
    static func namesArtist(_ note: String, artistWords: [String]) -> Bool {
        // A comma joins acts too; normalizing would drop it.
        let words = MatchText.tokens(note.replacingOccurrences(of: ",", with: " and "))
        let names = words.filter { !stopWords.contains($0) && !creditJoiners.contains($0) }
        guard !names.isEmpty, !artistWords.isEmpty else { return false }
        let hits = names.filter { word in artistWords.contains { MatchText.tokenMatch(word, $0) } }.count
        if Double(hits) / Double(names.count) > 0.5 { return true }
        let firstAct = words.prefix { !creditJoiners.contains($0) }.filter { !stopWords.contains($0) }
        guard firstAct.count < names.count, !firstAct.isEmpty else { return false }
        return firstAct.allSatisfy { word in artistWords.contains { MatchText.tokenMatch(word, $0) } }
            && artistWords.allSatisfy { word in firstAct.contains { MatchText.tokenMatch(word, $0) } }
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
    ///
    /// With the note's `query`, a best candidate that's a live recording, a cover or a sound-alike the note
    /// didn't ask for always needs a look, however well its words fit (`doubt(of:query:)` says which). The
    /// library's own songs are matched without one.
    public static func confidence(of ranked: [Scored], query: String? = nil) -> SongOrigin.MatchConfidence? {
        guard let first = ranked.first, first.score >= noMatchBelow else { return nil }
        if let query, let version = unaskedVersion(first.candidate, query: query), version != .otherVersion {
            return .check
        }
        let top = first.score
        // Other releases of the best song (the single, the album, the deluxe: same title, same artist) aren't
        // rivals for it, so they can't make it doubtful: "Lantern Road" by one artist, four times over, is
        // one clear match. Only a different song can. (Every exact title and artist match was "Check this
        // one" when the catalog listed the song under more than one release.)
        let second = ranked.dropFirst().first { !isSameSong($0.candidate, first.candidate) }?.score ?? 0
        if top >= 0.88, top - second >= 0.08 { return .exact }
        if top >= 0.95, second < 0.9 { return .exact }
        return .check
    }

    /// Why a match needs a look: what "Check this one" could say in a word. Core only; nothing shows it yet.
    public enum Doubt: String, Sendable, Hashable, CaseIterable {
        /// A karaoke, tribute, lullaby or sped-up version, or an act that makes them, that the note didn't ask for.
        case soundAlike
        /// A live recording the note didn't ask for.
        case live
        /// A cover the note didn't ask for, by its title's own word.
        case cover
        /// Another version the note didn't ask for: a remix, an edit, an acoustic or extended one…
        case otherVersion
        /// Another song with the same title, by another act, is nearly as likely: often the original and a
        /// cover, when the note doesn't name the artist.
        case sameTitle
        /// Another song is nearly as likely.
        case anotherSong
        /// The note's words only partly fit the song.
        case looseFit
    }

    /// Why the best candidate needs a look, for a match `confidence(of:query:)` calls `.check`; nil otherwise.
    /// `query` is the note's search text, so a version the note asks for ("live") isn't a doubt.
    public static func doubt(of ranked: [Scored], query: String) -> Doubt? {
        guard confidence(of: ranked, query: query) == .check, let first = ranked.first else { return nil }
        if let version = unaskedVersion(first.candidate, query: query) { return version }
        if let rival = ranked.dropFirst().first(where: { !isSameSong($0.candidate, first.candidate) }),
           first.score - rival.score < 0.08 {
            return coreTitle(rival.candidate) == coreTitle(first.candidate) ? .sameTitle : .anotherSong
        }
        return .looseFit
    }

    /// What kind of other version `candidate` is that the note `query` didn't ask for, if it is one: by the
    /// version words in its brackets or after its dash ("Opus (Live)", not "Live Your Life"), or a
    /// sound-alike act's name. "Original Mix" and "Original Version" aren't another version, and a credit
    /// bracket is names, not a version: "(feat. Live)" isn't live.
    static func unaskedVersion(_ candidate: CatalogCandidate, query: String) -> Doubt? {
        let queryTokens = Set(MatchText.tokens(query))
        let credits = #/[(\[]\s*(?:feat\.?|ft\.?|featuring|with)\s[^)\]]*[)\]]/#.ignoresCase()
        let titleTokens = Set(MatchText.tokens(candidate.title.replacing(credits, with: " ")))
        let versionPart = titleTokens.subtracting(MatchText.tokens(coreTitle(candidate))).subtracting(queryTokens)
        let artist = Set(MatchText.tokens(candidate.artist)).subtracting(queryTokens)
        if !versionPart.isDisjoint(with: hardPenalty) || !artist.isDisjoint(with: soundAlikeArtistWords) { return .soundAlike }
        if versionPart.contains("live") { return .live }
        if versionPart.contains("cover") { return .cover }
        let isOriginal = titleTokens.contains("original")
        if versionPart.contains(where: { versionWords.contains($0) && !(isOriginal && ($0 == "mix" || $0 == "version")) }) {
            return .otherVersion
        }
        return nil
    }

    /// The title without bracketed or dashed version info, normalized.
    static func coreTitle(_ candidate: CatalogCandidate) -> String {
        MatchText.normalize(MatchText.removingDashSuffix(MatchText.removingBrackets(candidate.title)))
    }

    /// Whether two candidates are one song, released more than once: the same title (brackets and dashed
    /// version info set aside) and the same artist, or one artist's words all among the other's ("Tiësto"
    /// and "Tiësto, Matthew Koma").
    static func isSameSong(_ a: CatalogCandidate, _ b: CatalogCandidate) -> Bool {
        func title(_ candidate: CatalogCandidate) -> String {
            MatchText.normalize(MatchText.removingDashSuffix(MatchText.removingBrackets(candidate.title)))
        }
        func artist(_ candidate: CatalogCandidate) -> Set<String> {
            Set(MatchText.tokens(candidate.artist).filter { !stopWords.contains($0) })
        }
        guard title(a) == title(b) else { return false }
        let first = artist(a), second = artist(b)
        return first.isSubset(of: second) || second.isSubset(of: first)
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
