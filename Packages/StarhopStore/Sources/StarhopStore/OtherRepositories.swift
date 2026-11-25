import Foundation
import GRDB
import StarhopCore

// MARK: - Sets and chains

/// Sets and chains: reads, writes and observable requests. Every read skips tombstoned sets.
public struct SetlistRepository: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    /// Every live set and chain, most recently changed first, as the web lists them.
    public static func all(_ db: Database) throws -> [Setlist] {
        try live.order(StoreColumn.updatedAt.desc, StoreColumn.id).fetchAll(db).map(\.setlist)
    }

    public static func setlist(_ db: Database, id: String) throws -> Setlist? {
        try live.filter(key: id).fetchOne(db)?.setlist
    }

    public static func count(_ db: Database) throws -> Int {
        try live.fetchCount(db)
    }

    static var live: QueryInterfaceRequest<SetlistRecord> {
        SetlistRecord.filter(StoreColumn.deletedAt == nil)
    }

    /// Live sets with a slot holding `songID`.
    static func containing(_ db: Database, songID: String) throws -> [Setlist] {
        try SetlistRecord.fetchAll(db, sql: """
            SELECT * FROM setlist
            WHERE deletedAt IS NULL
              AND EXISTS (SELECT 1 FROM json_each(setlist.items) WHERE json_extract(json_each.value, '$.songID') = ?)
            """, arguments: [songID]).map(\.setlist)
    }

    static func row(_ db: Database, id: String) throws -> Setlist? {
        try SetlistRecord.fetchOne(db, key: id)?.setlist
    }

    public func observeAll() -> ValueObservation<ValueReducers.Fetch<[Setlist]>> {
        ValueObservation.tracking(Self.all)
    }

    public func observeSetlist(id: String) -> ValueObservation<ValueReducers.Fetch<Setlist?>> {
        ValueObservation.tracking { db in try Self.setlist(db, id: id) }
    }

    public func all() throws -> [Setlist] {
        try writer.read(Self.all)
    }

    public func setlist(id: String) throws -> Setlist? {
        try writer.read { db in try Self.setlist(db, id: id) }
    }

    public func count() throws -> Int {
        try writer.read(Self.count)
    }

    public func save(_ setlist: Setlist) throws {
        try writer.write { db in try SetlistRecord(setlist).save(db) }
    }

    @discardableResult
    public func delete(id: String, at date: Date = Date()) throws -> Bool {
        try writer.write { db in
            let stamp = EpochMilliseconds.milliseconds(date)
            return try Self.live.filter(key: id).updateAll(
                db, StoreColumn.deletedAt.set(to: stamp), StoreColumn.updatedAt.set(to: stamp),
                StoreColumn.v.set(to: StarhopSchema.recordVersion)
            ) > 0
        }
    }
}

// MARK: - Ideas

/// Ideas: lines from notes that aren't songs yet. Every read skips tombstoned ideas.
public struct IdeaRepository: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    /// Every live idea, oldest first.
    public static func all(_ db: Database) throws -> [Idea] {
        try live.order(Column("createdAt"), StoreColumn.id).fetchAll(db).map(\.idea)
    }

    public static func count(_ db: Database) throws -> Int {
        try live.fetchCount(db)
    }

    static var live: QueryInterfaceRequest<IdeaRecord> {
        IdeaRecord.filter(StoreColumn.deletedAt == nil)
    }

    public func observeAll() -> ValueObservation<ValueReducers.Fetch<[Idea]>> {
        ValueObservation.tracking(Self.all)
    }

    public func all() throws -> [Idea] {
        try writer.read(Self.all)
    }

    public func count() throws -> Int {
        try writer.read(Self.count)
    }

    /// Inserts or replaces the idea, stamped as changed at `date`.
    public func save(_ idea: Idea, at date: Date = Date()) throws {
        try writer.write { db in try IdeaRecord(idea, updatedAt: date).save(db) }
    }

    @discardableResult
    public func delete(id: String, at date: Date = Date()) throws -> Bool {
        try writer.write { db in
            let stamp = EpochMilliseconds.milliseconds(date)
            return try Self.live.filter(key: id).updateAll(
                db, StoreColumn.deletedAt.set(to: stamp), StoreColumn.updatedAt.set(to: stamp),
                StoreColumn.v.set(to: StarhopSchema.recordVersion)
            ) > 0
        }
    }
}

