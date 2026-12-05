import Foundation

/// What to do with one line of pasted notes: the song it names, or something less.
public enum NoteChoice: Sendable, Hashable {
    /// A song the library has already.
    case library(Song)
    /// A song from the Apple Music catalog, new to the library.
    case catalog(CatalogCandidate)
    /// A new song as typed, with no catalog match: it keeps a chain whole, and can be matched later.
    case typed
    /// Not a song yet: kept in Ideas.
    case idea
    case skip

    /// True for the two kinds that are a real song, which a transition can use.
    public var isFound: Bool {
        switch self {
        case .library, .catalog: true
        case .typed, .idea, .skip: false
        }
    }

    /// True when `other` is the same song: the same library song, or the same catalog ID. The kinds that
    /// aren't a song are the same when they're the same kind.
    public func isSame(as other: NoteChoice) -> Bool {
        switch (self, other) {
        case let (.library(a), .library(b)): a.id == b.id
        case let (.catalog(a), .catalog(b)): a.appleMusicId == b.appleMusicId
        case (.typed, .typed), (.idea, .idea), (.skip, .skip): true
        default: false
        }
    }
}

/// One line of notes and what it's matched to (the review screen's row; the web's `Resolution`).
public struct NoteRow: Sendable, Hashable, Identifiable {
    public var reference: ParsedNotes.Reference
    public var choice: NoteChoice
    /// How sure the match is; nil for a choice that isn't a found song.
    public var confidence: SongOrigin.MatchConfidence?
    /// What else the line might mean, best first: library songs, then catalog songs (`.library` and
    /// `.catalog` only). The menu offers them; the current choice is among them when it came from here.
    public var alternatives: [NoteChoice]
    /// The artist, when the line names an artist rather than a song.
    public var artist: String?
    /// True when the catalog couldn't be asked, so the choice rests on the library and the text alone.
    public var searchFailed: Bool

    public var id: String { reference.id }

    public init(
        reference: ParsedNotes.Reference,
        choice: NoteChoice,
        confidence: SongOrigin.MatchConfidence? = nil,
        alternatives: [NoteChoice] = [],
        artist: String? = nil,
        searchFailed: Bool = false
    ) {
        self.reference = reference
        self.choice = choice
        self.confidence = choice.isFound ? confidence : nil
        self.alternatives = alternatives
        self.artist = artist
        self.searchFailed = searchFailed
    }

    /// The song's title as the row shows it: the match's, or the DJ's own words for the rest.
    public var title: String {
        switch choice {
        case let .library(song): song.title
        case let .catalog(candidate): candidate.title
        case .typed: reference.titleHint ?? reference.raw
        case .idea: artist ?? reference.raw
        case .skip: reference.raw
        }
    }

    /// The artists as the row shows them; empty when there's none to show.
    public var artists: String {
        switch choice {
        case let .library(song): song.artist
        case let .catalog(candidate): candidate.artist
        case .typed: reference.artistHint ?? ""
        case .idea, .skip: ""
        }
    }

    /// What identifies the song across rows, to tell when two lines name the same one: the library ID, the
    /// catalog song's ID, or the line itself for a typed song. Nil when the line isn't a song.
    public var songKey: String? {
        switch choice {
        case let .library(song): song.id
        case let .catalog(candidate): SongID.preferred(appleMusicId: candidate.appleMusicId, isrc: candidate.isrc, fileFingerprint: nil)
        case .typed: "typed:" + reference.id
        case .idea, .skip: nil
        }
    }

    /// The catalog songs among the alternatives, for a new song's origin.
    var catalogAlternatives: [CatalogCandidate] {
        alternatives.compactMap { if case let .catalog(candidate) = $0 { candidate } else { nil } }
    }

    /// This row with another choice. A found song is as sure as the DJ's own pick; the rest have no match
    /// to be sure of.
    public func choosing(_ choice: NoteChoice) -> NoteRow {
        var row = self
        row.choice = choice
        row.confidence = choice.isFound ? .exact : nil
        return row
    }
}

/// Matches lines of notes to songs, library first: many lines name songs the DJ already has, and those
/// don't need the catalog (or its rate limit).
///
/// 1. `libraryMatch(for:)` ranks the library's songs with the catalog matcher (`CatalogMatcher`). A clear
///    winner is the song, and the line is done.
/// 2. Otherwise the catalog is asked (`CatalogResolver`), and `row(for:library:catalog:isLinked:)` joins the
///    two: a catalog match the library has already (by `LibraryMembership`) is that library song; the
///    library's near misses come first among the alternatives.
public struct NoteMatching: Sendable {
    /// What the library said about a line.
    public struct LibraryMatch: Sendable, Hashable {
        /// The library song the line clearly names, when it does.
        public var song: Song?
        /// Library songs that might be it, best first, at most three.
        public var candidates: [Song]

