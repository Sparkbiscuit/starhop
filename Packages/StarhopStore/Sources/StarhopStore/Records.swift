import Foundation
import GRDB
import StarhopCore

// Rows to model values and back. The model types live in StarhopCore, which knows nothing of GRDB, so each
// table has a small record type here that wraps its model value and maps every column by hand.

// MARK: - Column coding

/// JSON columns use the backup's coders: sorted keys (the same value always writes the same text) and
/// epoch-millisecond dates.
enum ColumnJSON {
    static func text(_ value: some Encodable) throws -> String {
        String(decoding: try BackupJSON.makeEncoder(prettyPrinted: false).encode(value), as: UTF8.self)
    }

    static func textIfPresent(_ value: (some Encodable)?) throws -> String? {
        guard let value else { return nil }
        return try text(value)
    }

    static func value<T: Decodable>(_ type: T.Type, from text: String) throws -> T {
        try BackupJSON.makeDecoder().decode(type, from: Data(text.utf8))
    }
}

extension Row {
    func json<T: Decodable>(_ type: T.Type, _ column: String) throws -> T {
        try ColumnJSON.value(type, from: decode(String.self, forColumn: column))
    }

    func jsonIfPresent<T: Decodable>(_ type: T.Type, _ column: String) throws -> T? {
        guard let text = try decode(String?.self, forColumn: column) else { return nil }
        return try ColumnJSON.value(type, from: text)
    }

    func date(_ column: String) throws -> Date {
        EpochMilliseconds.date(try decode(Int64.self, forColumn: column))
    }

    func dateIfPresent(_ column: String) throws -> Date? {
        try decode(Int64?.self, forColumn: column).map(EpochMilliseconds.date)
    }

    /// An enum column. A raw value this build doesn't know, as a newer build might sync, reads as
    /// `fallback` rather than failing the whole fetch.
    func enumValue<T: RawRepresentable>(_ column: String, fallback: T) throws -> T where T.RawValue == String {
        T(rawValue: try decode(String.self, forColumn: column)) ?? fallback
    }

    func enumValueIfPresent<T: RawRepresentable>(_ column: String) throws -> T? where T.RawValue == String {
        try decode(String?.self, forColumn: column).flatMap(T.init(rawValue:))
    }
}

extension PersistenceContainer {
    /// Stores a date as whole epoch milliseconds.
    mutating func set(date: Date?, for column: String) {
        self[column] = date.map(EpochMilliseconds.milliseconds)
    }
}

/// The shared columns and filters.
enum StoreColumn {
    static let id = Column("id")
    static let deletedAt = Column("deletedAt")
    static let updatedAt = Column("updatedAt")
    static let v = Column("v")
}

// MARK: - Songs

struct SongRecord: FetchableRecord, PersistableRecord {
    static let databaseTableName = "song"

    var song: Song

    init(_ song: Song) {
        self.song = song
    }

    // Field by field rather than one initializer call, which is more than the type checker will take.
    init(row: Row) throws {
        var song = Song(
            id: try row.decode(String.self, forColumn: "id"),
            title: try row.decode(String.self, forColumn: "title"),
            artist: try row.decode(String.self, forColumn: "artist"),
            addedAt: try row.date("addedAt")
        )
        song.album = try row.decode(String.self, forColumn: "album")
        song.durationMs = try row.decode(Int?.self, forColumn: "durationMs")
        let durationSource: DurationSource? = try row.enumValueIfPresent("durationSource")
        song.durationSource = song.durationMs == nil ? nil : durationSource
        song.isrc = try row.decode(String?.self, forColumn: "isrc")
        song.appleMusicId = try row.decode(String?.self, forColumn: "appleMusicId")
        song.artworkURL = try row.decode(String?.self, forColumn: "artworkURL")
        song.previewURL = try row.decode(String?.self, forColumn: "previewURL")
        song.url = try row.decode(String?.self, forColumn: "url")
        song.genres = try row.json([String].self, "genres")
        song.releaseDate = try row.dateIfPresent("releaseDate")
        song.explicit = try row.decode(Bool.self, forColumn: "explicit")
        song.refs = try row.json(SongRefs.self, "refs")
        song.bpm = try row.jsonIfPresent(ResolvedValue<Double>.self, "bpm")
        song.key = try row.jsonIfPresent(ResolvedValue<MusicalKey>.self, "key")
        song.energy = try row.jsonIfPresent(ResolvedValue<Int>.self, "energy")
        song.bpmOverride = try row.decode(Double?.self, forColumn: "bpmOverride")
        song.keyOverride = try row.jsonIfPresent(MusicalKey.self, "keyOverride")
        song.energyOverride = try row.decode(Int?.self, forColumn: "energyOverride")
        song.rating = try row.decode(Int?.self, forColumn: "rating").map { Rating($0) }
        song.notes = try row.decode(String.self, forColumn: "notes")
        song.tags = try row.json([String].self, "tags")
        song.cues = try row.json(SongCues.self, "cues")
        song.origin = try row.jsonIfPresent(SongOrigin.self, "origin")
        song.updatedAt = try row.date("updatedAt")
        song.deletedAt = try row.dateIfPresent("deletedAt")
        self.song = song
    }

