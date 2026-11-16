import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

/// Nick's real starter library, the M0 test data (docs/milestones.md). It's personal and gitignored, so
/// these run only where the file is, and skip elsewhere. They check counts and sources only, so a failure
/// never prints a song.
@Suite("Nick's library")
struct RealLibraryTests {
    static let hasLibrary = StoreFixture.exists(StoreFixture.realLibrary)
    static let hasEnriched = StoreFixture.exists(StoreFixture.enrichedLibrary)

    let exportedAt = StoreFixture.date(0)

    @Test("DJ notes.segue.json imports as 32 songs, 14 transitions and 7 ideas", .enabled(if: hasLibrary))
    func counts() throws {
        let database = try StarhopDatabase.inMemory()
        let summary = try database.importer.importFile(at: StoreFixture.realLibrary)
        #expect(try database.songs.count() == 32)
        #expect(try database.transitions.count() == 14)
        #expect(try database.ideas.count() == 7)
        #expect(try database.setlists.count() == 0)
        #expect(summary.songs.added == 32)
        #expect(summary.transitions.added == 14)
        #expect(summary.ideas.added == 7)
        #expect(summary.skippedTransitions == 0)

        let songs = try database.songs.songs()
        #expect(songs.filter { $0.appleMusicId != nil && $0.id == SongID.appleMusic($0.appleMusicId ?? "") }.count == 32)
        #expect(songs.filter { $0.bpm != nil || $0.key != nil }.count == 0, "the plain file has no analysis")
        let transitions = try database.transitions.all()
        #expect(transitions.filter { $0.id == TransitionID.make(from: $0.from, to: $0.to, kind: $0.kind) }.count == 14)
        #expect(transitions.filter { $0.source == .notes }.count == 14, "every seed link came from the notes")
    }

    @Test("Nick's library survives export and re-import unchanged", .enabled(if: hasLibrary))
    func roundTrip() throws {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importFile(at: StoreFixture.realLibrary)
        let data = try database.exporter.exportData(exportedAt: exportedAt)

        let restored = try StarhopDatabase.inMemory()
        let summary = try restored.importer.importData(data, fileName: "DJ notes.starhop.json")
        #expect(summary.songs.added == 32 && summary.transitions.added == 14 && summary.ideas.added == 7)
        #expect(try restored.exporter.exportData(exportedAt: exportedAt) == data)

        let again = try database.importer.importFile(at: StoreFixture.realLibrary)
        #expect(again.songs.unchanged == 32 && again.transitions.unchanged == 14 && again.ideas.unchanged == 7)
        #expect(try database.exporter.exportData(exportedAt: exportedAt) == data)
    }

    @Test("Every song with an analysis gets BPM and key as preview estimates", .enabled(if: hasEnriched))
    func enriched() throws {
        guard case let .web(bundle) = try BackupFile.read(Data(contentsOf: StoreFixture.enrichedLibrary)) else {
            Issue.record("the enriched file isn't a web bundle")
            return
        }
        let analyzed = Set(bundle.tracks.filter { $0.analysis != nil }.map(\.id))
        #expect(analyzed.count > 0)

        let database = try StarhopDatabase.inMemory()
        try database.importer.importFile(at: StoreFixture.enrichedLibrary)
        #expect(try database.songs.count() == 32)
        #expect(try database.transitions.count() == 14)
        #expect(try database.ideas.count() == 7)

        let songs = try database.songs.songs().filter { analyzed.contains($0.id) }
        #expect(songs.count == analyzed.count)
        #expect(songs.filter { $0.bpm?.source == .previewEstimate }.count == analyzed.count)
        #expect(songs.filter { $0.key?.source == .previewEstimate }.count == analyzed.count)
        #expect(songs.filter { ($0.bpm?.value ?? 0) > 0 }.count == analyzed.count)
    }

    @Test("Opening the enriched file after the plain one fills in BPM and key", .enabled(if: hasLibrary && hasEnriched))
    func enrichedAfterPlain() throws {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importFile(at: StoreFixture.realLibrary)
        let summary = try database.importer.importFile(at: StoreFixture.enrichedLibrary)
        let estimated = try database.songs.songs().filter { $0.bpm?.source == .previewEstimate && $0.key?.source == .previewEstimate }
        #expect(summary.songs.added == 0)
        #expect(summary.songs.updated == estimated.count)
        #expect(estimated.count > 0)
        #expect(try database.songs.count() == 32)
    }
}
