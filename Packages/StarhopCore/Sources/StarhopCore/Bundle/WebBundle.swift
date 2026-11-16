import Foundation

/// The web prototype's library file, `.segue.json`: bundle version 1, as `makeBundle` in
/// `web/src/lib/state.ts` writes it.
///
/// The types mirror `web/src/lib/model.ts` field for field, with the web's names and its epoch-millisecond
/// numbers, so a bundle decodes and encodes without loss. `WebBundle.snapshot(analysisSource:)` converts it
/// to native values (docs/spec/data-model.md, Backups and imports).
///
/// Decoding is forgiving below the top level: a missing list is empty, and a field with an unexpected value
/// (an unknown technique, a key outside 0 to 11) is dropped rather than failing the whole library.
public struct WebBundle: Codable, Sendable, Hashable {
    public var app: String
    public var version: Int
    /// ISO 8601 text, as `new Date().toISOString()` writes it.
    public var exportedAt: String?
    public var tracks: [WebTrack]
    public var links: [WebLink]
    public var sets: [WebSet]
    /// Missing from the web's single-set exports.
    public var ideas: [WebIdea]

    public init(
        exportedAt: String? = nil,
        tracks: [WebTrack] = [],
        links: [WebLink] = [],
        sets: [WebSet] = [],
        ideas: [WebIdea] = []
    ) {
        self.app = BackupApp.segue.rawValue
        self.version = BackupApp.segue.version
        self.exportedAt = exportedAt
        self.tracks = tracks
        self.links = links
        self.sets = sets
        self.ideas = ideas
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        app = try c.decode(String.self, forKey: .app)
        version = try c.decode(Int.self, forKey: .version)
        exportedAt = try? c.decodeIfPresent(String.self, forKey: .exportedAt)
        tracks = try c.decode(.tracks, default: [])
        links = try c.decode(.links, default: [])
        sets = try c.decode(.sets, default: [])
        ideas = try c.decode(.ideas, default: [])
    }
}

/// The web's `Track`.
public struct WebTrack: Codable, Sendable, Hashable {
    public var id: String
    public var appleId: String?
    public var title: String
    public var artist: String
    public var album: String?
    /// A template with `{w}` and `{h}`.
    public var artwork: String?
    public var durationMs: Int?
    public var previewUrl: String?
    public var url: String?
    public var isrc: String?
    public var genre: String?
    /// ISO 8601 text.
    public var releaseDate: String?
    public var explicit: Bool?
    /// The web analyzer's result on the 30-second preview, without the waveform.
    public var analysis: WebAnalysis?
    public var analysisError: String?
    /// The user's own values.
    public var override: WebValues?
    /// Values from an import that carried its own BPM and key (rekordbox).
    public var imported: WebValues?
    public var rating: Rating?
    public var tags: [String]
    public var notes: String?
    public var cues: WebCues?
    public var origin: WebTrackOrigin?
    /// Epoch milliseconds.
    public var addedAt: Double
    /// Epoch milliseconds.
    public var updatedAt: Double

