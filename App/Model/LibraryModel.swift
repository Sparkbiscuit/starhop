import Foundation
import GRDB
import Observation
import StarhopCore
import StarhopStore

/// The library on this device, shared by every window: the GRDB database at `StarhopDatabase.defaultURL`
/// (in the app's container), observed with `ValueObservation`, so an import or an edit anywhere updates
/// every screen. It exposes the songs, the transitions, an ID lookup and the transition graph, and the
/// sets and chains and the ideas.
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
    /// Where the map starts with no last focus: the start of the longest chain.
    private(set) var chainStartID: String?
    /// Bumped on every change to the songs or transitions. Sets and ideas don't bump it.
    private(set) var revision = 0

    @ObservationIgnored private(set) var database: StarhopDatabase?
    @ObservationIgnored private var songsByID: [String: Song] = [:]
    @ObservationIgnored private var observations: [Task<Void, Never>] = []
    @ObservationIgnored private var opening: Task<Void, Never>?

    /// A model over a database that's already open, for previews and tests.
    init(database: StarhopDatabase? = nil) {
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
        guard phase == .failed else { return }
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

    @concurrent
    private nonisolated static func openDefault() async throws -> StarhopDatabase {
        try StarhopDatabase.open(at: try databaseURL())
    }

    /// The database file: `Library.sqlite`. In Debug builds `-StarhopScratch YES` opens `Scratch.sqlite`
    /// beside it instead, so a Mac Debug run never touches the library Nick tests with (the TestFlight Mac
    /// app shares the container), and `-StarhopReset` clears only the scratch one.
    nonisolated static func databaseURL() throws -> URL {
        let url = try StarhopDatabase.defaultURL()
        #if DEBUG
        if DebugFlags.bool("StarhopScratch") {
            return url.deletingLastPathComponent().appending(path: "Scratch.sqlite", directoryHint: .notDirectory)
        }
        #endif
        return url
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
        var chainStartID: String?
        var songsByID: [String: Song]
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
                    transitions: try TransitionRepository.all(db)
                )
            }
            .map { fetched in
                let graph = TransitionGraph(fetched.transitions)
                // Oldest first, as the songs came in, so the chain start keeps the web's tie order (and
                // matches `BackupOpeningReport.chainStartID`).
                let inOrder = fetched.songs.sorted { ($0.addedAt, $0.id) < ($1.addedAt, $1.id) }.map(\.id)
                return Contents(
                    songs: fetched.songs,
                    transitions: fetched.transitions,
                    graph: graph,
                    chainStartID: graph.chainStart(among: inOrder),
                    songsByID: Dictionary(fetched.songs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                )
            }
            .values(in: database.reader)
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
        let values = database.setlists.observeAll().removeDuplicates().values(in: database.reader)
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
        let values = database.ideas.observeAll().removeDuplicates().values(in: database.reader)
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
        graph = contents.graph
        chainStartID = contents.chainStartID
        songsByID = contents.songsByID
        revision += 1
        phase = .ready
    }
}

// MARK: - Editing

extension LibraryModel {
    /// Makes a set or chain with the next free default name ("Set 3", "Chain 1"), at the top of the list.
    ///
    /// PLACEHOLDER until packet A's `database.editor` lands: writes through the existing repository
    /// (`database.setlists.save`), so nothing registers an undo. Swap the body for
    /// `database.editor.createSetlist(name:kind:)` when A merges; the signature can stay.
    func createSetlist(kind: Setlist.Kind) -> Setlist? {
        guard let database else { return nil }
        let taken = Set(setlists.map(\.name))
        var number = setlists.count { $0.kind == kind } + 1
        func name(_ n: Int) -> String {
            switch kind {
            case .set: String(localized: .commandNewSetName(n))
            case .chain: String(localized: .commandNewChainName(n))
            }
        }
        while taken.contains(name(number)) { number += 1 }
        let setlist = Setlist(kind: kind, name: name(number))
        do {
            try database.setlists.save(setlist)
        } catch {
            return nil
        }
        return setlist
    }
}
