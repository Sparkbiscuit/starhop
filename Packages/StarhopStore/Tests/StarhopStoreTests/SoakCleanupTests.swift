import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

/// The one-time cleanup after the sync soak (`SoakCleanup`): exactly the soak's records go, by ID and
/// signature, with their transitions and set slots; everything else stays, the Mac's own djay songs that
/// share the soak import's IDs included.
@Suite("Soak cleanup: what the 2026-11-18 sync soak left in a library")
struct SoakCleanupTests {
    static func at(_ milliseconds: Int64) -> Date {
        EpochMilliseconds.date(milliseconds)
    }

    /// The library's own songs, added before the soak.
    static let own = at(1_794_774_150_000)
    static let runDate = at(1_795_100_000_000)

    static func song(_ id: String, _ title: String, addedAt: Date, deleted: Date? = nil) -> Song {
        var song = Song(id: id, title: title, artist: "Artist", addedAt: addedAt)
        song.deletedAt = deleted
        return song
    }

    static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-soak-cleanup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A djay import's song ID from the soak's list, `am:` or `local:`.
    static func djayID(_ prefix: String, _ index: Int = 0) -> String {
        SoakCleanup.djaySongs.filter { $0.hasPrefix(prefix) }[index]
    }

    struct Library {
        let database: StarhopDatabase
        let djayGoes = SoakCleanupTests.djayID("am:", 0)
        let djayStays = SoakCleanupTests.djayID("am:", 1)
        let djayMoved = SoakCleanupTests.djayID("local:", 0)
        let movedTo = "am:777000001"
        let ownSet = "set-friday"
    }

    /// A library that merged the soak's zone, with the library's own records around it: some sharing an ID
    /// or a title with the soak's, none sharing a signature.
    static func mergedLibrary() throws -> Library {
        let library = Library(database: try StarhopDatabase.inMemory())
        let database = library.database
        let djay = at(SoakCleanup.djayAddedAt)
        let songs = [
            song("am:1", "Ritual", addedAt: own),
            song("am:2", "Saving Up", addedAt: own),
            // The soak's djay import: one as it came, one the Apple Music backfill re-keyed since (the old row a
            // tombstone, an alias to the new).
            song(library.djayGoes, "Djay Song", addedAt: djay),
            song(library.djayMoved, "Djay Placeholder", addedAt: djay, deleted: runDate.addingTimeInterval(-60)),
            song(library.movedTo, "Djay Placeholder", addedAt: djay),
            // The same ID from the library's own djay import, as on the Mac: it stays.
            song(library.djayStays, "Own Djay Song", addedAt: own),
            // The soak's songs, and one with a soak ID but not the soak's addedAt.
            song("local:soak-r1-07", "Soak r1 Song 7", addedAt: at(1_790_000_000_000)),
            song("local:soak-r1-08", "Soak r1 Song 8", addedAt: at(1_790_000_000_000)),
            song("local:soak-r1-09", "Soak r1 Song 9", addedAt: own),
            song("debug-file-read", "Glass Elevator", addedAt: at(SoakCleanup.debugFileAddedAt)),
        ]
        for song in songs { try database.songs.save(song) }
        try database.writer.write { db in
            try db.execute(
                sql: "INSERT INTO songAlias (oldID, newID, createdAt, updatedAt) VALUES (?, ?, ?, ?)",
                arguments: [library.djayMoved, library.movedTo, 1_795_090_000_000, 1_795_090_000_000]
            )
        }
        try database.localFiles.save(LocalFile(fingerprint: "demo-glass", songID: "debug-file-read", displayName: "Glass Elevator.m4a"))
        try database.localFiles.save(LocalFile(fingerprint: "own-ritual", songID: "am:1", displayName: "Ritual.m4a"))

        let transitions = [
            Transition(from: "local:soak-r1-07", to: "local:soak-r1-08", createdAt: at(1_790_000_000_000)),
            Transition(from: "am:1", to: library.djayGoes, createdAt: own),
            Transition(from: "am:1", to: library.movedTo, createdAt: own),
            Transition(from: "am:1", to: "am:2", createdAt: own),
            Transition(from: "am:2", to: library.djayStays, createdAt: own),
        ]
        for transition in transitions { try database.transitions.save(transition) }

        try database.setlists.save(Setlist(
            id: library.ownSet, name: "Friday",
            items: [SetItem(songID: "am:1"), SetItem(songID: library.djayGoes), SetItem(songID: "am:2")], createdAt: own
        ))
        try database.setlists.save(Setlist(
            id: "23270750-F0BC-420B-872A-F67859A5D70F", name: "Soak Set r1",
            items: [SetItem(songID: "local:soak-r1-07")], createdAt: at(1_795_055_843_633)
        ))
        try database.setlists.save(Setlist(id: "set-own-soak", name: "Soak Set r1", createdAt: own))

        try database.ideas.save(Idea(
            id: "BE1B6E89-5472-4197-B733-0C169D443F1C", text: "Soak r1: hello from the phone, 2026-11-19T02:30:30Z",
            kind: .note, createdAt: at(1_795_055_430_005)
        ), at: at(1_795_055_430_005))
        try database.ideas.save(Idea(id: "idea-own-soak", text: "Soak r1: hello from the phone", kind: .note, createdAt: own), at: own)
        try database.ideas.save(Idea(id: "idea:notes0", text: "Ikkimel", kind: .artist, createdAt: own), at: own)

        // Sync's bookkeeping from the Development environment.
        try database.writer.write { db in
            try db.execute(sql: "UPDATE syncState SET accountID = '_edf284b2e', engineState = x'00', paused = 'x', refetch = 1")
            try db.execute(sql: "INSERT INTO syncRecord (recordName, recordType, localID, base) VALUES ('am:1', 'Song', 'am:1', '{}')")
        }
        return library
    }

