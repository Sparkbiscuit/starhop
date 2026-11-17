import Foundation
import StarhopCore
import StarhopSources
import Testing
@testable import StarhopStore

/// Nick's real djay library going into the store, from a copy at `build/djay-copy/` (gitignored, copied by
/// hand; never the live file), and onto his starter library when that's here too. Personal, so these run
/// only where the files are and skip elsewhere; they check counts only, and print one line of counts.
@Suite("Nick's djay library into the store (local copy)")
struct RealDjayImportTests {
    static let copyFolder = StoreFixture.repoRoot.appending(path: "build/djay-copy", directoryHint: .isDirectory)
    static let hasCopy = StoreFixture.exists(copyFolder.appending(path: "MediaLibrary.db"))
    static let hasBoth = hasCopy && StoreFixture.exists(StoreFixture.realLibrary)

    static func readCopy() throws -> DjayLibrary {
        let work = FileManager.default.temporaryDirectory.appending(path: "starhop-store-djay-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        return try DjayLibraryReader().readCopy(ofLibraryAt: copyFolder, workingIn: work)
    }

    @Test("Into an empty library: every djay song once, BPM and key on each analyzed one", .enabled(if: hasCopy))
    func emptyLibrary() throws {
        let djay = try Self.readCopy()
        let database = try StarhopDatabase.inMemory()
        let report = try database.sourceImporter.importSongs(djay.songsForImport(at: StoreFixture.importDate), at: StoreFixture.importDate)
        let analyzed = djay.songs.filter { $0.bpm != nil && $0.key != nil }.count
        #expect(report.summary.songs.added + report.summary.songs.updated + report.summary.songs.unchanged == djay.songs.count)
        #expect(try database.songs.count() == report.summary.songs.added)
        #expect(report.songsWithBPMAndKey == analyzed)
        #expect(try database.transitions.count() == 0, "history is never saved on its own")

        let songs = try database.songs.songs()
        #expect(songs.filter { $0.bpm?.source == .djay }.count == djay.songs.filter { $0.bpm != nil }.count)
        #expect(songs.allSatisfy { $0.refs.djayTitleID != nil })

        let again = try database.sourceImporter.importSongs(djay.songsForImport(at: StoreFixture.date(2 * 86_400)), at: StoreFixture.date(2 * 86_400))
        #expect(again.openingReport(named: "djay").isNothingNew)
        print("djay into an empty library:", report.summary.songs.added, "added,", report.summary.songs.updated, "merged within djay,",
              report.songsWithBPMAndKey, "with BPM and key")
    }

    @Test("Onto Nick's starter library: matched, not duplicated", .enabled(if: hasBoth))
    func ontoStarterLibrary() throws {
        let djay = try Self.readCopy()
        let database = try StarhopDatabase.inMemory()
        try database.importer.importFile(at: StoreFixture.realLibrary, at: StoreFixture.date(0))
        let starter = try database.songs.songs()
        let report = try database.sourceImporter.importSongs(djay.songsForImport(at: StoreFixture.importDate), at: StoreFixture.importDate)

        let after = try database.songs.songs()
        let starterIDs = Set(starter.map(\.id))
        let starterAfter = after.filter { starterIDs.contains($0.id) }
        #expect(starterAfter.count == starter.count, "no starter song lost")
        for song in starterAfter {
            let old = try #require(starter.first { $0.id == song.id })
            #expect(song.title == old.title && song.artist == old.artist && song.notes == old.notes)
            #expect(song.bpmOverride == old.bpmOverride && song.keyOverride == old.keyOverride)
        }
        #expect(try database.transitions.count() == 14)
        let matchedStarter = starterAfter.filter { $0.refs.djayTitleID != nil }.count
        print(
            "djay onto the starter library:", matchedStarter, "of", starter.count, "starter songs matched;",
            report.matches.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue) \($0.value)" }.joined(separator: ", "), ";",
            report.summary.songs.added, "added,", starterAfter.filter { $0.bpm?.source == .djay }.count, "starter songs now with djay BPM"
        )
    }
}
