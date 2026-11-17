import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

@Suite("Writing analyzer estimates")
struct AnalyzerEstimatesStoreTests {
    let added = StoreFixture.date(0)
    let analyzed = StoreFixture.date(3600)
    let aMinor = MusicalKey(tonic: 9, mode: .minor)

    func estimates(bpm: Double = 155, energy: Int = 10) -> AnalyzerEstimates {
        AnalyzerEstimates(
            bpm: ResolvedValue(value: bpm, source: .previewEstimate, confidence: 0.8, candidates: [bpm, bpm / 2], date: analyzed, analyzerVersion: 2),
            key: ResolvedValue(value: aMinor, source: .previewEstimate, confidence: 0.6, date: analyzed, analyzerVersion: 2),
            energy: ResolvedValue(value: energy, source: .previewEstimate, confidence: 0, date: analyzed, analyzerVersion: 2)
        )
    }

    func song(_ id: String, preview: Bool = true) -> Song {
        Song(id: id, title: id, artist: "X", previewURL: preview ? "https://example.com/\(id).m4a" : nil, addedAt: added)
    }

    @Test("Fills a song's gaps, stamps updatedAt, and reads back the same")
    func fills() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(song("am:1"))
        let stored = try #require(try database.songs.applyEstimates(estimates(), toSong: "am:1", at: analyzed))
        #expect(stored.bpm?.value == 155)
        #expect(stored.key?.value == aMinor)
        #expect(stored.energy?.value == 10)
        #expect(stored.energy?.analyzerVersion == 2)
        #expect(stored.updatedAt == analyzed)
        #expect(try database.songs.song(id: "am:1") == stored)
    }

    @Test("Keeps a better source, the user's overrides, and an edit made meanwhile")
    func keeps() throws {
        let database = try StarhopDatabase.inMemory()
        var s = song("am:1")
        s.bpm = ResolvedValue(value: 154.9, source: .djay, confidence: 0.95, date: added)
        s.energyOverride = 6
        s.notes = "Peak time only"
        try database.songs.save(s)
        let stored = try #require(try database.songs.applyEstimates(estimates(), toSong: "am:1", at: analyzed))
        #expect(stored.bpm?.source == .djay)
        #expect(stored.key?.source == .previewEstimate)
        #expect(stored.energy?.value == 10)
        #expect(stored.effectiveEnergy == 6)
        #expect(stored.energyOverride == 6)
        #expect(stored.notes == "Peak time only")
    }

    @Test("The same reading again writes nothing")
    func idempotent() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(song("am:1"))
        let first = try database.songs.applyEstimates(estimates(), toSong: "am:1", at: analyzed)
        let later = StoreFixture.date(7200)
        var again = estimates()
        again.bpm = again.bpm.map { ResolvedValue(value: $0.value, source: $0.source, confidence: $0.confidence, candidates: $0.candidates, date: later, analyzerVersion: 2) }
        let second = try database.songs.applyEstimates(again, toSong: "am:1", at: later)
        #expect(second == first)
        #expect(second?.updatedAt == analyzed)
    }

    @Test("Nothing happens to a deleted or missing song")
    func missing() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(song("am:1"))
        try database.songs.delete(id: "am:1", at: added)
        #expect(try database.songs.applyEstimates(estimates(), toSong: "am:1", at: analyzed) == nil)
        #expect(try database.songs.applyEstimates(estimates(), toSong: "am:404", at: analyzed) == nil)
        #expect(try database.reader.read { db in try SongRepository.row(db, id: "am:1") }?.bpm == nil)
    }

    @Test("Lists the songs with a preview that want analysis, oldest first, and drops them once done")
    func wanting() throws {
        let database = try StarhopDatabase.inMemory()
        var newer = song("am:2")
        newer.addedAt = StoreFixture.date(10)
        try database.songs.save(newer)
        try database.songs.save(song("am:1"))
        try database.songs.save(song("local:x", preview: false))
        var seeded = song("am:3")
        seeded.addedAt = StoreFixture.date(20)
        seeded.bpm = ResolvedValue(value: 124, source: .previewEstimate, confidence: 0.7, date: added)
        seeded.key = ResolvedValue(value: aMinor, source: .previewEstimate, confidence: 0.6, date: added)
        seeded.energy = ResolvedValue(value: 8, source: .previewEstimate, confidence: 0, date: added)
        try database.songs.save(seeded)

        func ids() throws -> [String] {
            try database.reader.read { db in try SongRepository.wantingPreviewAnalysis(db, analyzerVersion: 2).map(\.id) }
        }
        #expect(try ids() == ["am:1", "am:2", "am:3"])
        try database.songs.applyEstimates(estimates(), toSong: "am:1", at: analyzed)
        try database.songs.applyEstimates(estimates(), toSong: "am:3", at: analyzed)
        #expect(try ids() == ["am:2"])
        #expect(try database.reader.read { db in try SongRepository.wantingPreviewAnalysis(db, analyzerVersion: 3).map(\.id) } == ["am:1", "am:2", "am:3"])
    }
}
