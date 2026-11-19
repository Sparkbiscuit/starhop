import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

/// Where a song's length came from (`Song.durationSource`): the importer, the v2 migration and backups.
@Suite("Length sources in the library")
struct LengthSourceTests {
    let importDate = StoreFixture.importDate

    /// The fixture plus the cases that matter: a rekordbox length on a local song (the web's rekordbox
    /// import), a catalog song with no length, and a catalog song with a length that's tombstoned.
    static func bundle() -> WebBundle {
        var bundle = StoreFixture.bundle()
        bundle.tracks += [
            WebTrack(id: "local:rb1", title: "Warehouse Dub", artist: "Pier Nine", durationMs: 312_000,
                     imported: WebValues(bpm: 126), origin: WebTrackOrigin(kind: "rekordbox"), addedAt: StoreFixture.ms(3)),
            WebTrack(id: "am:404", appleId: "404", title: "Gone", artist: "Glass Harbor", durationMs: 188_000, addedAt: StoreFixture.ms(4)),
        ]
        return bundle
    }

    func imported() throws -> StarhopDatabase {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importData(StoreFixture.data(Self.bundle()), fileName: "segue-backup.segue.json", at: importDate)
        try database.songs.delete(id: "am:404", at: StoreFixture.date(90_000))
        return database
    }

    // MARK: - Importing

    @Test("A web backup's lengths are Apple's on catalog songs, and unknown on a rekordbox song")
    func importerSetsTheSource() throws {
        let database = try imported()
        let night = try #require(try database.songs.song(id: "am:101"))
        #expect(night.durationMs == 201_000 && night.durationSource == .appleMusic)
        #expect(LengthCredit(night) == .appleMusic)
        let rekordbox = try #require(try database.songs.song(id: "local:rb1"))
        #expect(rekordbox.durationMs == 312_000 && rekordbox.durationSource == nil)
        #expect(LengthCredit(rekordbox) == .backup)
        let noLength = try #require(try database.songs.song(id: "am:202"))
        #expect(noLength.durationMs == nil && noLength.durationSource == nil && LengthCredit(noLength) == nil)
    }

    @Test("Opening a web backup from the import sheet records the source too")
    func openingSetsTheSource() throws {
        let database = try StarhopDatabase.inMemory()
        _ = try database.importer.open(StoreFixture.data(Self.bundle()), fileName: "DJ notes.segue.json", at: importDate)
        #expect(try database.songs.song(id: "am:101")?.durationSource == .appleMusic)
        #expect(try database.songs.song(id: "local:rb1")?.durationSource == nil)
    }

    // MARK: - Backups

    @Test("A Starhop backup writes the source and brings it back")
    func backupRoundTrip() throws {
        let database = try imported()
        let exportedAt = StoreFixture.date(200_000)
        let data = try database.exporter.exportData(exportedAt: exportedAt)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains(#""durationSource" : "appleMusic""#))
        #expect(text.components(separatedBy: "durationSource").count - 1 == 1, "only am:101 has a known source among live songs")

        let restored = try StarhopDatabase.inMemory()
        try restored.importer.importData(data, fileName: "Starhop.starhop.json", at: importDate)
        #expect(try restored.songs.song(id: "am:101")?.durationSource == .appleMusic)
        #expect(try restored.songs.song(id: "local:rb1")?.durationSource == nil)
        #expect(try restored.exporter.exportData(exportedAt: exportedAt) == data)
    }

    @Test("A Starhop backup's length with no source stays unknown, Apple Music ID or not")
    func backupNeverInfers() throws {
        let song = Song(id: "am:7", title: "Tide", artist: "Glass Harbor", durationMs: 200_000, appleMusicId: "7",
                        addedAt: StoreFixture.date(0))
        let data = try StarhopBackup(exportedAt: StoreFixture.date(1), songs: [song]).encoded()
        let database = try StarhopDatabase.inMemory()
        try database.importer.importData(data, fileName: "x.starhop.json", at: importDate)
        let stored = try #require(try database.songs.song(id: "am:7"))
        #expect(stored.durationMs == 200_000 && stored.durationSource == nil)
        #expect(LengthCredit(stored) == .backup)
    }

    @Test("Opening the web backup again names the source of a length that matches")
    func reimportFillsTheSource() throws {
        let song = Song(id: "am:101", title: "Night Drive", artist: "Glass Harbor", durationMs: 201_000, appleMusicId: "101",
                        addedAt: StoreFixture.date(0))
        let database = try StarhopDatabase.inMemory()
        try database.importer.importData(StarhopBackup(exportedAt: StoreFixture.date(1), songs: [song]).encoded(), at: importDate)
        #expect(try database.songs.song(id: "am:101")?.durationSource == nil)
        try database.importer.importData(StoreFixture.data(), at: StoreFixture.date(100_000))
        #expect(try database.songs.song(id: "am:101")?.durationSource == .appleMusic)
    }

    // MARK: - The v2 migration

    @Test("A v1 library migrates with every row intact, and its catalog songs' lengths marked Apple's")
    func migratesV1() throws {
        let queue = try Self.v1Copy(of: try imported())
        let before = try Self.rows(queue)
        #expect(try queue.read { db in try db.columns(in: "song").contains { $0.name == "durationSource" } } == false)

        let database = try StarhopDatabase(queue)
        #expect(try database.reader.read { db in try StarhopSchema.migrator.appliedIdentifiers(db) } == ["v1", "v2", "v3", "v4", "v5", "v6", "v7"])
        #expect(try Self.rows(queue, columns: before.columns).rows == before.rows, "every v1 column of every row, updatedAt included")

        let sources = try database.reader.read { db in
            try Dictionary(uniqueKeysWithValues: Row.fetchAll(db, sql: "SELECT id, durationSource FROM song").map {
                (try $0.decode(String.self, forColumn: "id"), try $0.decode(String?.self, forColumn: "durationSource"))
            })
        }
        #expect(sources == [
            "am:101": "appleMusic", // a length and a catalog ID
            "am:202": nil, // no length
            "local:abc": nil, // neither
            "local:rb1": nil, // a rekordbox length, no catalog ID
            "am:404": "appleMusic", // tombstoned, but filled the same way
        ])
        #expect(try database.songs.song(id: "am:101")?.durationSource == .appleMusic)
        #expect(try database.songs.count() == 4)

