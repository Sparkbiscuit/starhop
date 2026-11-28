import Foundation
import GRDB
import StarhopCore

/// A record on its way to or from iCloud, in plain values: no CloudKit types, so everything that decides
/// what syncs runs in tests without iCloud. `CloudSyncEngine` turns these into `CKRecord`s and back.
public struct SyncRecord: Sendable, Hashable {
    /// The CloudKit record type (`SyncRecordType.rawValue`), kept as text so a type from a newer build
    /// passes through rather than failing.
    public var recordType: String
    public var recordName: String
    /// Going out: only the fields that changed since the server's last copy (`.null` clears one). Coming
    /// in: every field the record has.
    public var fields: SyncFields
    /// CloudKit's system fields (the change tag), archived. Opaque here; nil for a record the server
    /// doesn't have yet, as far as this device knows.
    public var systemFields: Data?

    public init(recordType: String, recordName: String, fields: SyncFields, systemFields: Data? = nil) {
        self.recordType = recordType
        self.recordName = recordName
        self.fields = fields
        self.systemFields = systemFields
    }
}

/// A change waiting for CloudKit, by record name: what `CKSyncEngine.PendingRecordZoneChange` holds.
public enum SyncPendingChange: Sendable, Hashable {
    case save(String)
    case delete(String)

    public var recordName: String {
        switch self {
        case let .save(name), let .delete(name): name
        }
    }

    /// The other kind of change for the same record, which this one replaces.
    var opposite: SyncPendingChange {
        switch self {
        case let .save(name): .delete(name)
        case let .delete(name): .save(name)
        }
    }
}

/// A record deleted from iCloud, as the engine reports it.
public struct SyncRecordDeletion: Sendable, Hashable {
    public var recordName: String
    public var recordType: String

    public init(recordName: String, recordType: String) {
        self.recordName = recordName
        self.recordType = recordType
    }
}

/// Why sync is waiting on the person, kept across launches.
public enum SyncPause: Sendable, Hashable {
    /// The iCloud account changed since this library last synced. The app asks whether to keep the library
    /// on this device (and merge it into the new account) or remove it; until then nothing syncs.
    case accountChanged(newAccountID: String)
    /// Starhop's data was deleted from iCloud (Settings, or the zone was purged). The library stays here;
    /// the app asks before uploading it again.
    case iCloudDataDeleted
}

