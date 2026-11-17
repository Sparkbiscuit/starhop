import Foundation
import StarhopCore

/// What a djay library holds, as plain values: its songs with their BPM and key, its play history, and the
/// transitions that history suggests (docs/spec/sources.md, "djay library (Mac), the v1 headline").
///
/// `DjayLibraryReader` makes one from a copy of djay's database. Values only: the app words everything.
public struct DjayLibrary: Sendable, Hashable {
    /// Every song djay knows that decoded, in the database's order.
    public var songs: [DjaySong]
    /// Every play in djay's history that decoded, oldest first.
    public var plays: [DjayPlay]
    /// How many history sessions the plays came from.
    public var sessionCount: Int
    /// Pairs played one into the next, best first (`DjayHistory`). Suggestions to confirm, never saved
    /// on their own.
    public var suggestedTransitions: [DjaySuggestedTransition]
    /// Records left out because they didn't decode.
    public var skipped: DjaySkippedRecords
    /// The schema the library was read with.
    public var fingerprint: DjaySchemaFingerprint
    /// The key table the keys were read with.
    public var keyMapping: DjayKeyMapping

    public init(
        songs: [DjaySong],
        plays: [DjayPlay] = [],
        sessionCount: Int = 0,
        suggestedTransitions: [DjaySuggestedTransition] = [],
        skipped: DjaySkippedRecords = DjaySkippedRecords(),
        fingerprint: DjaySchemaFingerprint = .recognized,
        keyMapping: DjayKeyMapping = .provisional
    ) {
        self.songs = songs
        self.plays = plays
        self.sessionCount = sessionCount
        self.suggestedTransitions = suggestedTransitions
        self.skipped = skipped
        self.fingerprint = fingerprint
        self.keyMapping = keyMapping
    }

    public func song(titleID: String) -> DjaySong? {
        songs.first { $0.titleID == titleID }
    }
}

/// A song in djay's library: one `mediaItemTitleIDs` record, with its analysis and its Apple Music link.
public struct DjaySong: Sendable, Hashable, Identifiable {
    /// djay's title ID: 32 lowercase hex characters, shared by the song's records in every collection.
    public var titleID: String
    public var title: String
    public var artist: String
    /// In seconds.
    public var duration: TimeInterval?
    /// As djay has it, uppercased; only a well-formed 12-character code is kept.
    public var isrc: String?
    /// The Apple Music catalog ID, from an `apple-music:catalog:track:<id>` location. A song djay knows only
    /// by its Apple Music library ID (`apple-music:library:track:i.…`) has none.
    public var appleMusicCatalogID: String?
    /// djay's tempo: the BPM set by hand in djay when there is one, otherwise its analysis.
    public var bpm: Double?
    /// True when `bpm` was set by hand in djay.
    public var isManualBPM: Bool
    /// djay's raw `keySignatureIndex`, 0 to 23.
    public var keyIndex: Int?
    /// `keyIndex` through the reader's key table (provisional until calibrated).
    public var key: MusicalKey?

    public var id: String {
        titleID
    }

    public init(
        titleID: String,
        title: String,
        artist: String,
        duration: TimeInterval? = nil,
        isrc: String? = nil,
        appleMusicCatalogID: String? = nil,
        bpm: Double? = nil,
        isManualBPM: Bool = false,
        keyIndex: Int? = nil,
        key: MusicalKey? = nil
    ) {
        self.titleID = titleID
        self.title = title
        self.artist = artist
        self.duration = duration
        self.isrc = isrc
        self.appleMusicCatalogID = appleMusicCatalogID
        self.bpm = bpm
        self.isManualBPM = isManualBPM
        self.keyIndex = keyIndex
        self.key = key
    }

    /// Where djay's BPM and key sit on the source ladder: tier 1, the user's own DJ software
    /// (docs/spec/bpm-key.md).
    public static let valueSource = ValueSource.djay
}

/// One play in djay's history: a song loaded on a deck in a session.
public struct DjayPlay: Sendable, Hashable {
    /// The history item's UUID.
    public var itemID: String
    public var sessionID: String
    public var titleID: String
    /// 1 or 2 here; nil when the record has none.
    public var deck: Int?
    public var startTime: Date
    /// The song's length in seconds, as the history item carries it.
    public var duration: TimeInterval?

    public init(itemID: String, sessionID: String, titleID: String, deck: Int?, startTime: Date, duration: TimeInterval?) {
        self.itemID = itemID
        self.sessionID = sessionID
        self.titleID = titleID
        self.deck = deck
        self.startTime = startTime
        self.duration = duration
    }
}

/// A pair djay's history says was played one into the next: "You played A then B on Oct 12. Keep it?"
public struct DjaySuggestedTransition: Sendable, Hashable {
    public var fromTitleID: String
    public var toTitleID: String
    /// How many sessions it happened in: the ranking (docs/spec/sources.md, History).
    public var sessionCount: Int
    /// How many times it happened in all.
    public var playCount: Int
    /// When the second song came in, the first and the last time.
    public var firstPlayed: Date
    public var lastPlayed: Date

    public init(fromTitleID: String, toTitleID: String, sessionCount: Int, playCount: Int, firstPlayed: Date, lastPlayed: Date) {
        self.fromTitleID = fromTitleID
        self.toTitleID = toTitleID
        self.sessionCount = sessionCount
        self.playCount = playCount
        self.firstPlayed = firstPlayed
        self.lastPlayed = lastPlayed
    }
}

/// Records the reader left out, by collection. A record that doesn't decode is skipped; the import goes on.
public struct DjaySkippedRecords: Sendable, Hashable {
    /// `mediaItemTitleIDs`: songs.
    public var titles = 0
    /// `secondaryIndex_mediaItemAnalyzedDataIndex` rows: BPM and key.
    public var analyses = 0
    /// `globalMediaItemLocations`: Apple Music links.
    public var locations = 0
    /// `historySessionItems`: plays.
    public var plays = 0
    /// `historySessions`.
    public var sessions = 0

    public init(titles: Int = 0, analyses: Int = 0, locations: Int = 0, plays: Int = 0, sessions: Int = 0) {
        self.titles = titles
        self.analyses = analyses
        self.locations = locations
        self.plays = plays
        self.sessions = sessions
    }

    public var total: Int {
        titles + analyses + locations + plays + sessions
    }
}
