/// What `NotesParser` reads out of a DJ's notes (the web's `ParsedNotes`): song references, the links
/// between them, and the lines it skipped. All values; ideas come later, from matching, for references
/// the catalog can't place.
public struct ParsedNotes: Sendable, Hashable {
    /// A song as the DJ wrote it, before catalog matching (the web's `ParsedRef`).
    public struct Reference: Sendable, Hashable, Identifiable {
        /// "r0", "r1", ... in the order found. Links point at these.
        public let id: String
        /// The text as written, trimmed.
        public let raw: String
        /// The search text: dashes become spaces, whitespace collapses.
        public let query: String
        /// For "Title - Artist", the part before the dash.
        public let titleHint: String?
        /// For "Title - Artist", the part after the dash.
        public let artistHint: String?
        /// Which note it came from, counting from 0.
        public let note: Int
        /// Which line of that note, counting from 0.
        public let line: Int
        /// True when the two hints are the sides of a typed "A - B" line, which a DJ writes either way round
        /// ("FISHER - Losing It" as often as "Losing It - FISHER"), so matching may read them reversed. False
        /// for a reference made from known fields (a file's tags, a CSV row, a library song, a heard song):
        /// its title and artist are what they say.
        public let hintsMayBeReversed: Bool

        public init(
            id: String, raw: String, query: String, titleHint: String?, artistHint: String?, note: Int, line: Int,
            hintsMayBeReversed: Bool = false
        ) {
            self.id = id
            self.raw = raw
            self.query = query
            self.titleHint = titleHint
            self.artistHint = artistHint
            self.note = note
            self.line = line
            self.hintsMayBeReversed = hintsMayBeReversed
        }
    }

    /// A transition or mashup between two references (the web's `ParsedLink`).
    public struct Link: Sendable, Hashable, Identifiable {
        /// "l0", "l1", ... in the order found.
        public let id: String
        public internal(set) var from: String
        public internal(set) var to: String
        public let kind: TransitionKind
        /// 0 to 5: the 🔥 count, capped.
        public internal(set) var rating: Int
        /// The 🔥 count as written, uncapped.
        public internal(set) var fires: Int
        public let notes: [Note]
        /// Written with a question mark, as "(> song?)" or "song?": an idea, not a tested mix.
        public let tentative: Bool

        public init(id: String, from: String, to: String, kind: TransitionKind, rating: Int, fires: Int, notes: [Note], tentative: Bool) {
            self.id = id
            self.from = from
            self.to = to
            self.kind = kind
            self.rating = rating
            self.fires = fires
            self.notes = notes
            self.tentative = tentative
        }
    }

    /// A note on a link. The web stores these as strings and joins them with " · " ("In G♭ · Mix"); here
    /// they're values, so the app writes the words from its string catalog.
    public enum Note: Sendable, Hashable {
        /// The DJ's own words, from "(...)".
        case text(String)
        /// A key from "in Gflat", spelled as the DJ chose but tidied: "G♭", "F♯m". The web writes "In G♭".
        case key(String)
        /// "/mix" or "mix ..." before a song. The web writes "Mix".
        case mix
    }

    /// A line the parser left out, and why.
    public struct SkippedLine: Sendable, Hashable {
        public enum Reason: String, Sendable, Hashable {
            /// The note's first line, with no arrows, mashups or 🔥, in a note of several lines.
            case title
        }

        public let note: Int
        public let line: Int
        public let text: String
        public let reason: Reason

        public init(note: Int, line: Int, text: String, reason: Reason) {
            self.note = note
            self.line = line
            self.text = text
            self.reason = reason
        }
    }

    public let refs: [Reference]
    public let links: [Link]
    public let skipped: [SkippedLine]

    public init(refs: [Reference], links: [Link], skipped: [SkippedLine]) {
        self.refs = refs
        self.links = links
        self.skipped = skipped
    }

    /// The reference with this ID.
    public func ref(_ id: String) -> Reference? {
        refs.first { $0.id == id }
    }
}

extension ParsedNotes.Link {
    /// The key a note says the second song is played in ("Wasted in Gflat"): the link's first key note,
    /// read as a key. Nil when the note names none, or none this reads.
    public var playedKey: MusicalKey? {
        for note in notes {
            if case let .key(spelled) = note, let key = Camelot.parseKey(spelled) { return key }
        }
        return nil
    }
}

extension Transition {
    /// The key a web note names for the second song: the web kept "Wasted in Gflat" as "In G♭", joined with
    /// " · " to any other notes. Nil when there's none.
    public static func playedKey(inNotes notes: String) -> MusicalKey? {
        for part in notes.components(separatedBy: " · ") where part.hasPrefix("In ") {
            if let key = Camelot.parseKey(String(part.dropFirst(3))) { return key }
        }
        return nil
    }
}
