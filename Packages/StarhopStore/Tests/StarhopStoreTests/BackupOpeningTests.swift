import Foundation
import StarhopCore
import Testing
@testable import StarhopStore

/// `BackupImporter.open(_:fileName:)`, the path the app's import sheet goes through.
@Suite("Opening a backup")
struct BackupOpeningTests {
    static let hasEnriched = StoreFixture.exists(StoreFixture.enrichedLibrary)

    @Test("A web bundle opens with its counts, facts and a place to start the map")
    func opens() throws {
        let database = try StarhopDatabase.inMemory()
        let report = try database.importer.open(try StoreFixture.data(), fileName: "Friday.segue.json", at: StoreFixture.importDate)
        #expect(report.fileName == "Friday.segue.json")
        #expect(report.summary.songs.added == 3)
        #expect(report.summary.transitions.added == 3)
        #expect(report.summary.ideas.added == 2)
        #expect(report.songsAlreadyHere == 0)
        #expect(!report.isNothingNew)
        // Night Drive has an analysis; Low Tide has overrides; the placeholder has neither.
        #expect(report.songsWithBPMAndKey == 2)
        #expect(report.chainStartID == "am:101")
    }

    @Test("The same file again is nothing new")
    func again() throws {
        let database = try StarhopDatabase.inMemory()
        let data = try StoreFixture.data()
        _ = try database.importer.open(data, fileName: "Friday.segue.json", at: StoreFixture.importDate)
        let report = try database.importer.open(data, fileName: "Friday.segue.json", at: StoreFixture.importDate)
        #expect(report.isNothingNew)
        #expect(report.songsAlreadyHere == 3)
        #expect(try database.songs.count() == 3)
    }

    @Test("Failures map to the three ways the app words them", arguments: [
        (#"not json"#, BackupOpeningFailure.notBackup),
        (#"[1, 2]"#, .notBackup),
        (#"{"tracks": []}"#, .notBackup),
        (#"{"app": "rekordbox", "version": 1}"#, .notBackup),
        (#"{"app": "segue", "version": 0}"#, .notBackup),
        (#"{"app": "starhop", "version": 1}"#, .notBackup),
        (#"{"app": "starhop", "version": 3}"#, .newerVersion),
        (#"{"app": "segue", "version": 2}"#, .newerVersion),
        (#"{"app": "segue", "version": 1, "tracks": "nope"}"#, .unreadable),
    ])
    func failures(json: String, expected: BackupOpeningFailure) throws {
        let database = try StarhopDatabase.inMemory()
        #expect(throws: expected) {
            try database.importer.open(Data(json.utf8), fileName: "file.json")
        }
        #expect(try database.songs.count() == 0, "a failed open changes nothing")
    }

    @Test("Nick's enriched library opens as 32 songs, 14 transitions and 7 ideas, keeping its preview estimates",
          .enabled(if: hasEnriched))
    func nicksEnrichedLibrary() throws {
        let database = try StarhopDatabase.inMemory()
        let data = try Data(contentsOf: StoreFixture.enrichedLibrary)
        let report = try database.importer.open(data, fileName: StoreFixture.enrichedLibrary.lastPathComponent)
        #expect(report.summary.songs.added == 32)
        #expect(report.summary.transitions.added == 14)
        #expect(report.summary.ideas.added == 7)
        #expect(report.summary.skippedTransitions == 0)
        #expect(try database.songs.count() == 32)
        #expect(try database.transitions.count() == 14)
        #expect(try database.ideas.count() == 7)
        #expect(report.songsWithBPMAndKey > 0)
        #expect(report.chainStartID != nil)

        let songs = try database.songs.songs()
        let estimated = songs.filter { $0.bpm?.source == .previewEstimate && $0.key?.source == .previewEstimate }
        #expect(estimated.count == report.songsWithBPMAndKey, "every analysis value is a preview estimate")
        let webValues = songs.filter { $0.bpm?.source == .web }
        #expect(webValues.isEmpty)

        let again = try database.importer.open(data, fileName: StoreFixture.enrichedLibrary.lastPathComponent)
        #expect(again.isNothingNew)
    }

    @Test("The same bytes under another name read the same preview estimates", .enabled(if: hasEnriched))
    func renamed() throws {
        let data = try Data(contentsOf: StoreFixture.enrichedLibrary)
        func estimated(openedAs name: String) throws -> Int {
            let database = try StarhopDatabase.inMemory()
            _ = try database.importer.open(data, fileName: name)
            return try database.songs.songs().filter { $0.bpm?.source == .previewEstimate }.count
        }
        let real = try estimated(openedAs: StoreFixture.enrichedLibrary.lastPathComponent)
        #expect(real > 0)
        #expect(try estimated(openedAs: "Library.segue.json") == real)
    }
}
