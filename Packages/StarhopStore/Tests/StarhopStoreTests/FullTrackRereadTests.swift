import Foundation
import StarhopCore
import Synchronization
import Testing
@testable import StarhopStore

/// Whole files across launches (docs/plans/analyzer.md, step 5 and 3.4): bookmarks kept at import, files
/// resolved and read at launch, a raised floor re-reading exactly the older files once each, each song's
/// state, and Read Again and Locate File. A stub stands in for `FullTrackAnalyzer`, another for bookmarks.
@Suite("Whole files: bookmarks, launches and re-reading")
@MainActor
struct FullTrackRereadTests {
    let added = StoreFixture.date(0)
    let earlier = StoreFixture.date(1800)
    let aMinor = MusicalKey(tonic: 9, mode: .minor)
    let cMajor = MusicalKey(tonic: 0, mode: .major)
    /// The whole-file floors as `Analyzer.fullTrackVersions` has them.
    let versions = AnalyzerVersions(current: 3, bpm: 3, key: 3, energy: 3)
    /// A later build whose whole-file key changed (a new model): only the key floor rises.
    let keyRaised = AnalyzerVersions(current: 4, bpm: 3, key: 4, energy: 3)

    func whole<V>(_ value: V, version: Int = 3) -> ResolvedValue<V> {
        ResolvedValue(value: value, source: .fullTrackAnalysis, confidence: 0.8, date: earlier, analyzerVersion: version)
    }

    func estimates(bpm: Double? = 124, key: MusicalKey? = nil, energy: Int = 7, version: Int = 3) -> AnalyzerEstimates {
        AnalyzerEstimates(
            bpm: bpm.map { whole($0, version: version) },
            key: whole(key ?? aMinor, version: version),
            energy: whole(energy, version: version)
        )
    }

    func fingerprint(_ n: Int) -> String {
        "\(3_000_000 + n)-\(String(format: "%016x", n))"
    }

    func path(_ n: Int) -> String {
        "/Music/Track \(n).mp3"
    }

    func fileSong(_ n: Int, read: Bool = false) -> Song {
        var song = Song(id: SongID.file(fingerprint: fingerprint(n)), title: "Track \(n)", artist: "X",
                        refs: SongRefs(fileFingerprint: fingerprint(n)), addedAt: added)
        if read {
            song.bpm = whole(124.0)
            song.key = whole(aMinor)
            song.energy = whole(7)
        }
        return song
    }

    func job(_ n: Int) -> FullTrackQueue.Job {
        FullTrackQueue.Job(file: ScopedFile(URL(fileURLWithPath: path(n))), fingerprint: fingerprint(n), songID: SongID.file(fingerprint: fingerprint(n)))
    }

    /// A row as an import would have left it, with the stub's bookmark for the file's path.
    func row(_ n: Int, tried: Int? = nil, outcome: LocalFile.Outcome? = nil, missing: LocalFile.Missing? = nil) -> LocalFile {
        LocalFile(fingerprint: fingerprint(n), songID: SongID.file(fingerprint: fingerprint(n)), bookmark: Bookmarks.data(path(n)),
                  displayName: "Track \(n).mp3", lastSeenAt: added, triedVersion: tried, outcome: outcome, missing: missing)
    }

    /// Bookmarks that are the file's path: every file is found where it was, unless told otherwise.
    final class Bookmarks: Sendable {
        struct State {
            var made: [String] = []
            var resolved: [String] = []
            var answers: [String: FileBookmarks.Resolution] = [:]
        }
        let state = Mutex(State())

        static func data(_ path: String) -> Data { Data(("bm:" + path).utf8) }
        static func path(_ data: Data) -> String { String(decoding: data.dropFirst(3), as: UTF8.self) }

        func answer(_ path: String, _ resolution: FileBookmarks.Resolution?) { state.withLock { $0.answers[path] = resolution } }
        var made: [String] { state.withLock { $0.made } }
        var resolved: [String] { state.withLock { $0.resolved } }

        var bookmarks: FileBookmarks {
            FileBookmarks(
                make: { [self] url in
                    state.withLock { $0.made.append(url.path) }
                    return Self.data(url.path)
                },
                resolve: { [self] data in
                    let path = Self.path(data)
                    return state.withLock { s in
                        s.resolved.append(path)
                        return s.answers[path] ?? .found(URL(fileURLWithPath: path), refreshed: nil)
                    }
                }
            )
        }
    }

