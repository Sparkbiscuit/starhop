import Foundation
import Testing
@testable import StarhopCore

private func song(_ title: String, _ artist: String, apple: String? = nil) -> Song {
    Song(id: SongID.preferred(appleMusicId: apple, isrc: nil, fileFingerprint: nil), title: title, artist: artist, appleMusicId: apple)
}

private func candidate(_ title: String, _ artist: String, id: String) -> CatalogCandidate {
    CatalogCandidate(appleMusicId: id, title: title, artist: artist)
}

private func reference(_ query: String, id: String = "r0", titleHint: String? = nil, artistHint: String? = nil) -> ParsedNotes.Reference {
    ParsedNotes.Reference(id: id, raw: query, query: query, titleHint: titleHint, artistHint: artistHint, note: 0, line: 0)
}

@Suite("Notes matching: the library first")
struct NoteMatchingLibraryTests {
    private let library = [
        song("Wasted (feat. Matthew Koma)", "Tiësto, Matthew Koma", apple: "1"),
        song("Ritual", "Tiësto, Jonita Gandhi", apple: "2"),
        song("Saving Up", "Dom Dolla", apple: "3"),
        song("Spring", "Mr. Polska, Ski Aggu", apple: "4"),
        song("3am", "Łaszewo", apple: "5"),
        song("3am", "carobae", apple: "6"),
    ]

    @Test("A line that clearly names a library song is that song")
    func clearMatch() {
        let matching = NoteMatching(librarySongs: library)
        #expect(matching.libraryMatch(for: reference("wasted tiesto")).song?.appleMusicId == "1")
        #expect(matching.libraryMatch(for: reference("saving up")).song?.appleMusicId == "3")
        #expect(matching.libraryMatch(for: reference("Ritual tiesto")).song?.appleMusicId == "2")
        // Typos and accents still find it.
        #expect(matching.libraryMatch(for: reference("rituall tiësto")).song?.appleMusicId == "2")
    }

    @Test("A title two library songs share is for a person to pick, with both as candidates")
    func ambiguous() {
        let match = NoteMatching(librarySongs: library).libraryMatch(for: reference("3am"))
        #expect(match.song == nil)
        #expect(Set(match.candidates.compactMap(\.appleMusicId)) == ["5", "6"])
    }

    @Test("A line the library has nothing like has no match and no candidates")
    func noMatch() {
        let match = NoteMatching(librarySongs: library).libraryMatch(for: reference("qwerty zxcvb"))
        #expect(match.song == nil)
        #expect(match.candidates.isEmpty)
        #expect(NoteMatching(librarySongs: []).libraryMatch(for: reference("wasted")).song == nil)
    }

    @Test("The artist hint picks between songs with one title")
    func artistHint() {
        let match = NoteMatching(librarySongs: library).libraryMatch(
            for: reference("3am carobae", titleHint: "3am", artistHint: "carobae")
        )
        #expect(match.song?.appleMusicId == "6")
    }

    @Test("A deleted song is never matched")
    func deleted() {
        var gone = song("Ritual", "Tiësto", apple: "2")
        gone.deletedAt = Date()
        #expect(NoteMatching(librarySongs: [gone]).libraryMatch(for: reference("ritual tiesto")).song == nil)
    }
}

@Suite("Notes matching: the row")
struct NoteMatchingRowTests {
    private let wasted = song("Wasted", "Tiësto", apple: "1")
    private func resolution(
        _ ref: ParsedNotes.Reference, choice: CatalogCandidate? = nil, confidence: SongOrigin.MatchConfidence? = nil,
        alternatives: [CatalogCandidate] = [], artist: String? = nil, didFail: Bool = false
    ) -> CatalogResolution {
        CatalogResolution(reference: ref, choice: choice, confidence: confidence, alternatives: alternatives, artist: artist, didFail: didFail)
    }

    @Test("A library match is the row, with no catalog asked")
    func libraryRow() {
        let matching = NoteMatching(librarySongs: [wasted])
        let ref = reference("wasted tiesto")
        let row = matching.row(for: ref, library: matching.libraryMatch(for: ref), catalog: nil, isLinked: true)
        #expect(row.choice == .library(wasted))
        #expect(row.confidence == .exact)
        #expect(row.songKey == wasted.id)
    }

