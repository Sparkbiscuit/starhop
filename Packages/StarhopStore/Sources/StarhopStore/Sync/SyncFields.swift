import Foundation
import GRDB
import StarhopCore
import Synchronization

/// One field's value, as a CloudKit record stores it.
///
/// Every column of a synced table is a field of the same name, with the column's storage as its type:
/// INTEGER as a 64-bit integer (dates are epoch milliseconds, booleans 0 or 1), REAL as a double, TEXT as a
/// string (the JSON columns too: refs, cues, the resolved values, set items), BLOB as bytes. `null` is a
/// field with no value; CloudKit doesn't tell an empty field from a missing one, and neither does this.
public enum SyncValue: Sendable, Hashable {
    case int(Int64)
    case double(Double)
    case string(String)
    case bytes(Data)
    case null

    init(_ value: DatabaseValue) {
        switch value.storage {
        case .null: self = .null
        case let .int64(int): self = .int(int)
        case let .double(double): self = .double(double)
        case let .string(string): self = .string(string)
        case let .blob(data): self = .bytes(data)
        }
    }

    var databaseValue: DatabaseValue {
        switch self {
        case let .int(int): int.databaseValue
        case let .double(double): double.databaseValue
        case let .string(string): string.databaseValue
        case let .bytes(data): data.databaseValue
        case .null: .null
        }
    }
}

/// A record's fields by name. A missing name and `.null` mean the same: no value.
public typealias SyncFields = [String: SyncValue]

extension SyncValue: Codable {
    private enum Key: String, CodingKey {
        case i, d, s, b
    }

    public init(from decoder: any Decoder) throws {
        if let single = try? decoder.singleValueContainer(), single.decodeNil() {
            self = .null
            return
        }
        let c = try decoder.container(keyedBy: Key.self)
        if let int = try c.decodeIfPresent(Int64.self, forKey: .i) {
            self = .int(int)
        } else if let double = try c.decodeIfPresent(Double.self, forKey: .d) {
            self = .double(double)
        } else if let string = try c.decodeIfPresent(String.self, forKey: .s) {
            self = .string(string)
        } else if let data = try c.decodeIfPresent(Data.self, forKey: .b) {
            self = .bytes(data)
        } else {
            self = .null
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .null:
            var c = encoder.singleValueContainer()
            try c.encodeNil()
        case let .int(int):
            var c = encoder.container(keyedBy: Key.self)
            try c.encode(int, forKey: .i)
        case let .double(double):
            var c = encoder.container(keyedBy: Key.self)
            try c.encode(double, forKey: .d)
        case let .string(string):
            var c = encoder.container(keyedBy: Key.self)
            try c.encode(string, forKey: .s)
        case let .bytes(data):
            var c = encoder.container(keyedBy: Key.self)
            try c.encode(data, forKey: .b)
        }
    }
}

enum SyncFieldsJSON {
    static func text(_ fields: SyncFields) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(fields), as: UTF8.self)
    }

    static func fields(_ text: String) throws -> SyncFields {
        try JSONDecoder().decode(SyncFields.self, from: Data(text.utf8))
    }
}

/// Why a record couldn't become a row.
public enum SyncMappingError: Error, Sendable, Hashable {
    /// A field the table needs, with no default, is missing.
    case missingField(type: SyncRecordType, field: String)
    /// A field's value doesn't read as its column's type (a JSON field that isn't JSON, say).
    case unreadable(type: SyncRecordType, recordName: String)
}

// MARK: - Record mapping

/// Rows to fields and back, for every synced type.
///
/// **The mapping is the table.** Each column is a field of the same name (`StarhopSchema`: column names
/// are the model's field names and the synced field names), so a column a later migration adds becomes a
/// field with no mapping code. What keeps that safe once CloudKit's schema is in Production, which only
/// ever adds:
/// - Name a field once; never rename one, never change its type or what it means. To change a meaning, add
///   a field and raise `StarhopSchema.recordVersion`, which every record carries as `v`.
/// - A field this build doesn't know is ignored on the way in and never written on the way out, so the
///   server keeps it for the builds that know it (only changed fields are sent; `SyncStore`).
/// - A field a record lacks (written by an older build) reads as the column's default, or as nil.
/// - A column that must stay on one device goes in `SyncRecordType.localOnlyColumns`.
protocol SyncedRecord: FetchableRecord, PersistableRecord, Equatable {
    static var syncType: SyncRecordType { get }
    /// The primary key: the record's ID.
    var syncID: String { get }
    var syncUpdatedAt: Date { get set }
    var syncDeletedAt: Date? { get set }
    /// A record with nothing set, the base of a three-way merge when this device has never synced the
    /// record (`SyncMerge`).
    static func blank(id: String) -> Self
}

