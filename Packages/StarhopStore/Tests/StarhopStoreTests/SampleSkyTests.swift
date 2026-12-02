import Foundation
import GRDB
import StarhopCore
import Synchronization
import Testing
@testable import StarhopStore

/// The sample sky (docs/design/sample-sky.md): the whole demo library in an in-memory database of its own,
/// restored from what the app bundles (App/Resources/Sample). What matters most is what it never does: write to
/// the person's library, reach iCloud, or reach the backfill, the analyzer or the whole-file reading. And that the
/// person's first song of their own replaces it.
@Suite("The sample sky")
struct SampleSkyTests {
    static let folder = StoreFixture.repoRoot.appending(path: "App/Resources/Sample", directoryHint: .isDirectory)
    static let file = folder.appending(path: "sample.segue.json")
    static let covers = folder.appending(path: "covers", directoryHint: .isDirectory)

    func sample() throws -> StarhopDatabase {
        try SampleSkyLibrary.open(file: Self.file, covers: Self.covers)
    }

    /// The person's own library: a file on disk, opened as the app opens `Library.sqlite`.
    func home() throws -> (database: StarhopDatabase, url: URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "SampleSkyTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let url = folder.appending(path: "Library.sqlite")
        return (try StarhopDatabase.open(at: url), url)
    }

    /// Every row of every table, as text: what the library holds, whatever the table.
    func everything(in database: StarhopDatabase) throws -> [String: [String]] {
        try database.reader.read { db in
            let tables = try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name")
            var rows: [String: [String]] = [:]
            for table in tables {
                rows[table] = try Row.fetchAll(db, sql: "SELECT * FROM \"\(table)\"").map(\.description).sorted()
            }
            return rows
        }
    }

    /// The bytes of the library's file and its write-ahead log (not the shared-memory index, which readers touch).
    func bytes(of url: URL) -> [Data?] {
        [url.path, url.path + "-wal"].map { FileManager.default.contents(atPath: $0) }
    }

    /// A song from Apple Music, as Jot, the Library's search or a playlist brings one in.
    func appleMusicSong(_ n: Int, at date: Date) -> Song {
        Song(
            id: "am:\(1_440_000_000 + n)", title: "Real Song \(n)", artist: "A Real Artist", appleMusicId: "\(1_440_000_000 + n)",
            previewURL: "https://audio-ssl.itunes.apple.com/\(n).m4a", origin: SongOrigin(kind: .search, raw: "real song \(n)"),
            addedAt: date
        )
    }

    // MARK: - What it is

    @Test("It restores the whole demo library in memory, marked as the sample, each song in its bundled cover")
    func restores() throws {
        let sample = try sample()
        #expect(sample.isSampleSky)
        #expect(try sample.reader.read { $0.isSampleSky })
        #expect((sample.writer as? DatabaseQueue)?.path == ":memory:", "it lives only in memory")

        let songs = try sample.songs.songs()
        #expect(songs.count == 44)
        #expect(try sample.transitions.all().filter { !$0.isDeleted }.count == 53)
        let sets = try sample.setlists.all()
        #expect(sets.map(\.name) == ["Friday at Kiln"])
        #expect(sets.first?.items.count == 12)
        #expect(try sample.ideas.count() == 2)

        for song in songs {
            #expect(song.id.hasPrefix("demo:"))
            // Made up: nothing to play, nothing to find in Apple Music.
            #expect(song.previewURL == nil && song.appleMusicId == nil, "\(song.id)")
            let cover = try #require(song.artworkURL.flatMap(URL.init(string:)), "\(song.id) wears a cover")
            #expect(cover.isFileURL && cover.pathExtension == "heic")
            #expect(FileManager.default.fileExists(atPath: cover.path), "\(cover.lastPathComponent) is bundled")
        }
    }

    @Test("A library opened the ordinary way isn't the sample")
    func ordinaryLibrariesArent() throws {
        #expect(!(try StarhopDatabase.inMemory().isSampleSky))
        let (home, _) = try home()
        #expect(!home.isSampleSky)
        // The same file restored the ordinary way isn't marked either: the mark is the sample loader's alone.
        let plain = try StarhopDatabase.inMemory()
        try plain.importer.importFile(at: Self.file)
        #expect(!plain.isSampleSky)
    }

    // MARK: - What it never does