        public init(song: Song? = nil, candidates: [Song] = []) {
            self.song = song
            self.candidates = candidates
        }
    }

    private struct Entry: Sendable {
        let song: Song
        let candidate: CatalogCandidate
        let tokens: [String]
    }

    private let entries: [Entry]
    /// Each different word of the library's songs, with the entries that have it, in order: a line's words
    /// are compared with each word once, not once for every song that has it (most of a keystroke's time in
    /// Jot over a big library).
    private let entriesByToken: [String: [Int]]
    private let membership: LibraryMembership

    /// How many library near misses a row offers.
    static let libraryCandidateLimit = 3

    /// `librarySongs` should be the live ones.
    public init(librarySongs: [Song]) {
        entries = librarySongs.filter { !$0.isDeleted }.map { song in
            let candidate = CatalogCandidate(
                appleMusicId: song.appleMusicId ?? "", title: song.title, artist: song.artist, durationMs: song.durationMs
            )
            return Entry(song: song, candidate: candidate, tokens: Self.tokens(title: song.title, artist: song.artist))
        }
        var byToken: [String: [Int]] = [:]
        for (index, entry) in entries.enumerated() {
            for token in entry.tokens where byToken[token]?.last != index {
                byToken[token, default: []].append(index)
            }
        }
        entriesByToken = byToken
        membership = LibraryMembership(songs: librarySongs)
    }

    /// A library song's words, title then artist; remembered by title and artist (`NameMemo`), so Jot's
    /// matcher, built again after each library change, only looks them up.
    static let tokens = NameMemo { title, artist in
        MatchText.tokens(title) + MatchText.tokens(artist)
    }

    // MARK: - The library

    public func libraryMatch(for reference: ParsedNotes.Reference) -> LibraryMatch {
        let words = MatchText.tokens(reference.query).filter { !CatalogMatcher.stopWords.contains($0) }
        guard !words.isEmpty else { return LibraryMatch() }
        let hints = CatalogMatcher.Hints(reference)
        // Only songs that share a word with the line are worth scoring: a song with any word that matches any
        // of the line's (`MatchText.tokenMatch`), in the library's order.
        var sharesAWord = [Bool](repeating: false, count: entries.count)
        for (token, indexes) in entriesByToken where words.contains(where: { MatchText.tokenMatch($0, token) }) {
            for index in indexes { sharesAWord[index] = true }
        }
        let ranked = entries.indices
            .filter { sharesAWord[$0] }
            .map { entries[$0] }
            .map { entry in
                (entry: entry, score: CatalogMatcher.score(reference.query, entry.candidate, rank: 0, hints: hints))
            }
            .sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                return (a.entry.song.title, a.entry.song.id) < (b.entry.song.title, b.entry.song.id)
            }
        let scored = ranked.map { CatalogMatcher.Scored(candidate: $0.entry.candidate, score: $0.score) }
        let near = ranked.filter { $0.score >= CatalogMatcher.noMatchBelow }.map(\.entry.song)
        if CatalogMatcher.confidence(of: scored) == .exact, let top = ranked.first {
            return LibraryMatch(song: top.entry.song, candidates: Array(near.dropFirst().prefix(Self.libraryCandidateLimit)))
        }
        return LibraryMatch(candidates: Array(near.prefix(Self.libraryCandidateLimit)))
    }

    // MARK: - The row

    /// The row for a line, once the library and (when the library wasn't sure) the catalog have answered.
    /// - Parameter isLinked: the line is part of a transition, so a song nobody found is kept as typed to
    ///   keep the chain whole; a loose line becomes an idea.
    public func row(
        for reference: ParsedNotes.Reference,
        library: LibraryMatch,
        catalog: CatalogResolution?,
        isLinked: Bool
    ) -> NoteRow {
        let nearMisses = library.candidates.map(NoteChoice.library)
        if let song = library.song {
            return NoteRow(reference: reference, choice: .library(song), confidence: .exact, alternatives: [.library(song)] + nearMisses)
        }
        var alternatives = nearMisses
        for candidate in catalog?.alternatives ?? [] {
            let choice = found(candidate)
            if !alternatives.contains(where: { $0.isSame(as: choice) }) { alternatives.append(choice) }
        }
        alternatives = Array(alternatives.prefix(CatalogResolution.maxAlternatives))
        if let candidate = catalog?.choice {
            return NoteRow(
                reference: reference, choice: found(candidate), confidence: catalog?.confidence, alternatives: alternatives
            )
        }
        let isArtist = catalog?.artist != nil
        return NoteRow(
            reference: reference,
            choice: isLinked && !isArtist ? .typed : .idea,
            alternatives: alternatives,
            artist: catalog?.artist,
            searchFailed: catalog?.didFail ?? false
        )
    }

    /// A catalog song as a choice: the library's own song when the library has it.
    public func found(_ candidate: CatalogCandidate) -> NoteChoice {
        membership.song(for: candidate).map(NoteChoice.library) ?? .catalog(candidate)
    }
}

