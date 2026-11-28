import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

@Suite("Backup importer and exporter")
struct BackupImporterTests {
    let importDate = StoreFixture.importDate

    func imported(_ bundle: WebBundle = StoreFixture.bundle()) throws -> StarhopDatabase {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importData(StoreFixture.data(bundle), at: importDate)
        return database
    }

    @Test("A web bundle lands as songs, transitions, sets and ideas")
    func importsWebBundle() throws {
        let database = try StarhopDatabase.inMemory()
        let summary = try database.importer.importData(StoreFixture.data(), at: importDate)
        #expect(summary.songs == .init(added: 3))
        #expect(summary.transitions == .init(added: 3))
        #expect(summary.setlists == .init(added: 1))
        #expect(summary.ideas == .init(added: 2))
        #expect(summary.skippedTransitions == 0)

        #expect(try database.songs.count() == 3)
        #expect(try database.transitions.count() == 3)
        #expect(try database.setlists.count() == 1)
        #expect(try database.ideas.count() == 2)

        // The stored records are exactly the converted ones, the bundle's own dates included.
        let expected = StoreFixture.bundle().snapshot()
        #expect(try database.exporter.snapshot().songs == expected.songs.sorted { $0.id < $1.id })
        #expect(try database.exporter.snapshot().transitions == expected.transitions.sorted { $0.id < $1.id })
        #expect(try database.setlists.all() == expected.setlists)
        #expect(try database.ideas.all() == expected.ideas)
    }

    @Test("Round trip: import, export, re-import gives the same library and the same file")
    func roundTrip() throws {
        let first = try imported()
        let exportedAt = StoreFixture.date(200_000)
        let backup = try first.exporter.backup(exportedAt: exportedAt)
        let data = try first.exporter.exportData(exportedAt: exportedAt)
        #expect(backup.app == "starhop" && backup.version == 2)
        #expect(backup.songs.count == 3 && backup.transitions.count == 3 && backup.sets.count == 1 && backup.ideas.count == 2)

        // Into a fresh library.
        let second = try StarhopDatabase.inMemory()
        let summary = try second.importer.importData(data, at: importDate)
        #expect(summary.songs.added == 3 && summary.transitions.added == 3 && summary.setlists.added == 1 && summary.ideas.added == 2)
        #expect(try second.exporter.backup(exportedAt: exportedAt) == backup)
        #expect(try second.exporter.exportData(exportedAt: exportedAt) == data)

        // Into the library it came from: nothing to add, nothing changes.
        let again = try first.importer.importData(data, at: StoreFixture.date(300_000))
        #expect(again.songs == .init(unchanged: 3))
        #expect(again.transitions == .init(unchanged: 3))
        #expect(again.setlists == .init(unchanged: 1))
        #expect(again.ideas == .init(unchanged: 2))
        #expect(try first.exporter.exportData(exportedAt: exportedAt) == data)

        // And the web bundle again on top: still nothing changes.
        let web = try first.importer.importData(StoreFixture.data(), at: StoreFixture.date(400_000))
        #expect(web.songs.updated == 0 && web.transitions.updated == 0 && web.setlists.updated == 0)
        #expect(try first.exporter.backup(exportedAt: exportedAt) == backup)
    }

    /// M0 read values in a file named ".enriched." as preview estimates and called any other web bundle's
    /// `web`. That exception is gone: the name reaches nothing, and every web bundle's analysis block is the
    /// web analyzer's preview estimates (version 1), which any better source replaces.
    @Test("A web bundle's analysis is the same preview estimates under any file name, '.enriched.' included")
    func analysisIsPreviewEstimates() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-names-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var first: [Song]?
        for name in ["DJ notes.segue.json", "DJ notes.enriched.segue.json", "Library.ENRICHED.segue.json", "enriched.json"] {
            let url = folder.appending(path: name)
            try StoreFixture.data().write(to: url)
            let database = try StarhopDatabase.inMemory()
            try database.importer.importFile(at: url, at: importDate)
            let song = try #require(try database.songs.song(id: "am:101"))
            #expect(song.bpm?.source == .previewEstimate && song.bpm?.value == 124.2 && song.bpm?.analyzerVersion == 1)
            #expect(song.key?.source == .previewEstimate && song.key?.value == MusicalKey(tonic: 9, mode: .minor))
            #expect(song.energy?.source == .previewEstimate && song.energy?.analyzerVersion == 1)
            // rekordbox values stay tier 1.
            #expect(try database.songs.song(id: "am:202")?.bpm?.source == .rekordbox)
            // Nothing else about the library depends on the name either.
            let songs = try database.exporter.snapshot().songs
            if let first { #expect(songs == first, "\(name) reads like the first file") } else { first = songs }
            // Opening it as the app does, with the name for the report, reads the same.
            let opened = try StarhopDatabase.inMemory()
            _ = try opened.importer.open(StoreFixture.data(), fileName: name, at: importDate)
            #expect(try opened.exporter.snapshot().songs == songs)
        }
    }

