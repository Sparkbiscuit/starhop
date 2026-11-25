import Foundation
import Observation
import StarhopCore
import StarhopSources
import StarhopStore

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
/// **Matching never holds Import.** The public search answers about 20 requests a minute, and a folder of 150
/// is minutes of asking (a busy service, more); the button works from the moment the review opens. A track
/// with no answer yet comes in as its tags have it, with no match confidence, and the catalog backfill finds
/// it afterwards (`CatalogBackfill.plan`); one the person chose for by hand has its confidence and is left as
/// chosen. The review's own matching stops at Import. When a busy service fails six lookups in a row it stops
/// asking, and the rest are left to the backfill the same way.
///
/// Import writes what the review says (`ImportPlan`) through `LibraryActions.importFile`, as one undo step.
@MainActor @Observable
final class FileImportModel: Identifiable {
    let id = UUID()
    let batch: ImportBatch
    /// The file's name ("Friday.csv"), or how many files.
    let fileName: String

    /// How each track matched, by track ID. A track with no row yet is still being matched (or, in a
    /// collection matched to the library only, isn't in the library, or matching ended without an answer for
    /// it: it comes in as the file has it).
    private(set) var rows: [String: NoteRow] = [:]
    /// Where matching is, and whether Import may run: the tracks with an answer, the ones chosen by hand,
    /// and whether matching has ended (`ImportMatchProgress`).
    private var progress: ImportMatchProgress
    /// The playlists to make sets from, by ID.
    var pickedPlaylists: Set<String>
    /// The suggested transitions the user kept, by ID.
    var pickedSuggestions: Set<String> = []
    /// CSV: save each playlist's running order as transitions.
    var savesRunningOrder = false

    @ObservationIgnored private var task: Task<Void, Never>?
    /// Which start the matching task belongs to, so an answer to an earlier one is let go.
    @ObservationIgnored private var generation = 0
    /// The batch's tracks by ID: a collection can hold tens of thousands.
    @ObservationIgnored private let tracksByID: [String: ImportedTrack]
    /// Music files: each track's file, its security scope held until Import hands it to the whole-file
    /// reading, or the review closes and lets it go.
    @ObservationIgnored private let files: [String: ScopedFile]
    @ObservationIgnored private let catalogMatching: Bool

    init(batch: ImportBatch, fileName: String, files: [String: ScopedFile] = [:], matchesCatalog: Bool = true) {
        self.batch = batch
        self.fileName = fileName
        self.files = files
        catalogMatching = matchesCatalog
        progress = ImportMatchProgress(total: batch.tracks.count)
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
        catalogMatching && batch.source != .rekordbox
    }

    var total: Int { batch.tracks.count }
    var matchedCount: Int { progress.matchedCount }
    /// Matching hasn't ended: the review's title says how far it is. It never holds Import (`canImport`).
    var isMatching: Bool { progress.isMatching }
    /// Whether `trackID` has its answer.
    func isMatched(_ trackID: String) -> Bool { progress.matched.contains(trackID) }

    // MARK: - Matching

    /// Starts matching, or starts it again after `stop()`: only the tracks without an answer are asked.
    func start(music: AppleMusic, library: LibraryModel) {
        guard task == nil, !progress.isFinished, result == nil else { return }
        let matching = NoteMatching(librarySongs: library.songs)
        let tracks = batch.tracks
        let catalog = matchesCatalog
        generation += 1
        let mine = generation
        task = Task { await match(tracks, with: matching, music: catalog ? music : nil, generation: mine) }
    }

    /// Stops asking. A later `start()` goes on from where it was. A lookup already out may still answer; its
    /// answer is dropped if matching has been started again since.
    func stop() {
        task?.cancel()
        task = nil
    }