    public init(
        id: String,
        appleId: String? = nil,
        title: String,
        artist: String,
        album: String? = nil,
        artwork: String? = nil,
        durationMs: Int? = nil,
        previewUrl: String? = nil,
        url: String? = nil,
        isrc: String? = nil,
        genre: String? = nil,
        releaseDate: String? = nil,
        explicit: Bool? = nil,
        analysis: WebAnalysis? = nil,
        analysisError: String? = nil,
        override: WebValues? = nil,
        imported: WebValues? = nil,
        rating: Rating? = nil,
        tags: [String] = [],
        notes: String? = nil,
        cues: WebCues? = nil,
        origin: WebTrackOrigin? = nil,
        addedAt: Double,
        updatedAt: Double? = nil
    ) {
        self.id = id
        self.appleId = appleId
        self.title = title
        self.artist = artist
        self.album = album
        self.artwork = artwork
        self.durationMs = durationMs
        self.previewUrl = previewUrl
        self.url = url
        self.isrc = isrc
        self.genre = genre
        self.releaseDate = releaseDate
        self.explicit = explicit
        self.analysis = analysis
        self.analysisError = analysisError
        self.override = override
        self.imported = imported
        self.rating = rating
        self.tags = tags
        self.notes = notes
        self.cues = cues
        self.origin = origin
        self.addedAt = addedAt
        self.updatedAt = updatedAt ?? addedAt
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let addedAt = try c.decode(.addedAt, default: 0.0)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            appleId: try? c.decodeIfPresent(String.self, forKey: .appleId),
            title: try c.decode(.title, default: ""),
            artist: try c.decode(.artist, default: ""),
            album: try? c.decodeIfPresent(String.self, forKey: .album),
            artwork: try? c.decodeIfPresent(String.self, forKey: .artwork),
            durationMs: c.lenientInt(.durationMs),
            previewUrl: try? c.decodeIfPresent(String.self, forKey: .previewUrl),
            url: try? c.decodeIfPresent(String.self, forKey: .url),
            isrc: try? c.decodeIfPresent(String.self, forKey: .isrc),
            genre: try? c.decodeIfPresent(String.self, forKey: .genre),
            releaseDate: try? c.decodeIfPresent(String.self, forKey: .releaseDate),
            explicit: try? c.decodeIfPresent(Bool.self, forKey: .explicit),
            analysis: try? c.decodeIfPresent(WebAnalysis.self, forKey: .analysis),
            analysisError: try? c.decodeIfPresent(String.self, forKey: .analysisError),
            override: try? c.decodeIfPresent(WebValues.self, forKey: .override),
            imported: try? c.decodeIfPresent(WebValues.self, forKey: .imported),
            rating: try? c.decodeIfPresent(Rating.self, forKey: .rating),
            tags: (try? c.decodeIfPresent([String].self, forKey: .tags)) ?? [],
            notes: try? c.decodeIfPresent(String.self, forKey: .notes),
            cues: try? c.decodeIfPresent(WebCues.self, forKey: .cues),
            origin: try? c.decodeIfPresent(WebTrackOrigin.self, forKey: .origin),
            addedAt: addedAt,
            updatedAt: try c.decode(.updatedAt, default: addedAt)
        )
    }
}

/// The web's `AnalysisSummary`: everything the analyzer returns except the waveform
/// (`web/src/lib/audio/types.ts`). Every field is optional here, so a partial analysis still imports what
/// it has.
public struct WebAnalysis: Codable, Sendable, Hashable {
    public var version: Int?
    public var duration: Double?
    public var bpm: Double?
    public var bpmConfidence: Double?
    /// Best first, octave alternatives included.
    public var bpmCandidates: [WebTempoCandidate]?
    public var beatOffset: Double?
    public var downbeatOffset: Double?
    public var key: MusicalKey?
    public var keyConfidence: Double?
    /// Best first.
    public var keyCandidates: [WebKeyCandidate]?
    public var tuningCents: Double?
    public var chroma: [Double]?
    /// 1 to 10.
    public var energy: Double?
    public var loudness: Double?

