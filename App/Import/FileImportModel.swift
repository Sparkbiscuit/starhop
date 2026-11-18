import Foundation
import Observation
import StarhopCore
import StarhopSources

/// The review of a rekordbox collection, CSV playlist or music files (docs/spec/sources.md: "Every import
/// ends on a review screen that lists matches marked 'check' with alternatives, and adds everything in one
/// undoable step"): what each track matched, which playlists become sets, and which of the history's
/// pairs to keep as transitions.
///
/// Matching works as Paste Notes' does: the library first (`NoteMatching`), so tracks the DJ has already are
/// done at once, then Apple Music for the rest (`AppleMusic.resolve`, three at a time, by ISRC first). A
/// rekordbox collection is matched to the library only, as djay's is: it can hold thousands of songs, and
/// its BPM and key are the point; each track that isn't in the library comes in as the file has it.
///
/// Import writes what the review says (`ImportPlan`) through `LibraryActions.importFile`, as one undo step.
@MainActor @Observable
final class FileImportModel: Identifiable {
    let id = UUID()
    let batch: ImportBatch
    /// The file's name ("Friday.csv"), or how many files.
    let fileName: String

    /// How each track matched, by track ID. A track with no row yet is still being matched (or, in a
    /// collection matched to the library only, isn't in the library).
    private(set) var rows: [String: NoteRow] = [:]
    /// Tracks whose matching has finished, row or not.
    private(set) var matched: Set<String> = []
    /// The playlists to make sets from, by ID.
    var pickedPlaylists: Set<String>
    /// The suggested transitions the user kept, by ID.
    var pickedSuggestions: Set<String> = []
    /// CSV: save each playlist's running order as transitions.
    var savesRunningOrder = false

    @ObservationIgnored private var task: Task<Void, Never>?
    /// The batch's tracks by ID: a collection can hold tens of thousands.
    @ObservationIgnored private let tracksByID: [String: ImportedTrack]

    init(batch: ImportBatch, fileName: String) {
        self.batch = batch
        self.fileName = fileName
        tracksByID = Dictionary(batch.tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // A CSV is a playlist: a set from it, as Add from Apple Music does. A rekordbox collection's
        // playlists are mostly crates, so none until picked.
        if case .csv = batch.source {
            pickedPlaylists = Set(batch.playlists.map(\.id))
        } else {
            pickedPlaylists = []
        }
    }

    /// Only CSV playlists and music files are looked up in Apple Music.
    var matchesCatalog: Bool {
        batch.source != .rekordbox
    }

    var total: Int { batch.tracks.count }
    var matchedCount: Int { matched.count }
    var isMatching: Bool { matched.count < batch.tracks.count }

    // MARK: - Matching

    func start(music: AppleMusic, library: LibraryModel) {
        guard task == nil else { return }
        let matching = NoteMatching(librarySongs: library.songs)
        let tracks = batch.tracks
        let catalog = matchesCatalog
        task = Task { await match(tracks, with: matching, music: catalog ? music : nil) }
    }

    func stop() {
        task?.cancel()
    }

    private func match(_ tracks: [ImportedTrack], with matching: NoteMatching, music: AppleMusic?) async {
        let libraryMatches = await Self.matchLibrary(tracks, with: matching)
        guard !Task.isCancelled else { return }
        var pending: [Int] = []
        // Built aside and set once: a collection can hold tens of thousands of tracks.
        var found = rows
        var done = matched
        for (index, track) in tracks.enumerated() {
            if libraryMatches[index].song != nil || music == nil {
                if libraryMatches[index].song != nil {
                    found[track.id] = matching.row(for: track.reference, library: libraryMatches[index], catalog: nil, isLinked: true)
                }
                done.insert(track.id)
            } else {
                pending.append(index)
            }
        }
        rows = found
        matched = done
        guard let music, !pending.isEmpty else { return }
        let references = pending.map { tracks[$0].reference }
        let isrcs = pending.map { tracks[$0].isrc }
        await music.resolve(references, isrcs: isrcs) { [weak self] position, resolution in
            guard let self else { return }
            let index = pending[position]
            let track = tracks[index]
            var row = matching.row(for: track.reference, library: libraryMatches[index], catalog: resolution, isLinked: true)
            // A file's track is a song whatever the catalog says: never an idea.
            if row.choice == .idea { row = row.choosing(.typed) }
            rows[track.id] = row
            matched.insert(track.id)
        }
    }

    @concurrent
    private nonisolated static func matchLibrary(_ tracks: [ImportedTrack], with matching: NoteMatching) async -> [NoteMatching.LibraryMatch] {
        tracks.map { matching.libraryMatch(for: $0.reference) }
    }

    // MARK: - Changing the review

    func track(_ id: String) -> ImportedTrack? {
        tracksByID[id]
    }

    func choose(_ choice: NoteChoice, for trackID: String) {
        if let row = rows[trackID] {
            rows[trackID] = row.choosing(choice)
        } else if let track = tracksByID[trackID] {
            rows[trackID] = NoteRow(reference: track.reference, choice: .typed).choosing(choice)
            matched.insert(trackID)
        }
    }

    func togglePlaylist(_ id: String) {
        if pickedPlaylists.contains(id) { pickedPlaylists.remove(id) } else { pickedPlaylists.insert(id) }
    }

    func toggleSuggestion(_ id: String) {
        if pickedSuggestions.contains(id) { pickedSuggestions.remove(id) } else { pickedSuggestions.insert(id) }
    }

    var areAllSuggestionsPicked: Bool {
        pickedSuggestions.count == batch.suggestions.count
    }

    func pickAllSuggestions(_ picked: Bool) {
        pickedSuggestions = picked ? Set(batch.suggestions.map(\.id)) : []
    }

    /// The track's name for a transition row: the match's title, or the file's.
    func title(of trackID: String) -> String {
        rows[trackID]?.title ?? tracksByID[trackID]?.title ?? ""
    }

    // MARK: - Importing

    private(set) var result: LibraryActions.FileImportResult?
    private(set) var importFailed = false

    func plan() -> ImportPlan {
        ImportPlan.make(
            batch: batch, rows: rows, playlists: pickedPlaylists, suggestions: pickedSuggestions,
            runningOrder: savesRunningOrder, label: fileName
        )
    }

    /// Something to import: a track not skipped (a set or transition needs one too).
    var canImport: Bool {
        !isMatching && result == nil && batch.tracks.contains { rows[$0.id]?.choice != .skip }
    }

    func performImport(actions: LibraryActions) {
        guard canImport else { return }
        if let result = actions.importFile(plan()) {
            self.result = result
            importFailed = false
        } else {
            importFailed = true
        }
    }
}
