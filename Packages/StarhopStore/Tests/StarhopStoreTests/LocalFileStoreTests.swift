import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

/// The `localFile` table (docs/plans/analyzer.md, step 5): its migration, that it never syncs, its writes,
/// and bookmarks on real files.
@Suite("Whole files: the localFile table and bookmarks")
struct LocalFileStoreTests {
    let seen = StoreFixture.date(7200)

    func fingerprint(_ n: Int) -> String {
        "\(2_000_000 + n)-\(String(format: "%016x", n))"
    }

    // MARK: - The migration

    @Test("A v4 library migrates to v5 with every row as it was, updatedAt included, and an empty localFile")
    func migratesV4() throws {
        let queue = try DatabaseQueue()
        try StarhopSchema.migrator.migrate(queue, upTo: "v4")
        // A library with every kind of row, a tombstone, an analyzer value, pending sync changes and sync's
        // own bookkeeping.
        try BackupImporter(queue).importData(StoreFixture.data(), at: StoreFixture.importDate)
        try SongRepository(queue).delete(id: "local:abc", at: StoreFixture.date(90_000))
        var song = try #require(try SongRepository(queue).song(id: "am:101"))
        song.energy = ResolvedValue(value: 7, source: .fullTrackAnalysis, confidence: 0, date: StoreFixture.date(90_001), analyzerVersion: 3)
        try SongRepository(queue).save(song)
        try queue.write { db in
            try db.execute(sql: "INSERT INTO syncRecord (recordName, recordType, localID, base) VALUES ('am:101', 'Song', 'am:101', '{}')")
        }
        let tables = try queue.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name <> 'grdb_migrations' ORDER BY name")
        }
        #expect(tables.count == 9, "\(tables)")
        func rows() throws -> [String: [Row]] {
            try queue.read { db in
                try Dictionary(uniqueKeysWithValues: tables.map { ($0, try Row.fetchAll(db, sql: "SELECT * FROM \"\($0)\" ORDER BY rowid")) })
            }
        }
        let before = try rows()
        #expect(before["song"]?.count == 3)
        #expect(before["syncPending"]?.isEmpty == false)