    // Ported from web/src/lib/state.test.ts, "importing again", through the whole importer.
    @Test("Re-importing fills gaps but never overwrites what was set in the app")
    func reimportKeepsEdits() throws {
        let database = try imported()
        var transition = try #require(try database.transitions.transition(id: StoreFixture.first))
        transition.rating = 5
        transition.status = .played
        transition.notes = "Loop the intro"
        transition.updatedAt = StoreFixture.date(90_000)
        try database.transitions.save(transition)

        var song = try #require(try database.songs.song(id: "am:101"))
        song.notes = "My own notes"
        song.tags = ["closer"]
        song.title = "Night Drive (Edit)"
        song.bpmOverride = 62.1
        song.updatedAt = StoreFixture.date(90_000)
        try database.songs.save(song)

        var set = try #require(try database.setlists.setlist(id: "set:fri"))
        set.name = "Friday at the Basement"
        set.items.removeLast()
        set.updatedAt = StoreFixture.date(90_000)
        try database.setlists.save(set)

        let summary = try database.importer.importData(StoreFixture.data(), at: StoreFixture.date(100_000))
        #expect(summary.songs == .init(unchanged: 3))
        #expect(summary.transitions == .init(unchanged: 3))
        #expect(summary.setlists == .init(unchanged: 1))

        let after = try #require(try database.transitions.transition(id: StoreFixture.first))
        #expect([after.rating.value, after.status.rawValue, after.notes] as [AnyHashable] == [5, "played", "Loop the intro"])
        #expect(after == transition)
        #expect(try database.songs.song(id: "am:101") == song)
        #expect(try database.setlists.setlist(id: "set:fri") == set)
    }

    @Test("Re-importing a richer file fills the gaps and stamps what changed")
    func reimportFillsGaps() throws {
        var sparse = StoreFixture.bundle()
        sparse.tracks[0].previewUrl = nil
        sparse.tracks[0].analysis = nil
        sparse.tracks[0].notes = nil
        sparse.links[0].rating = 0
        sparse.links[0].notes = nil
        sparse.links[0].status = .idea
        let database = try imported(sparse)

        let summary = try database.importer.importData(StoreFixture.data(),
                                                       at: StoreFixture.date(100_000))
        #expect(summary.songs == .init(updated: 1, unchanged: 2))
        #expect(summary.transitions == .init(updated: 1, unchanged: 2))

        let song = try #require(try database.songs.song(id: "am:101"))
        #expect(song.previewURL == "https://example.com/101.m4a")
        #expect(song.notes == "Big intro")
        #expect(song.bpm?.source == .previewEstimate)
        #expect(song.updatedAt == StoreFixture.date(100_000))
        let transition = try #require(try database.transitions.transition(id: StoreFixture.first))
        #expect(transition.rating == 3 && transition.notes == "In G♭" && transition.status == .tested)
        #expect(transition.updatedAt == StoreFixture.date(100_000))
        #expect(try database.songs.song(id: "am:202")?.updatedAt == StoreFixture.date(1))
    }

    @Test("A bundle's preview estimate doesn't replace a better value, and a better source replaces it")
    func reimportRespectsTiers() throws {
        let database = try imported()
        // A value of unknown origin (`web`, tier 3) stays over the bundle's preview estimate (tier 4).
        var song = try #require(try database.songs.song(id: "am:101"))
        song.bpm = ResolvedValue(value: 123, source: .web, confidence: 0.5, date: StoreFixture.date(50_000))
        try database.songs.save(song)
        try database.importer.importData(StoreFixture.data(), at: StoreFixture.date(100_000))
        #expect(try database.songs.song(id: "am:101")?.bpm?.value == 123)

        var rekordbox = StoreFixture.bundle()
        rekordbox.tracks[0].imported = WebValues(bpm: 124, key: MusicalKey(tonic: 9, mode: .minor))
        try database.importer.importData(StoreFixture.data(rekordbox), at: StoreFixture.date(100_001))
        let updated = try #require(try database.songs.song(id: "am:101"))
        #expect(updated.bpm?.source == .rekordbox && updated.bpm?.value == 124)
        #expect(updated.energy?.source == .previewEstimate)
    }

