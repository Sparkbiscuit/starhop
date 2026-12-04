import Foundation
import Observation
import StarhopCore
import StarhopStore

/// What the Apple Music playlist import has loaded and chosen: the playlists, which are picked, their songs
/// (each marked when the library has it), which songs are unticked, and what the add did.
///
/// Adding sends every ticked song through `SourceImporter`, the songs already in the library too: the import
/// merges them (it only fills their gaps, a cover or a preview) and says which library song each one landed
/// on, which is what a set made from the playlist needs. Sets are made with the window's `LibraryActions`, so
/// "Undo New Set" takes them out in one step.
@MainActor @Observable
final class PlaylistImportModel {
    enum Phase: Sendable, Hashable {
        case loading
        case loaded
        case failed
    }

    /// One song on the songs page.
    struct SongRow: Identifiable, Hashable {
        let id: String
        /// The song's key across playlists: its catalog ID, or its name when it has none.
        let key: String
        let song: Song
        /// The library has this song already (`LibraryMembership`).
        let isInLibrary: Bool
    }

    struct PlaylistSongs: Identifiable, Hashable {
        let playlist: AppleMusicPlaylist
        let rows: [SongRow]

        var id: String { playlist.id }
    }

    /// What an add did.
    struct Outcome: Hashable {
        /// Songs new to the library.
        var added: Int
        /// The names of the sets made, one per playlist.
        var setNames: [String]
        /// The sets made, in the same order: the done page's Open Set opens the first (1.1.1).
        var setIDs: [String] = []
    }

    // MARK: Playlists

    private(set) var playlists: [AppleMusicPlaylist] = []
    private(set) var playlistsPhase: Phase = .loading
    /// The picked playlists, by ID.
    var pickedIDs: Set<String> = []

    var pickedPlaylists: [AppleMusicPlaylist] {
        playlists.filter { pickedIDs.contains($0.id) }
    }

    func togglePlaylist(_ playlist: AppleMusicPlaylist) {
        if pickedIDs.contains(playlist.id) { pickedIDs.remove(playlist.id) } else { pickedIDs.insert(playlist.id) }
    }

    func loadPlaylists(using music: AppleMusic) async {
        playlistsPhase = .loading
        do {
            let found = try await music.playlists()
            playlists = found
            pickedIDs.formIntersection(found.map(\.id))
            playlistsPhase = .loaded
        } catch is CancellationError {
            return
        } catch {
            playlistsPhase = .failed
        }
    }

    // MARK: Songs

    private(set) var groups: [PlaylistSongs] = []
    private(set) var songsPhase: Phase = .loading
    /// Keys of songs the user unticked. Only songs not in the library can be: the others are only there to
    /// be in the set.
    private(set) var unticked: Set<String> = []
    /// The keys of the songs not in the library yet, in order, once each.
    private(set) var newKeys: [String] = []
    /// Make a set from each playlist too.
    var makesSet = true

    /// The songs, once each, across the playlists.
    var totalSongs: Int {
        Set(groups.flatMap { $0.rows.map(\.key) }).count
    }

    /// Songs not in the library that are ticked: what Add adds.
    var tickedNewCount: Int {
        newKeys.count - unticked.count
    }

    func isTicked(_ row: SongRow) -> Bool {
        row.isInLibrary || !unticked.contains(row.key)
    }

    func toggle(_ row: SongRow) {
        guard !row.isInLibrary else { return }
        if unticked.contains(row.key) { unticked.remove(row.key) } else { unticked.insert(row.key) }
    }

    func tickAll(_ ticked: Bool) {
        unticked = ticked ? [] : Set(newKeys)
    }

    var areAllNewTicked: Bool {
        unticked.isEmpty
    }

    /// The key songs go by across playlists: the catalog ID, or the name for a song with none.
    static func key(for candidate: CatalogCandidate) -> String {
        candidate.appleMusicId.isEmpty
            ? "name:" + TextNormalizer.normalize(candidate.title) + "|" + TextNormalizer.normalize(candidate.artist)
            : "am:" + candidate.appleMusicId
    }

    /// The songs page was asked for: forget the last picks' songs, so it shows its spinner and reads these.
    func beginSongs() {
        songsPhase = .loading
        groups = []
        newKeys = []
        unticked = []
        addFailed = false
    }

