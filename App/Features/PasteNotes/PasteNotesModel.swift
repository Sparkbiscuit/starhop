import Foundation
import Observation
import StarhopCore
import StarhopSources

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
    /// Screenshots being read or read (docs/design/screenshot-import.md); nil for typed or pasted text.
    private(set) var screenshots: ScreenshotReading?
    /// Read Screenshots' one switch: link each song read to the next, as ideas. Off by default: a playlist
    /// is a list, not a set of mixes.
    var linkInOrder = false {
        didSet { if linkInOrder != oldValue { relink() } }
    }
    /// The review's "Make a set from these songs" (1.1.1): Import also makes a set of the songs read, in the order
    /// read. Set when a reading begins: on only when no "A > B" lines were read and the library has no set yet (a
    /// list of songs on a first run is most likely a set); otherwise off. The person's own choice holds after that,
    /// Link Them in Order included.
    var makesSet = false

    /// What the made set is called, and that the songs came from screenshots or notes.
    enum SetSource { case notes, screenshots }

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
        screenshots = nil
        begin(parsed, music: music, library: library)
        return true
    }

    /// Shows `parsed` for review and starts matching its lines.
    private func begin(_ parsed: ParsedNotes, music: AppleMusic, library: LibraryModel) {
        self.parsed = parsed
        rows = [:]
        result = nil
        importFailed = false
        // Screenshots begin unlinked (Link Them in Order is off), so their links are the notes' own, never the switch's.
        makesSet = parsed.links.isEmpty && library.setlists.isEmpty
        #if DEBUG
        // `-StarhopMakeSet YES` (the store frames): the review opens with the switch on, whatever the default.
        if DebugFlags.bool("StarhopMakeSet") { makesSet = true }
        #endif
        linked = Set(parsed.links.flatMap { [$0.from, $0.to] })
        generation += 1
        let generation = generation
        let matching = NoteMatching(librarySongs: library.songs)
        task = Task { await match(parsed, with: matching, music: music, generation: generation) }
    }

    // MARK: - Screenshots

    /// Reads screenshots (the first ten), one after another, into lines; then, if there are songs, the
    /// lines go in the text as if pasted and are matched as Paste Notes matches a paste. Each line is
    /// read on its own (`ScreenshotSongs.parsedNotes`), so a list's first song isn't a note's title.
    func readScreenshots(_ images: [Data], music: AppleMusic, library: LibraryModel) {
        let images = Array(images.prefix(ScreenshotReading.limit))
        guard !images.isEmpty else { return }
        stop()
        parsed = nil
        rows = [:]
        result = nil
        importFailed = false
        foundNoSongs = false
        linkInOrder = false
        screenshots = ScreenshotReading(shots: images.indices.map { .init(id: $0, thumbnail: nil, state: .waiting) })
        generation += 1
        let generation = generation
        task = Task {
            let thumbnails = await ScreenshotReading.thumbnails(images)
            guard generation == self.generation else { return }
            for (index, thumbnail) in thumbnails.enumerated() {
                screenshots?.shots[index].thumbnail = thumbnail
            }
            var pages: [[ScreenshotRow]] = []
            for (index, data) in images.enumerated() {
                guard generation == self.generation, !Task.isCancelled else { return }
                screenshots?.shots[index].state = .reading
                let rows = await ScreenshotReading.rows(data)
                guard generation == self.generation, !Task.isCancelled else { return }
                screenshots?.shots[index].state = .read(rows.count)
                pages.append(rows)
            }
            let songs = ScreenshotSongs(pages: pages)
            screenshots?.songs = songs
            guard !songs.songs.isEmpty else { return }
            // In the text as if pasted, after anything typed there (Back shows them; Read Notes reads both).
            let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if typed.isEmpty {
                text = songs.text
            } else if !typed.contains(songs.text) {
                text = typed + "\n\n" + songs.text
            }
            begin(songs.parsedNotes(linkInOrder: linkInOrder), music: music, library: library)
        }
    }

    /// The switch moved: the same songs, linked one to the next or not. The rows stay as matched.
    private func relink() {
        guard let songs = screenshots?.songs, parsed != nil, result == nil else { return }
        let relinked = songs.parsedNotes(linkInOrder: linkInOrder)
        parsed = relinked
        linked = Set(relinked.links.flatMap { [$0.from, $0.to] })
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

    /// Back to the text: matching stops and the review goes. The text stays (a screenshot's lines too, as if
    /// pasted); the screenshots go.
    func reset() {
        stop()
        parsed = nil
        rows = [:]
        result = nil
        importFailed = false
        screenshots = nil
        linkInOrder = false
        makesSet = false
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

    /// Imports what the rows say, and with `makesSet` a set of the songs read, named `setName`.
    func performImport(actions: LibraryActions, setName: String? = nil) {
        guard !isMatching, result == nil, let plan = plan() else { return }
        if let result = actions.importNotes(plan, setName: makesSet ? setName : nil) {
            self.result = result
            importFailed = false
        } else {
            importFailed = true
        }
    }

    /// The made set's name: where the songs came from and today's date ("Screenshots, Dec 3", "Notes, Dec 3"), made
    /// unique among `taken` ("Notes, Dec 3 2"), as a shared set's name is (`SetNames`).
    static func setName(from source: SetSource, on date: Date = Date(), among taken: some Sequence<String>) -> String {
        let day = date.formatted(.dateTime.month(.abbreviated).day())
        let name = switch source {
        case .notes: String(localized: .pasteNotesSetName(day))
        case .screenshots: String(localized: .screenshotsSetName(day))
        }
        return SetNames.unique(name, among: taken)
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