        // Migrating again changes nothing.
        _ = try StarhopDatabase(queue)
        #expect(try Self.rows(queue, columns: before.columns).rows == before.rows)
    }

    @Test("Nick's library, at v1, migrates whole and every length on it is marked Apple's",
          .enabled(if: StoreFixture.exists(StoreFixture.realLibrary)))
    func migratesNicksLibrary() throws {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importFile(at: StoreFixture.realLibrary)
        let queue = try Self.v1Copy(of: database)
        let before = try Self.rows(queue)
        let migrated = try StarhopDatabase(queue)
        #expect(try Self.rows(queue, columns: before.columns).rows == before.rows)
        let songs = try migrated.songs.songs()
        let lengths = songs.filter { $0.durationMs != nil }
        #expect(songs.count == 32)
        #expect(!lengths.isEmpty)
        #expect(lengths.allSatisfy { $0.durationSource == .appleMusic })
        #expect(songs.filter { $0.durationSource != nil }.count == lengths.count)
        #expect(try migrated.exporter.snapshot().songs == database.exporter.snapshot().songs, "the same songs as importing today")
    }
}

// MARK: - A v1 database

extension LengthSourceTests {
    static let tables = ["song", "transition", "setlist", "idea", "syncedSettings", "songAlias"]

    /// A database at schema v1, as an install from before v2 has it, holding `library`'s rows: every v1
    /// column, as stored. `durationSource` isn't a v1 column, so it's left behind.
    static func v1Copy(of library: StarhopDatabase) throws -> DatabaseQueue {
        let queue = try DatabaseQueue()
        try StarhopSchema.migrator.migrate(queue, upTo: "v1")
        let columns = try queue.read { db in
            try Dictionary(uniqueKeysWithValues: tables.map { ($0, try db.columns(in: $0).map(\.name)) })
        }
        let rows = try library.reader.read { db in
            try Dictionary(uniqueKeysWithValues: tables.map { table in
                (table, try Row.fetchAll(db, sql: "SELECT \(quoted(columns[table] ?? [])) FROM \(table) ORDER BY rowid"))
            })
        }
        try queue.write { db in
            for table in tables {
                let names = columns[table] ?? []
                let marks = Array(repeating: "?", count: names.count).joined(separator: ", ")
                for row in rows[table] ?? [] {
                    let values = names.map { row[$0] as DatabaseValue }
                    try db.execute(sql: "INSERT INTO \(table) (\(quoted(names))) VALUES (\(marks))", arguments: StatementArguments(values))
                }
            }
        }
        return queue
    }

    /// Every table's v1 columns (or `columns`), row by row.
    static func rows(_ queue: DatabaseQueue, columns: [String: [String]]? = nil) throws -> (columns: [String: [String]], rows: [String: [Row]]) {
        try queue.read { db in
            let names = try columns ?? Dictionary(uniqueKeysWithValues: tables.map { ($0, try db.columns(in: $0).map(\.name)) })
            let rows = try Dictionary(uniqueKeysWithValues: tables.map { table in
                (table, try Row.fetchAll(db, sql: "SELECT \(quoted(names[table] ?? [])) FROM \(table) ORDER BY rowid"))
            })
            return (names, rows)
        }
    }

    static func quoted(_ names: [String]) -> String {
        names.map { "\"\($0)\"" }.joined(separator: ", ")
    }
}