    @Test("A catalog match the library already has is the library's song")
    func catalogMatchInLibrary() {
        // The library knows it by ID only; the note's words don't match it well enough on their own.
        let matching = NoteMatching(librarySongs: [wasted])
        let ref = reference("that tiesto track")
        let found = candidate("Wasted", "Tiësto", id: "1")
        let row = matching.row(for: ref, library: NoteMatching.LibraryMatch(), catalog: resolution(ref, choice: found, confidence: .exact, alternatives: [found]), isLinked: false)
        #expect(row.choice == .library(wasted))
        #expect(row.confidence == .exact)
    }

    @Test("A new catalog song, with the catalog's other versions as alternatives after the library's near misses")
    func catalogRow() {
        // Two library songs with the title: the library can't say which, so the catalog is asked.
        let matching = NoteMatching(librarySongs: [song("Ritual", "Other", apple: "9"), song("Ritual", "Another", apple: "8")])
        let ref = reference("ritual")
        let near = matching.libraryMatch(for: ref)
        #expect(near.song == nil)
        #expect(near.candidates.count == 2)
        let one = candidate("Ritual", "Tiësto", id: "10")
        let two = candidate("Ritual", "Someone", id: "11")
        let row = matching.row(for: ref, library: near, catalog: resolution(ref, choice: one, confidence: .check, alternatives: [one, two]), isLinked: false)
        #expect(row.choice == .catalog(one))
        #expect(row.confidence == .check)
        #expect(row.alternatives.count == 4)
        #expect(row.alternatives.map(\.isFound) == [true, true, true, true])
        #expect(row.alternatives.prefix(2).allSatisfy { if case .library = $0 { true } else { false } })
        #expect(row.alternatives.contains { $0.isSame(as: .catalog(two)) })
    }

    @Test("A line nobody found is kept as typed when it's in a transition, an idea when it's loose")
    func unresolved() {
        let matching = NoteMatching(librarySongs: [])
        let ref = reference("radw", titleHint: "radw")
        let none = resolution(ref)
        #expect(matching.row(for: ref, library: NoteMatching.LibraryMatch(), catalog: none, isLinked: true).choice == .typed)
        #expect(matching.row(for: ref, library: NoteMatching.LibraryMatch(), catalog: none, isLinked: false).choice == .idea)
        // An artist is an idea either way: there's no song to keep the chain whole with.
        let artist = resolution(ref, artist: "Ikkimel")
        let row = matching.row(for: ref, library: NoteMatching.LibraryMatch(), catalog: artist, isLinked: true)
        #expect(row.choice == .idea)
        #expect(row.artist == "Ikkimel")
        #expect(row.title == "Ikkimel")
    }

    @Test("A search that failed is flagged")
    func failed() {
        let matching = NoteMatching(librarySongs: [])
        let ref = reference("wasted tiesto")
        let row = matching.row(for: ref, library: NoteMatching.LibraryMatch(), catalog: resolution(ref, didFail: true), isLinked: true)
        #expect(row.searchFailed)
        #expect(row.choice == .typed)
    }

    @Test("Choosing another is a match as sure as the DJ's own pick; a choice that isn't a song has none")
    func choosing() {
        let matching = NoteMatching(librarySongs: [])
        let ref = reference("wasted tiesto")
        var row = matching.row(for: ref, library: NoteMatching.LibraryMatch(), catalog: resolution(ref, choice: candidate("Wasted", "Tiësto", id: "1"), confidence: .check), isLinked: false)
        #expect(row.confidence == .check)
        row = row.choosing(.catalog(candidate("Wasted", "Juice WRLD", id: "2")))
        #expect(row.confidence == .exact)
        row = row.choosing(.skip)
        #expect(row.confidence == nil)
        #expect(row.songKey == nil)
        #expect(row.title == "wasted tiesto")
    }
}

@Suite("Notes import plan")
struct NotesImportPlanTests {
    private func words(_ note: ParsedNotes.Note) -> String {
        switch note {
        case let .text(text): text
        case let .key(key): "In " + key
        case .mix: "Mix"
        }
    }

    /// Every line gets the choice `choose` gives it.
    private func rows(_ parsed: ParsedNotes, _ choose: (ParsedNotes.Reference) -> NoteChoice) -> [NoteRow] {
        parsed.refs.map { NoteRow(reference: $0, choice: choose($0), confidence: .exact) }
    }

