import Foundation
import StarhopCore
import Testing
@testable import StarhopSources

@Suite("djay library copy")
struct DjaySnapshotTests {
    static func workFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-djay-work-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Each file in `folder`, with its bytes and modification date.
    static func contents(of folder: URL) throws -> [String: (Data, Date?)] {
        var contents: [String: (Data, Date?)] = [:]
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
            let url = folder.appending(path: name)
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            contents[name] = (try Data(contentsOf: url), attributes[.modificationDate] as? Date)
        }
        return contents
    }

    @Test("A live WAL library: the copy takes the WAL, reads what's only in it, and leaves the source as it was")
    func walLibrary() throws {
        let library = try SyntheticDjayLibrary()
        try library.write(songs: Array(DjayLibraryReaderTests.songs.prefix(2)))
        try library.switchToWAL()
        // Written after the switch with checkpoints off, so this song is only in the WAL, as djay's newest are.
        try library.add(.init(titleID: titleID(9), title: "Fresh", artist: "New", duration: 190, catalogID: "909", bpm: 128, keyIndex: 2))
        let names = try FileManager.default.contentsOfDirectory(atPath: library.folder.path)
        #expect(Set(names) == ["MediaLibrary.db", "MediaLibrary.db-wal", "MediaLibrary.db-shm"])

        let before = try Self.contents(of: library.folder)
        let work = try Self.workFolder()
        defer { try? FileManager.default.removeItem(at: work) }

        let read = try DjayLibraryReader().readCopy(ofLibraryAt: library.folder, workingIn: work)
        #expect(read.songs.count == 3)
        #expect(read.song(titleID: titleID(9))?.appleMusicCatalogID == "909")
        #expect(read.song(titleID: titleID(9))?.key == MusicalKey(tonic: 1, mode: .major))

        let after = try Self.contents(of: library.folder)
        #expect(Set(after.keys) == Set(before.keys))
        for (name, (data, date)) in before {
            #expect(after[name]?.0 == data, "\(name) changed")
            #expect(after[name]?.1 == date, "\(name) was touched")
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.path).isEmpty, "the copy is removed after reading")
    }

    @Test("A library without a WAL copies too")
    func noWAL() throws {
        let library = try SyntheticDjayLibrary()
        try library.write(songs: DjayLibraryReaderTests.songs)
        let work = try Self.workFolder()
        defer { try? FileManager.default.removeItem(at: work) }
        let snapshot = try DjayLibrarySnapshot.copy(libraryFolder: library.folder, into: work)
        #expect(snapshot.folder.deletingLastPathComponent().standardizedFileURL == work.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: snapshot.databaseURL.path))
        #expect(try DjayLibraryReader().read(databaseAt: snapshot.databaseURL).songs.count == 4)
        snapshot.remove()
        snapshot.remove()
        #expect(!FileManager.default.fileExists(atPath: snapshot.folder.path))
    }

    @Test("A copy that fails part way (djay removing its WAL as it quits) is made again")
    func retriesAFailedCopy() throws {
        let library = try SyntheticDjayLibrary()
        try library.write(songs: DjayLibraryReaderTests.songs)
        let work = try Self.workFolder()
        defer { try? FileManager.default.removeItem(at: work) }

        let flaky = FlakyFileManager(failures: 2)
        let snapshot = try DjayLibrarySnapshot.copy(libraryFolder: library.folder, into: work, fileManager: flaky)
        #expect(flaky.copies == 3)
        #expect(try DjayLibraryReader().read(databaseAt: snapshot.databaseURL).songs.count == 4)
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.path).count == 1, "the failed copies are gone")
        snapshot.remove()

        let broken = FlakyFileManager(failures: 99)
        #expect(throws: DjayLibraryError.unreadable) {
            try DjayLibrarySnapshot.copy(libraryFolder: library.folder, into: work, fileManager: broken)
        }
        #expect(broken.copies == 3, "three tries, then it gives up")
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.path).isEmpty)
    }

    @Test("No library folder is not found, and leaves nothing behind")
    func notFound() throws {
        let work = try Self.workFolder()
        defer { try? FileManager.default.removeItem(at: work) }
        #expect(throws: DjayLibraryError.notFound) {
            try DjayLibraryReader().readCopy(ofLibraryAt: work.appending(path: "nowhere"), workingIn: work)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.path).isEmpty)
    }

    @Test("A refused library still has its copy removed")
    func refusedCopyRemoved() throws {
        let library = try SyntheticDjayLibrary()
        library.modelVersion = 9
        try library.write(songs: DjayLibraryReaderTests.songs)
        let work = try Self.workFolder()
        defer { try? FileManager.default.removeItem(at: work) }
        #expect(throws: DjayLibraryError.self) {
            try DjayLibraryReader().readCopy(ofLibraryAt: library.folder, workingIn: work)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.path).isEmpty)
    }

    @Test("The library lives at Music/djay/djay Media Library.djayMediaLibrary")
    func libraryPath() {
        let music = URL(fileURLWithPath: "/Users/someone/Music", isDirectory: true)
        #expect(DjayLibrarySnapshot.libraryFolder(inMusicFolder: music).path == "/Users/someone/Music/djay/djay Media Library.djayMediaLibrary")
    }
}

