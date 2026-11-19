import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

@Suite("Schema")
struct SchemaTests {
    let tables = ["song", "transition", "setlist", "idea", "syncedSettings", "songAlias"]

    @Test("Migrating creates the schema, v1 then v2, with one table per type")
    func createsSchema() throws {
        let database = try StarhopDatabase.inMemory()
        let (applied, completed, existing) = try database.reader.read { db in
            (
                try StarhopSchema.migrator.appliedIdentifiers(db),
                try StarhopSchema.migrator.hasCompletedMigrations(db),
                try tables.filter { try db.tableExists($0) }
            )
        }
        #expect(applied == ["v1", "v2", "v3", "v4", "v5", "v6", "v7"])
        #expect(completed)
        #expect(existing == tables)
        #expect(StarhopSchema.migrationIDs == ["v1", "v2", "v3", "v4", "v5", "v6", "v7"])
    }

    @Test("Every table carries a tombstone and a record version")
    func syncColumns() throws {
        let database = try StarhopDatabase.inMemory()
        try database.reader.read { db in
            for table in tables {
                let columns = try db.columns(in: table)
                let names = Set(columns.map(\.name))
                #expect(names.isSuperset(of: ["deletedAt", "v", "updatedAt"]), "\(table)")
                let v = try #require(columns.first { $0.name == "v" })
                #expect(v.isNotNull && v.defaultValueSQL == "1", "\(table)")
            }
        }
    }

    @Test("Songs have every model field, with JSON where the spec says JSON")
    func songColumns() throws {
        let database = try StarhopDatabase.inMemory()
        let columns = try database.reader.read { db in try db.columns(in: "song") }
        let types = Dictionary(uniqueKeysWithValues: columns.map { ($0.name, $0.type) })
        #expect(Set(types.keys) == [
            "id", "title", "artist", "album", "durationMs", "durationSource", "isrc", "appleMusicId", "artworkURL", "previewURL", "url",
            "genres", "releaseDate", "explicit", "refs", "bpm", "key", "energy", "bpmOverride", "keyOverride",
            "energyOverride", "rating", "notes", "tags", "cues", "origin", "addedAt", "updatedAt", "deletedAt", "v",
        ])
        for json in ["genres", "refs", "bpm", "key", "energy", "keyOverride", "tags", "cues", "origin"] {
            #expect(types[json] == "TEXT", "\(json)")
        }
        for date in ["releaseDate", "addedAt", "updatedAt", "deletedAt"] {
            #expect(types[date] == "INTEGER", "\(date)")
        }
        #expect(types["durationSource"] == "TEXT", "an enum's raw value")
    }

    @Test("Transitions index both ends and have no foreign keys")
    func transitionIndexes() throws {
        let database = try StarhopDatabase.inMemory()
        try database.reader.read { db in
            let indexed = Set(try db.indexes(on: "transition").flatMap(\.columns))
            #expect(indexed.isSuperset(of: ["from", "to"]))
            #expect(try db.foreignKeys(on: "transition").isEmpty)
            #expect(Set(try db.columns(in: "setlist").map(\.name)).isSuperset(of: ["items", "energyShape", "targetMinutes", "kind"]))
        }
    }

    @Test("Migrating twice changes nothing")
    func idempotent() throws {
        let queue = try DatabaseQueue()
        _ = try StarhopDatabase(queue)
        let database = try StarhopDatabase(queue)
        #expect(try database.reader.read { db in try StarhopSchema.migrator.appliedIdentifiers(db) } == ["v1", "v2", "v3", "v4", "v5", "v6", "v7"])
    }

    @Test("The app's pool opens on disk in WAL mode, migrated")
    func poolOnDisk() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-store-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Starhop").appending(path: "Library.sqlite")
        let database = try StarhopDatabase.open(at: url)
        #expect(database.writer is DatabasePool)
        let mode = try database.reader.read { db in try String.fetchOne(db, sql: "PRAGMA journal_mode") }
        #expect(mode == "wal")
        try database.songs.save(Song(id: "am:1", title: "A", artist: "X", addedAt: StoreFixture.date(0)))
        #expect(try StarhopDatabase.open(at: url).songs.count() == 1)
    }

    @Test("The default location is Application Support/Starhop")
    func defaultURL() throws {
        let url = try StarhopDatabase.defaultURL()
        #expect(url.lastPathComponent == "Library.sqlite")
        #expect(url.deletingLastPathComponent().lastPathComponent == "Starhop")
    }

    @Test("Backups come from the web prototype or the native app")
    func bundleAppNames() {
        #expect(StarhopStore.bundleAppNames == ["segue", "starhop"])
    }
}
