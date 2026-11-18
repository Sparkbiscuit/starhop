import Foundation

/// A song in the library (docs/spec/data-model.md, Songs).
///
/// Property names are the stored and synced field names: once the CloudKit schema is deployed they're
/// add-only, so never rename one. Dates are `Date`; the web bundle's epoch milliseconds are converted by
/// the importer.
public struct Song: Codable, Sendable, Hashable, Identifiable {
    /// Stable, and the CloudKit record name. See `SongID`.
    public var id: String
    public var title: String
    public var artist: String
    public var album: String
    public var durationMs: Int?
    /// Where `durationMs` came from, when that's known. Nil whenever there's no length.
    public var durationSource: DurationSource?
    /// The join between sources: Apple Music, djay, Spotify CSV, the shared knowledge base.
    public var isrc: String?
    /// The Apple Music catalog ID.
    public var appleMusicId: String?
    /// A template with `{w}` and `{h}`, as Apple returns it.
    public var artworkURL: String?
    /// The Apple preview. Streamed only, never downloaded or cached (docs/spec/legal.md).
    public var previewURL: String?
    /// The Apple Music link (the web's `url`, kept as it is).
    public var url: String?
    public var genres: [String]
    public var releaseDate: Date?
    public var explicit: Bool
    /// References into other sources. File bookmarks are per device and never live here.
    public var refs: SongRefs

    public var bpm: ResolvedValue<Double>?
    public var key: ResolvedValue<MusicalKey>?
    /// 1 to 10, Mixed In Key style perceived energy.
    public var energy: ResolvedValue<Int>?
    /// Set by the user; always wins over `bpm`.
    public var bpmOverride: Double?
    /// Set by the user; always wins over `key`.
    public var keyOverride: MusicalKey?
    /// Set by the user; always wins over `energy`.
    public var energyOverride: Int?

    /// The web track's rating, kept from imports though v1 doesn't show it.
    public var rating: Rating?
    public var notes: String
    public var tags: [String]
    /// Mix-in and mix-out points, for the DJ's own reference.
    public var cues: SongCues
    /// How the song got into the library.
    public var origin: SongOrigin?

    public var addedAt: Date
    public var updatedAt: Date
    /// The sync tombstone, purged after 30 days.
    public var deletedAt: Date?

    public init(
        id: String,
        title: String,
        artist: String,
        album: String = "",
        durationMs: Int? = nil,
        durationSource: DurationSource? = nil,
        isrc: String? = nil,
        appleMusicId: String? = nil,
        artworkURL: String? = nil,
        previewURL: String? = nil,
        url: String? = nil,
        genres: [String] = [],
        releaseDate: Date? = nil,
        explicit: Bool = false,
        refs: SongRefs = SongRefs(),
        bpm: ResolvedValue<Double>? = nil,
        key: ResolvedValue<MusicalKey>? = nil,
        energy: ResolvedValue<Int>? = nil,
        bpmOverride: Double? = nil,
        keyOverride: MusicalKey? = nil,
        energyOverride: Int? = nil,
        rating: Rating? = nil,
        notes: String = "",
        tags: [String] = [],
        cues: SongCues = SongCues(),
        origin: SongOrigin? = nil,
        addedAt: Date = Date(),
        updatedAt: Date? = nil,
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.durationMs = durationMs
        // A source says where a length came from, so with no length there's none.
        self.durationSource = durationMs == nil ? nil : durationSource
        self.isrc = isrc
        self.appleMusicId = appleMusicId
        self.artworkURL = artworkURL
        self.previewURL = previewURL
        self.url = url
        self.genres = genres
        self.releaseDate = releaseDate
        self.explicit = explicit
        self.refs = refs
        self.bpm = bpm
        self.key = key
        self.energy = energy
        self.bpmOverride = bpmOverride
        self.keyOverride = keyOverride
        self.energyOverride = energyOverride
        self.rating = rating
        self.notes = notes
        self.tags = tags
        self.cues = cues
        self.origin = origin
        self.addedAt = addedAt
        self.updatedAt = updatedAt ?? addedAt
        self.deletedAt = deletedAt
    }

