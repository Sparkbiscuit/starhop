import Foundation
import GRDB
import Observation
import StarhopCore
import StarhopStore

/// The library on this device, shared by every window: the GRDB database at `StarhopDatabase.defaultURL`
/// (in the app's container), observed with `ValueObservation`, so an import or an edit anywhere updates
/// every screen. It exposes the songs, the transitions, ID lookups and the transition graph, and the sets
/// and chains and the ideas. It only reads: every edit goes through the window's `LibraryActions`, which
/// registers its undo.
///
/// Three observations, each its own: songs and transitions (they build the graph and bump `revision`, which
/// the map re-lays out on), sets, and ideas. A set or idea edit never re-runs the graph or touches the map.
@Observable @MainActor
final class LibraryModel {
    enum Phase: Sendable, Hashable {
        case loading
        case ready
        /// The database didn't open: "Your library didn't open" / "Try Again".
        case failed
    }

    private(set) var phase: Phase = .loading
    /// Live songs by title, then artist.
    private(set) var songs: [Song] = []
    /// Live transitions, oldest first.
    private(set) var transitions: [Transition] = []
    /// Live sets and chains, most recently changed first.
    private(set) var setlists: [Setlist] = []
    /// Live ideas, oldest first.
    private(set) var ideas: [Idea] = []
    private(set) var graph = TransitionGraph([])
    /// The graph before the latest change: where a song just deleted led, for the map to step to
    /// (`AppModel.ensureFocus`).
    @ObservationIgnored private(set) var previousGraph = TransitionGraph([])
    /// Bumped on every change to the songs or transitions. Sets and ideas don't bump it.
    private(set) var revision = 0
    /// Where re-keyed songs moved (`SongAlias`), read with the songs: the Apple Music backfill re-keys songs
    /// to `am:` IDs, and a window's focus, history, path and pins follow them (`liveSongID(for:)`).
    @ObservationIgnored private(set) var aliases = SongAliasMap([])
    @ObservationIgnored private var chainStart: (revision: Int, id: String?)?

    /// Where the map starts with no last focus: the start of the longest chain. Worked out when asked, once
    /// per library change, rather than on every change: only a window with no focus to keep asks.
    var chainStartID: String? {
        if let chainStart, chainStart.revision == revision { return chainStart.id }
        // Oldest first, as the songs came in, so the chain start keeps the web's tie order (and matches
        // `BackupOpeningReport.chainStartID`).
        let inOrder = songs.sorted { ($0.addedAt, $0.id) < ($1.addedAt, $1.id) }.map(\.id)
        let id = graph.chainStart(among: inOrder)
        chainStart = (revision, id)
        return id
    }

    /// What the screens work out from the songs and transitions, kept until they change (`revision`).
    enum Derived: Hashable {
        /// The Library's songs in this order (`LibraryOrder.sorted`, with each song's link count).
        case order(LibraryOrder)
        /// The newest songs first, as many as `count` (Jot's Recent).
        case newest(count: Int)
        /// The best songs to follow `song`, as many as `count` (Jot's Into before anything is typed).
        case next(after: Song, count: Int)
    }

    @ObservationIgnored private var derived: (revision: Int, values: [Derived: [Song]]) = (-1, [:])

    /// The songs `what` asks for, worked out once per library change rather than on every redraw: over 5,000
    /// songs a sort takes up to 40 ms (it took 120), and the Library's search and Jot redraw on every
    /// keystroke. Reading it observes `revision`, which changes whenever the songs or transitions do.
    func songs(_ what: Derived) -> [Song] {
        if derived.revision != revision { derived = (revision, [:]) }
        if let known = derived.values[what] { return known }
        let made: [Song]
        switch what {
        case let .order(order):
            let graph = graph
            made = order.sorted(songs) { id in
                let degree = graph.degree(of: id)
                return degree.incoming + degree.outgoing
            }
        case let .newest(count):
            made = RecentSongs.newest(songs, count: count)
        case let .next(song, count):
            made = Array(NextSongRanking.ranked(songs, relativeTo: song, direction: .next).prefix(count))
        }
        derived.values[what] = made
        return made
    }

