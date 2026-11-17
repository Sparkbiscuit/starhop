import Foundation
import StarhopCore
import Testing
@testable import StarhopSources

@Suite("djay library reader, on a made-up library")
struct DjayLibraryReaderTests {
    typealias Song = SyntheticDjayLibrary.Song
    typealias Play = SyntheticDjayLibrary.Play

    static let songs: [Song] = [
        Song(titleID: titleID(1), title: "Night Drive", artist: "Glass Harbor", duration: 201.5, isrc: "xx-a01-26-00001",
             catalogID: "1440833098", bpm: 124, keyIndex: 19),
        Song(titleID: titleID(2), title: "Low Tide", artist: "Glass Harbor", duration: 180,
             libraryID: "i.abc123", bpm: 126.5, keyIndex: 0),
        Song(titleID: titleID(3), title: "Warehouse Edit", artist: "", duration: 300),
        Song(titleID: titleID(4), title: "Half Time", artist: "Slow Club", duration: 240, isrc: "N/A",
             catalogID: "77", bpm: 87, manualBPM: 174, keyIndex: 7),
    ]

    static let plays: [Play] = [
        Play(itemID: "p1", session: "s1", titleID: titleID(1), deck: 1, start: 815_000_000),
        Play(itemID: "p2", session: "s1", titleID: titleID(2), deck: 2, start: 815_000_150),
        Play(itemID: "p3", session: "s1", titleID: titleID(3), deck: 1, start: 815_000_160), // 10s: browsing
        Play(itemID: "p4", session: "s2", titleID: titleID(1), deck: 2, start: 815_090_000),
        Play(itemID: "p5", session: "s2", titleID: titleID(2), deck: 1, start: 815_090_100),
    ]

    static func library() throws -> SyntheticDjayLibrary {
        let library = try SyntheticDjayLibrary()
        try library.write(songs: songs, plays: plays, sessions: ["s1", "s2"])
        return library
    }

    @Test("Songs: title, artist, duration, ISRC and the Apple Music catalog ID")
    func songs() throws {
        let library = try Self.library()
        let read = try DjayLibraryReader().read(databaseAt: library.databaseURL)
        #expect(read.songs.map(\.titleID) == Self.songs.map(\.titleID))

        let night = try #require(read.song(titleID: titleID(1)))
        #expect(night.title == "Night Drive" && night.artist == "Glass Harbor")
        #expect(night.duration == 201.5)
        #expect(night.isrc == "XXA012600001", "normalized")
        #expect(night.appleMusicCatalogID == "1440833098")

        let low = try #require(read.song(titleID: titleID(2)))
        #expect(low.appleMusicCatalogID == nil, "a library-only song has no catalog ID")
        #expect(low.isrc == nil)
        #expect(read.song(titleID: titleID(4))?.isrc == nil, "a malformed ISRC is dropped")
        #expect(read.song(titleID: titleID(3))?.artist == "")
    }

    @Test("BPM and key from the analysis index, the key through the provisional table")
    func bpmAndKey() throws {
        let library = try Self.library()
        let read = try DjayLibraryReader().read(databaseAt: library.databaseURL)
        let night = try #require(read.song(titleID: titleID(1)))
        #expect(night.bpm == 124 && !night.isManualBPM)
        #expect(night.keyIndex == 19)
        #expect(night.key == MusicalKey(tonic: 6, mode: .minor), "19 is F sharp minor")
        #expect(read.song(titleID: titleID(2))?.key == MusicalKey(tonic: 0, mode: .major))
        let warehouse = try #require(read.song(titleID: titleID(3)))
        #expect(warehouse.bpm == nil && warehouse.key == nil && warehouse.keyIndex == nil)
        #expect(read.keyMapping == .provisional)
    }

    @Test("A BPM set by hand in djay wins over its analysis")
    func manualBPM() throws {
        let library = try Self.library()
        let half = try #require(try DjayLibraryReader().read(databaseAt: library.databaseURL).song(titleID: titleID(4)))
        #expect(half.bpm == 174)
        #expect(half.isManualBPM)
        #expect(half.key == MusicalKey(tonic: 0, mode: .minor))
    }

    @Test("Another key table can be passed in, as a calibrated or remotely updated one will be")
    func otherKeyTable() throws {
        let library = try Self.library()
        let reversed = try #require(DjayKeyMapping(name: "test", isProvisional: false, keys: DjayKeyMapping.provisional.keys.reversed()))
        let read = try DjayLibraryReader(keyMapping: reversed).read(databaseAt: library.databaseURL)
        #expect(read.song(titleID: titleID(1))?.key == DjayKeyMapping.provisional.key(forIndex: 4))
        #expect(read.keyMapping.name == "test")
    }

