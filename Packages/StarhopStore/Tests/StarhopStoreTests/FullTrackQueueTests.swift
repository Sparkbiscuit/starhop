import Foundation
import StarhopCore
import StarhopSources
import Synchronization
import Testing
@testable import StarhopStore

/// Whole-file readings (docs/plans/analyzer.md, step 3): where they're written and who wins, and the queue
/// that reads them, with a stub in place of `FullTrackAnalyzer`.
@Suite("Whole files: the write path and the queue")
@MainActor
struct FullTrackQueueTests {
    let added = StoreFixture.date(0)
    let read = StoreFixture.date(3600)
    let aMinor = MusicalKey(tonic: 9, mode: .minor)
    let cMajor = MusicalKey(tonic: 0, mode: .major)
    /// The whole-file floors as `Analyzer.fullTrackVersions` has them.
    let versions = AnalyzerVersions(current: 3, bpm: 3, key: 3, energy: 3)

    func whole(bpm: Double = 124, key: MusicalKey? = nil, energy: Int = 7) -> AnalyzerEstimates {
        AnalyzerEstimates(
            bpm: ResolvedValue(value: bpm, source: .fullTrackAnalysis, confidence: 0.9, candidates: [bpm, bpm / 2], date: read, analyzerVersion: 3),
            key: ResolvedValue(value: key ?? aMinor, source: .fullTrackAnalysis, confidence: 0.7, date: read, analyzerVersion: 3),
            energy: ResolvedValue(value: energy, source: .fullTrackAnalysis, confidence: 0, date: read, analyzerVersion: 3)
        )
    }

    func fingerprint(_ n: Int) -> String {
        "\(1_000_000 + n)-\(String(format: "%016x", n))"
    }

    func fileSong(_ n: Int, id: String? = nil) -> Song {
        let fp = fingerprint(n)
        return Song(id: id ?? SongID.file(fingerprint: fp), title: "Track \(n)", artist: "X", refs: SongRefs(fileFingerprint: fp), addedAt: added)
    }

    func job(_ n: Int, songID: String? = nil) -> FullTrackQueue.Job {
        FullTrackQueue.Job(
            file: ScopedFile(URL(fileURLWithPath: "/Music/Track \(n).mp3")), fingerprint: fingerprint(n),
            songID: songID ?? SongID.file(fingerprint: fingerprint(n))
        )
    }

    // MARK: - Who wins

    @Test("A whole-file value replaces a preview estimate and a bare tag")
    func replacesEstimatesAndTags() throws {
        let database = try StarhopDatabase.inMemory()
        var s = fileSong(1)
        s.bpm = ResolvedValue(value: 62, source: .previewEstimate, confidence: 0.6, date: added, analyzerVersion: 2)
        s.key = ResolvedValue(value: cMajor, source: .fileTags, confidence: 0.5, date: added)
        s.energy = ResolvedValue(value: 4, source: .previewEstimate, confidence: 0, date: added, analyzerVersion: 2)
        try database.songs.save(s)
        let write = try database.songs.applyEstimates(whole(), toFile: fingerprint(1), landedOn: s.id, versions: versions, at: read)
        #expect(write.changed == [s.id])
        let stored = try #require(try database.songs.song(id: s.id))
        #expect(stored.bpm?.value == 124)
        #expect(stored.bpm?.source == .fullTrackAnalysis)
        #expect(stored.bpm?.analyzerVersion == 3)
        #expect(stored.bpm?.candidates == [124, 62])
        #expect(stored.key?.value == aMinor)
        #expect(stored.key?.source == .fullTrackAnalysis)
        #expect(stored.energy?.value == 7)
        #expect(stored.updatedAt == read)
        // A web backup's value sits with the tags, tier 3: replaced too.
        var web = fileSong(2)
        web.bpm = ResolvedValue(value: 126, source: .web, confidence: 0.5, date: added)
        try database.songs.save(web)
        try database.songs.applyEstimates(whole(), toFile: fingerprint(2), landedOn: nil, versions: versions, at: read)
        #expect(try database.songs.song(id: web.id)?.bpm?.source == .fullTrackAnalysis)
    }

