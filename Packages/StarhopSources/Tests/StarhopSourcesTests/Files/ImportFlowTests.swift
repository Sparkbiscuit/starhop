import Foundation
import StarhopCore
import Testing
@testable import StarhopSources

/// The import's gate on matching, the jobs it makes of what it's given, folders of music, and the limit on
/// reading one file (code audit, 2026-11-18).
@Suite("Import flow: gate on matching, many URLs, folders, a limit on one file")
struct ImportFlowTests {
    // MARK: - The gate

    @Test("Import waits for matching to finish, not for a count")
    func gate() {
        var progress = ImportMatchProgress(total: 3)
        #expect(progress.isMatching)
        progress.match("a")
        progress.match("b")
        progress.match("c")
        // Every track answered, and matching still hasn't said it's done: Import waits.
        #expect(progress.matchedCount == 3)
        #expect(progress.isMatching)
        progress.finish()
        #expect(!progress.isMatching)
    }

    @Test("A choice made by hand fills the count but doesn't open the gate, and no late result replaces it")
    func choiceByHand() {
        var progress = ImportMatchProgress(total: 2)
        progress.choose("a")
        progress.choose("b")
        #expect(progress.matchedCount == 2)
        #expect(progress.isMatching)
        #expect(!progress.accepts("a"))
        #expect(progress.accepts("c"))
        progress.finish()
        #expect(!progress.isMatching)
    }

    @Test("A resolver that never reports a track doesn't keep Import shut once matching ends")
    func silentResolverDoesNotBlock() {
        var progress = ImportMatchProgress(total: 5)
        progress.match(["a", "b"])
        progress.finish()
        #expect(progress.matchedCount == 2)
        #expect(!progress.isMatching)
    }

    @Test("A review of nothing is not matching")
    func empty() {
        #expect(!ImportMatchProgress(total: 0).isMatching)
    }

    // MARK: - Many URLs

    private func url(_ path: String) -> URL { URL(fileURLWithPath: "/Users/dj/" + path) }