    @Test("History: plays, sessions and the suggested transitions")
    func history() throws {
        let library = try Self.library()
        let read = try DjayLibraryReader().read(databaseAt: library.databaseURL)
        #expect(read.plays.count == 5)
        #expect(read.plays.map(\.itemID) == ["p1", "p2", "p3", "p4", "p5"], "oldest first")
        #expect(read.plays.first?.startTime == Date(timeIntervalSinceReferenceDate: 815_000_000))
        #expect(read.plays.first?.deck == 1 && read.plays[1].deck == 2)
        #expect(read.plays.first?.duration == 201.5)
        #expect(read.sessionCount == 2)

        // 1 then 2 in both sessions; 2 then 3 came 10 seconds in, so it's browsing.
        #expect(read.suggestedTransitions.count == 1)
        let suggestion = try #require(read.suggestedTransitions.first)
        #expect(suggestion.fromTitleID == titleID(1) && suggestion.toTitleID == titleID(2))
        #expect(suggestion.sessionCount == 2 && suggestion.playCount == 2)
        #expect(suggestion.lastPlayed == Date(timeIntervalSinceReferenceDate: 815_090_100))
    }

    @Test("A broken record is skipped and counted; the rest still read")
    func skipsBrokenRecords() throws {
        let library = try Self.library()
        try library.insertRecord("mediaItemTitleIDs", titleID(20), data: Data("bplist00 not tsaf".utf8))
        var truncated = TSAFWriter.record(DjayRecords.title(titleID(21), title: "Cut", artist: "Off", duration: 100))
        truncated.removeLast(3)
        try library.insertRecord("mediaItemTitleIDs", titleID(21), data: truncated)
        try library.insertRecord("mediaItemTitleIDs", "not-a-title-id", data: TSAFWriter.record(DjayRecords.title("x", title: "X", artist: "Y", duration: 1)))
        try library.insertRecord("globalMediaItemLocations", titleID(22), data: Data([0x54, 0x53, 0x41, 0x46]))
        try library.insertRecord("historySessionItems", "p9", data: TSAFWriter.record(.object("ADCHistorySessionItem", [("uuid", .string("p9"))])))
        try library.insertRecord("historySessions", "s9", data: Data())
        let rowid = try library.insertRecord("mediaItemAnalyzedData", "zz-not-hex", data: Data())
        try library.execute(
            "INSERT INTO secondaryIndex_mediaItemAnalyzedDataIndex (rowid, bpm, manualBPM, keySignatureIndex) VALUES (?, 120, NULL, 3)",
            [.integer(rowid)]
        )

        let read = try DjayLibraryReader().read(databaseAt: library.databaseURL)
        #expect(read.songs.count == 4)
        #expect(read.skipped == DjaySkippedRecords(titles: 3, analyses: 1, locations: 1, plays: 1, sessions: 1))
        #expect(read.skipped.total == 7)
        #expect(read.plays.count == 5)
        #expect(read.song(titleID: titleID(1))?.appleMusicCatalogID == "1440833098")
    }

    @Test("A length no song has is dropped, not trusted, and never traps on the way to milliseconds")
    func absurdLength() throws {
        let library = try SyntheticDjayLibrary()
        try library.write(
            songs: [
                Song(titleID: titleID(1), title: "Huge", artist: "Broken", duration: .greatestFiniteMagnitude, bpm: 120, keyIndex: 0),
                Song(titleID: titleID(2), title: "Day", artist: "Long", duration: 86_400),
            ],
            plays: [Play(itemID: "p1", session: "s1", titleID: titleID(1), deck: 1, start: 815_000_000)],
            sessions: ["s1"]
        )
        let read = try DjayLibraryReader().read(databaseAt: library.databaseURL)
        #expect(read.songs.count == 2)
        #expect(read.song(titleID: titleID(1))?.duration == nil)
        #expect(read.song(titleID: titleID(1))?.bpm == 120)
        #expect(read.song(titleID: titleID(2))?.duration == 86_400)
        #expect(read.plays.first?.duration == nil)

        let made = DjaySong(titleID: titleID(3), title: "By hand", artist: "", duration: 1e300).song(importedAt: Date())
        #expect(made.durationMs == nil && made.durationSource == nil)
        #expect(DjaySong(titleID: titleID(4), title: "Nan", artist: "", duration: .nan).song(importedAt: Date()).durationMs == nil)
    }

    @Test("An analysis with a key index outside 0 to 23 keeps its BPM and loses its key")
    func keyIndexOutOfRange() throws {
        let library = try SyntheticDjayLibrary()
        try library.write(songs: [Song(titleID: titleID(1), title: "A", artist: "B", duration: 100, bpm: 120, keyIndex: 24)])
        let song = try #require(try DjayLibraryReader().read(databaseAt: library.databaseURL).songs.first)
        #expect(song.bpm == 120)
        #expect(song.keyIndex == nil && song.key == nil)
    }