    public init(
        version: Int? = nil,
        duration: Double? = nil,
        bpm: Double? = nil,
        bpmConfidence: Double? = nil,
        bpmCandidates: [WebTempoCandidate]? = nil,
        beatOffset: Double? = nil,
        downbeatOffset: Double? = nil,
        key: MusicalKey? = nil,
        keyConfidence: Double? = nil,
        keyCandidates: [WebKeyCandidate]? = nil,
        tuningCents: Double? = nil,
        chroma: [Double]? = nil,
        energy: Double? = nil,
        loudness: Double? = nil
    ) {
        self.version = version
        self.duration = duration
        self.bpm = bpm
        self.bpmConfidence = bpmConfidence
        self.bpmCandidates = bpmCandidates
        self.beatOffset = beatOffset
        self.downbeatOffset = downbeatOffset
        self.key = key
        self.keyConfidence = keyConfidence
        self.keyCandidates = keyCandidates
        self.tuningCents = tuningCents
        self.chroma = chroma
        self.energy = energy
        self.loudness = loudness
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            version: c.lenientInt(.version),
            duration: try? c.decodeIfPresent(Double.self, forKey: .duration),
            bpm: try? c.decodeIfPresent(Double.self, forKey: .bpm),
            bpmConfidence: try? c.decodeIfPresent(Double.self, forKey: .bpmConfidence),
            bpmCandidates: try? c.decodeIfPresent([WebTempoCandidate].self, forKey: .bpmCandidates),
            beatOffset: try? c.decodeIfPresent(Double.self, forKey: .beatOffset),
            downbeatOffset: try? c.decodeIfPresent(Double.self, forKey: .downbeatOffset),
            key: try? c.decodeIfPresent(MusicalKey.self, forKey: .key),
            keyConfidence: try? c.decodeIfPresent(Double.self, forKey: .keyConfidence),
            keyCandidates: c.lenientList(.keyCandidates),
            tuningCents: try? c.decodeIfPresent(Double.self, forKey: .tuningCents),
            chroma: try? c.decodeIfPresent([Double].self, forKey: .chroma),
            energy: try? c.decodeIfPresent(Double.self, forKey: .energy),
            loudness: try? c.decodeIfPresent(Double.self, forKey: .loudness)
        )
    }
}

public struct WebTempoCandidate: Codable, Sendable, Hashable {
    public var bpm: Double
    public var score: Double

    public init(bpm: Double, score: Double) {
        self.bpm = bpm
        self.score = score
    }
}

public struct WebKeyCandidate: Codable, Sendable, Hashable {
    public var key: MusicalKey
    public var score: Double

    public init(key: MusicalKey, score: Double) {
        self.key = key
        self.score = score
    }
}

/// The web's `override` (bpm, key, energy) and `imported` (bpm, key) objects.
public struct WebValues: Codable, Sendable, Hashable {
    public var bpm: Double?
    public var key: MusicalKey?
    public var energy: Double?

    public init(bpm: Double? = nil, key: MusicalKey? = nil, energy: Double? = nil) {
        self.bpm = bpm
        self.key = key
        self.energy = energy
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            bpm: try? c.decodeIfPresent(Double.self, forKey: .bpm),
            key: try? c.decodeIfPresent(MusicalKey.self, forKey: .key),
            energy: try? c.decodeIfPresent(Double.self, forKey: .energy)
        )
    }
}

public struct WebCues: Codable, Sendable, Hashable {
    public var mixIn: Double?
    public var mixOut: Double?

    public init(mixIn: Double? = nil, mixOut: Double? = nil) {
        self.mixIn = mixIn
        self.mixOut = mixOut
    }
}

/// The web's `TrackOrigin`. The kind stays text, so a kind this build doesn't know still decodes.
public struct WebTrackOrigin: Codable, Sendable, Hashable {
    public var kind: String
    public var label: String?
    public var raw: String?
    public var confidence: SongOrigin.MatchConfidence?
    public var alternatives: [WebCandidate]?

    public init(
        kind: String,
        label: String? = nil,
        raw: String? = nil,
        confidence: SongOrigin.MatchConfidence? = nil,
        alternatives: [WebCandidate]? = nil
    ) {
        self.kind = kind
        self.label = label
        self.raw = raw
        self.confidence = confidence
        self.alternatives = alternatives
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            kind: try c.decode(.kind, default: SongOrigin.Kind.backup.rawValue),
            label: try? c.decodeIfPresent(String.self, forKey: .label),
            raw: try? c.decodeIfPresent(String.self, forKey: .raw),
            confidence: try? c.decodeIfPresent(SongOrigin.MatchConfidence.self, forKey: .confidence),
            alternatives: c.lenientList(.alternatives)
        )
    }
}

