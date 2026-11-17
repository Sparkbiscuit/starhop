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
    /// Version 2 changed only energy, as the real one did.
    let versions = AnalyzerVersions(current: 2, bpm: 1, key: 1, energy: 2)

    func estimates(bpm: Double = 155, energy: Int = 10, at date: Date? = nil) -> AnalyzerEstimates {
        let date = date ?? analyzed
        return AnalyzerEstimates(
            bpm: ResolvedValue(value: bpm, source: .previewEstimate, confidence: 0.8, candidates: [bpm, bpm / 2], date: date, analyzerVersion: 2),
            key: ResolvedValue(value: aMinor, source: .previewEstimate, confidence: 0.6, date: date, analyzerVersion: 2),
            energy: ResolvedValue(value: energy, source: .previewEstimate, confidence: 0, date: date, analyzerVersion: 2)
        )
    }

    func song(_ id: String, preview: Bool = true) -> Song {
        Song(id: id, title: id, artist: "X", previewURL: preview ? "https://example.com/\(id).m4a" : nil, addedAt: added)
    }

    /// A song as the enriched seed left it: the web analyzer's estimates, with no version.
    func seeded(_ id: String) -> Song {
        var s = song(id)
        s.bpm = ResolvedValue(value: 160, source: .previewEstimate, confidence: 0.7, date: added)
        s.key = ResolvedValue(value: MusicalKey(tonic: 8, mode: .minor), source: .previewEstimate, confidence: 0.6, date: added)
        s.energy = ResolvedValue(value: 7, source: .previewEstimate, confidence: 0, date: added)
        return s
    }

    @Test("Fills a song's gaps, stamps updatedAt, and reads back the same")
    func fills() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(song("am:1"))
        let stored = try #require(try database.songs.applyEstimates(estimates(), toSong: "am:1", versions: versions, at: analyzed))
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
        let stored = try #require(try database.songs.applyEstimates(estimates(), toSong: "am:1", versions: versions, at: analyzed))
        #expect(stored.bpm?.source == .djay)
        #expect(stored.key?.source == .previewEstimate)
        #expect(stored.energy?.value == 10)
        #expect(stored.effectiveEnergy == 6)
        #expect(stored.energyOverride == 6)
        #expect(stored.notes == "Peak time only")
    }

    @Test("On the enriched seed, only the energy moves")
    func seedEnergyOnly() throws {
        let database = try StarhopDatabase.inMemory()
        let before = seeded("am:1")
        try database.songs.save(before)
        let stored = try #require(try database.songs.applyEstimates(estimates(bpm: 80), toSong: "am:1", versions: versions, at: analyzed))
        #expect(stored.bpm == before.bpm)
        #expect(stored.key == before.key)
        #expect(stored.energy?.value == 10)
        #expect(stored.energy?.analyzerVersion == 2)
    }

    @Test("A current reading again writes nothing; the debug refresh writes a different one")
    func idempotent() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(song("am:1"))
        let first = try database.songs.applyEstimates(estimates(), toSong: "am:1", versions: versions, at: analyzed)
        let later = StoreFixture.date(7200)
        let second = try database.songs.applyEstimates(estimates(at: later), toSong: "am:1", versions: versions, refresh: true, at: later)
        #expect(second == first)
        #expect(second?.updatedAt == analyzed)
        let third = try database.songs.applyEstimates(estimates(energy: 9, at: later), toSong: "am:1", versions: versions, at: later)
        #expect(third == first)
        let refreshed = try database.songs.applyEstimates(estimates(energy: 9, at: later), toSong: "am:1", versions: versions, refresh: true, at: later)
        #expect(refreshed?.energy?.value == 9)
        #expect(refreshed?.updatedAt == later)
    }

    @Test("Nothing happens to a deleted or missing song")
    func missing() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(song("am:1"))
        try database.songs.delete(id: "am:1", at: added)
        #expect(try database.songs.applyEstimates(estimates(), toSong: "am:1", versions: versions, at: analyzed) == nil)
        #expect(try database.songs.applyEstimates(estimates(), toSong: "am:404", versions: versions, at: analyzed) == nil)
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
        var old = seeded("am:3")
        old.addedAt = StoreFixture.date(20)
        try database.songs.save(old)

        func ids(_ versions: AnalyzerVersions) throws -> [String] {
            try database.reader.read { db in try SongRepository.wantingPreviewAnalysis(db, versions: versions).map(\.id) }
        }
        #expect(try ids(versions) == ["am:1", "am:2", "am:3"])
        try database.songs.applyEstimates(estimates(), toSong: "am:1", versions: versions, at: analyzed)
        try database.songs.applyEstimates(estimates(), toSong: "am:3", versions: versions, at: analyzed)
        #expect(try ids(versions) == ["am:2"])
        let keyBump = AnalyzerVersions(current: 3, bpm: 1, key: 3, energy: 2)
        #expect(try ids(keyBump) == ["am:1", "am:2", "am:3"])
    }
}