    /// The identity, names and dates are required; everything else falls back to its default when missing.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            title: try c.decode(String.self, forKey: .title),
            artist: try c.decode(String.self, forKey: .artist),
            album: try c.decode(.album, default: ""),
            durationMs: try c.decodeIfPresent(Int.self, forKey: .durationMs),
            // A source this build doesn't know reads as none, rather than failing the whole backup.
            durationSource: try c.decodeIfPresent(String.self, forKey: .durationSource).flatMap(DurationSource.init(rawValue:)),
            isrc: try c.decodeIfPresent(String.self, forKey: .isrc),
            appleMusicId: try c.decodeIfPresent(String.self, forKey: .appleMusicId),
            artworkURL: try c.decodeIfPresent(String.self, forKey: .artworkURL),
            previewURL: try c.decodeIfPresent(String.self, forKey: .previewURL),
            url: try c.decodeIfPresent(String.self, forKey: .url),
            genres: try c.decode(.genres, default: []),
            releaseDate: try c.decodeIfPresent(Date.self, forKey: .releaseDate),
            explicit: try c.decode(.explicit, default: false),
            refs: try c.decode(.refs, default: SongRefs()),
            bpm: try c.decodeIfPresent(ResolvedValue<Double>.self, forKey: .bpm),
            key: try c.decodeIfPresent(ResolvedValue<MusicalKey>.self, forKey: .key),
            energy: try c.decodeIfPresent(ResolvedValue<Int>.self, forKey: .energy),
            bpmOverride: try c.decodeIfPresent(Double.self, forKey: .bpmOverride),
            keyOverride: try c.decodeIfPresent(MusicalKey.self, forKey: .keyOverride),
            energyOverride: try c.decodeIfPresent(Int.self, forKey: .energyOverride),
            rating: try c.decodeIfPresent(Rating.self, forKey: .rating),
            notes: try c.decode(.notes, default: ""),
            tags: try c.decode(.tags, default: []),
            cues: try c.decode(.cues, default: SongCues()),
            origin: try c.decodeIfPresent(SongOrigin.self, forKey: .origin),
            addedAt: try c.decode(Date.self, forKey: .addedAt),
            updatedAt: try c.decode(Date.self, forKey: .updatedAt),
            deletedAt: try c.decodeIfPresent(Date.self, forKey: .deletedAt)
        )
    }

    // MARK: - Effective values: the user's override wins, then the resolved value.

    public var effectiveBPM: Double? {
        bpmOverride ?? bpm?.value
    }

    public var effectiveKey: MusicalKey? {
        keyOverride ?? key?.value
    }

    public var effectiveEnergy: Int? {
        energyOverride ?? energy?.value
    }

    /// True once the song is tombstoned for sync.
    public var isDeleted: Bool {
        deletedAt != nil
    }
}

/// A song's references into other sources (the `refs` field). Each is optional.
public struct SongRefs: Codable, Sendable, Hashable {
    public var spotifyURI: String?
    public var soundcloudURL: String?
    public var rekordboxTrackID: String?
    public var djayTitleID: String?
    /// The `file:` fingerprint (`SongID.fileFingerprint`), kept here too once a file song is re-keyed.
    public var fileFingerprint: String?

    public init(
        spotifyURI: String? = nil,
        soundcloudURL: String? = nil,
        rekordboxTrackID: String? = nil,
        djayTitleID: String? = nil,
        fileFingerprint: String? = nil
    ) {
        self.spotifyURI = spotifyURI
        self.soundcloudURL = soundcloudURL
        self.rekordboxTrackID = rekordboxTrackID
        self.djayTitleID = djayTitleID
        self.fileFingerprint = fileFingerprint
    }
}

/// Mix-in and mix-out points in seconds, for the DJ's own reference. Nothing plays them.
public struct SongCues: Codable, Sendable, Hashable {
    public var mixIn: Double?
    public var mixOut: Double?

    public init(mixIn: Double? = nil, mixOut: Double? = nil) {
        self.mixIn = mixIn
        self.mixOut = mixOut
    }
}