        let database = try StarhopDatabase(queue)
        #expect(try database.reader.read { db in try StarhopSchema.migrator.appliedIdentifiers(db) } == ["v1", "v2", "v3", "v4", "v5", "v6", "v7"])
        #expect(try rows() == before, "no row in any table changed, updatedAt included")
        #expect(try database.localFiles.all().isEmpty)
        let columns = try database.reader.read { db in try db.columns(in: "localFile").map(\.name) }
        #expect(columns == ["fingerprint", "songID", "bookmark", "displayName", "lastSeenAt", "triedVersion", "outcome", "missing", "noticed"])
    }

    // MARK: - Never synced

    @Test("The synced tables are the six library tables; localFile is in no record type and marks nothing")
    func neverSyncs() throws {
        #expect(SyncRecordType.allCases.map(\.table).sorted() == ["idea", "setlist", "song", "songAlias", "syncedSettings", "transition"])
        #expect(!SyncRecordType.allCases.contains { $0.table == LocalFileRecord.databaseTableName })
        #expect(SyncRecordType.allCases.allSatisfy { $0.localOnlyColumns.isEmpty })

        let database = try StarhopDatabase.inMemory()
        try database.reader.read { db in
            let triggers = try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'trigger' AND tbl_name = 'localFile'")
            #expect(triggers.isEmpty)
            #expect(try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM sqlite_master WHERE type = 'trigger'") == 18)
        }
        try database.localFiles.remember([.init(fingerprint: fingerprint(1), songID: "am:1", bookmark: Data([1, 2]), displayName: "One.mp3")], at: seen)
        try database.localFiles.record(.read, version: 3, fingerprint: fingerprint(1), displayName: "One.mp3", at: seen)
        try database.localFiles.apply([.missing(fingerprint(1), .notFound)], at: seen)
        try database.localFiles.markNoticed([fingerprint(1)])
        #expect(try database.reader.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM syncPending") } == 0)

        // A backup carries the library, never this device's files.
        let backup = String(decoding: try database.exporter.exportData(exportedAt: seen), as: UTF8.self)
        #expect(!backup.contains(fingerprint(1)))
        #expect(!backup.contains("One.mp3"))
    }

    // MARK: - Writes

    @Test("An import's bookmark and a reading's outcome land in either order, each keeping the other's")
    func writesKeepEachOther() throws {
        let database = try StarhopDatabase.inMemory()
        let rows = database.localFiles
        // The reading first (a file read before its bookmark was saved), then the import's row.
        try rows.record(.noTempo, version: 3, fingerprint: fingerprint(1), displayName: "Ambient.wav", at: seen)
        try rows.remember([.init(fingerprint: fingerprint(1), songID: "file:x", bookmark: Data([9]), displayName: "Ambient.wav")], at: seen)
        let one = try #require(try rows.file(fingerprint: fingerprint(1)))
        #expect(one.outcome == .noTempo)
        #expect(one.triedVersion == 3)
        #expect(one.bookmark == Data([9]))
        #expect(one.songID == "file:x")
        #expect(one.lastSeenAt == seen)
        #expect(one.state == .noTempo)

        // The import's first, then the reading.
        try rows.remember([.init(fingerprint: fingerprint(2), songID: "am:2", bookmark: Data([7]), displayName: "Two.m4a")], at: seen)
        try rows.record(.protected, version: 3, fingerprint: fingerprint(2), displayName: "Two.m4a", at: seen)
        let two = try #require(try rows.file(fingerprint: fingerprint(2)))
        #expect(two.bookmark == Data([7]))
        #expect(two.songID == "am:2")
        #expect(two.state == .protected)

        // A bookmark that couldn't be made this time keeps the one from before.
        try rows.remember([.init(fingerprint: fingerprint(2), songID: nil, bookmark: nil, displayName: "Two.m4a")], at: seen)
        #expect(try rows.file(fingerprint: fingerprint(2))?.bookmark == Data([7]))
        #expect(try rows.file(fingerprint: fingerprint(2))?.songID == "am:2")
    }

    @Test("Missing wins over the last outcome until the file is found; a failure is new only when its kind changes")
    func missingAndNoticed() throws {
        let database = try StarhopDatabase.inMemory()
        let rows = database.localFiles
        let fp = fingerprint(1)
        try rows.remember([.init(fingerprint: fp, songID: "am:1", bookmark: Data([1]), displayName: "One.mp3")], at: seen)
        try rows.record(.damaged, version: 3, fingerprint: fp, displayName: "One.mp3", at: seen)
        #expect(try rows.file(fingerprint: fp)?.isUnnoticedFailure == true)
        try rows.markNoticed([fp])
        #expect(try rows.file(fingerprint: fp)?.isUnnoticedFailure == false)

        // The same failure again (Read Again, or the next version): still seen.
        try rows.record(.damaged, version: 4, fingerprint: fp, displayName: "One.mp3", at: seen)
        #expect(try rows.file(fingerprint: fp)?.noticed == true)
        // Silent and timed out read as damaged too: not a new kind.
        try rows.record(.silent, version: 4, fingerprint: fp, displayName: "One.mp3", at: seen)
        #expect(try rows.file(fingerprint: fp)?.state == .damaged)
        #expect(try rows.file(fingerprint: fp)?.noticed == true)

        // Gone: not found, a new failure; the outcome and the version tried stay underneath.
        let later = StoreFixture.date(9000)
        try rows.apply([.missing(fp, .notFound)], at: later)
        var file = try #require(try rows.file(fingerprint: fp))
        #expect(file.state == .notFound)
        #expect(file.isUnnoticedFailure)
        #expect(file.outcome == .silent)
        #expect(file.triedVersion == 4)
        #expect(file.lastSeenAt == seen, "not seen since")

        // Found again, moved: the refreshed bookmark replaces the old, and it's seen now.
        try rows.apply([.found(fp, refreshed: Data([2]))], at: later)
        file = try #require(try rows.file(fingerprint: fp))
        #expect(file.missing == nil)
        #expect(file.bookmark == Data([2]))
        #expect(file.lastSeenAt == later)
        #expect(file.state == .damaged)

        // In iCloud: waiting, not a failure.
        try rows.apply([.missing(fp, .inCloud)], at: later)
        file = try #require(try rows.file(fingerprint: fp))
        #expect(file.state == .inCloud)
        #expect(!file.isUnnoticedFailure)
        // A row that's gone is skipped.
        #expect(try rows.apply([.missing(fingerprint(99), .notFound)], at: later).isEmpty)
    }

    @Test("Locate File points the row at the picked file, whatever it fingerprints as")
    func relocate() throws {
        let database = try StarhopDatabase.inMemory()
        let rows = database.localFiles
        let fp = fingerprint(1)
        try rows.remember([.init(fingerprint: fp, songID: "am:1", bookmark: Data([1]), displayName: "Old.mp3")], at: seen)
        try rows.record(.read, version: 3, fingerprint: fp, displayName: "Old.mp3", at: seen)
        try rows.apply([.missing(fp, .notFound)], at: seen)
        let later = StoreFixture.date(9000)
        let located = try rows.relocate(fingerprint: fp, songID: "am:1", bookmark: Data([5]), displayName: "New Place.mp3", at: later)
        #expect(located.fingerprint == fp)
        #expect(located.bookmark == Data([5]))
        #expect(located.displayName == "New Place.mp3")
        #expect(located.missing == nil)
        #expect(located.lastSeenAt == later)
        #expect(located.state == .read)
        #expect(try rows.all().count == 1)
    }

    @Test("A launch looks at files with a bookmark and a live song, and knows which could change it")
    func launchWork() throws {
        let database = try StarhopDatabase.inMemory()
        let added = StoreFixture.date(0)
        let files = AnalyzerVersions(current: 3, bpm: 3, key: 3, energy: 3)
        let keyRaised = AnalyzerVersions(current: 4, bpm: 3, key: 4, energy: 3)
        func whole<V>(_ value: V, version: Int = 3) -> ResolvedValue<V> {
            ResolvedValue(value: value, source: .fullTrackAnalysis, confidence: 0.8, date: added, analyzerVersion: version)
        }
        func song(_ n: Int, id: String? = nil, read: Bool) -> Song {
            var song = Song(id: id ?? SongID.file(fingerprint: fingerprint(n)), title: "Track \(n)", artist: "X",
                            refs: SongRefs(fileFingerprint: fingerprint(n)), addedAt: added)
            if read {
                song.bpm = whole(124.0)
                song.key = whole(MusicalKey(tonic: 9, mode: .minor))
                song.energy = whole(7)
            }
            return song
        }
        // 1: read at 3. 2: never read (the app quit first). 3: re-keyed to am: since its import. 4: its song is
        // deleted. 5: no bookmark. 6: read at 3, every value from djay.
        var rekeyed = song(3, id: "am:3", read: true)
        rekeyed.refs.fileFingerprint = fingerprint(3)
        var deleted = song(4, read: false)
        deleted.deletedAt = added
        var djay = song(6, read: false)
        djay.bpm = ResolvedValue(value: 125, source: .djay, confidence: 0.95, date: added)
        djay.key = ResolvedValue(value: MusicalKey(tonic: 0, mode: .major), source: .djay, confidence: 0.95, date: added)
        djay.energy = ResolvedValue(value: 6, source: .djay, confidence: 0.95, date: added)
        for s in [song(1, read: true), song(2, read: false), rekeyed, deleted, song(5, read: false), djay] {
            try database.songs.save(s)
        }
        let rows = database.localFiles
        for n in 1...6 {
            try rows.remember([.init(fingerprint: fingerprint(n), songID: SongID.file(fingerprint: fingerprint(n)),
                                     bookmark: n == 5 ? nil : Data([UInt8(n)]), displayName: "Track \(n).mp3")], at: seen)
        }
        for n in [1, 3, 6] {
            try rows.record(.read, version: 3, fingerprint: fingerprint(n), displayName: "Track \(n).mp3", at: seen)
        }

        let now = try rows.launchWork(versions: files)
        #expect(now.map(\.file.fingerprint) == [1, 2, 3, 6].map(fingerprint), "no deleted song, no bookmark")
        #expect(now.filter(\.wantsRead).map(\.file.fingerprint) == [fingerprint(2)], "only the one never read")
        #expect(now.first { $0.file.fingerprint == fingerprint(2) }?.isQuiet == false)
        #expect(now.first { $0.file.fingerprint == fingerprint(1) }?.isQuiet == true)

        let raised = try rows.launchWork(versions: keyRaised)
        #expect(raised.filter(\.wantsRead).map(\.file.fingerprint) == [1, 2, 3].map(fingerprint), "djay's key stays, so 6 isn't read")
    }

    // MARK: - Real bookmarks

    @Test("A real bookmark resolves; a moved file's is refreshed; a deleted file is not found")
    func systemBookmarks() throws {
        let folder = URL.temporaryDirectory.appending(path: "starhop-bookmarks-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let original = folder.appending(path: "Track.m4a")
        try Data(repeating: 1, count: 4096).write(to: original)

        let bookmarks = FileBookmarks.system
        let data = try #require(bookmarks.make(original), "a bookmark for a file this process can read")
        guard case let .found(url, refreshed) = bookmarks.resolve(data) else {
            Issue.record("the file is there")
            return
        }
        #expect(url.standardizedFileURL.resolvingSymlinksInPath().path == original.resolvingSymlinksInPath().path)
        #expect(refreshed == nil, "not stale")

        // Renamed in place: found at its new name, with a fresh bookmark that resolves there without going stale.
        let moved = folder.appending(path: "Renamed Track.m4a")
        try FileManager.default.moveItem(at: original, to: moved)
        guard case let .found(movedURL, fresh) = bookmarks.resolve(data) else {
            Issue.record("a renamed file is found by its bookmark")
            return
        }
        #expect(movedURL.lastPathComponent == "Renamed Track.m4a")
        let newData = try #require(fresh, "a stale bookmark is refreshed")
        guard case let .found(_, again) = bookmarks.resolve(newData) else {
            Issue.record("the refreshed bookmark resolves")
            return
        }
        #expect(again == nil)

        try FileManager.default.removeItem(at: moved)
        #expect(bookmarks.resolve(newData) == .notFound)
        #expect(bookmarks.resolve(Data("not a bookmark".utf8)) == .notFound)
        #expect(bookmarks.make(moved) == nil, "no bookmark for a file that isn't there")
        // Gone, the bookmark still says where it was: Locate File's picker opens there.
        let stored = try #require(FileBookmarks.storedURL(newData))
        // Compared by its folder, which is still there: a gone file's path keeps or loses /private by chance.
        #expect(stored.lastPathComponent == "Renamed Track.m4a")
        #expect(stored.deletingLastPathComponent().resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path)
        #expect(FileBookmarks.storedURL(Data("not a bookmark".utf8)) == nil)
    }
}
