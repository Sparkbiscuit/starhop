import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

@Suite("Moving the analyzer's tempos into a new tempo range")
struct TempoRefoldTests {
    let added = StoreFixture.date(0)
    let changed = StoreFixture.date(3600)
    let later = StoreFixture.date(7200)
    let dnb: Range<Double> = 100..<200
    let standard = SyncedSettings.defaultTempoFoldRange

    func song(_ id: String, bpm: Double, source: ValueSource, override: Double? = nil) -> Song {
        var s = Song(id: id, title: id, artist: "X", addedAt: added)
        s.bpm = ResolvedValue(value: bpm, source: source, confidence: 0.8, candidates: [bpm, bpm * 2], date: added, analyzerVersion: 4)
        s.bpmOverride = override
        return s
    }

    /// A library with a tempo of every kind: the analyzer's, from a preview and a whole file, at half time
    /// and in range; the user's DJ software's and a tag's at half time; one under the user's override; and a
    /// deleted song.
    func library() throws -> StarhopDatabase {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(song("am:preview-half", bpm: 87, source: .previewEstimate))
        try database.songs.save(song("am:file-half", bpm: 86.5, source: .fullTrackAnalysis))
        try database.songs.save(song("am:preview-house", bpm: 124, source: .previewEstimate))
        try database.songs.save(song("am:djay-half", bpm: 87, source: .djay))
        try database.songs.save(song("am:tag-half", bpm: 87, source: .fileTags))
        try database.songs.save(song("am:web-half", bpm: 87, source: .web))
        try database.songs.save(song("am:overridden", bpm: 87, source: .previewEstimate, override: 88))
        var deleted = song("am:deleted", bpm: 87, source: .previewEstimate)
        deleted.deletedAt = added
        try database.songs.save(deleted)
        return database
    }

    @Test("A new range moves the analyzer's tempos by doubling, and nothing else")
    func movesOnlyTheAnalyzers() throws {
        let database = try library()
        let moved = try database.settings.setTempoFoldRange(dnb, at: changed)
        #expect(Set(moved) == ["am:preview-half", "am:file-half", "am:overridden"])
        #expect(try database.settings.settings().tempoFoldRange == dnb)

        let preview = try #require(try database.songs.song(id: "am:preview-half"))
        #expect(preview.bpm?.value == 174)
        #expect(preview.bpm?.source == .previewEstimate)
        #expect(preview.bpm?.confidence == 0.8 && preview.bpm?.analyzerVersion == 4, "the reading's own details stay")
        #expect(preview.bpm?.date == added)
        #expect(preview.updatedAt == changed, "so sync carries it")
        #expect(try database.songs.song(id: "am:file-half")?.bpm?.value == 173)
        let house = try #require(try database.songs.song(id: "am:preview-house"))
        #expect(house.bpm?.value == 124, "in 100 to 200 already")
        #expect(house.updatedAt == added)

        for id in ["am:djay-half", "am:tag-half", "am:web-half"] {
            let s = try #require(try database.songs.song(id: id))
            #expect(s.bpm?.value == 87, "\(id)")
            #expect(s.updatedAt == added, "\(id) untouched")
        }
        let overridden = try #require(try database.songs.song(id: "am:overridden"))
        #expect(overridden.bpmOverride == 88, "the user's own BPM never changes")
        #expect(overridden.effectiveBPM == 88)
    }

    @Test("Refolding is idempotent: the same range again moves nothing and stamps nothing")
    func idempotent() throws {
        let database = try library()
        try database.settings.setTempoFoldRange(dnb, at: changed)
        let before = try database.songs.songs()
        let settingsBefore = try database.reader.read { db in try SettingsRecord.fetchOne(db, key: SettingsRecord.rowID)?.updatedAt }
        #expect(try database.settings.setTempoFoldRange(dnb, at: later).isEmpty)
        #expect(try database.songs.refoldAnalyzerTempos(at: later).isEmpty, "the launch pass, on the range now stored")
        #expect(try database.songs.songs() == before)
        let settingsAfter = try database.reader.read { db in try SettingsRecord.fetchOne(db, key: SettingsRecord.rowID)?.updatedAt }
        #expect(settingsAfter == settingsBefore, "an unchanged range doesn't move the settings' updatedAt")
    }

    @Test("Back to the old range puts every tempo back exactly")
    func roundTrip() throws {
        let database = try library()
        let original = try database.songs.songs().map { ($0.id, $0.bpm?.value) }
        try database.settings.setTempoFoldRange(dnb, at: changed)
        try database.settings.setTempoFoldRange(standard, at: later)
        let back = try database.songs.songs().map { ($0.id, $0.bpm?.value) }
        #expect(back.map(\.0) == original.map(\.0))
        #expect(back.map(\.1) == original.map(\.1))
    }