/// How a song got into the library: the import kind, the raw note text, how sure the catalog match was,
/// and up to six alternatives the song page can offer instead.
public struct SongOrigin: Codable, Sendable, Hashable {
    /// The import kind. The web's kinds keep the web's raw values (`apple-playlist`), so the importer maps
    /// them one to one.
    public enum Kind: String, Codable, Sendable, Hashable, CaseIterable {
        case notes
        case applePlaylist = "apple-playlist"
        case appleLibrary = "apple-library"
        case search
        case rekordbox
        case manual
        case share
        case backup
        case djay
        case csv
        case file
    }

    public enum MatchConfidence: String, Codable, Sendable, Hashable, CaseIterable {
        /// Matched with no doubt.
        case exact
        /// Matched by search with some doubt; the song page offers the alternatives.
        case check
    }

    /// The most alternatives an origin keeps.
    public static let maxAlternatives = 6

    public var kind: Kind
    /// Where it came from, such as a playlist or note name.
    public var label: String?
    /// The raw line of note text the song was matched from.
    public var raw: String?
    public var confidence: MatchConfidence?
    /// Other catalog matches, best first. At most six.
    public var alternatives: [CatalogCandidate] {
        didSet {
            if alternatives.count > Self.maxAlternatives {
                alternatives = Array(alternatives.prefix(Self.maxAlternatives))
            }
        }
    }

    public init(
        kind: Kind,
        label: String? = nil,
        raw: String? = nil,
        confidence: MatchConfidence? = nil,
        alternatives: [CatalogCandidate] = []
    ) {
        self.kind = kind
        self.label = label
        self.raw = raw
        self.confidence = confidence
        self.alternatives = Array(alternatives.prefix(Self.maxAlternatives))
    }

    /// A kind or confidence a newer build added reads as `manual` and none, rather than failing the whole
    /// song (a backup or iCloud from a newer build; iCloud keeps the raw value: docs/plans/sync.md).
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            kind: Kind(rawValue: try c.decode(String.self, forKey: .kind)) ?? .manual,
            label: try c.decodeIfPresent(String.self, forKey: .label),
            raw: try c.decodeIfPresent(String.self, forKey: .raw),
            confidence: try c.decodeIfPresent(String.self, forKey: .confidence).flatMap(MatchConfidence.init(rawValue:)),
            alternatives: try c.decode(.alternatives, default: [])
        )
    }
}

/// A catalog search result kept as an alternative match (the web's `Candidate`), in the song's field names.
public struct CatalogCandidate: Codable, Sendable, Hashable {
    public var appleMusicId: String
    public var title: String
    public var artist: String
    public var album: String?
    public var artworkURL: String?
    public var durationMs: Int?
    public var previewURL: String?
    public var url: String?
    public var isrc: String?
    public var genres: [String]
    public var releaseDate: Date?
    public var explicit: Bool

    public init(
        appleMusicId: String,
        title: String,
        artist: String,
        album: String? = nil,
        artworkURL: String? = nil,
        durationMs: Int? = nil,
        previewURL: String? = nil,
        url: String? = nil,
        isrc: String? = nil,
        genres: [String] = [],
        releaseDate: Date? = nil,
        explicit: Bool = false
    ) {
        self.appleMusicId = appleMusicId
        self.title = title
        self.artist = artist
        self.album = album
        self.artworkURL = artworkURL
        self.durationMs = durationMs
        self.previewURL = previewURL
        self.url = url
        self.isrc = isrc
        self.genres = genres
        self.releaseDate = releaseDate
        self.explicit = explicit
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            appleMusicId: try c.decode(String.self, forKey: .appleMusicId),
            title: try c.decode(String.self, forKey: .title),
            artist: try c.decode(String.self, forKey: .artist),
            album: try c.decodeIfPresent(String.self, forKey: .album),
            artworkURL: try c.decodeIfPresent(String.self, forKey: .artworkURL),
            durationMs: try c.decodeIfPresent(Int.self, forKey: .durationMs),
            previewURL: try c.decodeIfPresent(String.self, forKey: .previewURL),
            url: try c.decodeIfPresent(String.self, forKey: .url),
            isrc: try c.decodeIfPresent(String.self, forKey: .isrc),
            genres: try c.decode(.genres, default: []),
            releaseDate: try c.decodeIfPresent(Date.self, forKey: .releaseDate),
            explicit: try c.decode(.explicit, default: false)
        )
    }
}
