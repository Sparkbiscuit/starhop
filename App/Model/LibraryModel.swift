import Foundation
import GRDB
import Observation
import StarhopCore
import StarhopStore

/// The library on this device, shared by every window: the GRDB database at `StarhopDatabase.defaultURL`
/// (in the app's container), observed with `ValueObservation`, so an import or an edit anywhere updates
/// every screen. It exposes the songs, the transitions, an ID lookup and the transition graph.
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
    private(set) var ideaCount = 0
    private(set) var graph = TransitionGraph([])
    /// Where the map starts with no last focus: the start of the longest chain.
    private(set) var chainStartID: String?
    /// Bumped on every change the observation delivers.
    private(set) var revision = 0

    @ObservationIgnored private(set) var database: StarhopDatabase?
    @ObservationIgnored private var songsByID: [String: Song] = [:]
    @ObservationIgnored private var observation: Task<Void, Never>?
    @ObservationIgnored private var opening: Task<Void, Never>?

    /// A model over a database that's already open, for previews and tests.
    init(database: StarhopDatabase? = nil) {
        if let database {
            self.database = database
            observe(database)
        }
    }

    var isEmpty: Bool { songs.isEmpty }

    func song(_ id: String) -> Song? {
        songsByID[id]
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
        try StarhopDatabase.open(at: try StarhopDatabase.defaultURL())
    }

    /// Deletes the database files, for `-StarhopReset` (Debug builds) before anything opens them.
    nonisolated static func deleteDefaultDatabase() {
        guard let url = try? StarhopDatabase.defaultURL() else { return }
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
    }

    // MARK: - Observing

    /// Everything the screens read, fetched in one transaction and worked out off the main actor.
    private struct Contents: Sendable {
        var songs: [Song]
        var transitions: [Transition]
        var ideaCount: Int
        var graph: TransitionGraph
        var chainStartID: String?
        var songsByID: [String: Song]
    }

    private func observe(_ database: StarhopDatabase) {
        observation?.cancel()
        let values = ValueObservation
            .tracking { db in
                (
                    songs: try SongRepository.songs(db, order: .title),
                    transitions: try TransitionRepository.all(db),
                    ideas: try IdeaRepository.count(db)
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
                    ideaCount: fetched.ideas,
                    graph: graph,
                    chainStartID: graph.chainStart(among: inOrder),
                    songsByID: Dictionary(fetched.songs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                )
            }
            .values(in: database.reader)
        observation = Task { [weak self] in
            do {
                for try await contents in values {
                    self?.apply(contents)
                }
            } catch {
                self?.phase = .failed
            }
        }
    }

    private func apply(_ contents: Contents) {
        songs = contents.songs
        transitions = contents.transitions
        ideaCount = contents.ideaCount
        graph = contents.graph
        chainStartID = contents.chainStartID
        songsByID = contents.songsByID
        revision += 1
        phase = .ready
    }
}
