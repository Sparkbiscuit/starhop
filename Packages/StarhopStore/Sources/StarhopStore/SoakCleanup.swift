import Foundation
import GRDB
import StarhopCore

/// The one-time cleanup after the iCloud sync soak of 2026-11-18 (docs/plans/sync.md, The soak). A Debug
/// build on Nick's iPhone was woken by a silent push with no launch arguments, opened his real library with
/// sync on, and merged the soak's iCloud zone into it. This takes out exactly what came in, once per library,
/// on every device: on a library that never had it, it finds nothing and only resets the sync bookkeeping.
///
/// - **What goes.** Matched by ID and a signature that never changes, never by title
///   (SoakCleanupRecords.swift): the soak's 28 songs (ID and `addedAt`), the 9 whole-file demo songs (ID and
///   their `addedAt`), the 251 songs the soak's djay import added (ID and that import's `addedAt`, to the
///   millisecond: the same IDs with another `addedAt` are the library's own djay songs, as on the Mac, and
///   stay), the soak's 16 transitions and 3 sets (ID and `createdAt`), and its 6 ideas (ID and
///   `createdAt`). A song re-keyed since (the Apple Music backfill moves a placeholder to its `am:` ID) is
///   followed through its alias. Then, as `LibraryEditor.deleteSongs` does, every transition touching a song
///   that goes and every slot holding one in a set that stays, plus the aliases and local file rows naming
///   one.
/// - **What stays.** Everything else, the djay import's gap fills on the library's own songs included, and
///   the settings.
/// - **How.** Gone outright, not tombstoned, in one transaction with no undo step. A tombstone would go up
///   as a delete at the first iCloud sign-in and take the Mac's own djay songs, which share these IDs, with
///   it. The sync bookkeeping is reset to a never-synced library's (`syncState`'s one row back to its
///   defaults, `syncPending` and `syncRecord` emptied): it named the Development environment's records, and a
///   first sign-in marks every record pending anyway (`SyncCoordinator`), so nothing is lost. It runs as the
///   library opens, before sync starts (`LibraryModel.openDefault`), so a Release build that syncs never
///   reads the old bookkeeping.
/// - **Safety.** A full backup (`.starhop.json`, every live record) is written first, only when something
///   is to go; if it can't be written, nothing changes and the next launch tries again. The marker that it
///   ran is a row in the library itself (`oneTimeJob`), so a copied or restored library carries its own
///   answer.
public enum SoakCleanup {
    /// The marker's name in `oneTimeJob`.
    public static let jobID = "syncSoakCleanup-2026-11-18"

    /// What a run removed, or would.
    public struct Counts: Sendable, Hashable {
        public var songs = 0
        public var transitions = 0
        public var setlists = 0
        public var ideas = 0
        /// Slots taken out of sets that stay.
        public var slots = 0
        /// Sets that stay but lost slots.
        public var setlistsChanged = 0
        public var aliases = 0
        public var localFiles = 0

        public init() {}

        /// Records removed: songs, transitions, sets and ideas.
        public var records: Int { songs + transitions + setlists + ideas }

        public var isEmpty: Bool {
            records == 0 && slots == 0 && aliases == 0 && localFiles == 0
        }

        /// One line for the log.
        public var summary: String {
            "\(songs) songs, \(transitions) transitions, \(setlists) sets, \(ideas) ideas, \(slots) set slots from "
                + "\(setlistsChanged) other sets, \(aliases) aliases, \(localFiles) local file rows"
        }
    }

    public enum Outcome: Sendable, Hashable {
        /// It ran on this library before.
        case alreadyDone
        /// Nothing of the soak's here: the sync bookkeeping was reset and the marker set, with no backup.
        case nothingToRemove
        /// Removed `counts`, after writing the backup at `backup`.
        case cleaned(Counts, backup: URL)
        /// The backup couldn't be written, so nothing changed. The next launch tries again.
        case backupFailed(String)
    }

    /// What's still to go, plus the marker.
    struct Plan {
        var songIDs: Set<String> = []
        var transitionIDs: Set<String> = []
        var setlistIDs: Set<String> = []
        var ideaIDs: Set<String> = []

        var isEmpty: Bool {
            songIDs.isEmpty && transitionIDs.isEmpty && setlistIDs.isEmpty && ideaIDs.isEmpty
        }
    }