    func encode(to container: inout PersistenceContainer) throws {
        container["id"] = song.id
        container["title"] = song.title
        container["artist"] = song.artist
        container["album"] = song.album
        container["durationMs"] = song.durationMs
        container["durationSource"] = song.durationSource?.rawValue
        container["isrc"] = song.isrc
        container["appleMusicId"] = song.appleMusicId
        container["artworkURL"] = song.artworkURL
        container["previewURL"] = song.previewURL
        container["url"] = song.url
        container["genres"] = try ColumnJSON.text(song.genres)
        container.set(date: song.releaseDate, for: "releaseDate")
        container["explicit"] = song.explicit
        container["refs"] = try ColumnJSON.text(song.refs)
        container["bpm"] = try ColumnJSON.textIfPresent(song.bpm)
        container["key"] = try ColumnJSON.textIfPresent(song.key)
        container["energy"] = try ColumnJSON.textIfPresent(song.energy)
        container["bpmOverride"] = song.bpmOverride
        container["keyOverride"] = try ColumnJSON.textIfPresent(song.keyOverride)
        container["energyOverride"] = song.energyOverride
        container["rating"] = song.rating?.value
        container["notes"] = song.notes
        container["tags"] = try ColumnJSON.text(song.tags)
        container["cues"] = try ColumnJSON.text(song.cues)
        container["origin"] = try ColumnJSON.textIfPresent(song.origin)
        container.set(date: song.addedAt, for: "addedAt")
        container.set(date: song.updatedAt, for: "updatedAt")
        container.set(date: song.deletedAt, for: "deletedAt")
        container["v"] = StarhopSchema.recordVersion
    }
}

// MARK: - Transitions

struct TransitionRecord: FetchableRecord, PersistableRecord {
    static let databaseTableName = "transition"

    var transition: Transition

    init(_ transition: Transition) {
        self.transition = transition
    }

    /// The stored ID is the record name and wins, as when a transition is decoded from JSON.
    init(row: Row) throws {
        let from = try row.decode(String.self, forColumn: "from")
        let to = try row.decode(String.self, forColumn: "to")
        let kind: TransitionKind = try row.enumValue("kind", fallback: .transition)
        let technique: Technique? = try row.enumValueIfPresent("technique")
        let status: TransitionStatus = try row.enumValue("status", fallback: .idea)
        let source: TransitionSource = try row.enumValue("source", fallback: .manual)
        var stored = Transition(from: from, to: to, kind: kind, createdAt: try row.date("createdAt"))
        stored.rating = Rating(try row.decode(Int.self, forColumn: "rating"))
        stored.technique = technique
        stored.bars = try row.decode(Int?.self, forColumn: "bars")
        stored.outAt = try row.decode(Double?.self, forColumn: "outAt")
        stored.inAt = try row.decode(Double?.self, forColumn: "inAt")
        stored.notes = try row.decode(String.self, forColumn: "notes")
        stored.fromKey = try row.jsonIfPresent(MusicalKey.self, "fromKey")
        stored.toKey = try row.jsonIfPresent(MusicalKey.self, "toKey")
        stored.status = status
        stored.source = source
        stored.starred = try row.decode(Bool.self, forColumn: "starred")
        stored.updatedAt = try row.date("updatedAt")
        stored.deletedAt = try row.dateIfPresent("deletedAt")
        let id = try row.decode(String.self, forColumn: "id")
        transition = id == stored.id ? stored : try Self.transition(stored, id: id)
    }