// MARK: - Synced settings

/// The settings that sync: one row, defaults until the first save.
public struct SettingsRepository: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    public static func settings(_ db: Database) throws -> SyncedSettings {
        try SettingsRecord.fetchOne(db, key: SettingsRecord.rowID)?.settings ?? SyncedSettings()
    }

    public func observe() -> ValueObservation<ValueReducers.Fetch<SyncedSettings>> {
        ValueObservation.tracking(Self.settings)
    }

    public func settings() throws -> SyncedSettings {
        try writer.read(Self.settings)
    }

    public func save(_ settings: SyncedSettings, at date: Date = Date()) throws {
        try writer.write { db in try SettingsRecord(settings, updatedAt: date).save(db) }
    }

    /// Settings' tempo range (`TempoFold.presets`): saves it and moves the analyzer's stored tempos from the
    /// range stored before to this one (`TempoFold.refold(_:from:to:)`), in one transaction, so a quit or a
    /// crash part way leaves the old range with the old tempos, never the new range with half of them moved.
    /// The old range is read inside the write, so two quick picks apply in the order they commit. A doubled
    /// reading above the old range stays where the new one can read it too; everything else outside the new
    /// range folds into it, so picking the old range again puts those back. The settings' `updatedAt` moves
    /// only when the range does; picking the range in force moves nothing the analyzer could have read.
    /// - Returns: the IDs of the songs whose tempo moved.
    @discardableResult
    public func setTempoFoldRange(_ range: Range<Double>, at date: Date = Date()) throws -> [String] {
        try writer.write { db in
            var settings = try Self.settings(db)
            let old = settings.tempoFoldRange
            if old != range {
                settings.tempoFoldRange = range
                try SettingsRecord(settings, updatedAt: EpochMilliseconds.normalized(date)).save(db)
            }
            return try SongRepository.refoldAnalyzerTempos(db, from: old, to: range, at: date)
        }
    }
}

// MARK: - Aliases

/// The aliases re-keyed songs leave behind (`SongAlias`).
public struct SongAliasRepository: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    /// Every live alias, by old ID.
    public static func all(_ db: Database) throws -> [SongAlias] {
        try live.order(Column("oldID")).fetchAll(db).map(\.alias)
    }

    /// A lookup over every live alias.
    public static func map(_ db: Database) throws -> SongAliasMap {
        SongAliasMap(try all(db))
    }

    static var live: QueryInterfaceRequest<AliasRecord> {
        AliasRecord.filter(StoreColumn.deletedAt == nil)
    }

    public func all() throws -> [SongAlias] {
        try writer.read(Self.all)
    }

    /// The ID a song lives under now, following aliases.
    public func resolve(_ id: String) throws -> String {
        try writer.read { db in try Self.map(db).resolve(id) }
    }

    /// Records a move. Earlier aliases that pointed at the old ID now point at the new one, so lookups
    /// stay one hop; an alias that would point at itself is retired, and so is any alias away from the new
    /// ID, which is a live song again.
    static func record(_ db: Database, _ alias: SongAlias, at date: Date) throws {
        guard alias.oldID != alias.newID else { return }
        let stamp = EpochMilliseconds.milliseconds(date)
        let version = StarhopSchema.recordVersion
        let oldID = Column("oldID"), newID = Column("newID")

        try live.filter(newID == alias.oldID).updateAll(
            db, newID.set(to: alias.newID), StoreColumn.updatedAt.set(to: stamp), StoreColumn.v.set(to: version)
        )
        try live.filter(oldID == newID || oldID == alias.newID).updateAll(
            db, StoreColumn.deletedAt.set(to: stamp), StoreColumn.updatedAt.set(to: stamp), StoreColumn.v.set(to: version)
        )
        try AliasRecord(alias, updatedAt: date).save(db)
    }

    static func row(_ db: Database, oldID: String) throws -> AliasRecord? {
        try AliasRecord.fetchOne(db, key: oldID)
    }
}