    @Test("Halving works too, the edge of a half-open range folds down, and a doubled reading the new range reads stays")
    func halves() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(song("am:150", bpm: 150, source: .fullTrackAnalysis))
        try database.songs.save(song("am:140", bpm: 140, source: .previewEstimate))
        try database.songs.save(song("am:139", bpm: 139.5, source: .previewEstimate))
        // Read at 174 under 78 to 156 by the off-beat rule; 70 to 140 reads it the same way.
        try database.songs.save(song("am:174", bpm: 174, source: .fullTrackAnalysis))
        try database.settings.setTempoFoldRange(70..<140, at: changed)
        #expect(try database.songs.song(id: "am:150")?.bpm?.value == 75)
        #expect(try database.songs.song(id: "am:140")?.bpm?.value == 70)
        #expect(try database.songs.song(id: "am:139")?.bpm?.value == 139.5)
        #expect(try database.songs.song(id: "am:174")?.bpm?.value == 174)
    }

    /// The review's case (2026-11-25): the analyzer reads a doubled tempo up to 190 when the off-beat is
    /// strong, so drum and bass reads 174 in the default 78 to 156. Halving everything from 156 up at launch
    /// changed every such song on first launch and synced it (Nick's own library has WANDERHURE at 160), and
    /// halved each new one as it was written.
    @Test("On the default range nothing the analyzer reads moves: not at launch, not when it's written")
    func defaultRangeMovesNothing() throws {
        let database = try StarhopDatabase.inMemory()
        let tempos: [Double] = [78, 98.7, 124, 155.9, 156, 160, 174, 186.5, 190]
        for (index, bpm) in tempos.enumerated() {
            try database.songs.save(song("am:\(index)", bpm: bpm, source: index.isMultiple(of: 2) ? .previewEstimate : .fullTrackAnalysis))
        }
        let before = try database.songs.songs()
        #expect(try database.songs.refoldAnalyzerTempos(at: later).isEmpty, "the launch pass")
        #expect(try database.settings.setTempoFoldRange(standard, at: later).isEmpty, "picking the default again")
        #expect(try database.songs.songs() == before, "no value and no updatedAt moved")

        // New readings at 174 and 186.5, written by the preview path and the whole-file path.
        let versions = AnalyzerVersions(current: 5, bpm: 5, key: 1, energy: 2)
        func reading(_ bpm: Double, _ source: ValueSource) -> AnalyzerEstimates {
            AnalyzerEstimates(bpm: ResolvedValue(value: bpm, source: source, confidence: 0.8, date: later, analyzerVersion: 5))
        }
        try database.songs.save(Song(id: "am:new", title: "new", artist: "X", previewURL: "https://example.com/new.m4a", addedAt: added))
        let preview = try #require(try database.songs.applyEstimates(reading(174, .previewEstimate), toSong: "am:new", versions: versions, at: later))
        #expect(preview.bpm?.value == 174)
        let fileID = SongID.file(fingerprint: "fp-dnb")
        try database.songs.save(Song(id: fileID, title: "dnb", artist: "X", addedAt: added))
        let file = try database.songs.applyEstimates(reading(186.5, .fullTrackAnalysis), toFile: "fp-dnb", landedOn: fileID, versions: versions, at: later)
        #expect(file.songs.first?.bpm?.value == 186.5)
    }

    @Test("A quit part way leaves the old range with the old tempos, and the next try finishes the job")
    func survivesAQuitPartWay() throws {
        let database = try library()
        // The write fails after the range and some tempos are in, as a crash would stop it: the transaction
        // rolls back, so nothing of it is kept.
        struct Interrupted: Error {}
        #expect(throws: Interrupted.self) {
            try database.writer.write { db in
                var settings = try SettingsRepository.settings(db)
                settings.tempoFoldRange = dnb
                try SettingsRecord(settings, updatedAt: changed).save(db)
                _ = try SongRepository.refoldAnalyzerTempos(db, from: standard, to: dnb, at: changed)
                throw Interrupted()
            }
        }
        #expect(try database.settings.settings().tempoFoldRange == standard)
        #expect(try database.songs.song(id: "am:preview-half")?.bpm?.value == 87)
        // The launch pass (or picking it again) does the whole job.
        try database.settings.setTempoFoldRange(dnb, at: later)
        #expect(try database.songs.song(id: "am:preview-half")?.bpm?.value == 174)
    }

    @Test("A range that came by sync, with no write of its own here, is caught up by the launch pass")
    func launchPassCatchesUp() throws {
        let database = try library()
        // Sync wrote the other device's range alone.
        try database.settings.save(SyncedSettings(tempoFoldRange: dnb), at: changed)
        #expect(try database.songs.song(id: "am:preview-half")?.bpm?.value == 87)
        let moved = try database.songs.refoldAnalyzerTempos(at: later)
        #expect(moved.contains("am:preview-half"))
        #expect(try database.songs.song(id: "am:preview-half")?.bpm?.value == 174)
    }

    @Test("A reading made with the old range is written into the range as it is now")
    func staleReadingLandsInRange() throws {
        let database = try library()
        try database.settings.setTempoFoldRange(dnb, at: changed)
        try database.songs.save(Song(id: "am:new", title: "new", artist: "X", previewURL: "https://example.com/new.m4a", addedAt: added))
        // Read while the range was still 78 to 156.
        let reading = AnalyzerEstimates(
            bpm: ResolvedValue(value: 87, source: .previewEstimate, confidence: 0.8, date: changed, analyzerVersion: 4)
        )
        let versions = AnalyzerVersions(current: 4, bpm: 4, key: 1, energy: 2)
        let stored = try #require(try database.songs.applyEstimates(reading, toSong: "am:new", versions: versions, at: later))
        #expect(stored.bpm?.value == 174)
    }
}