    /// A stub analyzer: answers by file name (`answers`), holds the files named in `holding` until cancelled
    /// or let go, and otherwise reads `fallback`.
    final class Reader: Sendable {
        struct State {
            var calls: [String] = []
            var answers: [String: FullTrackQueue.Reading] = [:]
            var holding: Set<String> = []
        }
        let state = Mutex(State())
        let fallback: AnalyzerEstimates

        init(_ fallback: AnalyzerEstimates) {
            self.fallback = fallback
        }

        var calls: [String] { state.withLock { $0.calls } }
        func answer(_ name: String, _ reading: FullTrackQueue.Reading) { state.withLock { $0.answers[name] = reading } }
        func hold(_ names: String...) { state.withLock { $0.holding.formUnion(names) } }
        func release() { state.withLock { $0.holding = [] } }

        var read: FullTrackQueue.Read {
            { [self] url, _ in
                let name = url.lastPathComponent
                state.withLock { $0.calls.append(name) }
                try? await Task.sleep(for: .milliseconds(1))
                while state.withLock({ $0.holding.contains(name) }) {
                    if Task.isCancelled { return .cancelled }
                    try? await Task.sleep(for: .milliseconds(2))
                }
                if Task.isCancelled { return .cancelled }
                return state.withLock { $0.answers[name] } ?? .read(fallback)
            }
        }
    }

    func eventually(within limit: Duration = .seconds(10), _ condition: () throws -> Bool) async rethrows -> Bool {
        let clock = ContinuousClock()
        let end = clock.now.advanced(by: limit)
        while try !condition() {
            if clock.now > end { return false }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return true
    }

    /// A launch: a new queue on the same database loads the rows and checks the files.
    func launch(_ database: StarhopDatabase, versions: AnalyzerVersions, reader: Reader, bookmarks: Bookmarks) async -> FullTrackQueue {
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, bookmarks: bookmarks.bookmarks, read: reader.read)
        await queue.loadFiles(from: database)
        await queue.checkFiles(in: database)
        return queue
    }

    // MARK: - Across a quit

    @Test("An import keeps each file's bookmark; after a quit mid-read, the next launch reads only the rest")
    func quitMidRead() async throws {
        let database = try StarhopDatabase.inMemory()
        for n in 0..<3 { try database.songs.save(fileSong(n)) }
        let bookmarks = Bookmarks()
        let reader = Reader(estimates())
        reader.hold("Track 1.mp3")
        let first = FullTrackQueue(versions: versions, maxConcurrent: 1, bookmarks: bookmarks.bookmarks, read: reader.read)
        first.enqueue([job(0), job(1), job(2)], into: database)
        #expect(await eventually { first.outcomes[fingerprint(0)] == .written && first.inFlight[fingerprint(1)] != nil })
        #expect(try await eventually { try database.localFiles.all().allSatisfy { $0.bookmark != nil } && first.files.count == 3 })
        #expect(Set(bookmarks.made) == Set((0..<3).map(path)), "each bookmark made while the import held the file")
        let rows = try database.localFiles.all()
        #expect(rows.map(\.displayName) == ["Track 0.mp3", "Track 1.mp3", "Track 2.mp3"])
        #expect(rows.map(\.triedVersion) == [3, nil, nil])
        #expect(rows.map(\.songID) == (0..<3).map { SongID.file(fingerprint: fingerprint($0)) })
        #expect(first.fileState(for: fileSong(0)) == .read)
        #expect(first.fileState(for: fileSong(1)) == .reading)
        #expect(first.fileState(for: fileSong(2)) == .waiting)
        // The app quits.
        first.stop()

        reader.release()
        let second = await launch(database, versions: versions, reader: reader, bookmarks: bookmarks)
        #expect(second.fileState(for: fileSong(0)) == .read, "loaded from its row")
        await second.waitUntilIdle()
        #expect(reader.calls == ["Track 0.mp3", "Track 1.mp3", "Track 1.mp3", "Track 2.mp3"], "the two left unread, once")
        #expect(try database.songs.songs().allSatisfy { $0.key?.source == .fullTrackAnalysis })
        #expect(try database.localFiles.all().map(\.triedVersion) == [3, 3, 3])
        #expect(Set(bookmarks.resolved) == Set((0..<3).map(path)), "every bookmark resolved at launch")

        // Another launch: nothing to read.
        let third = await launch(database, versions: versions, reader: reader, bookmarks: bookmarks)
        await third.waitUntilIdle()
        #expect(reader.calls.count == 4)
        #expect(third.runTotal == 0)
    }