/// The database side of sync: the pending changes, the server's last copies, applying what iCloud sends,
/// merging conflicts, the purge, and the account's bookkeeping. Every call is one transaction.
///
/// Local edits need nothing from here: the v4 triggers mark them (`StarhopSchema.addSyncTracking`). What
/// comes from iCloud is written with `syncState.applyingRemote` set, so it's never marked and never echoes
/// back; a merge whose result differs from the server's copy is marked by hand, so it goes up.
public struct SyncStore: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    /// How long a tombstone is kept: 30 days (docs/spec/data-model.md).
    public static let tombstoneWindow: TimeInterval = 30 * 24 * 60 * 60

    // MARK: - Pending changes

    /// One pending change, with its record's name.
    struct Pending: Sendable, Hashable {
        var seq: Int64
        var type: SyncRecordType
        var localID: String
        var kind: SyncChangeKind
        var recordName: String

        var change: SyncPendingChange {
            kind == .save ? .save(recordName) : .delete(recordName)
        }
    }

    /// The pending changes made after `seq` (all of them for 0), oldest first. Remembers each record's
    /// name, so the engine can ask for a record by name later.
    func pending(after seq: Int64 = 0) throws -> [Pending] {
        try writer.write { db in
            let rows = try Row.fetchAll(
                db, sql: "SELECT seq, recordType, localID, change FROM \(SyncTables.pending) WHERE seq > ? ORDER BY seq",
                arguments: [seq]
            )
            return try rows.compactMap { row -> Pending? in
                guard let type = SyncRecordType(rawValue: row["recordType"]),
                      let kind = SyncChangeKind(rawValue: row["change"])
                else { return nil }
                let localID: String = row["localID"]
                let name = try Self.rememberName(type, localID, db)
                return Pending(seq: row["seq"], type: type, localID: localID, kind: kind, recordName: name)
            }
        }
    }

    /// The number of records with a change iCloud hasn't taken yet.
    public func pendingCount() throws -> Int {
        try writer.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(SyncTables.pending)") ?? 0 }
    }

    /// Marks every row of every synced table as a pending save: the first upload to an account, or after
    /// iCloud lost the zone. Pending deletes of rows already gone stay.
    func markEverythingPending() throws {
        try writer.write { db in
            for type in SyncRecordType.allCases {
                let key = "\"\(type.keyColumn)\""
                try db.execute(sql: """
                    DELETE FROM \(SyncTables.pending)
                    WHERE recordType = ? AND localID IN (SELECT \(key) FROM "\(type.table)")
                    """, arguments: [type.rawValue])
                try db.execute(sql: """
                    INSERT INTO \(SyncTables.pending) (recordType, localID, change)
                    SELECT ?, \(key), ? FROM "\(type.table)" ORDER BY rowid
                    """, arguments: [type.rawValue, SyncChangeKind.save.rawValue])
            }
        }
    }

    // MARK: - Sending

    /// What goes up for a pending save, and what to remember about it until CloudKit answers.
    struct Outgoing: Sendable {
        /// The record with only the fields that changed since the server's copy (all of them for a record
        /// the server doesn't have).
        var record: SyncRecord
        /// The pending change it carries; a later edit has a higher one.
        var seq: Int64
        /// Every field as sent, which becomes the server's copy once the save lands.
        var fields: SyncFields
    }

    /// The record to save for `recordName`, or nil when there's nothing to send: no pending save (a merge
    /// already settled it), the row is gone, or it doesn't differ from the server's copy (then the pending
    /// change is dropped).
    func outgoing(recordName: String) throws -> Outgoing? {
        try writer.write { db in
            guard let known = try Self.known(recordName, db),
                  let pending = try Self.pendingRow(known.type, known.localID, db), pending.kind == .save,
                  let record = try known.type.recordClass.fetchSynced(db, id: known.localID)
            else { return nil }
            let fields = try record.syncFields()
            var changed: SyncFields
            if known.systemFields != nil, let base = known.base {
                changed = fields.filter { base[$0.key] ?? .null != $0.value }
                for key in base.keys where fields[key] == nil {
                    changed[key] = .null
                }
                if changed.isEmpty {
                    try Self.clearPending(known.type, known.localID, upTo: pending.seq, db)
                    return nil
                }
            } else {
                changed = fields.filter { $0.value != .null }
            }
            let out = SyncRecord(
                recordType: known.type.rawValue, recordName: recordName, fields: changed, systemFields: known.systemFields
            )
            return Outgoing(record: out, seq: pending.seq, fields: fields)
        }
    }

    /// A save that landed: the record, its new change tag, and what this run sent in it (nil when this run
    /// didn't build it).
    typealias Saved = (recordName: String, systemFields: Data?, sent: (seq: Int64, fields: SyncFields)?)

    /// A save landed: the server's copy is now what was sent. Clears the pending change it carried.
    /// - Returns: true when the record changed again since, so it still needs sending.
    @discardableResult
    func didSave(recordName: String, systemFields: Data?, sent: (seq: Int64, fields: SyncFields)?) throws -> Bool {
        try writer.write { db in try Self.landSave(recordName: recordName, systemFields: systemFields, sent: sent, db) }
    }

    /// A send's saves that landed, in one transaction, so the `syncPending` observers fire once per send
    /// rather than once per record.
    /// - Returns: the names of the records that changed again since, in order, so they still need sending.
    func didSave(_ saves: [Saved]) throws -> [String] {
        guard !saves.isEmpty else { return [] }
        return try writer.write { db in
            try saves.filter { save in
                try Self.landSave(recordName: save.recordName, systemFields: save.systemFields, sent: save.sent, db)
            }.map(\.recordName)
        }
    }

    private static func landSave(
        recordName: String, systemFields: Data?, sent: (seq: Int64, fields: SyncFields)?, _ db: Database
    ) throws -> Bool {
        guard let known = try Self.known(recordName, db) else { return false }
        if let sent {
            try db.execute(
                sql: "UPDATE \(SyncTables.record) SET systemFields = ?, base = ? WHERE recordName = ?",
                arguments: [systemFields, try SyncFieldsJSON.text(sent.fields), recordName]
            )
            try Self.clearPending(known.type, known.localID, upTo: sent.seq, db)
        } else {
            // A save this run didn't build (a relaunch while it was in flight): keep the new change tag
            // and leave the pending change, which is sent again against it.
            try db.execute(
                sql: "UPDATE \(SyncTables.record) SET systemFields = ? WHERE recordName = ?",
                arguments: [systemFields, recordName]
            )
        }
        return try Self.pendingRow(known.type, known.localID, db) != nil
    }

    /// A delete landed, or the record was already gone. Forgets the server's copy, and the pending delete.
    func didDelete(recordName: String) throws {
        try writer.write { db in
            guard let known = try Self.known(recordName, db) else { return }
            try db.execute(
                sql: "DELETE FROM \(SyncTables.pending) WHERE recordType = ? AND localID = ? AND change = ?",
                arguments: [known.type.rawValue, known.localID, SyncChangeKind.delete.rawValue]
            )
            try Self.forgetServerCopy(recordName, db)
        }
    }

    /// The server no longer has the record (or its zone): the next save creates it afresh, with every field.
    func forgetServerRecord(recordName: String) throws {
        try writer.write { db in try Self.forgetServerCopy(recordName, db) }
    }

    // MARK: - Receiving

    /// What applying iCloud's changes did.
    struct ApplyReport: Sendable, Hashable {
        /// Records whose merge differs from iCloud's copy: marked pending, to go up.
        var needsSend: [String] = []
        /// Pending deletes cancelled because iCloud has the record live again (added again elsewhere).
        var cancelledDeletes: [String] = []
        /// Records applied as they came, merged or removed.
        var applied = 0
        var merged = 0
        var removed = 0
        /// Records this build couldn't read (an unknown type, or a field it needs missing), by name.
        var skipped: [String] = []
    }

    /// Applies records iCloud sent (a fetch, or the server's copy in a conflict) and deletions, in one
    /// transaction, then follows aliases and folds duplicate songs (`SyncRepairs`).
    ///
    /// For each record:
    /// - No row here: it's written as it came.
    /// - A row with no pending change: iCloud's copy replaces it. This device had nothing iCloud lacks.
    /// - A row with a pending save: the two are merged (`SyncMerge`) against the server's last copy. If the
    ///   result is iCloud's copy, the pending change is done; otherwise the result is marked to go up.
    /// - A pending delete (a purge here): a live copy from iCloud cancels it, since someone added the record
    ///   again; a tombstone leaves it to go ahead.
    ///
    /// For each deletion (another device purged a tombstone): the row goes, unless it's live and has a
    /// pending save or changed inside the tombstone window, when it's sent again as a new record.
    ///
    /// Rows from iCloud are written as the fields came (`SyncedRecord.rawRow`), so an enum case a newer
    /// build added stays in the row; merges, comparisons and the base use this build's reading of them.
    @discardableResult
    func apply(
        _ records: [SyncRecord], deletions: [SyncRecordDeletion] = [], context: SyncMergeContext
    ) throws -> ApplyReport {
        try writer.write { db in
            var report = ApplyReport()
            try Self.setApplyingRemote(true, db)
            let ordered = records.enumerated().sorted { a, b in
                let ta = SyncRecordType(rawValue: a.element.recordType)?.applyOrder ?? .max
                let tb = SyncRecordType(rawValue: b.element.recordType)?.applyOrder ?? .max
                return (ta, a.offset) < (tb, b.offset)
            }.map(\.element)
            var touchedSongs: Set<String> = []
            for record in ordered {
                guard let type = SyncRecordType(rawValue: record.recordType) else {
                    report.skipped.append(record.recordName)
                    continue
                }
                do {
                    let id = try Self.applyRecord(record, type: type, type.recordClass, db, context: context, report: &report)
                    if type == .song, let id { touchedSongs.insert(id) }
                } catch is SyncMappingError {
                    report.skipped.append(record.recordName)
                }
            }
            for deletion in deletions {
                try Self.applyDeletion(deletion, db, now: context.now(), report: &report)
            }
            try Self.setApplyingRemote(false, db)
            // Repairs are this device's own edits: tracked, so they sync like any other.
            if !records.isEmpty {
                try SyncRepairs.run(db, touchedSongs: touchedSongs, at: context.now())
            }
            return report
        }
    }

    private static func applyRecord<Record: SyncedRecord>(
        _ incoming: SyncRecord, type: SyncRecordType, _ recordType: Record.Type, _ db: Database,
        context: SyncMergeContext, report: inout ApplyReport
    ) throws -> String? {
        let name = incoming.recordName
        let known = try Self.known(name, db)
        guard let id = incoming.fields[type.keyColumn]?.stringValue ?? known?.localID else {
            throw SyncMappingError.missingField(type: type, field: type.keyColumn)
        }
        // iCloud's copy as it came (raw, so a case this build doesn't know survives in the row), and as this
        // build reads it (the model, with fallbacks). The model's reading is what merges and compares, and
        // the base, so a value this build can't represent never counts as changed and never goes back up.
        let raw: [String: DatabaseValue]
        let server: Record
        do {
            raw = try Record.rawRow(incoming.fields, id: id, db)
            server = try Record(row: Row(raw))
        } catch let error as SyncMappingError {
            throw error
        } catch {
            // Skipped rather than failing the batch; a later save of the record brings a readable copy.
            throw SyncMappingError.unreadable(type: type, recordName: name)
        }
        let serverFields = try server.syncFields()
        // A last copy this build can't read is as good as none: the merge starts from a blank record.
        let base = known?.base.flatMap { try? Record.decode($0, id: id, db) }
        let local = try Record.fetchOne(db, key: Record.key(id))
        let stored = try Record.storedRow(id: id, db)
        let pending = try pendingRow(type, id, db)

        // Whatever happens next, this is now the server's copy as this device knows it.
        try rememberName(type, id, db)
        try db.execute(
            sql: "UPDATE \(SyncTables.record) SET systemFields = ?, base = ? WHERE recordName = ?",
            arguments: [incoming.systemFields, try SyncFieldsJSON.text(serverFields), name]
        )

        if let pending, pending.kind == .delete {
            if server.syncDeletedAt == nil {
                // Added again somewhere since this device purged it: the purge is off.
                try clearPending(type, id, upTo: .max, db)
                report.cancelledDeletes.append(name)
                try Record.writeRow(raw, db)
                report.applied += 1
            }
            return id
        }
        guard let local, pending != nil else {
            // Nothing here iCloud lacks: take its copy as it came, unless the row already is that.
            if stored != raw {
                try Record.writeRow(raw, db)
            }
            report.applied += 1
            return id
        }

        let outcome = SyncMerge.merge(local: local, server: server, base: base, context: context)
        let mergedFields = try outcome.record.syncFields()
        // Where the merge kept iCloud's value, keep it raw too.
        var row = try outcome.record.databaseDictionary
        for (column, value) in mergedFields where serverFields[column] == value {
            row[column] = raw[column]
        }
        if stored != row {
            try Record.writeRow(row, db)
        }
        report.merged += 1
        if mergedFields == serverFields {
            try clearPending(type, id, upTo: .max, db)
        } else {
            try markPending(type, id, .save, db)
            report.needsSend.append(name)
        }
        for copy in outcome.copies {
            try copy.save(db)
            try markPending(type, copy.syncID, .save, db)
            report.needsSend.append(try rememberName(type, copy.syncID, db))
        }
        return id
    }

    private static func applyDeletion(
        _ deletion: SyncRecordDeletion, _ db: Database, now: Date, report: inout ApplyReport
    ) throws {
        guard let known = try known(deletion.recordName, db) else { return }
        let recordClass = known.type.recordClass
        let local = try recordClass.fetchSynced(db, id: known.localID)
        let pending = try pendingRow(known.type, known.localID, db)
        // Only a purge deletes a record, and only a tombstone older than the window. A live copy here that
        // changed inside the window is later than that tombstone (an edit, or the record added again while
        // the purge was on its way): it goes up again as a new record.
        let window = now.addingTimeInterval(-tombstoneWindow)
        if let local, local.syncDeletedAt == nil, pending?.kind == .save || local.syncUpdatedAt > window {
            try forgetServerCopy(deletion.recordName, db)
            try markPending(known.type, known.localID, .save, db)
            report.needsSend.append(deletion.recordName)
            return
        }
        if local != nil {
            try recordClass.deleteSynced(db, id: known.localID)
            report.removed += 1
        }
        try clearPending(known.type, known.localID, upTo: .max, db)
        try db.execute(sql: "DELETE FROM \(SyncTables.record) WHERE recordName = ?", arguments: [deletion.recordName])
    }

    // MARK: - The purge

    /// Removes tombstones older than the window, here and in iCloud.
    ///
    /// Only tombstones with no pending change are purged, so iCloud has each one before it goes. One that
    /// iCloud has (this device saved or received it) is deleted here and marked as a pending delete, so the
    /// record goes from iCloud too; one iCloud never had just goes. Run it right after a fetch, so a record
    /// someone added again since is already here and isn't a tombstone any more.
    /// - Returns: how many rows went.
    @discardableResult
    func purgeTombstones(before cutoff: Date) throws -> Int {
        let stamp = EpochMilliseconds.milliseconds(cutoff)
        return try writer.write { db in
            try Self.setApplyingRemote(true, db)
            var count = 0
            for type in SyncRecordType.allCases where type != .settings {
                let key = "\"\(type.keyColumn)\""
                let ids = try String.fetchAll(db, sql: """
                    SELECT t.\(key) FROM "\(type.table)" t
                    WHERE t.deletedAt IS NOT NULL AND t.deletedAt < ?
                      AND NOT EXISTS (SELECT 1 FROM \(SyncTables.pending) p WHERE p.recordType = ? AND p.localID = t.\(key))
                    """, arguments: [stamp, type.rawValue])
                for id in ids {
                    try type.recordClass.deleteSynced(db, id: id)
                    let name = SyncRecordName.make(type, id: id)
                    let onServer = try Bool.fetchOne(
                        db, sql: "SELECT systemFields IS NOT NULL FROM \(SyncTables.record) WHERE recordName = ?", arguments: [name]
                    ) ?? false
                    if onServer {
                        try Self.markPending(type, id, .delete, db)
                    } else {
                        try db.execute(sql: "DELETE FROM \(SyncTables.record) WHERE recordName = ?", arguments: [name])
                    }
                    count += 1
                }
            }
            try Self.setApplyingRemote(false, db)
            return count
        }
    }

    // MARK: - Accounts and the engine's state

    /// Forgets the change tags and the engine's state, keeping the library and its pending changes: a
    /// sign-out, a lost zone, a failed apply. Every record then goes up whole, as new.
    ///
    /// The last copies (the merge bases) stay unless `keepingBases` is false. They're still the common
    /// ancestor for the same account, so when everything goes up again and meets the other device's edits,
    /// only real changes count; without them a stale rating, a deleted note line or a removed tag would come
    /// back. Only a different account clears them: its records share no history with these.
    func forgetServerState(keepingBases: Bool = true) throws {
        try writer.write { db in
            try db.execute(sql: "UPDATE \(SyncTables.record) SET systemFields = NULL\(keepingBases ? "" : ", base = NULL")")
            try db.execute(sql: "UPDATE \(SyncTables.state) SET engineState = NULL WHERE id = ?", arguments: [SyncTables.stateRowID])
        }
    }

    /// Whether the next start must fetch everything: applying a fetch failed, and the engine had already
    /// counted it delivered.
    func needsRefetch() throws -> Bool {
        try writer.read { db in
            try Bool.fetchOne(db, sql: "SELECT refetch FROM \(SyncTables.state) WHERE id = ?", arguments: [SyncTables.stateRowID]) ?? false
        }
    }

    func setNeedsRefetch(_ on: Bool) throws {
        try writer.write { db in
            try db.execute(sql: "UPDATE \(SyncTables.state) SET refetch = ? WHERE id = ?", arguments: [on, SyncTables.stateRowID])
        }
    }

    /// Removes the whole library from this device without syncing the removal: the person chose to remove
    /// it after switching iCloud accounts. iCloud's copy, in the old account, is untouched.
    func removeLocalLibrary() throws {
        try writer.write { db in
            try Self.setApplyingRemote(true, db)
            for type in SyncRecordType.allCases {
                try db.execute(sql: "DELETE FROM \"\(type.table)\"")
            }
            try db.execute(sql: "DELETE FROM \(SyncTables.pending)")
            try db.execute(sql: "DELETE FROM \(SyncTables.record)")
            try Self.setApplyingRemote(false, db)
        }
    }

    /// The engine's saved state (`CKSyncEngine.State.Serialization`, encoded), if any.
    func engineState() throws -> Data? {
        try writer.read { db in
            try Data.fetchOne(db, sql: "SELECT engineState FROM \(SyncTables.state) WHERE id = ?", arguments: [SyncTables.stateRowID])
        }
    }

    func saveEngineState(_ data: Data?) throws {
        try writer.write { db in
            try db.execute(sql: "UPDATE \(SyncTables.state) SET engineState = ? WHERE id = ?", arguments: [data, SyncTables.stateRowID])
        }
    }

    /// The iCloud account (its user record name) this library last synced with.
    func accountID() throws -> String? {
        try writer.read { db in
            try String.fetchOne(db, sql: "SELECT accountID FROM \(SyncTables.state) WHERE id = ?", arguments: [SyncTables.stateRowID])
        }
    }

    func setAccountID(_ id: String?) throws {
        try writer.write { db in
            try db.execute(sql: "UPDATE \(SyncTables.state) SET accountID = ? WHERE id = ?", arguments: [id, SyncTables.stateRowID])
        }
    }

    func pause() throws -> SyncPause? {
        try writer.read { db in
            guard let text = try String.fetchOne(
                db, sql: "SELECT paused FROM \(SyncTables.state) WHERE id = ?", arguments: [SyncTables.stateRowID]
            ) else { return nil }
            if text == "iCloudDataDeleted" { return .iCloudDataDeleted }
            if text.hasPrefix("accountChanged:") { return .accountChanged(newAccountID: String(text.dropFirst("accountChanged:".count))) }
            return nil
        }
    }

    func setPause(_ pause: SyncPause?) throws {
        let text: String? = switch pause {
        case nil: nil
        case .iCloudDataDeleted: "iCloudDataDeleted"
        case let .accountChanged(id): "accountChanged:" + id
        }
        try writer.write { db in
            try db.execute(sql: "UPDATE \(SyncTables.state) SET paused = ? WHERE id = ?", arguments: [text, SyncTables.stateRowID])
        }
    }

    // MARK: - Helpers

    struct Known {
        var type: SyncRecordType
        var localID: String
        var systemFields: Data?
        var base: SyncFields?
    }

    /// What this device knows about the record `name`: its type and ID, and the server's last copy.
    static func known(_ name: String, _ db: Database) throws -> Known? {
        guard let row = try Row.fetchOne(
            db, sql: "SELECT recordType, localID, systemFields, base FROM \(SyncTables.record) WHERE recordName = ?", arguments: [name]
        ), let type = SyncRecordType(rawValue: row["recordType"]) else { return nil }
        let base: String? = row["base"]
        return Known(type: type, localID: row["localID"], systemFields: row["systemFields"], base: try base.map(SyncFieldsJSON.fields))
    }

    /// The record's name, remembered with its type and ID.
    @discardableResult
    static func rememberName(_ type: SyncRecordType, _ localID: String, _ db: Database) throws -> String {
        let name = SyncRecordName.make(type, id: localID)
        try db.execute(
            sql: "INSERT OR IGNORE INTO \(SyncTables.record) (recordName, recordType, localID) VALUES (?, ?, ?)",
            arguments: [name, type.rawValue, localID]
        )
        return name
    }

    static func pendingRow(_ type: SyncRecordType, _ localID: String, _ db: Database) throws -> (seq: Int64, kind: SyncChangeKind)? {
        guard let row = try Row.fetchOne(
            db, sql: "SELECT seq, change FROM \(SyncTables.pending) WHERE recordType = ? AND localID = ?",
            arguments: [type.rawValue, localID]
        ), let kind = SyncChangeKind(rawValue: row["change"]) else { return nil }
        return (row["seq"], kind)
    }

    /// Marks a change by hand, with a new `seq`: for writes made while `applyingRemote` is set.
    static func markPending(_ type: SyncRecordType, _ localID: String, _ kind: SyncChangeKind, _ db: Database) throws {
        try db.execute(
            sql: "DELETE FROM \(SyncTables.pending) WHERE recordType = ? AND localID = ?", arguments: [type.rawValue, localID]
        )
        try db.execute(
            sql: "INSERT INTO \(SyncTables.pending) (recordType, localID, change) VALUES (?, ?, ?)",
            arguments: [type.rawValue, localID, kind.rawValue]
        )
        try rememberName(type, localID, db)
    }

    static func clearPending(_ type: SyncRecordType, _ localID: String, upTo seq: Int64, _ db: Database) throws {
        try db.execute(
            sql: "DELETE FROM \(SyncTables.pending) WHERE recordType = ? AND localID = ? AND seq <= ?",
            arguments: [type.rawValue, localID, seq]
        )
    }

    /// Forgets one record's change tag, so it goes up whole, as new. Its last copy stays as the base for
    /// merging with whatever another device saved meanwhile.
    static func forgetServerCopy(_ name: String, _ db: Database) throws {
        try db.execute(sql: "UPDATE \(SyncTables.record) SET systemFields = NULL WHERE recordName = ?", arguments: [name])
    }

    static func setApplyingRemote(_ on: Bool, _ db: Database) throws {
        try db.execute(
            sql: "UPDATE \(SyncTables.state) SET applyingRemote = ? WHERE id = ?", arguments: [on, SyncTables.stateRowID]
        )
    }
}

extension SyncValue {
    var stringValue: String? {
        if case let .string(string) = self { string } else { nil }
    }
}

extension SyncedRecord {
    static func key(_ id: String) -> [String: (any DatabaseValueConvertible)?] {
        [syncType.keyColumn: id]
    }

    /// The row with `id`, tombstoned or not.
    static func fetchSynced(_ db: Database, id: String) throws -> (any SyncedRecord)? {
        try fetchOne(db, key: key(id))
    }

    static func deleteSynced(_ db: Database, id: String) throws {
        _ = try deleteOne(db, key: key(id))
    }
}

extension StarhopDatabase {
    /// Sync's side of the database. The app reaches it through `SyncCoordinator`.
    public var sync: SyncStore {
        SyncStore(writer)
    }
}