    @Test("The fingerprint of today's djay is recognized")
    func fingerprint() throws {
        let library = try Self.library()
        let read = try DjayLibraryReader().read(databaseAt: library.databaseURL)
        #expect(read.fingerprint == .recognized)
        #expect(read.fingerprint.isRecognized)
    }

    @Test("A newer analysis index is refused, with what it found")
    func refusesNewerIndex() throws {
        let library = try SyntheticDjayLibrary()
        library.analysisVersionTag = "3"
        try library.write(songs: Self.songs)
        let error = #expect(throws: DjayLibraryError.self) {
            try DjayLibraryReader().read(databaseAt: library.databaseURL)
        }
        guard case let .unrecognized(fingerprint) = error else {
            Issue.record("expected an unrecognized schema, got \(String(describing: error))")
            return
        }
        #expect(fingerprint.analysisIndexVersionTag == "3" && fingerprint.formatVersion == 2 && fingerprint.missing.isEmpty)
    }

    @Test("A newer model version is refused")
    func refusesNewerModel() throws {
        let library = try SyntheticDjayLibrary()
        library.modelVersion = 3
        try library.write(songs: Self.songs)
        let error = #expect(throws: DjayLibraryError.self) {
            try DjayLibraryReader().read(databaseAt: library.databaseURL)
        }
        guard case let .unrecognized(fingerprint) = error else {
            Issue.record("expected an unrecognized schema, got \(String(describing: error))")
            return
        }
        #expect(fingerprint.modelVersion == 3 && !fingerprint.isRecognized)
    }

    @Test("A database without the analysis index is refused, naming what's missing")
    func refusesMissingTable() throws {
        let library = try SyntheticDjayLibrary()
        try library.createSchema(includeAnalysisIndex: false)
        try library.writeVersions()
        let error = #expect(throws: DjayLibraryError.self) {
            try DjayLibraryReader().read(databaseAt: library.databaseURL)
        }
        guard case let .unrecognized(fingerprint) = error else {
            Issue.record("expected an unrecognized schema, got \(String(describing: error))")
            return
        }
        #expect(fingerprint.missing == [
                "secondaryIndex_mediaItemAnalyzedDataIndex.bpm",
                "secondaryIndex_mediaItemAnalyzedDataIndex.keySignatureIndex",
                "secondaryIndex_mediaItemAnalyzedDataIndex.rowid",
            ])
    }

    @Test("Some other SQLite database is refused")
    func refusesOtherDatabase() throws {
        let library = try SyntheticDjayLibrary()
        try library.execute("CREATE TABLE notes (id INTEGER PRIMARY KEY, text TEXT);")
        let error = #expect(throws: DjayLibraryError.self) {
            try DjayLibraryReader().read(databaseAt: library.databaseURL)
        }
        guard case let .unrecognized(fingerprint) = error else {
            Issue.record("expected an unrecognized schema, got \(String(describing: error))")
            return
        }
        #expect(fingerprint.missing.count == 10 && fingerprint.formatVersion == nil)
    }

    @Test("When most song records don't decode, the record format changed: refused")
    func refusesUndecodableRecords() throws {
        let library = try SyntheticDjayLibrary()
        try library.write(songs: [Self.songs[0]])
        for n in 30..<32 {
            try library.insertRecord("mediaItemTitleIDs", titleID(n), data: TSAFWriter.record(.object("X", []), version: (4, 0)))
        }
        #expect(throws: DjayLibraryError.undecodable(failed: 2, total: 3)) {
            try DjayLibraryReader().read(databaseAt: library.databaseURL)
        }
    }

    @Test("An empty library reads as empty")
    func empty() throws {
        let library = try SyntheticDjayLibrary()
        try library.write(songs: [])
        let read = try DjayLibraryReader().read(databaseAt: library.databaseURL)
        #expect(read.songs.isEmpty && read.plays.isEmpty && read.suggestedTransitions.isEmpty)
        #expect(read.sessionCount == 0 && read.skipped.total == 0)
    }

    @Test("No file is not found; a file that isn't SQLite is unreadable")
    func missingAndGarbage() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-djay-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(throws: DjayLibraryError.notFound) {
            try DjayLibraryReader().read(databaseAt: folder.appending(path: "MediaLibrary.db"))
        }
        let garbage = folder.appending(path: "garbage.db")
        try Data(repeating: 0x42, count: 4096).write(to: garbage)
        #expect(throws: DjayLibraryError.unreadable) {
            try DjayLibraryReader().read(databaseAt: garbage)
        }
    }
}