    private func match(_ tracks: [ImportedTrack], with matching: NoteMatching, music: AppleMusic?, generation mine: Int) async {
        guard let libraryMatches = await Self.matchLibrary(tracks, with: matching), !Task.isCancelled else { return }
        var pending: [Int] = []
        // Built aside and set once: a collection can hold tens of thousands of tracks.
        var found = rows
        var done: [String] = []
        for (index, track) in tracks.enumerated() {
            // Started again after a stop: what has its answer already isn't asked again.
            if progress.matched.contains(track.id) { continue }
            if libraryMatches[index].song != nil || music == nil {
                // A track the person already chose for keeps their choice.
                if libraryMatches[index].song != nil, progress.accepts(track.id) {
                    found[track.id] = matching.row(for: track.reference, library: libraryMatches[index], catalog: nil, isLinked: true)
                }
                done.append(track.id)
            } else {
                pending.append(index)
            }
        }
        rows = found
        progress.match(done)
        guard let music, !pending.isEmpty else {
            // Nothing for Apple Music to do: matching has ended, and what has no row comes in as the file has it.
            progress.finish()
            return
        }
        let references = pending.map { tracks[$0].reference }
        let isrcs = pending.map { tracks[$0].isrc }
        // A big batch asks once a track: the artist fallback is up to four more requests each, and the public
        // search allows about 20 a minute. A service that fails six in a row is left alone.
        await music.resolve(
            references, isrcs: isrcs, stopAfterFailures: Self.stopAfterFailures, artistFallback: pending.count <= Self.fallbackUpTo
        ) { [weak self] position, resolution in
            guard let self, generation == mine else { return }
            let index = pending[position]
            let track = tracks[index]
            // A late answer doesn't replace a choice made by hand.
            guard progress.accepts(track.id) else { return }
            // A lookup that failed (a busy service, one that timed out) isn't an answer: no row, and the track
            // comes in as the file has it, to be found later.
            if resolution.didFail {
                progress.match(track.id)
                return
            }
            var row = matching.row(for: track.reference, library: libraryMatches[index], catalog: resolution, isLinked: true)
            // A file's track is a song whatever the catalog says: never an idea.
            if row.choice == .idea { row = row.choosing(.typed) }
            rows[track.id] = row
            progress.match(track.id)
        }
        // Closed or imported while it asked: leave it as it is.
        guard !Task.isCancelled else { return }
        // What the resolver never asked (it stopped on a busy service) has no answer and no row: it counts as
        // done, and comes in as the file has it.
        progress.match(pending.map { tracks[$0].id })
        progress.finish()
    }

    /// Lookups in a row that fail before the review stops asking the catalog.
    static let stopAfterFailures = 6
    /// Up to this many tracks still to ask get the artist fallback (a new release the search hasn't indexed).
    static let fallbackUpTo = 12

    /// The library match of each track, in order; nil when cancelled part way (a collection holds tens of
    /// thousands, and the review may close before this is done).
    @concurrent
    private nonisolated static func matchLibrary(_ tracks: [ImportedTrack], with matching: NoteMatching) async -> [NoteMatching.LibraryMatch]? {
        var matches: [NoteMatching.LibraryMatch] = []
        matches.reserveCapacity(tracks.count)
        for track in tracks {
            if matches.count.isMultiple(of: 128), Task.isCancelled { return nil }
            matches.append(matching.libraryMatch(for: track.reference))
        }
        return matches
    }

    // MARK: - Changing the review

    func track(_ id: String) -> ImportedTrack? {
        tracksByID[id]
    }

    func choose(_ choice: NoteChoice, for trackID: String) {
        if let row = rows[trackID] {
            rows[trackID] = row.choosing(choice)
            progress.choose(trackID)
        } else if let track = tracksByID[trackID] {
            rows[trackID] = NoteRow(reference: track.reference, choice: .typed).choosing(choice)
            progress.choose(trackID)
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

    /// Something to import: a track not skipped (a set or transition needs one too). Matching doesn't hold it:
    /// a track with no answer yet comes in as its tags have it and is found afterwards.
    var canImport: Bool {
        result == nil && batch.tracks.contains { rows[$0.id]?.choice != .skip }
    }

    /// Imports what the review says, then hands each imported music file to the whole-file reading
    /// (`fileReading`), its scope still held, aimed at the song it landed on.
    func performImport(actions: LibraryActions, fileReading: FullTrackQueue? = nil, database: StarhopDatabase? = nil) {
        guard canImport else { return }
        // What the review has matched so far goes in; what it hasn't is the backfill's. Its asking stops here,
        // so the lookups don't go on spending the rate limit the backfill needs.
        stop()
        let plan = plan()
        if let result = actions.importFile(plan) {
            self.result = result
            importFailed = false
            if let fileReading, let database {
                let jobs = Self.readingJobs(batch: batch, rows: rows, plan: plan, landed: result.landedSongIDs, files: files)
                if !jobs.isEmpty { fileReading.enqueue(jobs, into: database) }
            }
        } else {
            importFailed = true
        }
    }

    /// One whole-file reading per imported music file, in the file's order: skipped tracks and files with no
    /// fingerprint are left out. Each carries the file's fingerprint, which finds its song whatever ID it
    /// takes, and the song the import says it landed on.
    static func readingJobs(
        batch: ImportBatch, rows: [String: NoteRow], plan: ImportPlan, landed: [String: String], files: [String: ScopedFile]
    ) -> [FullTrackQueue.Job] {
        var planned: [String: String] = [:]
        for song in plan.songs {
            if let fingerprint = song.refs.fileFingerprint, planned[fingerprint] == nil { planned[fingerprint] = song.id }
        }
        return batch.tracks.compactMap { track in
            guard rows[track.id]?.choice != .skip, let file = files[track.id],
                  let fingerprint = track.refs.fileFingerprint, !fingerprint.isEmpty else { return nil }
            let songID = planned[fingerprint].map { landed[$0] ?? $0 }
            return FullTrackQueue.Job(file: file, fingerprint: fingerprint, songID: songID)
        }
    }
}
