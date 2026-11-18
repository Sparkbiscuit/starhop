import GRDB

/// v4 (2026-11-17): iCloud sync's bookkeeping. Three local tables that never sync, and triggers that mark
/// every change to a synced row. No library row changes, `updatedAt` included.
///
/// - `syncPending`: one row per record with a local change CloudKit hasn't taken yet: `save` (inserted or
///   updated, a tombstone included) or `delete` (the row is gone, which only a purge does). `seq` rises with
///   every change, so a save that was in flight when the row changed again doesn't clear the newer change.
/// - `syncRecord`: per record, the server's last copy as this device knows it: CloudKit's system fields
///   (the change tag) and the field values (`base`), which the three-way merge starts from. Also the
///   record's type and ID by name.
/// - `syncState`: one row: the engine's saved state, the iCloud account the library last synced with, a
///   pause waiting on the person, a flag to fetch everything again after a failed apply, and
///   `applyingRemote`, set only inside the transaction that writes what came from iCloud, so those writes
///   aren't marked as local changes and never echo back.
///
/// The triggers catch every writer (`LibraryEditor`, the importers, the analyzer, the repositories) without
/// any of them knowing about sync, in the same transaction as the edit: a small indexed insert per row.
extension StarhopSchema {
    static func addSyncTracking(_ db: Database) throws {
        try db.create(table: SyncTables.state) { t in
            t.primaryKey("id", .text)
            t.column("applyingRemote", .boolean).notNull().defaults(to: false)
            t.column("engineState", .blob)
            t.column("accountID", .text)
            t.column("paused", .text)
            // Set when applying a fetch failed: the next start fetches everything again.
            t.column("refetch", .boolean).notNull().defaults(to: false)
        }
        try db.execute(sql: "INSERT INTO \(SyncTables.state) (id) VALUES (?)", arguments: [SyncTables.stateRowID])

        try db.create(table: SyncTables.pending) { t in
            t.autoIncrementedPrimaryKey("seq")
            t.column("recordType", .text).notNull()
            t.column("localID", .text).notNull()
            t.column("change", .text).notNull()
            t.uniqueKey(["recordType", "localID"])
        }

        try db.create(table: SyncTables.record) { t in
            t.primaryKey("recordName", .text)
            t.column("recordType", .text).notNull()
            t.column("localID", .text).notNull()
            t.column("systemFields", .blob)
            t.column("base", .text)
            t.uniqueKey(["recordType", "localID"])
        }

        for type in SyncRecordType.allCases {
            try createTriggers(for: type, db)
        }
    }

    /// After an insert, an update or a delete on `type`'s table, unless iCloud's changes are being applied:
    /// the record's pending change becomes the latest, with a new `seq`. A delete then insert, rather than
    /// an upsert, so the outer statement's conflict policy (an `INSERT OR IGNORE` somewhere) can't stop it.
    static func createTriggers(for type: SyncRecordType, _ db: Database) throws {
        let table = type.table, key = type.keyColumn, kind = type.rawValue
        let tracking = """
            COALESCE((SELECT applyingRemote FROM \(SyncTables.state) WHERE id = '\(SyncTables.stateRowID)'), 0) = 0
            """
        func mark(_ row: String, _ change: SyncChangeKind) -> String {
            """
            DELETE FROM \(SyncTables.pending) WHERE recordType = '\(kind)' AND localID = \(row)."\(key)";
            INSERT INTO \(SyncTables.pending) (recordType, localID, change) VALUES ('\(kind)', \(row)."\(key)", '\(change.rawValue)');
            """
        }
        try db.execute(sql: """
            CREATE TRIGGER "syncTrack_\(table)_insert" AFTER INSERT ON "\(table)" WHEN \(tracking)
            BEGIN
            \(mark("NEW", .save))
            END;
            CREATE TRIGGER "syncTrack_\(table)_update" AFTER UPDATE ON "\(table)" WHEN \(tracking)
            BEGIN
            DELETE FROM \(SyncTables.pending)
                WHERE recordType = '\(kind)' AND localID = OLD."\(key)" AND OLD."\(key)" IS NOT NEW."\(key)";
            INSERT INTO \(SyncTables.pending) (recordType, localID, change)
                SELECT '\(kind)', OLD."\(key)", '\(SyncChangeKind.delete.rawValue)' WHERE OLD."\(key)" IS NOT NEW."\(key)";
            \(mark("NEW", .save))
            END;
            CREATE TRIGGER "syncTrack_\(table)_delete" AFTER DELETE ON "\(table)" WHEN \(tracking)
            BEGIN
            \(mark("OLD", .delete))
            END;
            """)
    }
}

/// The sync tables' names. Local only: none of them ever syncs.
enum SyncTables {
    static let pending = "syncPending"
    static let record = "syncRecord"
    static let state = "syncState"
    static let stateRowID = "engine"
}

/// What a pending change asks CloudKit to do.
enum SyncChangeKind: String, Sendable, Hashable {
    /// Save the row as it is now: new, edited or tombstoned.
    case save
    /// Delete the record: the row is gone (purged).
    case delete
}