    @Test("It never replaces a djay value or an override, and changes nothing when nothing changes")
    func keepsDJSoftwareAndOverrides() throws {
        let database = try StarhopDatabase.inMemory()
        var s = fileSong(1)
        s.bpm = ResolvedValue(value: 124.9, source: .djay, confidence: 0.95, date: added)
        s.key = ResolvedValue(value: cMajor, source: .mixedInKey, confidence: 0.9, date: added)
        s.energyOverride = 5
        s.bpmOverride = 125
        try database.songs.save(s)
        let write = try database.songs.applyEstimates(whole(), toFile: fingerprint(1), landedOn: s.id, versions: versions, at: read)
        let stored = try #require(write.songs.first)
        #expect(stored.bpm?.source == .djay)
        #expect(stored.bpm?.value == 124.9)
        #expect(stored.key?.source == .mixedInKey)
        #expect(stored.key?.value == cMajor)
        #expect(stored.bpmOverride == 125)
        #expect(stored.energyOverride == 5)
        #expect(stored.effectiveEnergy == 5, "the override still wins on screen")
        #expect(stored.effectiveBPM == 125)
        // The energy gap filled under the override; nothing else moved.
        #expect(stored.energy?.source == .fullTrackAnalysis)

        // All three from the DJ app: the reading changes nothing, and updatedAt stays.
        var djay = fileSong(2)
        djay.bpm = ResolvedValue(value: 128, source: .djay, confidence: 0.95, date: added)
        djay.key = ResolvedValue(value: cMajor, source: .djay, confidence: 0.95, date: added)
        djay.energy = ResolvedValue(value: 8, source: .djay, confidence: 0.95, date: added)
        try database.songs.save(djay)
        let none = try database.songs.applyEstimates(whole(), toFile: fingerprint(2), landedOn: djay.id, versions: versions, at: read)
        #expect(none.changed.isEmpty)
        #expect(try database.songs.song(id: djay.id) == djay)
    }

    @Test("A newer whole-file reading from another device is kept over an older one; an older floor is replaced")
    func keepsNewerReadings() throws {
        let database = try StarhopDatabase.inMemory()
        var s = fileSong(1)
        s.bpm = ResolvedValue(value: 130, source: .fullTrackAnalysis, confidence: 0.9, date: added, analyzerVersion: 4)
        try database.songs.save(s)
        try database.songs.applyEstimates(whole(), toFile: fingerprint(1), landedOn: nil, versions: versions, at: read)
        #expect(try database.songs.song(id: s.id)?.bpm?.value == 130, "version 4 from the Mac stays over this build's 3")
        let raised = AnalyzerVersions(current: 5, bpm: 5, key: 3, energy: 3)
        var newer = whole(bpm: 126)
        newer.bpm = ResolvedValue(value: 126, source: .fullTrackAnalysis, confidence: 0.9, date: read, analyzerVersion: 5)
        try database.songs.applyEstimates(newer, toFile: fingerprint(1), landedOn: nil, versions: raised, at: read)
        #expect(try database.songs.song(id: s.id)?.bpm?.value == 126, "a raised floor re-reads it")
    }

    @Test("The reading goes to the song the import put the file on; once that's re-keyed, it finds it by fingerprint")
    func findsTheSong() throws {
        let database = try StarhopDatabase.inMemory()
        // Imported as file:<fp>, then re-keyed by a catalog match while it was read: the landed ID is gone,
        // and the am: song carries the fingerprint.
        var rekeyed = fileSong(1)
        rekeyed.deletedAt = added
        let matched = fileSong(1, id: "am:1440833089")
        // Merged into a library song that already had another file's fingerprint.
        var library = fileSong(2, id: "am:555")
        library.refs.fileFingerprint = fingerprint(99)
        // A deleted song with the fingerprint is left alone.
        var deleted = fileSong(3)
        deleted.deletedAt = added
        // Once matched to one song, now imported onto another: only the new one is filled.
        let before = fileSong(4, id: "am:400")
        var now = fileSong(4, id: "am:401")
        now.refs.fileFingerprint = fingerprint(98)
        for song in [rekeyed, matched, library, deleted, before, now] { try database.songs.save(song) }

        let one = try database.songs.applyEstimates(whole(), toFile: fingerprint(1), landedOn: rekeyed.id, versions: versions, at: read)
        #expect(one.songs.map(\.id) == ["am:1440833089"])
        let two = try database.songs.applyEstimates(whole(), toFile: fingerprint(2), landedOn: "am:555", versions: versions, at: read)
        #expect(two.songs.map(\.id) == ["am:555"])
        #expect(try database.songs.song(id: "am:555")?.key?.source == .fullTrackAnalysis)
        let three = try database.songs.applyEstimates(whole(), toFile: fingerprint(3), landedOn: nil, versions: versions, at: read)
        #expect(three.songs.isEmpty)
        let four = try database.songs.applyEstimates(whole(), toFile: fingerprint(4), landedOn: "am:401", versions: versions, at: read)
        #expect(four.songs.map(\.id) == ["am:401"])
        #expect(try database.songs.song(id: "am:400")?.key == nil, "the song the file was on before is left alone")
        // A fingerprint that's a prefix of another's doesn't match it.
        #expect(try database.reader.read { db in try SongRepository.songs(db, fileFingerprint: "1000001-") }.isEmpty)
    }

