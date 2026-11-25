import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

private func date(_ seconds: Double) -> Date {
    StoreFixture.date(seconds)
}

/// Random values that depend only on their seed.
private struct NarrowReadRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// A row no build could read: its `cues` aren't JSON. A read that decodes every song fails on it.
private func addUnreadableSong(_ database: StarhopDatabase, id: String = "am:999") throws {
    var song = Song(id: id, title: "Unreadable", artist: "Nobody", previewURL: "https://example.com/999.m4a", addedAt: date(0))
    song.bpm = ResolvedValue(value: 124, source: .djay, confidence: 1, date: date(0))
    song.key = ResolvedValue(value: MusicalKey(tonic: 0, mode: .major), source: .djay, confidence: 1, date: date(0))
    song.energy = ResolvedValue(value: 5, source: .fullTrackAnalysis, confidence: 1, date: date(0), analyzerVersion: 9)
    try database.songs.save(song)
    try database.writer.write { db in
        try db.execute(sql: "UPDATE song SET cues = 'not json' WHERE id = ?", arguments: [id])
    }
    #expect(throws: (any Error).self) { try database.songs.songs() }
}

@Suite("Reading only the songs a write needs")
struct NarrowReadTests {
    @Test("Adding songs reads only the songs they match, not the whole library")
    func addSongsReadsMatchesOnly() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(catalogSong(1, title: "Ritual", artist: "Tiësto", at: date(0)))
        try addUnreadableSong(database)