    /// Rebuilds `transition` with a stored ID that differs from the derived one, through its Codable form,
    /// which keeps a stored ID as it is.
    private static func transition(_ transition: Transition, id: String) throws -> Transition {
        var object = try JSONSerialization.jsonObject(with: BackupJSON.makeEncoder(prettyPrinted: false).encode(transition)) as? [String: Any] ?? [:]
        object["id"] = id
        return try BackupJSON.makeDecoder().decode(Transition.self, from: JSONSerialization.data(withJSONObject: object))
    }

    func encode(to container: inout PersistenceContainer) throws {
        container["id"] = transition.id
        container["from"] = transition.from
        container["to"] = transition.to
        container["kind"] = transition.kind.rawValue
        container["rating"] = transition.rating.value
        container["technique"] = transition.technique?.rawValue
        container["bars"] = transition.bars
        container["outAt"] = transition.outAt
        container["inAt"] = transition.inAt
        container["notes"] = transition.notes
        container["fromKey"] = try ColumnJSON.textIfPresent(transition.fromKey)
        container["toKey"] = try ColumnJSON.textIfPresent(transition.toKey)
        container["status"] = transition.status.rawValue
        container["source"] = transition.source.rawValue
        container["starred"] = transition.starred
        container.set(date: transition.createdAt, for: "createdAt")
        container.set(date: transition.updatedAt, for: "updatedAt")
        container.set(date: transition.deletedAt, for: "deletedAt")
        container["v"] = StarhopSchema.recordVersion
    }
}

// MARK: - Sets and chains

struct SetlistRecord: FetchableRecord, PersistableRecord {
    static let databaseTableName = "setlist"

    var setlist: Setlist

    init(_ setlist: Setlist) {
        self.setlist = setlist
    }

    init(row: Row) throws {
        let kind: Setlist.Kind = try row.enumValue("kind", fallback: .set)
        var setlist = Setlist(
            id: try row.decode(String.self, forColumn: "id"),
            kind: kind,
            name: try row.decode(String.self, forColumn: "name"),
            createdAt: try row.date("createdAt")
        )
        setlist.notes = try row.decode(String.self, forColumn: "notes")
        setlist.venue = try row.decode(String.self, forColumn: "venue")
        setlist.date = try row.dateIfPresent("date")
        setlist.items = try row.json([SetItem].self, "items")
        setlist.energyShape = try row.jsonIfPresent([Double].self, "energyShape")
        setlist.targetMinutes = try row.decode(Int?.self, forColumn: "targetMinutes")
        setlist.updatedAt = try row.date("updatedAt")
        setlist.deletedAt = try row.dateIfPresent("deletedAt")
        self.setlist = setlist
    }

    func encode(to container: inout PersistenceContainer) throws {
        container["id"] = setlist.id
        container["kind"] = setlist.kind.rawValue
        container["name"] = setlist.name
        container["notes"] = setlist.notes
        container["venue"] = setlist.venue
        container.set(date: setlist.date, for: "date")
        container["items"] = try ColumnJSON.text(setlist.items)
        container["energyShape"] = try ColumnJSON.textIfPresent(setlist.energyShape)
        container["targetMinutes"] = setlist.targetMinutes
        container.set(date: setlist.createdAt, for: "createdAt")
        container.set(date: setlist.updatedAt, for: "updatedAt")
        container.set(date: setlist.deletedAt, for: "deletedAt")
        container["v"] = StarhopSchema.recordVersion
    }
}

// MARK: - Ideas

/// The `Idea` model has no `updatedAt` or `deletedAt`; sync needs both, so the record carries them.
struct IdeaRecord: FetchableRecord, PersistableRecord {
    static let databaseTableName = "idea"

    var idea: Idea
    var updatedAt: Date
    var deletedAt: Date?

    init(_ idea: Idea, updatedAt: Date? = nil, deletedAt: Date? = nil) {
        self.idea = idea
        self.updatedAt = updatedAt ?? idea.createdAt
        self.deletedAt = deletedAt
    }

    var isDeleted: Bool {
        deletedAt != nil
    }