    // MARK: - The queue

    /// A stub analyzer: counts calls and how many run at once, can hold every file until `release()`, and
    /// can call `during` while a file is being read.
    final class Stub: Sendable {
        struct State {
            var calls: [URL] = []
            var running = 0
            var most = 0
            var held = false
            /// Answers to give, in turn, by file name; then the estimates.
            var answers: [String: [FullTrackQueue.Reading]] = [:]
        }
        let state = Mutex(State())
        let estimates: AnalyzerEstimates
        let during: (@Sendable (URL) async -> Void)?
        /// How long each file takes. A moment by default, so overlap would show; none to time the queue alone.
        let pause: Duration

        init(
            estimates: AnalyzerEstimates, held: Bool = false, pause: Duration = .milliseconds(1),
            during: (@Sendable (URL) async -> Void)? = nil
        ) {
            self.estimates = estimates
            self.pause = pause
            self.during = during
            state.withLock { $0.held = held }
        }

        var calls: [URL] { state.withLock { $0.calls } }
        var most: Int { state.withLock { $0.most } }
        func release() { state.withLock { $0.held = false } }
        func hold() { state.withLock { $0.held = true } }
        func answer(_ name: String, _ reading: FullTrackQueue.Reading) { state.withLock { $0.answers[name, default: []].append(reading) } }

        var read: FullTrackQueue.Read {
            { [self] url, _ in
                state.withLock { s in
                    s.calls.append(url)
                    s.running += 1
                    s.most = max(s.most, s.running)
                }
                defer { state.withLock { $0.running -= 1 } }
                if let during { await during(url) }
                if pause > .zero { try? await Task.sleep(for: pause) }
                while state.withLock({ $0.held }) {
                    if Task.isCancelled { return .cancelled }
                    try? await Task.sleep(for: .milliseconds(2))
                }
                if Task.isCancelled { return .cancelled }
                let answer = state.withLock { s -> FullTrackQueue.Reading? in
                    guard var queued = s.answers[url.lastPathComponent], !queued.isEmpty else { return nil }
                    let first = queued.removeFirst()
                    s.answers[url.lastPathComponent] = queued
                    return first
                }
                if let answer { return answer }
                return .read(estimates)
            }
        }
    }