    // MARK: - A raised floor

    @Test("Raising a floor re-reads exactly the files read before it, once each, and leaves overrides and DJ values alone")
    func raisedFloor() async throws {
        let database = try StarhopDatabase.inMemory()
        // 1, 2: read at 3. 3: read at 3, key corrected by the user. 4: read at 3, key from djay.
        // 5: read at 3 here, but its key came by sync from the Mac's version 4 reading. 6: never read here,
        // and every value is djay's. 7: read at 4 already (a failure: copy-protected).
        var overridden = fileSong(3, read: true)
        overridden.keyOverride = cMajor
        var djayKey = fileSong(4, read: true)
        djayKey.key = ResolvedValue(value: cMajor, source: .djay, confidence: 0.95, date: added)
        var synced = fileSong(5, read: true)
        synced.key = whole(cMajor, version: 4)
        var djay = fileSong(6)
        djay.bpm = ResolvedValue(value: 125, source: .djay, confidence: 0.95, date: added)
        djay.key = ResolvedValue(value: cMajor, source: .djay, confidence: 0.95, date: added)
        djay.energy = ResolvedValue(value: 6, source: .djay, confidence: 0.95, date: added)
        let protected = fileSong(7)
        let songs = [fileSong(1, read: true), fileSong(2, read: true), overridden, djayKey, synced, djay, protected]
        for song in songs { try database.songs.save(song) }
        for n in 1...5 { try database.localFiles.save(row(n, tried: 3, outcome: .read)) }
        try database.localFiles.save(row(6))
        try database.localFiles.save(row(7, tried: 4, outcome: .protected))

        // This build reads keys afresh: the key reads differently, the rest the same.
        let reader = Reader(estimates(key: MusicalKey(tonic: 2, mode: .minor), version: 4))
        let bookmarks = Bookmarks()
        let queue = await launch(database, versions: keyRaised, reader: reader, bookmarks: bookmarks)
        await queue.waitUntilIdle()
        #expect(reader.calls == ["Track 1.mp3", "Track 2.mp3"])

        let dMinor = MusicalKey(tonic: 2, mode: .minor)
        for n in [1, 2] {
            let song = try #require(try database.songs.song(id: SongID.file(fingerprint: fingerprint(n))))
            #expect(song.key?.value == dMinor)
            #expect(song.key?.analyzerVersion == 4)
            #expect(song.bpm?.analyzerVersion == 3, "the BPM floor didn't move, so the BPM stays")
            #expect(try database.localFiles.file(fingerprint: fingerprint(n))?.triedVersion == 4)
        }
        // Everything else exactly as it was, updatedAt included.
        for song in songs where ![1, 2].contains(song.title.split(separator: " ").last.flatMap { Int($0) } ?? 0) {
            #expect(try database.songs.song(id: song.id) == song, "\(song.title)")
        }
        #expect(try database.localFiles.file(fingerprint: fingerprint(3))?.triedVersion == 3, "not tried: nothing it could change")

        // The next launch, and the one after: nothing more.
        for _ in 0..<2 {
            let next = await launch(database, versions: keyRaised, reader: reader, bookmarks: bookmarks)
            await next.waitUntilIdle()
        }
        #expect(reader.calls.count == 2, "once each")
    }