/// The web's `Candidate`: a catalog search result.
public struct WebCandidate: Codable, Sendable, Hashable {
    public var appleId: String
    public var title: String
    public var artist: String
    public var album: String?
    public var artwork: String?
    public var durationMs: Int?
    public var previewUrl: String?
    public var url: String?
    public var isrc: String?
    public var genre: String?
    public var releaseDate: String?
    public var explicit: Bool?

    public init(
        appleId: String,
        title: String,
        artist: String,
        album: String? = nil,
        artwork: String? = nil,
        durationMs: Int? = nil,
        previewUrl: String? = nil,
        url: String? = nil,
        isrc: String? = nil,
        genre: String? = nil,
        releaseDate: String? = nil,
        explicit: Bool? = nil
    ) {
        self.appleId = appleId
        self.title = title
        self.artist = artist
        self.album = album
        self.artwork = artwork
        self.durationMs = durationMs
        self.previewUrl = previewUrl
        self.url = url
        self.isrc = isrc
        self.genre = genre
        self.releaseDate = releaseDate
        self.explicit = explicit
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            appleId: try c.decode(String.self, forKey: .appleId),
            title: try c.decode(.title, default: ""),
            artist: try c.decode(.artist, default: ""),
            album: try? c.decodeIfPresent(String.self, forKey: .album),
            artwork: try? c.decodeIfPresent(String.self, forKey: .artwork),
            durationMs: c.lenientInt(.durationMs),
            previewUrl: try? c.decodeIfPresent(String.self, forKey: .previewUrl),
            url: try? c.decodeIfPresent(String.self, forKey: .url),
            isrc: try? c.decodeIfPresent(String.self, forKey: .isrc),
            genre: try? c.decodeIfPresent(String.self, forKey: .genre),
            releaseDate: try? c.decodeIfPresent(String.self, forKey: .releaseDate),
            explicit: try? c.decodeIfPresent(Bool.self, forKey: .explicit)
        )
    }
}

/// The web's `Link`. Its `ln:` ID is replaced by the deterministic transition ID on conversion.
public struct WebLink: Codable, Sendable, Hashable {
    public var id: String?
    public var from: String
    public var to: String
    public var kind: TransitionKind
    public var rating: Rating
    public var technique: Technique?
    public var bars: Int?
    /// Seconds into `from`.
    public var outAt: Double?
    /// Seconds into `to`.
    public var inAt: Double?
    public var notes: String?
    /// The web has idea, tested and played.
    public var status: TransitionStatus
    public var highlighted: Bool?
    /// Epoch milliseconds.
    public var createdAt: Double
    /// Epoch milliseconds.
    public var updatedAt: Double

    public init(
        id: String? = nil,
        from: String,
        to: String,
        kind: TransitionKind = .transition,
        rating: Rating = .unrated,
        technique: Technique? = nil,
        bars: Int? = nil,
        outAt: Double? = nil,
        inAt: Double? = nil,
        notes: String? = nil,
        status: TransitionStatus = .idea,
        highlighted: Bool? = nil,
        createdAt: Double,
        updatedAt: Double? = nil
    ) {
        self.id = id
        self.from = from
        self.to = to
        self.kind = kind
        self.rating = rating
        self.technique = technique
        self.bars = bars
        self.outAt = outAt
        self.inAt = inAt
        self.notes = notes
        self.status = status
        self.highlighted = highlighted
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let createdAt = try c.decode(.createdAt, default: 0.0)
        self.init(
            id: try? c.decodeIfPresent(String.self, forKey: .id),
            from: try c.decode(String.self, forKey: .from),
            to: try c.decode(String.self, forKey: .to),
            kind: (try? c.decodeIfPresent(TransitionKind.self, forKey: .kind)) ?? .transition,
            rating: (try? c.decodeIfPresent(Rating.self, forKey: .rating)) ?? .unrated,
            technique: try? c.decodeIfPresent(Technique.self, forKey: .technique),
            bars: c.lenientInt(.bars),
            outAt: try? c.decodeIfPresent(Double.self, forKey: .outAt),
            inAt: try? c.decodeIfPresent(Double.self, forKey: .inAt),
            notes: try? c.decodeIfPresent(String.self, forKey: .notes),
            status: (try? c.decodeIfPresent(TransitionStatus.self, forKey: .status)) ?? .idea,
            highlighted: try? c.decodeIfPresent(Bool.self, forKey: .highlighted),
            createdAt: createdAt,
            updatedAt: try c.decode(.updatedAt, default: createdAt)
        )
    }
}