        let added = try database.editor.addSongs(
            [catalogSong(1, title: "Ritual", artist: "Tiësto", at: date(1)), catalogSong(2, title: "New", at: date(1))], at: date(1)
        )
        #expect(added.songIDs == ["am:1": "am:1", "am:2": "am:2"])
        #expect(added.undo == .deleteSongs(ids: ["am:2"]))
    }

    @Test("A source import reads only the songs it matches, and counts BPM and key from the columns")
    func sourceImportReadsMatchesOnly() throws {
        let database = try StarhopDatabase.inMemory()
        var djay = Song(id: "djay:a", title: "Ritual", artist: "Tiësto", addedAt: date(0))
        djay.refs.djayTitleID = "title-a"
        try database.songs.save(djay)
        try addUnreadableSong(database)

        // The same djay title under another ID lands on it through `refs`, read with SQLite's JSON.
        var incoming = Song(id: "djay:other", title: "Ritual (Extended)", artist: "Tiësto", addedAt: date(1))
        incoming.refs.djayTitleID = "title-a"
        incoming.bpm = ResolvedValue(value: 126, source: .djay, confidence: 1, date: date(1))
        incoming.key = ResolvedValue(value: MusicalKey(tonic: 9, mode: .minor), source: .djay, confidence: 1, date: date(1))
        var keyOnly = Song(id: "djay:b", title: "Saving Up", artist: "Dom Dolla", addedAt: date(1))
        keyOnly.keyOverride = MusicalKey(tonic: 2, mode: .major)
        var overrides = Song(id: "djay:c", title: "Losing It", artist: "Fisher", addedAt: date(1))
        overrides.bpmOverride = 125
        overrides.keyOverride = MusicalKey(tonic: 4, mode: .minor)

        let report = try database.sourceImporter.importSongs([incoming, keyOnly, overrides], at: date(1))
        #expect(report.matches[.djayTitleID] == 1)
        #expect(report.songIDs["djay:other"] == "djay:a")
        #expect(report.addedSongIDs == ["djay:b", "djay:c"])
        #expect(report.songsWithBPMAndKey == 2, "Ritual from its values, Losing It from its overrides; Saving Up has no BPM")
        #expect(report.chainStartID == "am:999", "the oldest live song (then the first ID), with no transitions")
    }

    @Test("Opening a backup reads only the songs it names")
    func backupOpeningReadsNamedOnly() throws {
        let database = try StarhopDatabase.inMemory()
        try addUnreadableSong(database, id: "local:unrelated")
        let report = try database.importer.open(StoreFixture.data(), fileName: "Library.segue.json", at: StoreFixture.importDate)
        #expect(report.summary.songs.added == 3)
        #expect(report.songsWithBPMAndKey == 2)
    }

    @Test("Songs wanting preview analysis: SQL and Swift pick the same songs from a varied library", arguments: [
        AnalyzerVersions(current: 2, bpm: 1, key: 1, energy: 2),
        AnalyzerVersions(current: 3, bpm: 3, key: 2, energy: 3),
        AnalyzerVersions(current: 1, bpm: 1, key: 1, energy: 1),
        // Version 4: a missing BPM after a preview read at the BPM floor heard no tempo.
        AnalyzerVersions(current: 4, bpm: 4, key: 1, energy: 2),
        AnalyzerVersions(current: 4, bpm: 2, key: 1, energy: 2),
    ])
    func previewAnalysisSQLAgreesWithSwift(versions: AnalyzerVersions) throws {
        let database = try StarhopDatabase.inMemory()
        var rng = NarrowReadRandom(state: 2026_11_18)
        let sources = ValueSource.allCases
        func value<V>(_ make: @autoclosure () -> V) -> ResolvedValue<V>? {
            let roll = Int.random(in: 0..<(sources.count + 3), using: &rng)
            guard roll < sources.count else { return nil }
            let source = sources[roll]
            let version: Int? = switch Int.random(in: 0..<5, using: &rng) {
            case 0: nil
            default: Int.random(in: 1...4, using: &rng)
            }
            return ResolvedValue(value: make(), source: source, confidence: 0.5, date: date(0), analyzerVersion: version)
        }
        for n in 0..<800 {
            let preview: String? = switch n % 7 {
            case 0: nil
            case 1: ""
            default: "https://example.com/\(n).m4a"
            }
            var song = Song(id: "am:\(n)", title: "Song \(n)", artist: "Artist", previewURL: preview, addedAt: date(Double(n % 50)))
            song.bpm = value(120.0)
            song.key = value(MusicalKey(tonic: n % 12, mode: .minor))
            song.energy = value(n % 10 + 1)
            if Int.random(in: 0..<6, using: &rng) == 0 { song.bpmOverride = 128 }
            if Int.random(in: 0..<6, using: &rng) == 0 { song.keyOverride = MusicalKey(tonic: 1, mode: .major) }
            if Int.random(in: 0..<6, using: &rng) == 0 { song.energyOverride = 6 }
            if n % 23 == 0 { song.deletedAt = date(10) }
            try database.songs.save(song)
        }
        // A source from a newer build, which this one reads as `web`.
        try database.writer.write { db in
            try db.execute(sql: #"UPDATE song SET energy = replace(energy, '"source":"web"', '"source":"beatport"') WHERE rowid % 2 = 0"#)
        }

        let swift = try database.reader.read { db in
            try SongRecord.fetchAll(db).map(\.song).filter { $0.wantsPreviewAnalysis(versions) }
                .sorted { ($0.addedAt, $0.id) < ($1.addedAt, $1.id) }.map(\.id)
        }
        let sql = try database.reader.read { db in
            try SongRepository.wantingPreviewAnalysisRequest(versions: versions).fetchAll(db).map(\.song.id)
        }
        #expect(!swift.isEmpty && swift.count < 700, "a library with some of each")
        #expect(sql == swift)
        #expect(try database.reader.read { db in try SongRepository.wantingPreviewAnalysis(db, versions: versions).map(\.id) } == swift)
    }

    @Test("Songs wanting preview analysis skip a song they'd never pick without decoding it")
    func previewAnalysisSkipsUnreadable() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(Song(id: "am:1", title: "Wants it", artist: "X", previewURL: "https://example.com/1.m4a", addedAt: date(0)))
        try addUnreadableSong(database)
        let versions = AnalyzerVersions(current: 2, bpm: 1, key: 1, energy: 2)
        #expect(try database.reader.read { db in try SongRepository.wantingPreviewAnalysis(db, versions: versions).map(\.id) } == ["am:1"])
    }
}