    func eventually(within limit: Duration = .seconds(10), _ condition: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let end = clock.now.advanced(by: limit)
        while !condition() {
            if clock.now > end { return false }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return true
    }

    func library(_ count: Int) throws -> StarhopDatabase {
        let database = try StarhopDatabase.inMemory()
        try database.writer.write { db in
            for n in 0..<count { try SongRecord(fileSong(n)).save(db) }
        }
        return database
    }

    @Test("One file at a time on iPhone and iPad, two on the Mac")
    func oneAtATime() async throws {
        #expect(FullTrackQueue.concurrency(onMac: false) == 1)
        #expect(FullTrackQueue.concurrency(onMac: true) == 2)
        for (limit, expected) in [(FullTrackQueue.concurrency(onMac: false), 1), (FullTrackQueue.concurrency(onMac: true), 2)] {
            let database = try library(8)
            let stub = Stub(estimates: whole())
            let queue = FullTrackQueue(versions: versions, maxConcurrent: limit, read: stub.read)
            queue.enqueue((0..<8).map { job($0) }, into: database)
            #expect(queue.runTotal == 8)
            await queue.waitUntilIdle()
            #expect(stub.most == expected)
            #expect(queue.mostInFlight == expected)
            #expect(stub.calls.count == 8)
            #expect(queue.runDone == 8)
            #expect(queue.writtenCount == 8)
            #expect(try database.songs.songs().allSatisfy { $0.key?.source == .fullTrackAnalysis })
        }
    }

    @Test("Low Power Mode and heat stop new files; the file in flight finishes; it goes on when they clear")
    func pauses() async throws {
        let database = try library(3)
        let stub = Stub(estimates: whole(), held: true)
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, read: stub.read)

        // Low Power Mode from the start: nothing starts.
        queue.setConditions(.init(isLowPower: true))
        queue.enqueue([job(0), job(1), job(2)], into: database)
        #expect(queue.pause == .lowPower)
        try await Task.sleep(for: .milliseconds(50))
        #expect(stub.calls.isEmpty)
        #expect(queue.inFlight.isEmpty)
        #expect(queue.runTotal == 3, "the files still count, so the line says what's left")

        // Cleared: the first file starts.
        queue.setConditions(.init())
        #expect(await eventually { stub.calls.count == 1 })

        // Hot while it reads: it finishes, and the next doesn't start.
        queue.setConditions(.init(isHot: true))
        #expect(queue.pause == .hot)
        stub.release()
        #expect(await eventually { queue.runDone == 1 })
        try await Task.sleep(for: .milliseconds(50))
        #expect(stub.calls.count == 1)
        #expect(queue.inFlight.isEmpty)
        #expect(queue.waiting.count == 2)
        #expect(queue.outcomes[fingerprint(0)] == .written)

        // Hot and in Low Power Mode: still paused, heat named first. Then both clear.
        queue.setConditions(.init(isLowPower: true, isHot: true))
        #expect(queue.pause == .hot)
        queue.setConditions(.init())
        await queue.waitUntilIdle()
        #expect(stub.calls.count == 3)
        #expect(queue.runDone == 3)
    }

    @Test("Going to the background cancels the file in flight; it goes first again on return")
    func cancelsOnBackground() async throws {
        let database = try library(2)
        let stub = Stub(estimates: whole(), held: true)
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, read: stub.read)
        queue.enqueue([job(0), job(1)], into: database)
        #expect(await eventually { stub.calls.count == 1 })

        queue.setConditions(.init(isInBackground: true))
        #expect(queue.pause == .background)
        #expect(await eventually { queue.inFlight.isEmpty })
        #expect(queue.waiting.map(\.fingerprint) == [fingerprint(0), fingerprint(1)], "the cancelled file first")
        #expect(queue.runDone == 0, "a cancelled file isn't done")
        #expect(try database.songs.song(id: SongID.file(fingerprint: fingerprint(0)))?.key == nil, "nothing written")
        try await Task.sleep(for: .milliseconds(50))
        #expect(stub.calls.count == 1)