    @ObservationIgnored private var notes: (revision: Int, matching: NoteMatching)?

    /// The notes matcher over the live songs (Jot's title and artist typed in one line), built when first
    /// asked after the songs change rather than on every change: over 5,000 songs it takes about 15 ms, and
    /// the analyzer changes the library many times while nothing is being typed.
    var noteMatching: NoteMatching {
        if let notes, notes.revision == revision { return notes.matching }
        let matching = NoteMatching(librarySongs: songs)
        notes = (revision, matching)
        return matching
    }

    /// Where the song `id` lives now: `id` while it's in the library, the ID an alias moved it to, or nil once
    /// it's gone.
    func liveSongID(for id: String) -> String? {
        if songsByID[id] != nil { return id }
        let moved = aliases.resolve(id)
        return moved != id && songsByID[moved] != nil ? moved : nil
    }

    @ObservationIgnored private(set) var database: StarhopDatabase?
    @ObservationIgnored private var songsByID: [String: Song] = [:]
    @ObservationIgnored private var transitionsByID: [String: Transition] = [:]
    @ObservationIgnored private var observations: [Task<Void, Never>] = []
    @ObservationIgnored private var opening: Task<Void, Never>?

    /// The sample sky's library (App/Sample/SampleSky.swift), as its database says (`SampleSkyLibrary`): in
    /// memory, never the person's. Nothing that works on the person's library (sync, the analyzer, the backfill,
    /// the whole-file reading, Spotlight, the widgets, the Live Activity) is ever given it, and each of them
    /// refuses it if it is.
    let isSample: Bool

    /// A model over a database that's already open: previews, tests, onboarding's sky and the sample sky.
    init(database: StarhopDatabase? = nil) {
        isSample = database?.isSampleSky ?? false
        if let database {
            self.database = database
            observe(database)
        }
    }

    var isEmpty: Bool { songs.isEmpty }

    var ideaCount: Int { ideas.count }

    func song(_ id: String) -> Song? {
        songsByID[id]
    }

    /// A live transition by ID.
    func transition(_ id: String) -> Transition? {
        transitionsByID[id]
    }

    func setlist(_ id: String) -> Setlist? {
        setlists.first { $0.id == id }
    }

    /// The first song whose title contains `text`, ignoring case and accents.
    func song(titleContaining text: String) -> Song? {
        songs.first { $0.title.localizedStandardContains(text) }
    }

    // MARK: - Opening

    /// Opens the database once; later calls wait for the first.
    func open() async {
        // The sample's database is its own and already open: it never opens the person's, whatever happens.
        if isSample { return }
        if database != nil, phase != .failed { return }
        if let opening {
            await opening.value
            return
        }
        let task = Task { await openDatabase() }
        opening = task
        await task.value
        opening = nil
    }

    /// Try Again after a failure.
    func reopen() {
        guard phase == .failed, !isSample else { return }
        database = nil
        Task { await open() }
    }

    private func openDatabase() async {
        phase = .loading
        do {
            let database = try await Self.openDefault()
            self.database = database
            observe(database)
        } catch {
            phase = .failed
        }
    }

    /// Opens and migrates the library, then runs the one-time cleanup after the sync soak
    /// (`SoakCleanupLaunch`) before anything else can read it: everything waits on `open()`.
    @concurrent
    private nonisolated static func openDefault() async throws -> StarhopDatabase {
        let database = try StarhopDatabase.open(at: try databaseURL())
        SoakCleanupLaunch.run(on: database)
        return database
    }

    /// The database file: `Library.sqlite`. In Debug builds `-StarhopScratch YES` opens `Scratch.sqlite`
    /// beside it instead, so a Mac Debug run never touches the library Nick tests with (the TestFlight Mac
    /// app shares the container), and `-StarhopReset` clears only the scratch one.
    nonisolated static func databaseURL() throws -> URL {
        let url = try StarhopDatabase.defaultURL()
        #if DEBUG
        if DebugFlags.isScratch {
            // `-StarhopScratchName Soak`: Soak.sqlite, a scratch library no other Debug run on this Mac opens
            // (the sync soak's, App/Debug/SoakDriver.swift). `-StarhopDemoStore YES`: Demo.sqlite, the store
            // screenshots' library (App/Debug/DemoStore.swift), cleared at every launch.
            let name = DebugFlags.string("StarhopScratchName").map { $0 + ".sqlite" }
                ?? (DebugFlags.isDemoStore ? "Demo.sqlite" : "Scratch.sqlite")
            return url.deletingLastPathComponent().appending(path: name, directoryHint: .notDirectory)
        }
        #endif
        return url
    }