    /// Whether it has run on this library.
    public static func hasRun(_ db: Database) throws -> Bool {
        try Bool.fetchOne(db, sql: "SELECT 1 FROM oneTimeJob WHERE id = ?", arguments: [jobID]) ?? false
    }

    /// Runs it on `database` unless it ran there before: writes the backup into `backupFolder` as
    /// `backupName` (replacing a file of that name, as a run the backup outlived wrote it), then removes and
    /// resets in one transaction. Nothing else should be using the library meanwhile: the app runs it as the
    /// library opens, before anything reads it.
    /// - Parameter writeBackup: writes the backup's bytes; the tests stand in a failing one.
    /// - Throws: only a database error in the removal, which rolls it back whole (the backup stays).
    public static func run(
        on database: StarhopDatabase, backupFolder: URL, backupName: String, at date: Date = Date(),
        writeBackup: (Data, URL) throws -> Void = { data, url in try data.write(to: url, options: .atomic) }
    ) throws -> Outcome {
        let (done, plan) = try database.reader.read { db in (try hasRun(db), try Self.plan(db)) }
        if done { return .alreadyDone }

        if plan.isEmpty {
            try database.writer.write { db in
                try resetSyncBookkeeping(db)
                try markDone(db, at: date)
            }
            return .nothingToRemove
        }

        let backup = backupFolder.appending(path: backupName, directoryHint: .notDirectory)
        do {
            let data = try database.exporter.exportData(exportedAt: date)
            try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
            try writeBackup(data, backup)
        } catch {
            return .backupFailed(String(describing: error))
        }

        let counts = try database.writer.write { db in
            // Planned again inside the transaction, so what goes is what's there as it goes.
            let counts = try remove(Self.plan(db), db, at: date)
            try resetSyncBookkeeping(db)
            try markDone(db, at: date)
            return counts
        }
        return .cleaned(counts, backup: backup)
    }

    // MARK: - Finding it

    /// Every record of the soak's still in the library, live or tombstoned, by ID and signature.
    static func plan(_ db: Database) throws -> Plan {
        var plan = Plan()

        // Songs: each listed ID with its own `addedAt`, and wherever an alias moved it since.
        var expected: [String: Int64] = soakSongs
        for id in debugFileSongs { expected[id] = debugFileAddedAt }
        for id in djaySongs { expected[id] = djayAddedAt }
        var frontier = Array(expected.keys)
        while !frontier.isEmpty {
            let moves = try Row.fetchAll(
                db, sql: "SELECT oldID, newID FROM songAlias WHERE oldID IN (\(placeholders(frontier.count)))",
                arguments: StatementArguments(frontier)
            )
            frontier = []
            for move in moves {
                let old: String = move["oldID"], new: String = move["newID"]
                guard expected[new] == nil, let addedAt = expected[old] else { continue }
                expected[new] = addedAt
                frontier.append(new)
            }
        }
        for (id, addedAt) in try rows(db, table: "song", dateColumn: "addedAt", ids: Array(expected.keys))
        where expected[id] == addedAt {
            plan.songIDs.insert(id)
        }

        for (id, createdAt) in try rows(db, table: "transition", dateColumn: "createdAt", ids: Array(soakTransitions.keys))
        where soakTransitions[id] == createdAt {
            plan.transitionIDs.insert(id)
        }
        // Every transition touching a song that goes, as deleting the song does.
        if !plan.songIDs.isEmpty {
            let songs = Array(plan.songIDs)
            let touching = try String.fetchAll(
                db,
                sql: #"SELECT id FROM "transition" WHERE "from" IN (\#(placeholders(songs.count))) OR "to" IN (\#(placeholders(songs.count)))"#,
                arguments: StatementArguments(songs + songs)
            )
            plan.transitionIDs.formUnion(touching)
        }

        let sets = try Row.fetchAll(
            db, sql: "SELECT id, createdAt, name FROM setlist WHERE id IN (\(placeholders(soakSetlists.count)))",
            arguments: StatementArguments(Array(soakSetlists.keys))
        )
        for row in sets {
            let id: String = row["id"], createdAt: Int64 = row["createdAt"], name: String = row["name"]
            if soakSetlists[id] == createdAt, name.hasPrefix("Soak Set r1") { plan.setlistIDs.insert(id) }
        }

        let ideas = try Row.fetchAll(
            db, sql: "SELECT id, createdAt, text FROM idea WHERE id IN (\(placeholders(soakIdeas.count)))",
            arguments: StatementArguments(Array(soakIdeas.keys))
        )
        for row in ideas {
            let id: String = row["id"], createdAt: Int64 = row["createdAt"], text: String = row["text"]
            if soakIdeas[id] == createdAt, text.hasPrefix("Soak r1: ") { plan.ideaIDs.insert(id) }
        }
        return plan
    }

