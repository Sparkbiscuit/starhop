import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

private func date(_ seconds: Double) -> Date {
    StoreFixture.date(seconds)
}

/// The pending changes as (type, ID, change), in `seq` order.
private func pending(_ database: StarhopDatabase) throws -> [String] {
    try database.reader.read { db in
        try Row.fetchAll(db, sql: "SELECT recordType, localID, change FROM syncPending ORDER BY seq").map {
            "\($0["recordType"] as String) \($0["localID"] as String) \($0["change"] as String)"
        }
    }
}

private func seq(_ database: StarhopDatabase, _ type: SyncRecordType, _ id: String) throws -> Int64? {
    try database.reader.read { db in
        try Int64.fetchOne(db, sql: "SELECT seq FROM syncPending WHERE recordType = ? AND localID = ?", arguments: [type.rawValue, id])
    }
}

@Suite("Sync: the v4 migration and change tracking")
struct SyncSchemaTests {
    @Test("v4 adds the three local sync tables, one state row, and three triggers per synced table")
    func tables() throws {
        let database = try StarhopDatabase.inMemory()
        try database.reader.read { db in
            for table in ["syncPending", "syncRecord", "syncState"] {
                #expect(try db.tableExists(table), "\(table)")
            }
            #expect(try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM syncState") == 1)
            let triggers = try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'trigger' ORDER BY name")
            #expect(triggers.count == 18)
            for type in SyncRecordType.allCases {
                for kind in ["insert", "update", "delete"] {
                    #expect(triggers.contains("syncTrack_\(type.table)_\(kind)"))
                }
            }
        }
        #expect(try pending(database).isEmpty)
    }

    @Test("A v3 library migrates to v4 with every row as it was, updatedAt included, and nothing pending")
    func migratesV3() throws {
        let queue = try DatabaseQueue()
        try StarhopSchema.migrator.migrate(queue, upTo: "v3")
        try BackupImporter(queue).importData(StoreFixture.data(), at: StoreFixture.importDate)
        try SongRepository(queue).delete(id: "local:abc", at: date(90_000))
        let tables = SyncRecordType.allCases.map(\.table)
        func rows() throws -> [String: [Row]] {
            try queue.read { db in
                try Dictionary(uniqueKeysWithValues: tables.map { ($0, try Row.fetchAll(db, sql: "SELECT * FROM \"\($0)\" ORDER BY rowid")) })
            }
        }
        let before = try rows()
        #expect(before["song"]?.count == 3)

        let database = try StarhopDatabase(queue)
        #expect(try database.reader.read { db in try StarhopSchema.migrator.appliedIdentifiers(db) } == ["v1", "v2", "v3", "v4", "v5", "v6", "v7"])
        #expect(try rows() == before)
        #expect(try pending(database).isEmpty, "a library isn't uploaded until sync starts for an account")
    }

    @Test("Edits through the editor are marked: saves for inserts, edits and tombstones")
    func editorMarks() throws {
        let database = try StarhopDatabase.inMemory()
        let editor = database.editor
        try editor.addSongs([catalogSong(1, title: "A", at: date(0)), catalogSong(2, title: "B", at: date(0))], at: date(0))
        let saved = try editor.addTransition(from: "am:1", to: "am:2", at: date(1)).transition
        try editor.updateTransition(id: saved.id, at: date(2)) { $0.rating = 4 }
        let set = try editor.createSetlist(name: "Friday", kind: .set, songIDs: ["am:1"], at: date(3))
        try editor.deleteSongs(ids: ["am:2"], at: date(4))
        let idea = try editor.createIdea(text: "Dig", at: date(5))
        try database.settings.save(SyncedSettings(keyNotation: .openKey), at: date(6))

        #expect(try pending(database) == [
            "Song am:1 save",
            "Set \(set.id) save",
            "Song am:2 save",
            "Transition \(saved.id) save",
            "Idea \(idea.id) save",
            "Settings settings save",
        ])
    }

    @Test("Each change gets a new seq, so a later edit is never cleared by an earlier save")
    func seqRises() throws {
        let database = try StarhopDatabase.inMemory()
        try database.editor.addSongs([catalogSong(1, title: "A", at: date(0))], at: date(0))
        let first = try #require(try seq(database, .song, "am:1"))
        try database.editor.editSong(id: "am:1", at: date(1)) { $0.bpmOverride = 124 }
        let second = try #require(try seq(database, .song, "am:1"))
        #expect(second > first)
        #expect(try pending(database) == ["Song am:1 save"], "one row per record")
    }

    @Test("Importers mark what they write: a backup and a source import")
    func importersMark() throws {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importData(StoreFixture.data(), at: StoreFixture.importDate)
        let marked = try pending(database)
        #expect(marked.filter { $0.hasPrefix("Song ") }.count == 3)
        #expect(marked.filter { $0.hasPrefix("Transition ") }.count == 3)
        #expect(marked.filter { $0.hasPrefix("Set ") }.count == 1)
        #expect(marked.filter { $0.hasPrefix("Idea ") }.count == 2)

        let fresh = try StarhopDatabase.inMemory()
        try fresh.sourceImporter.importSongs([catalogSong(7, title: "Seven", at: date(0))], at: date(1))
        #expect(try pending(fresh) == ["Song am:7 save"])
    }

    @Test("A hard delete (the purge) is marked as a delete; a re-insert turns it back into a save")
    func deletes() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(catalogSong(1, title: "A", at: date(0)))
        _ = try database.writer.write { db in try SongRecord.deleteOne(db, key: "am:1") }
        #expect(try pending(database) == ["Song am:1 delete"])
        try database.songs.save(catalogSong(1, title: "A", at: date(1)))
        #expect(try pending(database) == ["Song am:1 save"])
    }

    @Test("Writes made while iCloud's changes are applied aren't marked, so nothing echoes back")
    func applyingIsNotMarked() throws {
        let database = try StarhopDatabase.inMemory()
        try database.writer.write { db in
            try SyncStore.setApplyingRemote(true, db)
            try SongRecord(catalogSong(1, title: "A", at: date(0))).insert(db)
            try SyncStore.setApplyingRemote(false, db)
        }
        #expect(try pending(database).isEmpty)
        // A transaction that fails rolls the flag back with everything else.
        #expect(throws: (any Error).self) {
            try database.writer.write { db in
                try SyncStore.setApplyingRemote(true, db)
                throw CancellationError()
            }
        }
        try database.songs.save(catalogSong(2, title: "B", at: date(0)))
        #expect(try pending(database) == ["Song am:2 save"])
    }

    @Test("Marking stays cheap: an edit or an import with tracking takes about what it did without it")
    func trackingCost() throws {
        let songs = (0..<2_000).map { catalogSong($0 + 1, title: "Song \($0)", at: date(0)) }
        func timeImport(tracking: Bool) throws -> TimeInterval {
            let database = try StarhopDatabase.inMemory()
            if !tracking {
                try database.writer.write { db in try SyncStore.setApplyingRemote(true, db) }
            }
            let start = Date()
            try database.sourceImporter.importSongs(songs, at: date(1))
            return Date().timeIntervalSince(start)
        }
        let without = try timeImport(tracking: false)
        let with = try timeImport(tracking: true)
        // Generous, for a busy machine: the trigger is one indexed insert per row.
        #expect(with < max(without * 2, 0.5), "with \(with)s, without \(without)s")
    }
}