    /// Whether this launch opens a scratch library rather than `Library.sqlite`, judged by the file itself.
    /// Debug builds sync only a scratch library (`SyncLaunch.OffReason.realLibraryInDebug`); when the paths
    /// can't be worked out it answers no, so sync stays off.
    nonisolated static var opensScratchLibrary: Bool {
        guard let url = try? databaseURL(), let real = try? StarhopDatabase.defaultURL() else { return false }
        return url.standardizedFileURL.path != real.standardizedFileURL.path
    }

    /// Deletes the database files, for `-StarhopReset` (Debug builds) before anything opens them.
    nonisolated static func deleteDefaultDatabase() {
        guard let url = try? databaseURL() else { return }
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
    }

    // MARK: - Observing

    /// Everything the screens read, fetched in one transaction and worked out off the main actor.
    private struct Contents: Sendable {
        var songs: [Song]
        var transitions: [Transition]
        var graph: TransitionGraph
        var aliases: SongAliasMap
        var songsByID: [String: Song]
        var transitionsByID: [String: Transition]
    }

    private func observe(_ database: StarhopDatabase) {
        for observation in observations { observation.cancel() }
        observations = [observeSongsAndTransitions(database), observeSetlists(database), observeIdeas(database)]
    }

    /// Songs and transitions, with the graph: the only observation that bumps `revision`.
    private func observeSongsAndTransitions(_ database: StarhopDatabase) -> Task<Void, Never> {
        let values = ValueObservation
            .tracking { db in
                (
                    songs: try SongRepository.songs(db, order: .title),
                    transitions: try TransitionRepository.all(db),
                    aliases: try SongAliasRepository.map(db)
                )
            }
            .map { fetched in
                let graph = TransitionGraph(fetched.transitions)
                // Every song's display parts, here off the main actor, so the screens only look them up.
                for song in fetched.songs { _ = DisplayTitle.cached(song) }
                return Contents(
                    songs: fetched.songs,
                    transitions: fetched.transitions,
                    graph: graph,
                    aliases: fetched.aliases,
                    songsByID: Dictionary(fetched.songs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
                    transitionsByID: Dictionary(fetched.transitions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                )
            }
            .values(in: database.reader, bufferingPolicy: .bufferingNewest(1))
        return Task { [weak self] in
            do {
                for try await contents in values {
                    self?.apply(contents)
                }
            } catch {
                self?.phase = .failed
            }
        }
    }

    /// Sets and chains. Not part of `revision`: the map doesn't draw them.
    private func observeSetlists(_ database: StarhopDatabase) -> Task<Void, Never> {
        let values = database.setlists.observeAll().removeDuplicates().values(in: database.reader, bufferingPolicy: .bufferingNewest(1))
        return Task { [weak self] in
            do {
                for try await setlists in values {
                    self?.setlists = setlists
                }
            } catch {
                self?.phase = .failed
            }
        }
    }

    /// Ideas. Not part of `revision`: the map doesn't draw them.
    private func observeIdeas(_ database: StarhopDatabase) -> Task<Void, Never> {
        let values = database.ideas.observeAll().removeDuplicates().values(in: database.reader, bufferingPolicy: .bufferingNewest(1))
        return Task { [weak self] in
            do {
                for try await ideas in values {
                    self?.ideas = ideas
                }
            } catch {
                self?.phase = .failed
            }
        }
    }

    private func apply(_ contents: Contents) {
        songs = contents.songs
        transitions = contents.transitions
        previousGraph = graph
        graph = contents.graph
        aliases = contents.aliases
        songsByID = contents.songsByID
        transitionsByID = contents.transitionsByID
        revision += 1
        phase = .ready
    }
}