    private func catalogChoice(_ ref: ParsedNotes.Reference) -> NoteChoice {
        .catalog(candidate(ref.query, "Artist", id: ref.id))
    }

    @Test("A chain of found songs is songs and transitions: rated is Tested, tentative and unrated are Ideas")
    func chain() {
        let parsed = NotesParser.parse(notes: ["Ritual > Saving Up 🔥🔥🔥\nWasted > Say my name (> Messy?)"])
        let plan = NotesImport.make(parsed: parsed, rows: rows(parsed, catalogChoice), noteText: words)
        #expect(plan.songs.count == parsed.refs.count)
        #expect(plan.transitions.count == parsed.links.count)
        #expect(plan.transitions[0].rating == 3)
        #expect(plan.transitions[0].status == .tested)
        #expect(plan.transitions[1].rating == 0)
        #expect(plan.transitions[1].status == .idea)
        #expect(plan.transitions.last?.status == .idea)
        #expect(plan.ideas.isEmpty)
        #expect(plan.firstSongID == plan.transitions[0].from)
        #expect(plan.songs.allSatisfy { SongID.scheme(of: $0.id) == .appleMusic })
    }

    @Test("A mashup keeps its kind, and notes are joined with a dot")
    func mashupAndNotes() {
        let parsed = NotesParser.parse(notes: ["Say my name x get lucky (clean) in Gflat"])
        let plan = NotesImport.make(parsed: parsed, rows: rows(parsed, catalogChoice), noteText: words)
        #expect(plan.transitions.count == 1)
        #expect(plan.transitions[0].kind == .mashup)
        #expect(plan.transitions[0].notes == "clean · In G♭")
    }

    @Test("Library songs go in as their own IDs and aren't added again")
    func librarySongs() {
        let parsed = NotesParser.parse(notes: ["Ritual > Saving Up"])
        let ritual = song("Ritual", "Tiësto", apple: "2")
        let plan = NotesImport.make(parsed: parsed, rows: rows(parsed) { ref in ref.id == "r0" ? .library(ritual) : catalogChoice(ref) }, noteText: words)
        #expect(plan.songs.count == 1)
        #expect(plan.transitions[0].from == ritual.id)
        #expect(plan.transitions[0].to == plan.songs[0].id)
    }

    @Test("A typed song is a new local song with the note's words")
    func typed() {
        let parsed = NotesParser.parse(notes: ["Radw - Someone > Joost"])
        let plan = NotesImport.make(parsed: parsed, rows: rows(parsed) { _ in .typed }, noteText: words)
        #expect(plan.songs.count == 2)
        #expect(plan.songs.allSatisfy { SongID.scheme(of: $0.id) == .local })
        #expect(plan.songs[0].title == "Radw")
        #expect(plan.songs[0].artist == "Someone")
        #expect(plan.songs[0].origin?.kind == .notes)
        #expect(plan.songs[0].origin?.raw == "Radw - Someone")
        #expect(plan.songs[0].origin?.confidence == .check)
        #expect(plan.transitions.count == 1)
    }

    @Test("A link with an end that isn't a song is kept as an idea, and so is the line")
    func unresolvedEnds() {
        let parsed = NotesParser.parse(notes: ["Ritual > Mystery song"])
        let plan = NotesImport.make(parsed: parsed, rows: rows(parsed) { ref in ref.id == "r0" ? catalogChoice(ref) : .idea }, noteText: words)
        #expect(plan.transitions.isEmpty)
        #expect(plan.songs.count == 1)
        #expect(plan.ideas.map(\.kind) == [.unresolved, .note])
        #expect(plan.ideas[0].text == "Mystery song")
        #expect(plan.ideas[1].text == "Ritual → Mystery song")
    }

    @Test("An artist line is an artist idea, a skipped line is nothing, and a mashup idea uses ×")
    func ideasAndSkips() {
        let parsed = NotesParser.parse(notes: ["Ikkimel\nWasted x Mystery"])
        var rows = parsed.refs.map { NoteRow(reference: $0, choice: .skip) }
        rows[0] = NoteRow(reference: parsed.refs[0], choice: .idea, artist: "Ikkimel")
        rows[1] = NoteRow(reference: parsed.refs[1], choice: .catalog(candidate("Wasted", "Tiësto", id: "1")), confidence: .exact)
        let plan = NotesImport.make(parsed: parsed, rows: rows, noteText: words)
        #expect(plan.ideas.first == NotesImport.PlannedIdea(text: "Ikkimel", kind: .artist))
        #expect(plan.ideas.contains { $0.text.contains("×") })
        #expect(plan.songs.count == 1)
    }

