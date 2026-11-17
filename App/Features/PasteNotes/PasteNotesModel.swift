import Foundation
import Observation
import StarhopCore

/// What Paste Notes holds between its pages: the text, what it parsed to, how each line matched, and what
/// the import did.
///
/// Reading a paste (`read(music:library:)`) parses it with `NotesParser` and matches every line, library
/// first: a line that clearly names a library song is done at once (many do), and only the rest go to Apple
/// Music (`AppleMusic.resolve`, three at a time). Each answer lands in `rows` as it arrives. The user can
/// change any row; Import writes what the rows say (`NotesImport`).
@MainActor @Observable
final class PasteNotesModel {
    var text = ""
    private(set) var parsed: ParsedNotes?
    /// How each line matched, by reference ID. A line with no row yet is still being matched.
    private(set) var rows: [String: NoteRow] = [:]
    /// The last read found no songs in the text.
    private(set) var foundNoSongs = false

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var linked: Set<String> = []

    // MARK: - Reading

    var total: Int { parsed?.refs.count ?? 0 }
    var matchedCount: Int { rows.count }
    var isMatching: Bool { parsed != nil && rows.count < total }

    /// Parses the text and starts matching its lines.
    /// - Returns: false when there's no song in the text.
    @discardableResult
    func read(music: AppleMusic, library: LibraryModel) -> Bool {
        let parsed = NotesParser.parse(text)
        guard !parsed.refs.isEmpty else {
            foundNoSongs = true
            return false
        }
        foundNoSongs = false
        stop()
        self.parsed = parsed
        rows = [:]
        result = nil
        importFailed = false
        linked = Set(parsed.links.flatMap { [$0.from, $0.to] })
        generation += 1
        let generation = generation
        let matching = NoteMatching(librarySongs: library.songs)
        task = Task { await match(parsed, with: matching, music: music, generation: generation) }
        return true
    }

    /// The text changed, so "no songs" is old news.
    func clearEmptyNote() {
        if foundNoSongs { foundNoSongs = false }
    }

    /// Stops matching, as going back to the text does.
    func stop() {
        task?.cancel()
        task = nil
        generation += 1
    }

    /// Back to the text: matching stops and the review goes. The text stays.
    func reset() {
        stop()
        parsed = nil
        rows = [:]
        result = nil
        importFailed = false
    }

    private func match(_ parsed: ParsedNotes, with matching: NoteMatching, music: AppleMusic, generation: Int) async {
        let libraryMatches = await Self.matchLibrary(parsed.refs, with: matching)
        guard generation == self.generation, !Task.isCancelled else { return }
        var pending: [Int] = []
        for (index, reference) in parsed.refs.enumerated() {
            if libraryMatches[index].song != nil {
                rows[reference.id] = matching.row(
                    for: reference, library: libraryMatches[index], catalog: nil, isLinked: linked.contains(reference.id)
                )
            } else {
                pending.append(index)
            }
        }
        let references = pending.map { parsed.refs[$0] }
        await music.resolve(references) { [weak self] position, resolution in
            guard let self, generation == self.generation else { return }
            let index = pending[position]
            let reference = references[position]
            rows[reference.id] = matching.row(
                for: reference, library: libraryMatches[index], catalog: resolution, isLinked: linked.contains(reference.id)
            )
        }
    }

    @concurrent
    private nonisolated static func matchLibrary(
        _ references: [ParsedNotes.Reference], with matching: NoteMatching
    ) async -> [NoteMatching.LibraryMatch] {
        references.map { matching.libraryMatch(for: $0) }
    }

    // MARK: - Changing a row

    func choose(_ choice: NoteChoice, for referenceID: String) {
        guard let row = rows[referenceID] else { return }
        rows[referenceID] = row.choosing(choice)
    }

    // MARK: - Importing

    private(set) var result: LibraryActions.NotesImportResult?
    private(set) var importFailed = false

    /// What Import would write, for the review's button and the import itself.
    func plan() -> NotesImport? {
        guard let parsed else { return nil }
        return NotesImport.make(
            parsed: parsed, rows: parsed.refs.compactMap { rows[$0.id] }, noteText: Self.words(for:)
        )
    }

    func performImport(actions: LibraryActions) {
        guard !isMatching, result == nil, let plan = plan() else { return }
        if let result = actions.importNotes(plan) {
            self.result = result
            importFailed = false
        } else {
            importFailed = true
        }
    }

    /// A link's note as words: the DJ's own, or "In G♭" and "Mix" from our strings.
    private nonisolated static func words(for note: ParsedNotes.Note) -> String {
        switch note {
        case let .text(text): text
        case let .key(key): String(localized: .pasteNotesNoteKey(key))
        case .mix: String(localized: .pasteNotesNoteMix)
        }
    }
}