        stub.release()
        queue.setConditions(.init())
        await queue.waitUntilIdle()
        #expect(stub.calls.map(\.lastPathComponent) == ["Track 0.mp3", "Track 0.mp3", "Track 1.mp3"])
        #expect(queue.runDone == 2)
        #expect(queue.outcomes.values.allSatisfy { $0 == .written })
    }

    @Test("Back in front before the cancelled file answers: it still goes again, not counted as done")
    func quickReturn() async throws {
        let database = try library(1)
        let stub = Stub(estimates: whole(), held: true)
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, read: stub.read)
        queue.enqueue([job(0)], into: database)
        #expect(await eventually { stub.calls.count == 1 })
        queue.setConditions(.init(isInBackground: true))
        queue.setConditions(.init())
        #expect(await eventually { stub.calls.count == 2 }, "read again once the cancelled answer came back")
        stub.release()
        await queue.waitUntilIdle()
        #expect(queue.runDone == 1)
        #expect(queue.outcomes[fingerprint(0)] == .written)
    }

    @Test("A reading that comes back after the cancel isn't a failure: its write is refused, and it goes first again")
    func readingAfterCancel() async throws {
        let database = try library(1)
        let estimates = whole()
        let calls = Mutex(0)
        // Like FullTrackAnalyzer past its last cancel check (pooling the windows, building the result): the
        // cancel lands and the reading comes back anyway, so GRDB refuses the cancelled task's write.
        let read: FullTrackQueue.Read = { _, _ in
            let call = calls.withLock { $0 += 1; return $0 }
            if call == 1 {
                while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(2)) }
            }
            return .read(estimates)
        }
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, read: read)
        queue.enqueue([job(0)], into: database)
        #expect(await eventually { calls.withLock { $0 } == 1 })

        queue.setConditions(.init(isInBackground: true))
        #expect(await eventually { queue.inFlight.isEmpty })
        #expect(queue.failures.isEmpty)
        #expect(queue.waiting.map(\.fingerprint) == [fingerprint(0)], "it goes first again on return")
        #expect(queue.runDone == 0, "a cancelled file isn't done")

        queue.setConditions(.init())
        await queue.waitUntilIdle()
        #expect(calls.withLock { $0 } == 2)
        #expect(queue.outcomes[fingerprint(0)] == .written)
        #expect(try database.songs.song(id: SongID.file(fingerprint: fingerprint(0)))?.key?.source == .fullTrackAnalysis)
    }

    @Test("A write that fails with nothing cancelled is still Not Saved, and leaves the song as it was")
    func writeFails() async throws {
        let database = try library(1)
        try await database.writer.write { db in
            try db.execute(sql: "CREATE TRIGGER failInsert BEFORE INSERT ON localFile BEGIN SELECT RAISE(ABORT, 'no'); END")
            try db.execute(sql: "CREATE TRIGGER failUpdate BEFORE UPDATE ON localFile BEGIN SELECT RAISE(ABORT, 'no'); END")
        }
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, read: Stub(estimates: whole()).read)
        queue.enqueue([job(0)], into: database)
        await queue.waitUntilIdle()
        #expect(queue.failures[fingerprint(0)] == .notSaved)
        #expect(queue.outcomes[fingerprint(0)] == .failed(.notSaved))
        #expect(try database.songs.song(id: SongID.file(fingerprint: fingerprint(0)))?.key == nil, "rolled back")
    }

    @Test("An edit made while the file is read survives the write")
    func editDuringRead() async throws {
        let database = try library(1)
        let id = SongID.file(fingerprint: fingerprint(0))
        let stub = Stub(estimates: whole()) { _ in
            // The user renames the song, rates it and corrects its key while the analyzer works.
            guard var song = try? database.songs.song(id: id) else { return }
            song.title = "Renamed"
            song.notes = "Peak time only"
            song.keyOverride = MusicalKey(tonic: 7, mode: .major)
            try? database.songs.save(song)
        }
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, read: stub.read)
        queue.enqueue([job(0)], into: database)
        await queue.waitUntilIdle()
        let stored = try #require(try database.songs.song(id: id))
        #expect(stored.title == "Renamed")
        #expect(stored.notes == "Peak time only")
        #expect(stored.keyOverride == MusicalKey(tonic: 7, mode: .major))
        #expect(stored.key?.value == aMinor, "the reading went in under the override")
        #expect(stored.effectiveKey == MusicalKey(tonic: 7, mode: .major))
        #expect(stored.bpm?.source == .fullTrackAnalysis)
    }

    @Test("Failures are kept per file; a time-out goes once more at the end; a file's scope is let go when it's done")
    func failuresAndScopes() async throws {
        let database = try library(4)
        let stub = Stub(estimates: whole())
        stub.answer("Track 1.mp3", .failed(.protected))
        stub.answer("Track 2.mp3", .failed(.timedOut))
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, read: stub.read)
        weak var released: ScopedFile?
        do {
            let first = job(0)
            released = first.file
            queue.enqueue([first, job(1), job(2), job(3), job(3)], into: database)
        }
        #expect(queue.runTotal == 4, "a file listed twice comes in once")
        await queue.waitUntilIdle()
        #expect(stub.calls.map(\.lastPathComponent) == ["Track 0.mp3", "Track 1.mp3", "Track 2.mp3", "Track 3.mp3", "Track 2.mp3"])
        #expect(queue.failures == [fingerprint(1): .protected])
        #expect(queue.outcomes[fingerprint(2)] == .written, "read on the second go")
        #expect(queue.runDone == 4)
        #expect(await eventually { released == nil }, "the queue let the file's scope go")

        // A song deleted before its file was read: nothing to write.
        try database.songs.delete(id: SongID.file(fingerprint: fingerprint(0)))
        queue.enqueue([job(0)], into: database)
        #expect(queue.runTotal == 1, "a new run counts from nothing")
        await queue.waitUntilIdle()
        #expect(queue.outcomes[fingerprint(0)] == .noSong)

        // Timed out twice: the second time it's a failure, not another go.
        stub.answer("Track 3.mp3", .failed(.timedOut))
        stub.answer("Track 3.mp3", .failed(.timedOut))
        let callsBefore = stub.calls.count
        queue.enqueue([job(3)], into: database)
        await queue.waitUntilIdle()
        #expect(stub.calls.count - callsBefore == 2)
        #expect(queue.failures == [fingerprint(3): .timedOut])
    }

    @Test("A file's scope is held while it's read, and let go once it's written")
    func scopeHeldWhileReading() async throws {
        /// The file, weakly, so the queue's job is its only holder once it's queued.
        final class Watch: Sendable {
            struct Ref { weak var file: ScopedFile? }
            let ref = Mutex(Ref())
            let aliveDuringRead = Mutex<Bool?>(nil)
            var isAlive: Bool { ref.withLock { $0.file != nil } }
        }
        let database = try library(1)
        let watch = Watch()
        let stub = Stub(estimates: whole()) { _ in
            let alive = watch.isAlive
            watch.aliveDuringRead.withLock { $0 = alive }
        }
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, read: stub.read)
        do {
            let first = job(0)
            watch.ref.withLock { $0.file = first.file }
            queue.enqueue([first], into: database)
        }
        await queue.waitUntilIdle()
        #expect(watch.aliveDuringRead.withLock { $0 } == true, "held while the analyzer read it")
        #expect(queue.outcomes[fingerprint(0)] == .written)
        #expect(await eventually { !watch.isAlive }, "let go once it was written")
    }

    @Test("Stop drops every file, and an answer from before it is ignored")
    func stop() async throws {
        let database = try library(3)
        let stub = Stub(estimates: whole(), held: true)
        let queue = FullTrackQueue(versions: versions, maxConcurrent: 1, read: stub.read)
        queue.enqueue([job(0), job(1), job(2)], into: database)
        #expect(await eventually { stub.calls.count == 1 })
        queue.stop()
        #expect(!queue.isBusy)
        await queue.waitUntilIdle()
        try await Task.sleep(for: .milliseconds(50))
        #expect(queue.runDone == 0)
        #expect(stub.calls.count == 1)
    }

    @Test("2,000 files into a 2,000-song library: the queue's own work is noise beside the reading")
    func twoThousand() async throws {
        let count = 2_000
        let database = try library(count)
        // A stub that answers at once, so the time is the queue's: its bookkeeping, the hops to and from the
        // main actor, finding each song by fingerprint and writing it.
        let stub = Stub(estimates: whole(), pause: .zero)
        // Bookmarks that cost nothing too: making 2,000 real ones is the file system's time, off the main actor.
        let bookmarks = FileBookmarks(make: { url in Data(url.path.utf8) }, resolve: { _ in .notFound })
        let queue = FullTrackQueue(
            versions: versions, maxConcurrent: FullTrackQueue.concurrency(onMac: false), bookmarks: bookmarks, read: stub.read
        )
        let clock = ContinuousClock()
        let start = clock.now
        queue.enqueue((0..<count).map { job($0) }, into: database)
        let enqueued = clock.now - start
        await queue.waitUntilIdle()
        let elapsed = clock.now - start
        let perFile = elapsed / count
        print("FullTrackQueue: \(count) files, stub analyzer answering at once: \(elapsed) (enqueue \(enqueued), \(perFile) a file)")
        #expect(queue.runDone == count)
        #expect(queue.writtenCount == count)
        #expect(stub.calls.count == count)
        #expect(try database.songs.songs().allSatisfy { $0.bpm?.source == .fullTrackAnalysis })
        // A real file takes one to two seconds on a phone, so 2,000 take about an hour. The queue's share
        // must stay a few milliseconds a file, under 1% of that, even on a loaded Mac in Debug.
        #expect(enqueued < .milliseconds(500))
        #expect(perFile < .milliseconds(10))
    }
}