    @Test("A quiet re-read isn't counted in the Library's line; a song missing its key is")
    func quietRereads() async throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(fileSong(1, read: true))
        try database.songs.save(fileSong(2, read: true))
        var noKey = fileSong(3, read: true)
        noKey.key = nil
        try database.songs.save(noKey)
        for n in 1...3 { try database.localFiles.save(row(n, tried: 3, outcome: .read)) }
        let reader = Reader(estimates(version: 4))
        reader.hold("Track 1.mp3")
        let queue = await launch(database, versions: keyRaised, reader: reader, bookmarks: Bookmarks())
        #expect(queue.runTotal == 3)
        #expect(queue.visibleTotal == 1)
        #expect(queue.visibleRemaining == 1)
        reader.release()
        await queue.waitUntilIdle()
        #expect(queue.visibleDone == 1)
        #expect(queue.visibleRemaining == 0)
        #expect(queue.runDone == 3)
    }

    @Test("A launch over 2,000 files after a floor rose: the look and the bookkeeping stay small beside the reading")
    func twoThousandAtLaunch() async throws {
        let count = 2_000
        let database = try StarhopDatabase.inMemory()
        let songs = (0..<count).map { fileSong($0, read: true) }
        let rows = (0..<count).map { row($0, tried: 3, outcome: .read) }
        try await database.writer.write { db in
            for song in songs { try SongRecord(song).save(db) }
            for row in rows { try LocalFileRecord(row).save(db) }
        }
        // The first file is held, so the look is timed alone; the reading's own bookkeeping is the import
        // test's (FullTrackQueueTests), and two 2,000-file runs at once on the main actor slow both.
        let reader = Reader(estimates(version: 4))
        reader.hold("Track 0.mp3")
        let queue = FullTrackQueue(versions: keyRaised, maxConcurrent: 1, bookmarks: Bookmarks().bookmarks, read: reader.read)
        let clock = ContinuousClock()
        let start = clock.now
        await queue.loadFiles(from: database)
        let loaded = clock.now - start
        await queue.checkFiles(in: database)
        let checked = clock.now - start
        print("FullTrackQueue launch: \(count) files: loaded \(loaded), looked at and queued \(checked)")
        #expect(queue.files.count == count)
        #expect(queue.runTotal == count)
        #expect(queue.visibleTotal == 0, "every song has its BPM and key: all quiet")
        #expect(queue.waiting.count == count - 1)
        // The look (2,000 rows, 2,000 songs, 2,000 bookmarks resolved and recorded) is about half a second on
        // this Mac in Debug.
        #expect(checked < .seconds(2))
        queue.stop()
    }

    // MARK: - Where the files are

    @Test("A stale bookmark is refreshed, a missing file waits as not found, one in iCloud waits; found again, they're read")
    func missingFiles() async throws {
        let database = try StarhopDatabase.inMemory()
        for n in 1...3 {
            try database.songs.save(fileSong(n))
            try database.localFiles.save(row(n))
        }
        let bookmarks = Bookmarks()
        let fresh = Bookmarks.data("/Music/Moved/Track 1.mp3")
        bookmarks.answer(path(1), .found(URL(fileURLWithPath: "/Music/Moved/Track 1.mp3"), refreshed: fresh))
        bookmarks.answer(path(2), .notFound)
        bookmarks.answer(path(3), .inCloud)
        let reader = Reader(estimates())
        let queue = await launch(database, versions: versions, reader: reader, bookmarks: bookmarks)
        await queue.waitUntilIdle()
        #expect(reader.calls == ["Track 1.mp3"])
        #expect(try database.localFiles.file(fingerprint: fingerprint(1))?.bookmark == fresh)
        #expect(queue.files[fingerprint(1)]?.bookmark == fresh)
        #expect(queue.fileState(for: fileSong(1)) == .read)
        #expect(queue.fileState(for: fileSong(2)) == .notFound)
        #expect(queue.fileState(for: fileSong(3)) == .inCloud)
        #expect(queue.failures.isEmpty, "a missing file isn't a failed reading: it waits, with no alert")
        #expect(queue.hasMissingFiles)
        #expect(try database.localFiles.file(fingerprint: fingerprint(2))?.triedVersion == nil, "not tried, so it goes when it's back")
        #expect(queue.isUnnoticedFailure(fileSong(2)))
        #expect(!queue.isUnnoticedFailure(fileSong(3)), "waiting for iCloud isn't a failure")

        // The drive is back and iCloud has downloaded: the next look reads both.
        bookmarks.answer(path(2), nil)
        bookmarks.answer(path(3), nil)
        await queue.checkFiles(in: database)
        await queue.waitUntilIdle()
        #expect(reader.calls == ["Track 1.mp3", "Track 2.mp3", "Track 3.mp3"])
        #expect(queue.fileState(for: fileSong(2)) == .read)
        #expect(queue.fileState(for: fileSong(3)) == .read)
        #expect(!queue.hasMissingFiles)
    }

    @Test("A launch reads a file from the song it's on now, whatever ID that song has taken")
    func rekeyedSong() async throws {
        let database = try StarhopDatabase.inMemory()
        // Imported as file:<fp>, then matched to Apple Music: the file song is gone, the am: one carries it.
        var gone = fileSong(1)
        gone.deletedAt = added
        var matched = fileSong(1)
        matched.id = "am:1440833089"
        try database.songs.save(gone)
        try database.songs.save(matched)
        try database.localFiles.save(row(1))
        let reader = Reader(estimates())
        let queue = await launch(database, versions: versions, reader: reader, bookmarks: Bookmarks())
        await queue.waitUntilIdle()
        #expect(reader.calls == ["Track 1.mp3"])
        #expect(try database.songs.song(id: "am:1440833089")?.key?.source == .fullTrackAnalysis)
        #expect(queue.fileState(for: matched) == .read, "found by the fingerprint it carries")
    }

    // MARK: - States

    @Test("Each song's state follows its file: waiting, reading, then what the reading gave")
    func states() async throws {
        let database = try StarhopDatabase.inMemory()
        for n in 0..<8 { try database.songs.save(fileSong(n)) }
        let reader = Reader(estimates())
        reader.answer("Track 1.mp3", .failed(.protected))
        reader.answer("Track 2.mp3", .failed(.damaged))
        reader.answer("Track 3.mp3", .failed(.tooLong))
        reader.answer("Track 4.mp3", .read(estimates(bpm: nil)))
        reader.answer("Track 5.mp3", .failed(.noAudio))
        reader.answer("Track 6.mp3", .read(AnalyzerEstimates()))
        reader.answer("Track 7.mp3", .failed(.timedOut))
        reader.hold("Track 0.mp3")
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, bookmarks: Bookmarks().bookmarks, read: reader.read)
        queue.enqueue((0..<8).map(job), into: database)
        #expect(await eventually { reader.calls.count == 1 })
        #expect(queue.fileState(for: fileSong(0)) == .reading)
        #expect(queue.fileState(for: fileSong(1)) == .waiting)
        #expect(queue.visibleTotal == 8)
        reader.release()
        await queue.waitUntilIdle()

        let expected: [LocalFileState] = [.read, .protected, .damaged, .tooLong, .noTempo, .damaged, .damaged, .damaged]
        #expect((0..<8).map { queue.fileState(for: fileSong($0)) } == expected)
        // The rows say the same, read back from the database.
        let rows = try database.localFiles.all()
        #expect(rows.map(\.state) == expected)
        #expect(rows.map(\.outcome) == [.read, .protected, .damaged, .tooLong, .noTempo, .noAudio, .silent, .timedOut])
        #expect(rows.allSatisfy { $0.triedVersion == 3 })
        #expect(reader.calls.filter { $0 == "Track 7.mp3" }.count == 2, "a time-out goes once more")
        // Failures for the Library's notice: 6, 7 and 8, not 9.
        #expect((0..<8).filter { queue.isUnnoticedFailure(fileSong($0)) } == [1, 2, 3, 5, 6, 7])
        #expect(queue.canReadAgain(fileSong(2)) == true)
        #expect(!queue.canReadAgain(fileSong(1)), "copy-protected: reading again can't help")
        #expect(LocalFileState.notFound.action == .locate)
        #expect(LocalFileState.damaged.action == .readAgain)
        #expect(LocalFileState.allCases.filter(\.isFailure) == [.notFound, .damaged, .protected, .tooLong])

        queue.markNoticed((0..<8).map { fileSong($0) }, in: database)
        #expect((0..<8).allSatisfy { !queue.isUnnoticedFailure(fileSong($0)) }, "seen at once")
        await queue.waitUntilIdle()
        #expect(try database.localFiles.all().allSatisfy { !$0.isUnnoticedFailure })

        // A song with no file on this device (it came by sync) has no state.
        #expect(queue.fileState(for: Song(id: "am:9", title: "Synced", artist: "X", addedAt: added)) == nil)
    }

    @Test("The state outlives the queue: a new launch shows each song's state from its row")
    func statesFromRows() async throws {
        let database = try StarhopDatabase.inMemory()
        let rows: [(LocalFile.Outcome?, LocalFile.Missing?, LocalFileState)] = [
            (.read, nil, .read), (.noTempo, nil, .noTempo), (.protected, nil, .protected), (.damaged, nil, .damaged),
            (.tooLong, nil, .tooLong), (.read, .notFound, .notFound), (nil, .inCloud, .inCloud),
        ]
        for (n, entry) in rows.enumerated() {
            try database.songs.save(fileSong(n, read: true))
            var file = row(n, tried: entry.0 == nil ? nil : 3, outcome: entry.0, missing: entry.1)
            file.bookmark = nil
            try database.localFiles.save(file)
        }
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, bookmarks: Bookmarks().bookmarks, read: Reader(estimates()).read)
        await queue.loadFiles(from: database)
        #expect(rows.indices.map { queue.fileState(for: fileSong($0)) } == rows.map(\.2))
    }

    // MARK: - The person asks

    @Test("Read Again puts a damaged file first and reads it; a second failure shows the same state")
    func readAgain() async throws {
        let database = try StarhopDatabase.inMemory()
        for n in 0..<3 { try database.songs.save(fileSong(n)) }
        try database.localFiles.save(row(0, tried: 3, outcome: .damaged))
        let reader = Reader(estimates())
        reader.hold("Track 1.mp3")
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, bookmarks: Bookmarks().bookmarks, read: reader.read)
        await queue.loadFiles(from: database)
        #expect(queue.canReadAgain(fileSong(0)))
        queue.enqueue([job(1), job(2)], into: database)
        #expect(await eventually { reader.calls == ["Track 1.mp3"] })

        queue.readAgain(fileSong(0), in: database)
        #expect(await eventually { queue.waiting.first?.fingerprint == fingerprint(0) }, "first in line")
        #expect(queue.fileState(for: fileSong(0)) == .waiting)
        reader.release()
        await queue.waitUntilIdle()
        #expect(reader.calls == ["Track 1.mp3", "Track 0.mp3", "Track 2.mp3"])
        #expect(queue.fileState(for: fileSong(0)) == .read)
        #expect(try database.songs.song(id: fileSong(0).id)?.bpm?.source == .fullTrackAnalysis)

        // It fails again: the same line, and nothing new for the notice.
        try database.localFiles.save(row(0, tried: 3, outcome: .damaged))
        let again = FullTrackQueue(versions: versions, maxConcurrent: 1, bookmarks: Bookmarks().bookmarks, read: reader.read)
        await again.loadFiles(from: database)
        again.markNoticed([fileSong(0)], in: database)
        await again.waitUntilIdle()
        reader.answer("Track 0.mp3", .failed(.damaged))
        again.readAgain(fileSong(0), in: database)
        await again.waitUntilIdle()
        #expect(again.fileState(for: fileSong(0)) == .damaged)
        #expect(!again.isUnnoticedFailure(fileSong(0)))
    }

    @Test("Locate File points the song at the picked file and reads it first; its values replace the old file's")
    func locate() async throws {
        let database = try StarhopDatabase.inMemory()
        let song = fileSong(1, read: true)
        try database.songs.save(song)
        try database.localFiles.save(row(1, tried: 3, outcome: .read, missing: .notFound))
        let bookmarks = Bookmarks()
        // The picked file is another rip: it reads 128, at the same version as the old file's 124.
        let reader = Reader(estimates(bpm: 128))
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, bookmarks: bookmarks.bookmarks, read: reader.read)
        await queue.loadFiles(from: database)
        #expect(queue.fileState(for: song) == .notFound)
        #expect(queue.fileState(for: song)?.action == .locate)

        queue.locate(song, at: URL(fileURLWithPath: "/Volumes/Crate/Found Again.mp3"), in: database)
        await queue.waitUntilIdle()
        #expect(reader.calls == ["Found Again.mp3"])
        #expect(bookmarks.made == ["/Volumes/Crate/Found Again.mp3"])
        let file = try #require(try database.localFiles.file(fingerprint: fingerprint(1)))
        #expect(file.bookmark == Bookmarks.data("/Volumes/Crate/Found Again.mp3"))
        #expect(file.displayName == "Found Again.mp3")
        #expect(file.missing == nil)
        #expect(queue.fileState(for: song) == .read)
        #expect(try database.songs.song(id: song.id)?.bpm?.value == 128, "the located file's reading replaces the old one")
        #expect(try database.localFiles.all().count == 1)
    }
}