    /// `id` and an integer date column for the rows of `table` with one of `ids`.
    private static func rows(_ db: Database, table: String, dateColumn: String, ids: [String]) throws -> [(String, Int64)] {
        guard !ids.isEmpty else { return [] }
        return try Row.fetchAll(
            db, sql: #"SELECT id, "\#(dateColumn)" AS date FROM "\#(table)" WHERE id IN (\#(placeholders(ids.count)))"#,
            arguments: StatementArguments(ids)
        ).map { ($0["id"], $0["date"]) }
    }

    private static func placeholders(_ count: Int) -> String {
        Array(repeating: "?", count: count).joined(separator: ", ")
    }

    // MARK: - Removing it

    private static func remove(_ plan: Plan, _ db: Database, at date: Date) throws -> Counts {
        var counts = Counts()
        let songs = Array(plan.songIDs)

        // Slots in the sets that stay, live ones, as deleting the songs does; the set is stamped as changed.
        if !plan.songIDs.isEmpty {
            for setlist in try SetlistRepository.live.fetchAll(db).map(\.setlist) where !plan.setlistIDs.contains(setlist.id) {
                let removal = setlist.removingSongs(plan.songIDs)
                guard !removal.removed.isEmpty else { continue }
                var changed = removal.setlist
                changed.updatedAt = date
                try SetlistRecord(changed).save(db)
                counts.slots += removal.removed.count
                counts.setlistsChanged += 1
            }
        }

        counts.transitions = try deleteRows(db, table: "transition", column: "id", ids: Array(plan.transitionIDs))
        counts.setlists = try deleteRows(db, table: "setlist", column: "id", ids: Array(plan.setlistIDs))
        counts.ideas = try deleteRows(db, table: "idea", column: "id", ids: Array(plan.ideaIDs))
        counts.aliases = try deleteRows(db, table: "songAlias", column: "oldID", ids: songs)
            + deleteRows(db, table: "songAlias", column: "newID", ids: songs)
        counts.localFiles = try deleteRows(db, table: "localFile", column: "songID", ids: songs)
        counts.songs = try deleteRows(db, table: "song", column: "id", ids: songs)
        return counts
    }

    private static func deleteRows(_ db: Database, table: String, column: String, ids: [String]) throws -> Int {
        guard !ids.isEmpty else { return 0 }
        try db.execute(
            sql: #"DELETE FROM "\#(table)" WHERE "\#(column)" IN (\#(placeholders(ids.count)))"#,
            arguments: StatementArguments(ids)
        )
        return db.changesCount
    }

    /// The sync bookkeeping back to a never-synced library's: v4's one state row with its defaults, no pending
    /// changes and no server copies.
    static func resetSyncBookkeeping(_ db: Database) throws {
        try db.execute(sql: "DELETE FROM \(SyncTables.pending)")
        try db.execute(sql: "DELETE FROM \(SyncTables.record)")
        try db.execute(sql: "DELETE FROM \(SyncTables.state)")
        try db.execute(sql: "INSERT INTO \(SyncTables.state) (id) VALUES (?)", arguments: [SyncTables.stateRowID])
    }

    private static func markDone(_ db: Database, at date: Date) throws {
        try db.execute(
            sql: "INSERT OR REPLACE INTO oneTimeJob (id, doneAt) VALUES (?, ?)",
            arguments: [jobID, EpochMilliseconds.milliseconds(date)]
        )
    }
}

extension StarhopSchema {
    /// v7 (2026-11-19): `oneTimeJob`, the one-time jobs that have run on this library, by name, with when
    /// (`SoakCleanup`). Local only: no sync triggers, no record type, never in a backup. It touches no
    /// library row.
    static func addOneTimeJobs(_ db: Database) throws {
        try db.create(table: "oneTimeJob") { t in
            t.primaryKey("id", .text)
            t.column("doneAt", .integer).notNull()
        }
    }
}