/// What importing reviewed notes writes (the web's `doImport`): the new songs, the transitions between
/// songs, and the ideas for what isn't a song.
public struct NotesImport: Sendable, Hashable {
    public struct PlannedTransition: Sendable, Hashable {
        /// A library song's ID, or a new song's own ID before it lands (`LibraryEditor.addSongs` says where).
        public var from: String
        public var to: String
        public var kind: TransitionKind
        /// 0 to 5.
        public var rating: Int
        /// The link's notes, joined with " · " as the web does.
        public var notes: String
        public var status: TransitionStatus
        /// "in Gflat": the key the second song is played in for this link.
        public var toKey: MusicalKey? = nil
    }

    public struct PlannedIdea: Sendable, Hashable {
        public var text: String
        public var kind: Idea.Kind
    }

    /// New songs to add, found ones and typed ones, once each. They merge with the library when they go in.
    public var songs: [Song] = []
    public var transitions: [PlannedTransition] = []
    public var ideas: [PlannedIdea] = []
    /// Links whose two ends turned out to be one song.
    public var droppedLinks = 0
    /// The song to show first: where the first transition starts, else the first song.
    public var firstSongID: String?
    /// Every song the lines name, library songs and new ones, in the order they were read and once each: the
    /// running order of the set the review's "Make a set from these songs" makes (1.1.1). As in `transitions`,
    /// library songs go by their own IDs and new ones by theirs before they land.
    public var songOrder: [String] = []

    public var isEmpty: Bool {
        songs.isEmpty && transitions.isEmpty && ideas.isEmpty
    }

    /// The source tag the ideas carry.
    public static let ideaSource = "notes"

    /// The plan for `parsed` with each line's choice in `rows`.
    ///
    /// - A link between two songs is a transition: Tested when it's rated (🔥 means tried it), an Idea when
    ///   it's tentative or unrated. A link with an end that isn't a song (an idea, a skipped line) is kept
    ///   as an idea, "Ritual → Saving Up".
    /// - A line kept as an idea is an idea: the artist's name for an artist, else the line.
    /// - Parameter noteText: a note as words, since the app has the strings ("In G♭", "Mix").
    public static func make(
        parsed: ParsedNotes,
        rows: [NoteRow],
        noteText: (ParsedNotes.Note) -> String,
        at date: Date = Date()
    ) -> NotesImport {
        var plan = NotesImport()
        let byReference = Dictionary(rows.map { ($0.reference.id, $0) }, uniquingKeysWith: { first, _ in first })
        var songIDs: [String: String] = [:]
        var added: Set<String> = []

        for reference in parsed.refs {
            guard let row = byReference[reference.id] else { continue }
            let song: Song?
            switch row.choice {
            case let .library(found):
                songIDs[reference.id] = found.id
                song = nil
            case let .catalog(candidate):
                song = Song(
                    candidate: candidate,
                    origin: SongOrigin(
                        kind: .notes, raw: reference.raw, confidence: row.confidence == .exact ? .exact : .check,
                        alternatives: row.catalogAlternatives
                    ),
                    at: date
                )
            case .typed:
                song = Song(
                    id: SongID.local(), title: reference.titleHint ?? reference.raw, artist: reference.artistHint ?? "",
                    origin: SongOrigin(kind: .notes, raw: reference.raw, confidence: .check, alternatives: row.catalogAlternatives),
                    addedAt: date
                )
            case .idea:
                plan.ideas.append(PlannedIdea(text: row.artist ?? reference.raw, kind: row.artist == nil ? .unresolved : .artist))
                song = nil
            case .skip:
                song = nil
            }
            if let song {
                songIDs[reference.id] = song.id
                if added.insert(song.id).inserted { plan.songs.append(song) }
            }
        }

        for link in parsed.links {
            if let from = songIDs[link.from], let to = songIDs[link.to] {
                guard from != to else {
                    plan.droppedLinks += 1
                    continue
                }
                plan.transitions.append(PlannedTransition(
                    from: from, to: to, kind: link.kind, rating: link.rating,
                    notes: link.notes.map(noteText).joined(separator: " · "),
                    status: link.tentative ? .idea : (link.rating > 0 ? .tested : .idea),
                    toKey: link.playedKey
                ))
            } else if let from = parsed.ref(link.from), let to = parsed.ref(link.to) {
                plan.ideas.append(PlannedIdea(
                    text: "\(from.raw) \(link.kind == .mashup ? "×" : "→") \(to.raw)", kind: .note
                ))
            }
        }
        plan.firstSongID = plan.transitions.first?.from ?? parsed.refs.compactMap { songIDs[$0.id] }.first
        var ordered: Set<String> = []
        plan.songOrder = parsed.refs.compactMap { songIDs[$0.id] }.filter { ordered.insert($0).inserted }
        return plan
    }
}