    /// Reads the songs of the picked playlists and marks the ones the library has.
    func loadSongs(using music: AppleMusic, library: LibraryModel) async {
        songsPhase = .loading
        let membership = LibraryMembership(songs: library.songs)
        let date = Date()
        var songsByKey: [String: Song] = [:]
        var built: [PlaylistSongs] = []
        do {
            for playlist in pickedPlaylists {
                let candidates = try await music.songs(inPlaylist: playlist)
                let rows = candidates.map { candidate in
                    let key = Self.key(for: candidate)
                    // One Song for each key, so a `local:` song keeps its ID wherever it's listed.
                    let song = songsByKey[key]
                        ?? Song(candidate: candidate, origin: SongOrigin(kind: .applePlaylist, label: playlist.name), at: date)
                    songsByKey[key] = song
                    return SongRow(id: playlist.id + "/" + key, key: key, song: song, isInLibrary: membership.contains(candidate))
                }
                built.append(PlaylistSongs(playlist: playlist, rows: rows))
            }
        } catch is CancellationError {
            return
        } catch {
            songsPhase = .failed
            return
        }
        var seen: Set<String> = []
        newKeys = built.flatMap(\.rows).filter { !$0.isInLibrary && seen.insert($0.key).inserted }.map(\.key)
        unticked = []
        groups = built
        songsPhase = .loaded
    }

    // MARK: Adding

    private(set) var isAdding = false
    private(set) var addFailed = false
    private(set) var outcome: Outcome?

    /// Adds the ticked songs, then makes the sets when asked: one undo step ("Undo New Set") for the sets.
    func add(library: LibraryModel, actions: LibraryActions) async {
        guard !isAdding else { return }
        guard let database = library.database else {
            addFailed = true
            return
        }
        isAdding = true
        addFailed = false

        // Every ticked song once, in playlist order, and the ID each key goes in under.
        var incoming: [Song] = []
        var incomingIDs: [String: String] = [:]
        for row in groups.flatMap(\.rows) where isTicked(row) && incomingIDs[row.key] == nil {
            incoming.append(row.song)
            incomingIDs[row.key] = row.song.id
        }
        let report: SourceImportReport
        do {
            report = try await Self.importSongs(incoming, into: database, at: Date())
        } catch {
            isAdding = false
            addFailed = true
            return
        }

        var setNames: [String] = []
        var setIDs: [String] = []
        if makesSet {
            for group in groups {
                var seen: Set<String> = []
                let ids = group.rows.filter(isTicked).compactMap { row -> String? in
                    guard let incomingID = incomingIDs[row.key], let id = report.songIDs[incomingID], seen.insert(id).inserted else { return nil }
                    return id
                }
                guard !ids.isEmpty, let setlist = actions.newSet(kind: .set, songIDs: ids) else { continue }
                let name = group.playlist.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { actions.renameSet(setlist.id, to: name) }
                setNames.append(name.isEmpty ? setlist.name : name)
                setIDs.append(setlist.id)
            }
            // The new sets and their names are one step, named for what the user did.
            actions.undoManager?.setActionName(String(localized: .commandNewSet))
        }
        outcome = Outcome(added: report.summary.songs.added, setNames: setNames, setIDs: setIDs)
        isAdding = false
    }

    #if DEBUG
    /// `-StarhopPlaylistImportDone`: the done page as if a playlist named each of `setNames` had come in as a set,
    /// each made of the next eight of the library's songs, as `add` makes them (one undo step, "Undo New Set").
    func debugFinish(setNames: [String], library: LibraryModel, actions: LibraryActions) {
        let songs = library.songs.map(\.id)
        var setIDs: [String] = []
        for (index, name) in setNames.enumerated() {
            let ids = Array(songs.dropFirst(index * 8).prefix(8))
            guard !ids.isEmpty, let setlist = actions.newSet(kind: .set, songIDs: ids) else { continue }
            actions.renameSet(setlist.id, to: name)
            setIDs.append(setlist.id)
        }
        actions.undoManager?.setActionName(String(localized: .commandNewSet))
        outcome = Outcome(added: min(songs.count, setNames.count * 8), setNames: setNames, setIDs: setIDs)
    }
    #endif

    @concurrent
    private nonisolated static func importSongs(_ songs: [Song], into database: StarhopDatabase, at date: Date) async throws -> SourceImportReport {
        try database.sourceImporter.importSongs(songs, at: date)
    }
}