extension SyncedRecord {
    /// The record's fields: every column but the local-only ones.
    func syncFields() throws -> SyncFields {
        let local = Self.syncType.localOnlyColumns
        var fields: SyncFields = [:]
        for (column, value) in try databaseDictionary where !local.contains(column) {
            fields[column] = SyncValue(value)
        }
        return fields
    }

    /// The row `fields` make, value for value as they came: a missing field takes its column's default (or
    /// nil), and the key comes from `id` when the fields don't carry it.
    ///
    /// Raw, so a value this build can't represent survives in the row: an enum case a newer build added
    /// reads through the model as its fallback (`Row.enumValue(_:fallback:)`, `ValueSource.reading(_:)`),
    /// but the text stays, and the same row reads right once the app is updated.
    static func rawRow(_ fields: SyncFields, id: String, _ db: Database) throws -> [String: DatabaseValue] {
        var values: [String: DatabaseValue] = [:]
        for column in try SyncColumns.columns(of: syncType, db) {
            if let value = fields[column.name], value != .null {
                values[column.name] = value.databaseValue
            } else if column.name == syncType.keyColumn {
                values[column.name] = id.databaseValue
            } else if let fallback = column.fallback {
                values[column.name] = fallback
            } else if column.isNotNull {
                throw SyncMappingError.missingField(type: syncType, field: column.name)
            } else {
                values[column.name] = .null
            }
        }
        return values
    }

    /// The record for `fields`, as this build reads it (`rawRow`).
    static func decode(_ fields: SyncFields, id: String, _ db: Database) throws -> Self {
        try Self(row: Row(try rawRow(fields, id: id, db)))
    }

    /// The fields as a round trip through the model leaves them: what this build would store and send.
    static func normalized(_ fields: SyncFields, id: String, _ db: Database) throws -> SyncFields {
        try decode(fields, id: id, db).syncFields()
    }

    /// The row with `id` as stored, synced columns only; nil when there's none.
    static func storedRow(id: String, _ db: Database) throws -> [String: DatabaseValue]? {
        let columns = try SyncColumns.columns(of: syncType, db).map(\.name)
        let list = columns.map { "\"\($0)\"" }.joined(separator: ", ")
        guard let row = try Row.fetchOne(
            db, sql: "SELECT \(list) FROM \"\(syncType.table)\" WHERE \"\(syncType.keyColumn)\" = ?", arguments: [id]
        ) else { return nil }
        return Dictionary(uniqueKeysWithValues: columns.map { ($0, row[$0] as DatabaseValue) })
    }

    /// Writes `values` as the row, inserting it or updating it in place. Columns `values` lacks (a
    /// local-only one) keep what they had.
    static func writeRow(_ values: [String: DatabaseValue], _ db: Database) throws {
        let columns = try SyncColumns.columns(of: syncType, db).map(\.name).filter { values[$0] != nil }
        let key = syncType.keyColumn
        let list = columns.map { "\"\($0)\"" }.joined(separator: ", ")
        let marks = Array(repeating: "?", count: columns.count).joined(separator: ", ")
        let updates = columns.filter { $0 != key }.map { "\"\($0)\" = excluded.\"\($0)\"" }.joined(separator: ", ")
        try db.execute(
            sql: """
                INSERT INTO "\(syncType.table)" (\(list)) VALUES (\(marks))
                ON CONFLICT("\(key)") DO UPDATE SET \(updates)
                """,
            arguments: StatementArguments(columns.map { values[$0]! })
        )
    }
}

/// A synced table's columns, read from the schema once per table.
struct SyncColumns {
    struct Column: Sendable {
        var name: String
        var isNotNull: Bool
        /// The column's default, evaluated; nil when it has none.
        var fallback: DatabaseValue?
    }

    private static let cache = Mutex<[SyncRecordType: [Column]]>([:])

    static func columns(of type: SyncRecordType, _ db: Database) throws -> [Column] {
        if let cached = cache.withLock({ $0[type] }) { return cached }
        let local = type.localOnlyColumns
        let columns = try db.columns(in: type.table).filter { !local.contains($0.name) }.map { info in
            Column(
                name: info.name,
                isNotNull: info.isNotNull,
                fallback: try info.defaultValueSQL.flatMap { sql in try DatabaseValue.fetchOne(db, sql: "SELECT \(sql)") }
            )
        }
        cache.withLock { $0[type] = columns }
        return columns
    }
}

// MARK: - The six types

// Equality by hand: Swift synthesizes it only in the file that declares the type (Records.swift).