    @Test("Every music file is one review; every other file a job of its own, none dropped")
    func jobs() {
        let urls = [url("a.csv"), url("one.mp3"), url("collection.xml"), url("two.flac"), url("Starhop backup.starhop.json")]
        let jobs = ImportJobs.plan(urls, isFolder: { _ in false })
        #expect(jobs == [
            .file(url("a.csv"), kind: .csv),
            .music(files: [url("one.mp3"), url("two.flac")], folders: []),
            .file(url("collection.xml"), kind: .rekordbox),
            .file(url("Starhop backup.starhop.json"), kind: .backup),
        ])
    }

    @Test("Several CSV playlists are several jobs, in order")
    func severalCSVs() {
        let jobs = ImportJobs.plan([url("b.csv"), url("a.csv")], isFolder: { _ in false })
        #expect(jobs == [.file(url("b.csv"), kind: .csv), .file(url("a.csv"), kind: .csv)])
    }

    @Test("Files it doesn't open are left out, unless that's everything")
    func unsupported() {
        #expect(ImportJobs.plan([url("notes.txt"), url("a.csv")], isFolder: { _ in false }) == [.file(url("a.csv"), kind: .csv)])
        #expect(ImportJobs.plan([url("notes.txt"), url("photo.png")], isFolder: { _ in false }) == [.unsupported(url("notes.txt"))])
        #expect(ImportJobs.plan([], isFolder: { _ in false }).isEmpty)
    }

    @Test("A single file is a single job, as before")
    func single() {
        #expect(ImportJobs.plan([url("a.csv")], isFolder: { _ in false }) == [.file(url("a.csv"), kind: .csv)])
        #expect(ImportJobs.plan([url("one.mp3")], isFolder: { _ in false }) == [.music(files: [url("one.mp3")], folders: [])])
    }

    @Test("Folders join the music review, wherever they come among the files")
    func foldersAreMusic() {
        let folder = url("Music/House")
        let jobs = ImportJobs.plan([url("a.csv"), folder, url("one.mp3")], isFolder: { $0 == folder })
        #expect(jobs == [.file(url("a.csv"), kind: .csv), .music(files: [url("one.mp3")], folders: [folder])])
        #expect(ImportJobs.plan([folder], isFolder: { $0 == folder }) == [.music(files: [], folders: [folder])])
    }

    // MARK: - Folders

    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-folder-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func touch(_ folder: URL, _ path: String) throws {
        let url = folder.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: url)
    }

    @Test("A folder gives its music, folders under it too, in path order, and nothing else")
    func musicInAFolder() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        for path in ["b.mp3", "a.flac", "Sub/c.m4a", "Sub/Deeper/d.wav", "notes.txt", "cover.jpg", ".hidden.mp3", "Sub/.DS_Store"] {
            try touch(folder, path)
        }
        // A package, which is a folder to the disk and a file to a person: left alone.
        try touch(folder, "Library.photoslibrary/inside.mp3")
        let found = ImportFolder.musicFiles(in: folder)
        #expect(found.leftOut == 0)
        // The disk may answer with the real path of a temporary folder (/private/var for /var).
        let root = folder.resolvingSymlinksInPath().path + "/"
        let names = found.files.map { $0.resolvingSymlinksInPath().path.replacingOccurrences(of: root, with: "") }
        #expect(names == ["a.flac", "b.mp3", "Sub/c.m4a", "Sub/Deeper/d.wav"])
    }

    @Test("Past the limit, the first by path are kept and the rest counted")
    func limit() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        for n in 1...12 { try touch(folder, "song \(n).mp3") }
        let found = ImportFolder.musicFiles(in: folder, limit: 5)
        #expect(found.files.map(\.lastPathComponent) == ["song 1.mp3", "song 2.mp3", "song 3.mp3", "song 4.mp3", "song 5.mp3"])
        #expect(found.leftOut == 7)
    }

    @Test("The limit is for the whole import: each folder gets what the ones before it left, files picked alone counted")
    func limitIsPerImport() throws {
        let first = try makeFolder(), second = try makeFolder(), third = try makeFolder()
        defer { for folder in [first, second, third] { try? FileManager.default.removeItem(at: folder) } }
        for n in 1...7 { try touch(first, "a \(n).mp3"); try touch(second, "b \(n).mp3") }
        try touch(third, "c 1.mp3")

        let both = ImportFolder.musicFiles(inEach: [first, second, third], limit: 10)
        #expect(both.map(\.found.files.count) == [7, 3, 0])
        #expect(both.map(\.found.leftOut) == [0, 4, 1])
        #expect(both.map(\.folder) == [first, second, third])
        // Two folders of 2,000 are 2,000 in all, not 4,000: here the same with a limit of 10 and two of 7.
        #expect(both.reduce(0) { $0 + $1.found.files.count } == 10)

        // Four files picked on their own use four of the ten.
        let withFiles = ImportFolder.musicFiles(inEach: [first, second], taken: 4, limit: 10)
        #expect(withFiles.map(\.found.files.count) == [6, 0])
        #expect(withFiles.map(\.found.leftOut) == [1, 7])

        // Already over the limit: nothing from any folder, all of it left out.
        let over = ImportFolder.musicFiles(inEach: [first], taken: 12, limit: 10)
        #expect(over.map(\.found.files.count) == [0])
        #expect(over.map(\.found.leftOut) == [7])

        // The real limit is 2,000.
        #expect(ImportFolder.fileLimit == 2_000)
        #expect(ImportFolder.musicFiles(inEach: []).isEmpty)
    }

    @Test("A folder that isn't there, or has no music, is nothing")
    func nothing() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try touch(folder, "readme.txt")
        #expect(ImportFolder.musicFiles(in: folder) == ImportFolder.Found(files: [], leftOut: 0))
        let missing = folder.appending(path: "nowhere")
        #expect(ImportFolder.musicFiles(in: missing).files.isEmpty)
        #expect(ImportJobs.isFolder(folder))
        #expect(!ImportJobs.isFolder(folder.appending(path: "readme.txt")))
    }

    // MARK: - A limit on one file

    private func track(_ id: String) -> ImportedTrack {
        ImportedTrack(id: id, title: "Song \(id)", artist: "A", album: "", durationSource: .file, fallbackSongID: "file:\(id)")
    }

    @Test("A file that never answers is skipped at the limit and the rest still read")
    func hungFileIsSkipped() async throws {
        let reader = AudioFileReader(readFile: { url, id, _ in
            if url.lastPathComponent == "stuck.mp3" {
                // Never comes back, and never looks at cancellation.
                return await withCheckedContinuation { (_: CheckedContinuation<ImportedTrack?, Never>) in }
            }
            return ImportedTrack(id: id, title: url.lastPathComponent, artist: "A", album: "", durationSource: .file, fallbackSongID: "file:" + id)
        })
        let urls = [url("a.mp3"), url("stuck.mp3"), url("b.mp3")]
        let clock = ContinuousClock()
        let started = clock.now
        let batch = try await reader.read(urls, fileTimeLimit: .milliseconds(300))
        let elapsed = clock.now - started
        #expect(batch.tracks.map(\.title) == ["a.mp3", "b.mp3"])
        #expect(batch.skipped == 1)
        #expect(elapsed < .seconds(30), "took \(elapsed)")
    }

    @Test("When every file hangs there's nothing to import, and it says so on time")
    func everyFileHangs() async {
        let reader = AudioFileReader(readFile: { _, _, _ in
            await withCheckedContinuation { (_: CheckedContinuation<ImportedTrack?, Never>) in }
        })
        await #expect(throws: AudioFileError.noAudio) {
            try await reader.read([url("a.mp3"), url("b.mp3")], fileTimeLimit: .milliseconds(100))
        }
    }

    @Test("Cancelling the read stops it at the next file")
    func cancelled() async {
        let counter = Counter()
        let reader = AudioFileReader(readFile: { _, id, _ in
            counter.add()
            try? await Task.sleep(for: .milliseconds(50))
            return ImportedTrack(id: id, title: id, artist: "A", album: "", durationSource: .file, fallbackSongID: "file:" + id)
        })
        let urls = (0..<200).map { url("song \($0).mp3") }
        let task = Task { try? await reader.read(urls) }
        try? await Task.sleep(for: .milliseconds(200))
        task.cancel()
        _ = await task.value
        #expect(counter.value < 50, "read \(counter.value) files after the cancel")
    }

    @Test("Reading says how many files are done, of how many, after each one, the skipped included")
    func readingProgress() async throws {
        let reader = AudioFileReader(readFile: { url, id, _ in
            // The third never reads, as a file that won't open.
            if url.lastPathComponent == "song 3.mp3" { return nil }
            return ImportedTrack(id: id, title: url.lastPathComponent, artist: "A", album: "", durationSource: .file, fallbackSongID: "file:" + id)
        })
        let heard = Counter()
        let totals = Counter()
        let urls = (1...5).map { url("song \($0).mp3") }
        let batch = try await reader.read(urls, progress: { done, total in
            heard.add()
            if done == heard.value { totals.add(total) }
        })
        #expect(batch.tracks.count == 4)
        #expect(batch.skipped == 1)
        #expect(heard.value == 5)
        // Each report named the files done so far, in order, and all of five.
        #expect(totals.value == 5 * 5)
    }

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0

        var value: Int {
            lock.lock()
            defer { lock.unlock() }
            return count
        }

        func add(_ amount: Int = 1) {
            lock.lock()
            count += amount
            lock.unlock()
        }
    }
}