    @Test("Nothing done in it writes to the person's library")
    func neverWritesTheirLibrary() throws {
        let (home, url) = try home()
        let rowsBefore = try everything(in: home)
        let bytesBefore = bytes(of: url)

        let sample = try sample()
        let editor = sample.editor
        let transition = try #require(try sample.transitions.all().first)
        // A rating, a note, a technique and a star.
        _ = try editor.editTransition(id: transition.id) { edited in
            edited.rating = Rating(5)
            edited.notes = "Ride the filter out"
            edited.technique = .filter
            edited.starred = true
        }
        // A reordered set, a new set, a new mix and a new idea.
        let set = try #require(try sample.setlists.all().first)
        try editor.moveInSetlist(id: set.id, from: 0, to: 3)
        let songs = try sample.songs.songs().map(\.id)
        _ = try editor.createSetlist(name: "Late", kind: .set, songIDs: Array(songs.prefix(3)))
        let saved = Set(try sample.transitions.all().map { "\($0.from)>\($0.to)" })
        let from = try #require(songs.first)
        let into = try #require(songs.dropFirst().first { !saved.contains("\(from)>\($0)") })
        _ = try editor.saveTransition(from: from, to: into)
        _ = try editor.createIdea(text: "Tidewater into something slower")
        // And a song deleted.
        _ = try editor.deleteSongs(ids: [songs[5]])

        #expect(try everything(in: home) == rowsBefore, "every table of theirs is as it was")
        #expect(bytes(of: url) == bytesBefore, "and so is the file")
        #expect(try home.songs.count() == 0)
        #expect(try home.transitions.count() == 0)
        #expect(try home.sync.pendingCount() == 0, "nothing waits to go to iCloud")
        // The sample kept its edits, in itself.
        #expect(try sample.transitions.all().first { $0.id == transition.id }?.rating == Rating(5))
        #expect(try sample.setlists.count() == 2)
    }

    @Test("Nothing in it reaches iCloud: the engine and the coordinator refuse its database")
    func neverReachesICloud() async throws {
        let sample = try sample()
        // Its rows are marked to sync by the schema's own triggers, as any library's are: the refusal is what
        // keeps them here.
        #expect(try sample.sync.pendingCount() > 0)

        let engine = CloudSyncEngine(database: sample, context: SyncMergeContext(conflictCopyName: { $0 }))
        await #expect(throws: SampleSkyRefusal.sync) {
            try await engine.start()
        }