    static func ids(_ database: StarhopDatabase, _ table: String) throws -> Set<String> {
        try database.reader.read { db in try Set(String.fetchAll(db, sql: "SELECT id FROM \"\(table)\"")) }
    }

    static func syncBookkeeping(_ database: StarhopDatabase) throws -> (state: Row?, pending: Int, records: Int) {
        try database.reader.read { db in
            (
                try Row.fetchOne(db, sql: "SELECT accountID, engineState, paused, refetch, applyingRemote FROM syncState"),
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM syncPending") ?? -1,
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM syncRecord") ?? -1
            )
        }
    }

    @Test("Exactly the soak's records go, with their transitions and set slots; the library's own stay, djay songs of the same ID included")
    func removesExactly() throws {
        let library = try Self.mergedLibrary()
        let database = library.database
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }

        let outcome = try SoakCleanup.run(on: database, backupFolder: folder, backupName: "Before.starhop.json", at: Self.runDate)
        guard case let .cleaned(counts, backup) = outcome else {
            Issue.record("expected a cleanup, got \(outcome)")
            return
        }
        #expect(counts.songs == 6)
        #expect(counts.transitions == 3)
        #expect(counts.setlists == 1)
        #expect(counts.ideas == 1)
        #expect(counts.slots == 1)
        #expect(counts.setlistsChanged == 1)
        #expect(counts.aliases == 1)
        #expect(counts.localFiles == 1)

        #expect(try Self.ids(database, "song") == ["am:1", "am:2", library.djayStays, "local:soak-r1-09"])
        let transitions = try database.transitions.all().map { "\($0.from)>\($0.to)" }
        #expect(Set(transitions) == ["am:1>am:2", "am:2>\(library.djayStays)"])
        #expect(try Self.ids(database, "setlist") == [library.ownSet, "set-own-soak"], "never by name")
        #expect(try Self.ids(database, "idea") == ["idea-own-soak", "idea:notes0"], "never by text")
        #expect(try database.aliases.all().isEmpty)
        #expect(try database.localFiles.all().map(\.fingerprint) == ["own-ritual"])

        // The set that stays loses the slot, as deleting the song does, and is stamped as changed.
        let friday = try #require(try database.setlists.setlist(id: library.ownSet))
        #expect(friday.items.map(\.songID) == ["am:1", "am:2"])
        #expect(friday.updatedAt == Self.runDate)