extension SongRecord: Equatable, SyncedRecord {
    static func == (lhs: SongRecord, rhs: SongRecord) -> Bool {
        lhs.song == rhs.song
    }

    static let syncType = SyncRecordType.song
    var syncID: String { song.id }
    var syncUpdatedAt: Date {
        get { song.updatedAt }
        set { song.updatedAt = newValue }
    }
    var syncDeletedAt: Date? {
        get { song.deletedAt }
        set { song.deletedAt = newValue }
    }

    static func blank(id: String) -> SongRecord {
        SongRecord(Song(id: id, title: "", artist: "", addedAt: .distantPast))
    }
}

extension TransitionRecord: Equatable, SyncedRecord {
    static func == (lhs: TransitionRecord, rhs: TransitionRecord) -> Bool {
        lhs.transition == rhs.transition
    }

    static let syncType = SyncRecordType.transition
    var syncID: String { transition.id }
    var syncUpdatedAt: Date {
        get { transition.updatedAt }
        set { transition.updatedAt = newValue }
    }
    var syncDeletedAt: Date? {
        get { transition.deletedAt }
        set { transition.deletedAt = newValue }
    }

    /// Its ends and kind don't matter: they're part of the ID, so a merge never touches them.
    static func blank(id: String) -> TransitionRecord {
        TransitionRecord(Transition(from: "", to: "", createdAt: .distantPast))
    }
}

extension SetlistRecord: Equatable, SyncedRecord {
    static func == (lhs: SetlistRecord, rhs: SetlistRecord) -> Bool {
        lhs.setlist == rhs.setlist
    }

    static let syncType = SyncRecordType.setlist
    var syncID: String { setlist.id }
    var syncUpdatedAt: Date {
        get { setlist.updatedAt }
        set { setlist.updatedAt = newValue }
    }
    var syncDeletedAt: Date? {
        get { setlist.deletedAt }
        set { setlist.deletedAt = newValue }
    }

    static func blank(id: String) -> SetlistRecord {
        SetlistRecord(Setlist(id: id, name: "", createdAt: .distantPast))
    }
}

extension IdeaRecord: Equatable, SyncedRecord {
    static func == (lhs: IdeaRecord, rhs: IdeaRecord) -> Bool {
        lhs.idea == rhs.idea && lhs.updatedAt == rhs.updatedAt && lhs.deletedAt == rhs.deletedAt
    }

    static let syncType = SyncRecordType.idea
    var syncID: String { idea.id }
    var syncUpdatedAt: Date {
        get { updatedAt }
        set { updatedAt = newValue }
    }
    var syncDeletedAt: Date? {
        get { deletedAt }
        set { deletedAt = newValue }
    }

    static func blank(id: String) -> IdeaRecord {
        IdeaRecord(Idea(id: id, text: "", kind: .note, createdAt: .distantPast))
    }
}

extension SettingsRecord: Equatable, SyncedRecord {
    static func == (lhs: SettingsRecord, rhs: SettingsRecord) -> Bool {
        lhs.settings == rhs.settings && lhs.updatedAt == rhs.updatedAt
    }

    static let syncType = SyncRecordType.settings
    var syncID: String { Self.rowID }
    var syncUpdatedAt: Date {
        get { updatedAt }
        set { updatedAt = newValue }
    }
    /// Settings are never deleted.
    var syncDeletedAt: Date? {
        get { nil }
        set {}
    }

    /// The defaults: what a device that never saved settings has.
    static func blank(id: String) -> SettingsRecord {
        SettingsRecord(SyncedSettings(), updatedAt: .distantPast)
    }
}

extension AliasRecord: Equatable, SyncedRecord {
    static func == (lhs: AliasRecord, rhs: AliasRecord) -> Bool {
        lhs.alias == rhs.alias && lhs.updatedAt == rhs.updatedAt && lhs.deletedAt == rhs.deletedAt
    }

    static let syncType = SyncRecordType.alias
    var syncID: String { alias.oldID }
    var syncUpdatedAt: Date {
        get { updatedAt }
        set { updatedAt = newValue }
    }
    var syncDeletedAt: Date? {
        get { deletedAt }
        set { deletedAt = newValue }
    }

    static func blank(id: String) -> AliasRecord {
        AliasRecord(SongAlias(oldID: id, newID: "", createdAt: .distantPast))
    }
}

extension SyncRecordType {
    var recordClass: any SyncedRecord.Type {
        switch self {
        case .song: SongRecord.self
        case .transition: TransitionRecord.self
        case .setlist: SetlistRecord.self
        case .idea: IdeaRecord.self
        case .settings: SettingsRecord.self
        case .alias: AliasRecord.self
        }
    }
}