/// A file manager whose first `failures` copies throw, as when djay removes its WAL between the check and the
/// copy. Used by one test at a time.
final class FlakyFileManager: FileManager, @unchecked Sendable {
    private var failuresLeft: Int
    private(set) var copies = 0

    init(failures: Int) {
        failuresLeft = failures
        super.init()
    }

    override func copyItem(at srcURL: URL, to dstURL: URL) throws {
        // Count each attempt at the database, the first file of every copy.
        if srcURL.lastPathComponent == DjayLibrarySnapshot.databaseName { copies += 1 }
        if failuresLeft > 0 {
            failuresLeft -= 1
            throw CocoaError(.fileNoSuchFile)
        }
        try super.copyItem(at: srcURL, to: dstURL)
    }
}

@Suite("djay songs as library songs")
struct DjayImportConversionTests {
    static let date = Date(timeIntervalSince1970: 1_794_860_000)

    @Test("The new song's ID: Apple Music, then ISRC, then a local ID made from djay's title ID")
    func preferredID() throws {
        var song = DjaySong(titleID: titleID(1), title: "A", artist: "B", isrc: "XXA012600001", appleMusicCatalogID: "123")
        #expect(song.preferredSongID == "am:123")
        song.appleMusicCatalogID = nil
        #expect(song.preferredSongID == "isrc:XXA012600001")
        song.isrc = nil
        #expect(song.preferredSongID == "local:00000000-0000-0000-0000-000000abc001")
        #expect(song.preferredSongID == song.preferredSongID, "the same every time")
        let odd = DjaySong(titleID: "not hex", title: "A", artist: "B")
        #expect(odd.preferredSongID == odd.preferredSongID)
        #expect(SongID.scheme(of: odd.preferredSongID) == .local)
    }

    @Test("A library song: djay's BPM and key at tier 1, its length, its title ID, and where it came from")
    func song() throws {
        let djay = DjaySong(
            titleID: titleID(1), title: "Night Drive", artist: "Glass Harbor", duration: 201.4996,
            isrc: "XXA012600001", appleMusicCatalogID: "123", bpm: 124, keyIndex: 19, key: MusicalKey(tonic: 6, mode: .minor)
        )
        let song = djay.song(importedAt: Self.date)
        #expect(song.id == "am:123")
        #expect(song.title == "Night Drive" && song.artist == "Glass Harbor")
        #expect(song.durationMs == 201_500)
        #expect(song.durationSource == .djay)
        #expect(LengthCredit(song) == .djApp)
        #expect(song.isrc == "XXA012600001" && song.appleMusicId == "123")
        #expect(song.refs.djayTitleID == titleID(1))
        #expect(song.bpm == ResolvedValue(value: 124, source: .djay, confidence: 1, date: Self.date))
        #expect(song.key == ResolvedValue(value: MusicalKey(tonic: 6, mode: .minor), source: .djay, confidence: 1, date: Self.date))
        #expect(song.bpm?.source.tier == 1)
        #expect(song.origin == SongOrigin(kind: .djay, confidence: .exact))
        #expect(song.addedAt == Self.date && song.updatedAt == Self.date)
        #expect(song.bpmOverride == nil && song.keyOverride == nil, "a reader never writes the user's tier")

        let bare = DjaySong(titleID: titleID(2), title: "Bare", artist: "").song(importedAt: Self.date)
        #expect(bare.durationMs == nil && bare.durationSource == nil)
        #expect(bare.bpm == nil && bare.key == nil)
    }

    @Test("Confirmed suggestions become transitions from djay history, between the songs' incoming IDs")
    func transitions() throws {
        let library = DjayLibrary(songs: [
            DjaySong(titleID: titleID(1), title: "A", artist: "X", appleMusicCatalogID: "1"),
            DjaySong(titleID: titleID(2), title: "B", artist: "Y", isrc: "XXA012600002"),
        ])
        let played = Date(timeIntervalSinceReferenceDate: 815_000_000)
        let suggestions = [
            DjaySuggestedTransition(fromTitleID: titleID(1), toTitleID: titleID(2), sessionCount: 2, playCount: 3, firstPlayed: played, lastPlayed: played),
            DjaySuggestedTransition(fromTitleID: titleID(1), toTitleID: titleID(7), sessionCount: 1, playCount: 1, firstPlayed: played, lastPlayed: played),
        ]
        let transitions = library.transitions(for: suggestions, at: Self.date)
        #expect(transitions.count == 1, "a song the library doesn't hold drops its suggestion")
        let transition = try #require(transitions.first)
        #expect(transition.from == "am:1" && transition.to == "isrc:XXA012600002")
        #expect(transition.kind == .transition)
        #expect(transition.source == .djayHistory)
        #expect(transition.status == .tested)
        #expect(transition.createdAt == Self.date)
        #expect(transition.id == TransitionID.make(from: "am:1", to: "isrc:XXA012600002", kind: .transition))
        #expect(library.songsForImport(at: Self.date).map(\.id) == ["am:1", "isrc:XXA012600002"])
    }
}
