import Foundation

/// The broad families Apple's genre names fall into, so Into's Apple Music results can put the From song's
/// kind of music first (Jot a Transition). Broad on purpose: a DJ mixing out of progressive house wants dance
/// music before a classical Opus, not a ruling on subgenres. A name can be in two families ("Dance Pop",
/// "Pop/Rock", "Afro House"); a name the table doesn't know ("Comedy", "Children's Music", "Holiday") is in
/// none, and says nothing either way.
public enum GenreFamily: String, CaseIterable, Sendable, Hashable {
    /// Dance and electronic: house, techno, trance, drum and bass, dubstep, disco, ambient.
    case dance
    /// Hip-hop, rap, R&B, soul and funk.
    case hipHop
    /// Pop, K-pop and J-pop, schlager.
    case pop
    /// Rock, alternative, indie, metal, punk.
    case rock
    /// Latin, reggaeton, salsa, bachata, cumbia.
    case latin
    /// Reggae, dancehall, afrobeats, amapiano.
    case reggae
    /// Classical, opera, orchestral, baroque.
    case classical
    /// Jazz and blues.
    case jazz
    /// Country, folk, Americana, singer-songwriter.
    case country
    /// Film, TV, game and musical scores.
    case soundtrack

    /// One word of a genre name, normalized (`TextNormalizer.normalize`: lowercase, accents and "&" read
    /// out), and the family it puts the name in.
    static let words: [String: GenreFamily] = {
        var table: [String: GenreFamily] = [:]
        func add(_ family: GenreFamily, _ words: [String]) { for word in words { table[word] = family } }
        add(.dance, [
            "dance", "electronic", "electronica", "electro", "elektro", "elektronisch", "elektronische", "house",
            "techno", "trance", "edm", "dnb", "jungle", "dubstep", "breakbeat", "breaks", "garage", "hardstyle",
            "downtempo", "ambient", "idm", "rave", "club", "disco", "eurodance", "bass", "techhouse", "drumnbass",
        ])
        add(.hipHop, ["rap", "hiphop", "trap", "grime", "drill", "deutschrap", "rnb", "soul", "funk"])
        add(.pop, ["pop", "kpop", "jpop", "cpop", "schlager", "deutschpop", "synthpop", "electropop"])
        add(.rock, ["rock", "alternative", "indie", "metal", "punk", "grunge", "emo", "britpop", "rocknroll"])
        add(.latin, [
            "latin", "latino", "latina", "reggaeton", "salsa", "bachata", "cumbia", "merengue", "urbano",
            "mexicano", "mexicana", "tropical", "bossa",
        ])
        add(.reggae, [
            "reggae", "dancehall", "ska", "dub", "afrobeats", "afrobeat", "afropop", "afro", "amapiano", "soca", "kizomba",
        ])
        add(.classical, [
            "classical", "klassik", "classique", "opera", "oper", "baroque", "orchestral", "chamber", "choral",
            "symphony", "symphonic", "concerto",
        ])
        add(.jazz, ["jazz", "blues", "swing", "bebop"])
        add(.country, ["country", "folk", "americana", "bluegrass"])
        add(.soundtrack, ["soundtrack", "soundtracks", "score", "film", "musicals"])
        return table
    }()

    /// Two words that name a family only together, joined by a space after "and" is dropped.
    static let pairs: [String: GenreFamily] = [
        "hip hop": .hipHop, "r b": .hipHop, "drum bass": .dance, "big band": .jazz, "singer songwriter": .country,
        "romantic era": .classical, "modern era": .classical, "video game": .soundtrack, "new wave": .rock,
    ]

    /// The families one genre name is in: "Progressive House" is dance, "Hip-Hop/Rap" hip-hop, "Pop/Rock"
    /// both pop and rock. Empty for a name the table doesn't know.
    public static func families(of genre: String) -> Set<GenreFamily> {
        // "and" is how the normalizer reads "&" ("R&B", "Drum & Bass"), and "n" is what's left of " 'n' "
        // ("Drum 'n' Bass"; written with no spaces the apostrophes go and it's one word, "drumnbass").
        let tokens = MatchText.tokens(genre).filter { $0 != "and" && $0 != "n" }
        var found: Set<GenreFamily> = []
        for token in tokens {
            if let family = words[token] { found.insert(family) }
        }
        for (first, second) in zip(tokens, tokens.dropFirst()) {
            if let family = pairs[first + " " + second] { found.insert(family) }
        }
        return found
    }

    /// Every family any of `genres` is in.
    public static func families(of genres: some Sequence<String>) -> Set<GenreFamily> {
        genres.reduce(into: []) { $0.formUnion(families(of: $1)) }
    }
}

/// What Into's Apple Music search knows about the From song: the genre families its results are ranked by
/// (`CatalogMatcher.rank(_:_:hints:context:)`).
///
/// The From song's genres and tags say it. A song with none (typed in, a file with no genre tag, a djay song
/// Apple Music hasn't matched) borrows the families of the songs it's already linked to, in or out. Apple's
/// search results carry no BPM or key, so the From song's tempo and key have nothing to be compared with
/// here; the library's own matches, listed above the catalog's, show those as chips.
public struct IntoContext: Sendable, Hashable {
    public var families: Set<GenreFamily>

    public init(families: Set<GenreFamily>) {
        self.families = families
    }

    /// `song`'s families, or, when its genres and tags name none, those of `linked`.
    public init(from song: Song, linked: [Song] = []) {
        let own = GenreFamily.families(of: song.genres + song.tags)
        families = own.isEmpty ? GenreFamily.families(of: linked.flatMap { $0.genres + $0.tags }) : own
    }

    /// Nothing known: the ranking is `rank(_:_:hints:)`'s alone.
    public var isEmpty: Bool { families.isEmpty }
}

extension CatalogMatcher {
    /// Where a result stands against Into's context, best first.
    public enum Fit: Int, Comparable, Sendable {
        /// Shares a family with the From song.
        case sameFamily
        /// Its genres name no family the table knows, or it has none: it might be either.
        case unknown
        /// In other families only.
        case otherFamily

        public static func < (a: Fit, b: Fit) -> Bool { a.rawValue < b.rawValue }
    }

    public static func fit(_ candidate: CatalogCandidate, _ context: IntoContext) -> Fit {
        let families = GenreFamily.families(of: candidate.genres)
        if families.isEmpty { return .unknown }
        return families.isDisjoint(with: context.families) ? .otherFamily : .sameFamily
    }

    /// Into's results: `rank(_:_:hints:)`, then the matches (a score of `noMatchBelow` or more) in three
    /// groups, the From song's family first, then results whose genre says nothing, then other families,
    /// each group best match first, so an exact title still leads its family. Results that don't match the
    /// text keep their place below every match, whatever their genre: the family reorders matches, it never
    /// lifts a song nobody typed. With an empty context it's `rank(_:_:hints:)` as it is.
    public static func rank(_ query: String, _ candidates: [CatalogCandidate], hints: Hints? = nil, context: IntoContext) -> [Scored] {
        let ranked = rank(query, candidates, hints: hints)
        guard !context.isEmpty else { return ranked }
        let keyed = ranked.enumerated().map { index, scored in
            (index: index, scored: scored, matches: scored.score >= noMatchBelow, fit: fit(scored.candidate, context))
        }
        return keyed.sorted { a, b in
            if a.matches != b.matches { return a.matches }
            if a.matches, a.fit != b.fit { return a.fit < b.fit }
            return a.index < b.index
        }
        .map(\.scored)
    }
}
