import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

@Suite("The v6 migration: a web bundle's analysis becomes preview estimates")
struct WebAnalysisMigrationTests {
    let added = StoreFixture.date(0)
    let edited = StoreFixture.date(500)
    let aMinor = MusicalKey(tonic: 9, mode: .minor)

    /// A value as builds before 2026-11-18 imported a bundle's `analysis`: `web`, no analyzer version.
    func web<V>(_ value: V, confidence: Double = 0.5, candidates: [V] = []) -> ResolvedValue<V> {
        ResolvedValue(value: value, source: .web, confidence: confidence, candidates: candidates, date: added)
    }

    /// `value` as the migration should leave it.
    func estimate<V>(_ value: ResolvedValue<V>) -> ResolvedValue<V> {
        ResolvedValue(
            value: value.value, source: .previewEstimate, confidence: value.confidence, candidates: value.candidates,
            date: value.date, analyzerVersion: 1
        )
    }

    /// A v5 library: the songs saved as an older build left them.
    func v5Library() throws -> DatabaseQueue {
        let queue = try DatabaseQueue()
        try StarhopSchema.migrator.migrate(queue, upTo: "v5")
        var fromBundle = Song(id: "am:1", title: "From a bundle", artist: "X", previewURL: "https://example.com/1.m4a", addedAt: added)
        fromBundle.bpm = web(124.2, confidence: 0.81, candidates: [124.2, 62.1])
        fromBundle.key = web(aMinor, confidence: 0.42, candidates: [aMinor])
        fromBundle.energy = web(7, confidence: 0)
        fromBundle.bpmOverride = 126
        fromBundle.keyOverride = MusicalKey(tonic: 2, mode: .major)
        fromBundle.updatedAt = edited

        var mixed = Song(id: "am:2", title: "Mixed", artist: "X", addedAt: added)
        mixed.bpm = ResolvedValue(value: 125.5, source: .djay, confidence: 1, date: added)
        mixed.key = web(MusicalKey(tonic: 7, mode: .minor))
        mixed.energy = ResolvedValue(value: 6, source: .fullTrackAnalysis, confidence: 0.7, date: added, analyzerVersion: 2)

        var newer = Song(id: "am:3", title: "A newer build's source", artist: "X", addedAt: added)
        newer.energy = web(8)

        var deleted = Song(id: "am:4", title: "Deleted", artist: "X", addedAt: added)
        deleted.energy = web(8)
        deleted.deletedAt = edited

        let plain = Song(id: "am:5", title: "No values", artist: "X", addedAt: added)
        try queue.write { db in
            for song in [fromBundle, mixed, newer, deleted, plain] {
                try SongRecord(song).insert(db)
            }
            // Written by a build that knows a source this one doesn't: it reads as `web`, but isn't one.
            try db.execute(sql: #"UPDATE song SET energy = replace(energy, '"source":"web"', '"source":"beatport"') WHERE id = 'am:3'"#)
        }
        return queue
    }

    func rows(_ reader: any DatabaseReader) throws -> [String: Row] {
        try reader.read { db in
            try Dictionary(uniqueKeysWithValues: Row.fetchAll(db, sql: "SELECT * FROM song").map { (try $0.decode(String.self, forColumn: "id"), $0) })
        }
    }

    @Test("Only values stored as web change, to version 1 preview estimates; everything else stays, updatedAt included")
    func retiers() throws {
        let queue = try v5Library()
        let before = try rows(queue)
        let old = try queue.read { db in try SongRecord.fetchAll(db).map(\.song) }
        let oldByID = Dictionary(uniqueKeysWithValues: old.map { ($0.id, $0) })

        let database = try StarhopDatabase(queue)
        #expect(try database.reader.read { db in try StarhopSchema.migrator.appliedIdentifiers(db) }.contains("v6"))
        let after = try rows(queue)

        let fromBundle = try #require(try database.songs.song(id: "am:1"))
        let original = try #require(oldByID["am:1"])
        #expect(fromBundle.bpm == estimate(try #require(original.bpm)))
        #expect(fromBundle.key == estimate(try #require(original.key)))
        #expect(fromBundle.energy == estimate(try #require(original.energy)))
        #expect(fromBundle.bpmOverride == 126 && fromBundle.keyOverride == MusicalKey(tonic: 2, mode: .major))
        #expect(fromBundle.updatedAt == edited)
        // Written as the app writes JSON, so the same value is always the same text.
        #expect(after["am:1"]?["energy"] == (try ColumnJSON.text(estimate(try #require(original.energy)))))

        let mixed = try #require(try database.songs.song(id: "am:2"))
        #expect(mixed.key?.source == .previewEstimate && mixed.key?.analyzerVersion == 1)
        #expect(mixed.bpm == oldByID["am:2"]?.bpm && mixed.energy == oldByID["am:2"]?.energy)

        let deleted = try database.reader.read { db in try SongRepository.row(db, id: "am:4") }
        #expect(deleted?.energy?.source == .previewEstimate && deleted?.isDeleted == true)

        // Every other column of every row is as it was, and a newer build's source keeps its own text.
        let changed: [String: Set<String>] = ["am:1": ["bpm", "key", "energy"], "am:2": ["key"], "am:4": ["energy"]]
        for (id, row) in before {
            for column in row.columnNames where !(changed[id]?.contains(column) ?? false) {
                #expect(after[id]?[column] as DatabaseValue? == row[column] as DatabaseValue?, "\(id).\(column)")
            }
        }
        #expect((after["am:3"]?["energy"] as String?)?.contains("beatport") == true)
    }

    @Test("Once re-tiered, the analyzer replaces the web's energy, which used to stick")
    func energyNoLongerSticks() throws {
        let versions = AnalyzerVersions(current: 2, bpm: 1, key: 1, energy: 2)
        let queue = try v5Library()
        let stuck = try queue.read { db in try SongRecord.fetchOne(db, key: "am:1")?.song }
        #expect(stuck?.wantsPreviewAnalysis(versions) == false, "before: web energy is tier 3, which the analyzer leaves")

        let database = try StarhopDatabase(queue)
        #expect(try database.reader.read { db in try SongRepository.wantingPreviewAnalysis(db, versions: versions).map(\.id) } == ["am:1"])
        let estimates = AnalyzerEstimates(energy: ResolvedValue(value: 5, source: .previewEstimate, confidence: 0, date: edited, analyzerVersion: 2))
        let song = try #require(try database.songs.applyEstimates(estimates, toSong: "am:1", versions: versions, at: edited))
        #expect(song.energy?.value == 5 && song.energy?.analyzerVersion == 2)
        #expect(song.bpm?.value == 124.2, "BPM's floor is still 1: the web's reading stays")
    }
}