/// The web's `DJSet`.
public struct WebSet: Codable, Sendable, Hashable {
    public var id: String
    public var name: String
    public var items: [WebSetItem]
    public var notes: String?
    /// Free text in the web; read as an ISO 8601 date when it is one.
    public var date: String?
    public var targetMinutes: Int?
    /// Epoch milliseconds.
    public var createdAt: Double
    /// Epoch milliseconds.
    public var updatedAt: Double

    public init(
        id: String,
        name: String,
        items: [WebSetItem] = [],
        notes: String? = nil,
        date: String? = nil,
        targetMinutes: Int? = nil,
        createdAt: Double,
        updatedAt: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.items = items
        self.notes = notes
        self.date = date
        self.targetMinutes = targetMinutes
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let createdAt = try c.decode(.createdAt, default: 0.0)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            name: try c.decode(.name, default: ""),
            items: try c.decode(.items, default: []),
            notes: try? c.decodeIfPresent(String.self, forKey: .notes),
            date: try? c.decodeIfPresent(String.self, forKey: .date),
            targetMinutes: c.lenientInt(.targetMinutes),
            createdAt: createdAt,
            updatedAt: try c.decode(.updatedAt, default: createdAt)
        )
    }
}

/// The web's `SetItem`.
public struct WebSetItem: Codable, Sendable, Hashable {
    public var id: String
    public var trackId: String
    public var note: String?

    public init(id: String, trackId: String, note: String? = nil) {
        self.id = id
        self.trackId = trackId
        self.note = note
    }
}

/// The web's `Idea`.
public struct WebIdea: Codable, Sendable, Hashable {
    public var id: String
    public var text: String
    public var kind: Idea.Kind
    /// Epoch milliseconds.
    public var createdAt: Double
    public var source: String?

    public init(id: String, text: String, kind: Idea.Kind, createdAt: Double, source: String? = nil) {
        self.id = id
        self.text = text
        self.kind = kind
        self.createdAt = createdAt
        self.source = source
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            text: try c.decode(.text, default: ""),
            kind: (try? c.decodeIfPresent(Idea.Kind.self, forKey: .kind)) ?? .note,
            createdAt: try c.decode(.createdAt, default: 0.0),
            source: try? c.decodeIfPresent(String.self, forKey: .source)
        )
    }
}

// MARK: - Forgiving reads

extension KeyedDecodingContainer {
    /// A whole number, from an integer or from a finite fractional number (rounded). Nil otherwise.
    func lenientInt(_ key: Key) -> Int? {
        if let whole = try? decodeIfPresent(Int.self, forKey: key) {
            return whole
        }
        guard let number = try? decodeIfPresent(Double.self, forKey: key), number.isFinite,
              abs(number) < Double(Int32.max) else { return nil }
        return Int(number.rounded())
    }

    /// The elements of a list that decode, skipping any that don't. Nil when the key is missing or isn't a list.
    func lenientList<Element: Decodable>(_ key: Key) -> [Element]? {
        guard let values = try? decodeIfPresent([Lenient<Element>].self, forKey: key) else { return nil }
        return values.compactMap(\.value)
    }
}

/// Decodes to nil instead of throwing, so one bad element doesn't sink a list.
private struct Lenient<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) throws {
        value = try? Value(from: decoder)
    }
}