        // The sync bookkeeping is a never-synced library's.
        let sync = try Self.syncBookkeeping(database)
        let state = try #require(sync.state)
        #expect(state["accountID"] as String? == nil)
        #expect(state["engineState"] as Data? == nil)
        #expect(state["paused"] as String? == nil)
        #expect(state["refetch"] as Bool == false)
        #expect(state["applyingRemote"] as Bool == false)
        #expect(sync.pending == 0)
        #expect(sync.records == 0)

        // The backup holds the library as it was, the soak's records with it.
        let file = try BackupFile.read(Data(contentsOf: backup))
        guard case let .native(saved) = file else {
            Issue.record("expected a native backup")
            return
        }
        #expect(backup.lastPathComponent == "Before.starhop.json")
        #expect(Set(saved.songs.map(\.id)).isSuperset(of: [library.djayGoes, library.movedTo, "local:soak-r1-07", "debug-file-read", "am:1"]))
        #expect(saved.sets.contains { $0.id == library.ownSet && $0.items.count == 3 })

        // Once per library.
        #expect(try database.reader.read { db in try SoakCleanup.hasRun(db) })
        try FileManager.default.removeItem(at: backup)
        #expect(try SoakCleanup.run(on: database, backupFolder: folder, backupName: "Before.starhop.json", at: Self.runDate) == .alreadyDone)
        #expect(!FileManager.default.fileExists(atPath: backup.path), "no second backup")
    }

    @Test("A backup that can't be written changes nothing, and the next launch tries again")
    func backupFails() throws {
        let library = try Self.mergedLibrary()
        let database = library.database
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        struct DiskFull: Error {}
        let songs = try Self.ids(database, "song")

        let failed = try SoakCleanup.run(on: database, backupFolder: folder, backupName: "Before.starhop.json", at: Self.runDate) { _, _ in
            throw DiskFull()
        }
        guard case .backupFailed = failed else {
            Issue.record("expected the backup to fail, got \(failed)")
            return
        }
        #expect(try Self.ids(database, "song") == songs)
        #expect(try !database.reader.read { db in try SoakCleanup.hasRun(db) })
        #expect(try Self.syncBookkeeping(database).records == 1, "the sync bookkeeping is untouched too")

        let next = try SoakCleanup.run(on: database, backupFolder: folder, backupName: "Before.starhop.json", at: Self.runDate)
        guard case let .cleaned(counts, _) = next else {
            Issue.record("expected a cleanup, got \(next)")
            return
        }
        #expect(counts.records == 11)
    }

    @Test("A library that never had the soak's records only gets its sync bookkeeping reset, with no backup")
    func nothingToRemove() throws {
        let database = try StarhopDatabase.inMemory()
        // The Mac's real library: its own djay import, under IDs the soak's import also used.
        let stays = Self.djayID("am:", 1), alsoStays = Self.djayID("local:", 1)
        for song in [Self.song("am:1", "Ritual", addedAt: Self.own), Self.song(stays, "Own Djay", addedAt: Self.own),
                     Self.song(alsoStays, "Own Djay Two", addedAt: Self.at(SoakCleanup.djayAddedAt + 1))] {
            try database.songs.save(song)
        }
        try database.transitions.save(Transition(from: "am:1", to: stays, createdAt: Self.own))
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(try SoakCleanup.run(on: database, backupFolder: folder, backupName: "Before.starhop.json", at: Self.runDate) == .nothingToRemove)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty, "no backup")
        #expect(try Self.ids(database, "song") == ["am:1", stays, alsoStays])
        #expect(try database.transitions.count() == 1)
        #expect(try Self.syncBookkeeping(database).pending == 0)
        #expect(try database.reader.read { db in try SoakCleanup.hasRun(db) })
    }

    @Test("v7 adds an empty oneTimeJob, with no sync triggers, and changes no row")
    func migration() throws {
        let queue = try DatabaseQueue()
        try StarhopSchema.migrator.migrate(queue, upTo: "v6")
        try BackupImporter(queue).importData(StoreFixture.data(), at: StoreFixture.importDate)
        let tables = try queue.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name <> 'grdb_migrations'")
        }
        func rows() throws -> [String: [Row]] {
            try queue.read { db in
                try Dictionary(uniqueKeysWithValues: tables.map { ($0, try Row.fetchAll(db, sql: "SELECT * FROM \"\($0)\" ORDER BY rowid")) })
            }
        }
        let before = try rows()
        let database = try StarhopDatabase(queue)
        #expect(try rows() == before)
        let (jobs, triggers, ran) = try database.reader.read { db in
            (
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM oneTimeJob"),
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM sqlite_master WHERE type = 'trigger' AND tbl_name = 'oneTimeJob'"),
                try SoakCleanup.hasRun(db)
            )
        }
        #expect(jobs == 0)
        #expect(triggers == 0)
        #expect(!ran)
    }

    // MARK: - The soak's own library

    /// The soak's Mac library, which knew every record in the zone: `build/night/recovery/Soak.sqlite` in
    /// this checkout or the one it's a worktree of (copied there by hand, gitignored), or
    /// `STARHOP_SOAK_LIBRARY`. Never opened itself: the test works on a copy.
    static let soakLibrary: URL? = {
        if let path = ProcessInfo.processInfo.environment["STARHOP_SOAK_LIBRARY"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        var folder = StoreFixture.repoRoot
        for _ in 0..<4 {
            let candidate = folder.appending(path: "build/night/recovery/Soak.sqlite")
            if StoreFixture.exists(candidate) { return candidate }
            folder = folder.deletingLastPathComponent()
        }
        return nil
    }()

    @Test("On a copy of the soak's Mac library: the 313 records go (the 314 in the zone, less the settings)", .enabled(if: soakLibrary != nil))
    func soakLibraryCopy() throws {
        let original = try #require(Self.soakLibrary)
        let attributes = try FileManager.default.attributesOfItem(atPath: original.path)
        let work = StoreFixture.repoRoot.appending(path: "build/soak-cleanup-test/\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let copy = work.appending(path: "Soak.sqlite")
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: original.path + suffix)
            guard StoreFixture.exists(source) else { continue }
            try FileManager.default.copyItem(at: source, to: URL(fileURLWithPath: copy.path + suffix))
        }

        let database = try StarhopDatabase.open(at: copy)
        let outcome = try SoakCleanup.run(
            on: database, backupFolder: work.appending(path: "Documents"), backupName: "Before.starhop.json", at: Self.runDate
        )
        guard case let .cleaned(counts, backup) = outcome else {
            Issue.record("expected a cleanup, got \(outcome)")
            return
        }
        print("Soak.sqlite copy: removed \(counts.records) records: \(counts.summary)")
        #expect(counts.songs == 288)
        #expect(counts.transitions == 16)
        #expect(counts.setlists == 3)
        #expect(counts.ideas == 6)
        #expect(counts.records == 313)
        #expect(counts.slots == 0 && counts.aliases == 0 && counts.localFiles == 0)
        // Every listed record was there with its signature: nothing in the lists is a guess.
        #expect(counts.songs == SoakCleanup.soakSongs.count + SoakCleanup.debugFileSongs.count + SoakCleanup.djaySongs.count)

        // What stays: the 36 songs, 17 transitions and 7 ideas the library uploaded at 02:30:11Z, the 28
        // djay touched keeping what djay filled in, and the settings.
        #expect(try database.reader.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM song") } == 36)
        #expect(try database.reader.read { db in try Int.fetchOne(db, sql: #"SELECT COUNT(*) FROM "transition""#) } == 17)
        #expect(try database.reader.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM idea") } == 7)
        #expect(try database.reader.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM setlist") } == 0)
        #expect(try database.songs.songs().filter { $0.refs.djayTitleID != nil }.count == 28)
        #expect(try database.settings.settings().keyNotation == .musical, "the settings stay as they are")
        let sync = try Self.syncBookkeeping(database)
        #expect(sync.records == 0 && sync.pending == 0)
        #expect(StoreFixture.exists(backup))

        let after = try FileManager.default.attributesOfItem(atPath: original.path)
        #expect(after[.modificationDate] as? Date == attributes[.modificationDate] as? Date, "the original is never opened")
        #expect(after[.size] as? Int == attributes[.size] as? Int)
    }
}
