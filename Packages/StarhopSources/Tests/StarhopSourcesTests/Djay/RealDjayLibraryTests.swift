import Foundation
import StarhopCore
import Testing
@testable import StarhopSources

/// Nick's real djay library, read from a copy at `build/djay-copy/` (gitignored, made by hand from
/// `~/Music/djay/djay Media Library.djayMediaLibrary/`; never the live file). It's personal, so these run
/// only where the copy is and skip elsewhere, and they check counts and shapes only: a failure never prints
/// a song. The one line they print is counts.
@Suite("Nick's djay library (local copy)")
struct RealDjayLibraryTests {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // Djay
        .deletingLastPathComponent() // StarhopSourcesTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // StarhopSources
        .deletingLastPathComponent() // Packages
        .deletingLastPathComponent() // the repository root
    static let copyFolder = repoRoot.appending(path: "build/djay-copy", directoryHint: .isDirectory)
    static let hasCopy = FileManager.default.fileExists(atPath: copyFolder.appending(path: "MediaLibrary.db").path)

    /// Reads a second copy of the copy, as the app does, so even `build/djay-copy` is left as it is.
    static func read() throws -> DjayLibrary {
        let work = try workFolder()
        defer { try? FileManager.default.removeItem(at: work) }
        return try DjayLibraryReader().readCopy(ofLibraryAt: copyFolder, workingIn: work)
    }

    /// The copy's database, copied again and opened read-only.
    static func withDatabase(_ body: (ReadOnlySQLite) throws -> Void) throws {
        let work = try workFolder()
        defer { try? FileManager.default.removeItem(at: work) }
        let snapshot = try DjayLibrarySnapshot.copy(libraryFolder: copyFolder, into: work)
        try body(try ReadOnlySQLite(url: snapshot.databaseURL))
    }

    static func workFolder() throws -> URL {
        let work = FileManager.default.temporaryDirectory.appending(path: "starhop-djay-real-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        return work
    }

    @Test("It reads whole: a recognized schema, nothing skipped, and the shapes hold", .enabled(if: hasCopy))
    func readsWhole() throws {
        let library = try Self.read()
        #expect(library.fingerprint.isRecognized)
        #expect(library.skipped.total == 0)
        #expect(!library.songs.isEmpty)
        #expect(Set(library.songs.map(\.titleID)).count == library.songs.count)

        for song in library.songs {
            #expect(song.titleID.count == 32)
            #expect(song.duration.map { $0 > 0 } ?? true)
            if let isrc = song.isrc { #expect(isrc.count == 12) }
            if let catalogID = song.appleMusicCatalogID { #expect(Int(catalogID) != nil) }
            if let bpm = song.bpm { #expect(bpm > 40 && bpm < 300) }
            #expect((song.keyIndex == nil) == (song.key == nil))
            #expect(SongID.scheme(of: song.preferredSongID) != nil)
        }
        let known = Set(library.songs.map(\.titleID))
        #expect(library.plays.allSatisfy { known.contains($0.titleID) })
        #expect(library.plays.allSatisfy { $0.deck != nil })
        #expect(zip(library.plays, library.plays.dropFirst()).allSatisfy { $0.startTime <= $1.startTime })
        for suggestion in library.suggestedTransitions {
            #expect(known.contains(suggestion.fromTitleID) && known.contains(suggestion.toTitleID))
            #expect(suggestion.fromTitleID != suggestion.toTitleID)
            #expect(suggestion.sessionCount >= 1 && suggestion.playCount >= suggestion.sessionCount)
        }
        let ranks = library.suggestedTransitions.map(\.sessionCount)
        #expect(ranks == ranks.sorted(by: >))

        let songs = library.songs
        print(
            "djay copy:", songs.count, "songs,",
            songs.filter { $0.bpm != nil }.count, "with BPM,",
            songs.filter { $0.key != nil }.count, "with key,",
            songs.filter { $0.isrc != nil }.count, "with ISRC,",
            songs.filter { $0.appleMusicCatalogID != nil }.count, "with Apple Music IDs,",
            songs.filter(\.isManualBPM).count, "hand-set BPM,",
            library.plays.count, "plays in", library.sessionCount, "sessions,",
            library.suggestedTransitions.count, "suggested transitions",
            "(\(library.suggestedTransitions.filter { $0.sessionCount > 1 }.count) in 2+ sessions),",
            library.skipped.total, "records skipped"
        )
    }

    @Test("Every analysis record's TSAF agrees with the plain-SQL index", .enabled(if: hasCopy))
    func decoderAgreesWithIndex() throws {
        var compared = 0
        try Self.withDatabase { database in
            try database.forEachRow("""
                SELECT d.key, d.data, i.bpm, i.keySignatureIndex FROM secondaryIndex_mediaItemAnalyzedDataIndex AS i
                JOIN database2 AS d ON d.rowid = i.rowid WHERE d.collection = 'mediaItemAnalyzedData'
                """) { row in
                let object = try TSAFDecoder.decodeObject(try #require(row.blob(1)))
                #expect(object.string("uuid") == row.text(0))
                #expect(object.number("bpm").map { abs($0 - (row.double(2) ?? -1)) < 0.001 } == true)
                #expect(object.integer("keySignatureIndex") == row.integer(3))
                #expect(object.array("titleIDs")?.first?.object?.string("uuid") == row.text(0))
                compared += 1
            }
        }
        #expect(compared > 0)
    }

    @Test("Every record of the five collections decodes with no bytes left over", .enabled(if: hasCopy))
    func everyRecordDecodes() throws {
        let collections = ["mediaItemTitleIDs", "mediaItemAnalyzedData", "globalMediaItemLocations", "historySessionItems", "historySessions"]
        try Self.withDatabase { database in
            for collection in collections {
                var failures = 0
                var total = 0
                try database.forEachRow("SELECT data FROM database2 WHERE collection = ?", [collection]) { row in
                    total += 1
                    if (try? TSAFDecoder.decodeObject(row.blob(0) ?? Data())) == nil { failures += 1 }
                }
                #expect(total > 0)
                #expect(failures == 0, "\(failures) of \(total) \(collection) records failed")
            }
        }
    }
}