    init(row: Row) throws {
        idea = Idea(
            id: try row.decode(forColumn: "id"),
            text: try row.decode(forColumn: "text"),
            kind: try row.enumValue("kind", fallback: Idea.Kind.note),
            source: try row.decode(forColumn: "source"),
            createdAt: try row.date("createdAt")
        )
        updatedAt = try row.date("updatedAt")
        deletedAt = try row.dateIfPresent("deletedAt")
    }

    func encode(to container: inout PersistenceContainer) throws {
        container["id"] = idea.id
        container["text"] = idea.text
        container["kind"] = idea.kind.rawValue
        container["source"] = idea.source
        container.set(date: idea.createdAt, for: "createdAt")
        container.set(date: updatedAt, for: "updatedAt")
        container.set(date: deletedAt, for: "deletedAt")
        container["v"] = StarhopSchema.recordVersion
    }
}

// MARK: - Synced settings

/// One row, `id` "settings", which is also its CloudKit record name.
struct SettingsRecord: FetchableRecord, PersistableRecord {
    static let databaseTableName = "syncedSettings"
    static let rowID = "settings"

    var settings: SyncedSettings
    var updatedAt: Date

    init(_ settings: SyncedSettings, updatedAt: Date) {
        self.settings = settings
        self.updatedAt = updatedAt
    }

    init(row: Row) throws {
        let lower: Double = try row.decode(forColumn: "tempoFoldLower")
        let upper: Double = try row.decode(forColumn: "tempoFoldUpper")
        // A range needs lower <= upper; anything else is corrupt, and the default stands in.
        let range = lower.isFinite && upper.isFinite && lower < upper ? lower..<upper : SyncedSettings.defaultTempoFoldRange
        settings = SyncedSettings(
            keyNotation: try row.enumValue("keyNotation", fallback: KeyNotation.camelot),
            tempoFoldRange: range,
            maxPitchPercent: try row.decode(forColumn: "maxPitchPercent"),
            assumesKeyLock: try row.decode(forColumn: "assumesKeyLock"),
            learnedMixCheckWeights: try row.jsonIfPresent([String: Double].self, "learnedMixCheckWeights"),
            allowsPreviewEstimates: try row.decode(forColumn: "allowsPreviewEstimates")
        )
        updatedAt = try row.date("updatedAt")
    }

    func encode(to container: inout PersistenceContainer) throws {
        container["id"] = Self.rowID
        container["keyNotation"] = settings.keyNotation.rawValue
        container["tempoFoldLower"] = settings.tempoFoldRange.lowerBound
        container["tempoFoldUpper"] = settings.tempoFoldRange.upperBound
        container["maxPitchPercent"] = settings.maxPitchPercent
        container["assumesKeyLock"] = settings.assumesKeyLock
        container["learnedMixCheckWeights"] = try ColumnJSON.textIfPresent(settings.learnedMixCheckWeights)
        container["allowsPreviewEstimates"] = settings.allowsPreviewEstimates
        container.set(date: updatedAt, for: "updatedAt")
        container.set(date: nil, for: "deletedAt")
        container["v"] = StarhopSchema.recordVersion
    }
}

// MARK: - Aliases

struct AliasRecord: FetchableRecord, PersistableRecord {
    static let databaseTableName = "songAlias"

    var alias: SongAlias
    var updatedAt: Date
    var deletedAt: Date?

    init(_ alias: SongAlias, updatedAt: Date? = nil, deletedAt: Date? = nil) {
        self.alias = alias
        self.updatedAt = updatedAt ?? alias.createdAt
        self.deletedAt = deletedAt
    }

    init(row: Row) throws {
        alias = SongAlias(
            oldID: try row.decode(forColumn: "oldID"),
            newID: try row.decode(forColumn: "newID"),
            createdAt: try row.date("createdAt")
        )
        updatedAt = try row.date("updatedAt")
        deletedAt = try row.dateIfPresent("deletedAt")
    }

    func encode(to container: inout PersistenceContainer) throws {
        container["oldID"] = alias.oldID
        container["newID"] = alias.newID
        container.set(date: alias.createdAt, for: "createdAt")
        container.set(date: updatedAt, for: "updatedAt")
        container.set(date: deletedAt, for: "deletedAt")
        container["v"] = StarhopSchema.recordVersion
    }
}