    @Test("Two lines that turn out to be one song make no transition")
    func sameSong() {
        let parsed = NotesParser.parse(notes: ["Ritual > Ritual tiesto"])
        let ritual = song("Ritual", "Tiësto", apple: "2")
        let plan = NotesImport.make(parsed: parsed, rows: rows(parsed) { _ in .library(ritual) }, noteText: words)
        #expect(plan.transitions.isEmpty)
        #expect(plan.droppedLinks == parsed.links.count)
    }

    @Test("A catalog song chosen twice is added once")
    func catalogOnce() {
        let parsed = NotesParser.parse(notes: ["Ritual > Saving Up\nSaving Up > Wasted"])
        let plan = NotesImport.make(parsed: parsed, rows: rows(parsed) { _ in .catalog(candidate("One", "Artist", id: "1")) }, noteText: words)
        #expect(plan.songs.count == 1)
    }

    /// The catalog's song for a line, one per name: a song read twice is the same song.
    private func byName(_ ref: ParsedNotes.Reference) -> NoteChoice {
        .catalog(candidate(ref.query, "Artist", id: ref.query.lowercased()))
    }

    @Test("The songs in the order read, once each, library and new alike: a set's running order")
    func songOrder() {
        let parsed = NotesParser.parse(notes: ["Ritual > Saving Up\nWasted > Saving Up"])
        let ritual = song("Ritual", "Tiësto", apple: "2")
        let plan = NotesImport.make(parsed: parsed, rows: rows(parsed) { ref in ref.query.lowercased() == "ritual" ? .library(ritual) : byName(ref) }, noteText: words)
        let savingUp = plan.songs.first { $0.title.lowercased() == "saving up" }?.id
        let wasted = plan.songs.first { $0.title.lowercased() == "wasted" }?.id
        #expect(plan.songOrder.count == 3)
        #expect(plan.songOrder.first == ritual.id)
        #expect(plan.songOrder.dropFirst().first == savingUp, "the second line, not the last time it was read")
        #expect(plan.songOrder.last == wasted)
    }

    @Test("A chain read as links runs in the order its songs were first read; ideas and skipped lines aren't in it")
    func songOrderLeavesOutWhatIsNotASong() {
        let parsed = NotesParser.parse(notes: ["Ritual > Saving Up\nSaving Up > Mystery\nWasted"])
        let plan = NotesImport.make(parsed: parsed, rows: rows(parsed) { ref in
            ref.raw.lowercased().contains("mystery") ? .idea : byName(ref)
        }, noteText: words)
        let titles = plan.songOrder.compactMap { id in plan.songs.first { $0.id == id }?.title }
        #expect(titles.count == 3)
        #expect(!titles.contains { $0.lowercased().contains("mystery") })
    }

    @Test("A new song's origin keeps its alternatives, catalog ones only")
    func origin() {
        let parsed = NotesParser.parse(notes: ["Ritual > Saving Up"])
        let alt = candidate("Ritual", "Other", id: "9")
        var rows = rows(parsed, catalogChoice)
        rows[0].alternatives = [.library(song("x", "y")), .catalog(alt)]
        rows[0].confidence = .check
        let plan = NotesImport.make(parsed: parsed, rows: rows, noteText: words)
        #expect(plan.songs[0].origin?.confidence == .check)
        #expect(plan.songs[0].origin?.alternatives == [alt])
    }

    @Test("Nothing chosen is an empty plan")
    func empty() {
        let parsed = NotesParser.parse(notes: ["Ritual > Saving Up"])
        let plan = NotesImport.make(parsed: parsed, rows: rows(parsed) { _ in .skip }, noteText: words)
        #expect(plan.songs.isEmpty && plan.transitions.isEmpty)
        #expect(plan.ideas.count == 1)
        #expect(plan.ideas[0].kind == .note)
        #expect(NotesImport().isEmpty)
    }
}