        let coordinator = SyncCoordinator(database: sample, context: SyncMergeContext(conflictCopyName: { $0 }))
        let driver = FakeEngine(cloud: FakeCloud(), account: "someone")
        await #expect(throws: SampleSkyRefusal.sync) {
            try await coordinator.attach(driver)
        }
        await coordinator.connect(driver)
        try await coordinator.localChangesDidCommit()
        try await coordinator.retry()
        #expect(driver.pendingChanges.isEmpty, "nothing was handed to the engine")
        #expect(!driver.hasZoneSave)
    }

    @Test("The backfill and the analyzer find nothing in it, even a song they'd want anywhere else")
    func neverReachesTheBackfillOrTheAnalyzer() throws {
        let sample = try sample()
        let versions = AnalyzerVersions(current: 4, bpm: 4, key: 4, energy: 4)
        func wanted(_ database: StarhopDatabase) throws -> (catalog: [String], previews: [String]) {
            try database.reader.read { db in
                (try SongRepository.wantingCatalogDetails(db).map(\.id), try SongRepository.wantingPreviewAnalysis(db, versions: versions).map(\.id))
            }
        }
        #expect(try wanted(sample).catalog.isEmpty)
        #expect(try wanted(sample).previews.isEmpty)

        // A song with a catalog ID, a preview and no artwork or BPM: the backfill and the analyzer both want it in
        // any other library. In the sample they never see it.
        let real = appleMusicSong(1, at: StoreFixture.date(0))
        let elsewhere = try StarhopDatabase.inMemory()
        try elsewhere.songs.save(real)
        #expect(try wanted(elsewhere).catalog == [real.id])
        #expect(try wanted(elsewhere).previews == [real.id])
        try sample.songs.save(real)
        #expect(try wanted(sample).catalog.isEmpty)
        #expect(try wanted(sample).previews.isEmpty)

        // The person's library, beside the sample, has nothing for them either.
        let (home, _) = try home()
        #expect(try wanted(home).catalog.isEmpty && wanted(home).previews.isEmpty)
    }

    @Test("The whole-file reading never reads into it")
    @MainActor
    func neverReachesTheWholeFileReading() async throws {
        let sample = try sample()
        let reads = Mutex(0)
        let queue = FullTrackQueue(versions: AnalyzerVersions(current: 3, bpm: 3, key: 3, energy: 3), maxConcurrent: 1) { _, _ in
            reads.withLock { $0 += 1 }
            return .cancelled
        }
        let song = try #require(try sample.songs.songs().first)
        let job = FullTrackQueue.Job(url: URL(fileURLWithPath: "/Music/Tidewater.mp3"), fingerprint: "1000001-00000000000000a1", songID: song.id)
        queue.enqueue([job], into: sample)
        #expect(queue.runTotal == 0)
        #expect(!queue.isBusy)
        await queue.checkFiles(in: sample)
        queue.readAgain(song, in: sample)
        queue.locate(song, at: URL(fileURLWithPath: "/Music/Tidewater.mp3"), in: sample)
        await queue.waitUntilIdle()
        #expect(reads.withLock { $0 } == 0)
        #expect(try sample.localFiles.all().isEmpty)
    }

    // MARK: - How it goes

    @Test("Their first song replaces it, and the map lands on that song")
    func theirFirstSongReplacesIt() throws {
        let (home, _) = try home()
        var state = SampleSkyState()
        #expect(state.explore(homeIsEmpty: true) == .explored)
        #expect(state.isShowing)
        #expect(state.explore(homeIsEmpty: true) == nil, "once is enough")

        // Nothing of theirs yet: the sample stays.
        let empty = try home.songs.songs()
        #expect(state.homeChanged(songs: empty, graph: TransitionGraph(try home.transitions.all())) == nil)
        #expect(state.isShowing)

        // A Jot with two songs from Apple Music: From is their first song.
        let date = StoreFixture.date(10)
        let from = appleMusicSong(1, at: date), into = appleMusicSong(2, at: date)
        let added = try home.editor.addSongs([into, from], at: date)
        let fromID = try #require(added.songIDs[from.id]), intoID = try #require(added.songIDs[into.id])
        try home.editor.saveTransition(from: fromID, to: intoID, at: date)
        let change = state.homeChanged(songs: try home.songs.songs(), graph: TransitionGraph(try home.transitions.all()))
        #expect(change == .replaced(firstSongID: fromID))
        #expect(!state.isShowing)
        #expect(state.homeChanged(songs: try home.songs.songs(), graph: TransitionGraph([])) == nil, "it went once")
    }

    @Test("One song from Apple Music is the first song; an import's first is the first it brought")
    func firstSongs() throws {
        let one = appleMusicSong(7, at: StoreFixture.date(0))
        #expect(SampleSkyState.firstSong(songs: [one], graph: TransitionGraph([])) == one.id)
        let imported = (0..<5).map { appleMusicSong($0, at: StoreFixture.date(Double($0))) }
        #expect(SampleSkyState.firstSong(songs: imported.reversed(), graph: TransitionGraph([])) == imported[0].id)
        #expect(SampleSkyState.firstSong(songs: [], graph: TransitionGraph([])) == nil)
    }

    @Test("Leave the Sample goes at once; it's only offered over an empty library")
    func leaving() {
        var state = SampleSkyState()
        #expect(state.leave() == nil)
        #expect(state.explore(homeIsEmpty: false) == nil, "never over their own songs")
        #expect(state.explore(homeIsEmpty: true) == .explored)
        #expect(state.leave() == .left)
        #expect(!state.isShowing)
    }

    @Test("It comes back at the next launch until it's left or replaced")
    func survivesARelaunch() throws {
        let suite = "SampleSkyTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let memory = SampleSkyMemory(defaults)
        #expect(!memory.isShowing)
        #expect(!SampleSkyState(remembered: memory.isShowing).isShowing)

        var state = SampleSkyState(remembered: memory.isShowing)
        _ = state.explore(homeIsEmpty: true)
        memory.isShowing = state.isShowing
        // The next launch.
        var relaunched = SampleSkyState(remembered: SampleSkyMemory(defaults).isShowing)
        #expect(relaunched.isShowing)
        _ = relaunched.leave()
        memory.isShowing = relaunched.isShowing
        #expect(!SampleSkyState(remembered: SampleSkyMemory(defaults).isShowing).isShowing)
        #expect(defaults.object(forKey: SampleSkyMemory.key) == nil, "nothing is left behind")
    }

    // MARK: - Pro in the sample

    @Test("Booth and Find a Path work in it for everyone; it has no limits; it never shares or syncs")
    func proInTheSample() {
        #expect(SampleSkyGate.of(.feature(.booth), unlocksProFeatures: true) == .allowed)
        #expect(SampleSkyGate.of(.feature(.paths), unlocksProFeatures: true) == .allowed)
        #expect(SampleSkyGate.of(.feature(.setFlowChart), unlocksProFeatures: true) == .allowed)
        // The one-line change back: the plans hold for them as they would on an empty library.
        #expect(SampleSkyGate.of(.feature(.booth), unlocksProFeatures: false) == .freePlan)
        #expect(SampleSkyGate.of(.feature(.paths), unlocksProFeatures: false) == .freePlan)
        // Its 53 transitions and its set count against nothing: a free plan with the sample's counts would stop
        // the next transition and the next set.
        let counted = PlanAllowance(isPro: false, transitionCount: 53, setCount: 1)
        #expect(counted.check(.newTransition) == .transitionLimit)
        #expect(counted.check(.newSet) == .setLimit)
        for use: PlanUse in [.newTransition, .newTransitions(40), .newSet, .pastedNotes(newTransitions: 3)] {
            for unlocks in [true, false] {
                #expect(SampleSkyGate.of(use, unlocksProFeatures: unlocks) == .allowed)
            }
        }
        // A sample is never sent anywhere as someone's own, and never syncs, whatever the plan.
        for unlocks in [true, false] {
            #expect(SampleSkyGate.of(.feature(.exports), unlocksProFeatures: unlocks) == .notInSample)
            #expect(SampleSkyGate.of(.feature(.sync), unlocksProFeatures: unlocks) == .notInSample)
        }
    }
}