    @Test("A deleted record comes back when its backup is opened")
    func restoresTombstones() throws {
        let database = try imported()
        try database.songs.delete(id: "local:abc", at: StoreFixture.date(90_000))
        try database.transitions.delete(id: StoreFixture.second, at: StoreFixture.date(90_000))
        try database.setlists.delete(id: "set:fri", at: StoreFixture.date(90_000))
        try database.ideas.delete(id: "idea:2", at: StoreFixture.date(90_000))
        #expect(try database.songs.count() == 2)

        let summary = try database.importer.importData(StoreFixture.data(), at: StoreFixture.date(100_000))
        #expect(summary.songs == .init(added: 1, unchanged: 2))
        #expect(summary.transitions == .init(added: 1, unchanged: 2))
        #expect(summary.setlists == .init(added: 1))
        #expect(summary.ideas == .init(added: 1, unchanged: 1))
        let song = try #require(try database.songs.song(id: "local:abc"))
        #expect(song.deletedAt == nil)
        #expect(song.updatedAt == StoreFixture.date(100_000), "newer than the tombstone, so sync keeps it")
        #expect(try database.transitions.count() == 3)
        #expect(try database.setlists.count() == 1)
        #expect(try database.ideas.count() == 2)
    }

    @Test("Transitions with a missing song are skipped, as the web skips them")
    func skipsDanglingTransitions() throws {
        var bundle = StoreFixture.bundle()
        bundle.links.append(WebLink(from: "am:101", to: "am:999", createdAt: StoreFixture.ms(13)))
        bundle.links.append(WebLink(from: "am:999", to: "am:998", createdAt: StoreFixture.ms(14)))
        let database = try StarhopDatabase.inMemory()
        let summary = try database.importer.importData(StoreFixture.data(bundle), at: importDate)
        #expect(summary.transitions.added == 3)
        #expect(summary.skippedTransitions == 2)
        #expect(try database.transitions.count() == 3)
    }

    @Test("A file that isn't a library is refused with its reason, and nothing is written")
    func refusesOtherFiles() throws {
        let database = try StarhopDatabase.inMemory()
        #expect(throws: BackupFileError.unknownApp("rekordbox")) {
            try database.importer.importData(Data(#"{"app":"rekordbox","version":1}"#.utf8))
        }
        #expect(throws: BackupFileError.notJSONObject) {
            try database.importer.importData(Data("<DJ_PLAYLISTS/>".utf8))
        }
        #expect(throws: BackupFileError.unsupportedVersion(.starhop, 3)) {
            try database.importer.importData(Data(#"{"app":"starhop","version":3}"#.utf8))
        }
        #expect(try database.songs.count() == 0)
    }

    @Test("Imports read files from disk")
    func importsFromURL() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-import-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Library.enriched.segue.json")
        try StoreFixture.data().write(to: url)
        let database = try StarhopDatabase.inMemory()
        let summary = try database.importer.importFile(at: url, at: importDate)
        #expect(summary.songs.added == 3)
        #expect(try database.songs.song(id: "am:101")?.bpm?.source == .previewEstimate)
    }

    @Test("An import is all or nothing")
    func atomic() throws {
        let database = try imported()
        try database.writer.write { db in
            try db.execute(sql: """
                CREATE TRIGGER refuse_ideas BEFORE INSERT ON idea WHEN NEW.id = 'idea:boom'
                BEGIN SELECT RAISE(ABORT, 'refused'); END
                """)
        }
        var bundle = StoreFixture.bundle()
        bundle.tracks.append(WebTrack(id: "am:303", title: "New", artist: "X", addedAt: StoreFixture.ms(50)))
        bundle.ideas.append(WebIdea(id: "idea:boom", text: "Boom", kind: .note, createdAt: StoreFixture.ms(51)))
        #expect(throws: (any Error).self) {
            try database.importer.importData(StoreFixture.data(bundle), at: StoreFixture.date(100_000))
        }
        #expect(try database.songs.song(id: "am:303") == nil)
        #expect(try database.songs.count() == 3)
    }
}
