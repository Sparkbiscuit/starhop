import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

/// A reviewed file's import writes in one transaction (code audit, 2026-11-18): songs, transitions and sets
/// all go in or none does, and observers hear of it once.
@Suite("File import: one transaction for songs, transitions and sets")
struct FileImportWriteTests {
    private func date(_ seconds: Double) -> Date { EditorFixture.date(seconds) }

    private func newSong(_ id: String, title: String? = nil) -> Song {
        Song(id: id, title: title ?? id, artist: "Someone", addedAt: date(1))
    }

    private func planned(_ from: String, _ to: String, kind: TransitionKind = .transition) -> Transition {
        Transition(from: from, to: to, kind: kind, status: .idea, source: .playlistOrder)
    }

    /// A made-up file: four new songs, a transition between each neighbour, and one set of all four.
    private var songs: [Song] { ["w", "x", "y", "z"].map { newSong("local:" + $0) } }
    private var transitions: [Transition] { [planned("local:w", "local:x"), planned("local:x", "local:y"), planned("local:y", "local:z")] }
    private var sets: [LibraryEditor.NewSet] { [.init(name: "Friday", songIDs: ["local:w", "local:x", "local:y", "local:z"])] }

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var value: Int {
            lock.lock()
            defer { lock.unlock() }
            return count
        }

        func add() {
            lock.lock()
            count += 1
            lock.unlock()
        }
    }

    // MARK: - One transaction

    @Test("The whole import is one write: observers of songs and transitions hear of it once")
    func oneCommit() throws {
        let database = try StarhopDatabase.inMemory()
        let counter = Counter()
        let cancellable = DatabaseRegionObservation(tracking: SongRecord.all(), TransitionRecord.all(), SetlistRecord.all())
            .start(in: database.writer, onError: { _ in }, onChange: { _ in counter.add() })
        defer { cancellable.cancel() }
        let written = try database.editor.importFile(songs: songs, transitions: transitions, sets: sets, at: date(2))
        #expect(counter.value == 1)
        #expect(written.songs.songIDs.count == 4)
        #expect(written.transitions.count == 3)
        #expect(written.setlists.count == 1)
        #expect(try database.songs.count() == 4)
        #expect(try database.transitions.count() == 3)
    }

    @Test("Several sets lead the Sets list in the file's own order, the first on top (1.1.1)")
    func setsInTheFilesOrder() throws {
        let database = try StarhopDatabase.inMemory()
        let names = ["Warm Up", "Peak Time", "Close Out", "After Hours"]
        let planned = names.map { LibraryEditor.NewSet(name: $0, songIDs: ["local:w", "local:x"]) }
        // Every set in one write at one moment: the stamps alone must order them, not their random IDs.
        let written = try database.editor.importFile(songs: songs, sets: planned, at: date(2))
        #expect(written.setlists.map(\.name) == names)
        #expect(try database.setlists.all().map(\.name) == names, "newest first is the file's order")
        let stamps = written.setlists.map { EpochMilliseconds.milliseconds($0.updatedAt) }
        #expect(stamps == stamps.sorted(by: >) && Set(stamps).count == stamps.count, "a millisecond apart, the first newest")
    }

    @Test("The same import as separate calls is a commit for each (what it was)")
    func separateCallsAreManyCommits() throws {
        let database = try StarhopDatabase.inMemory()
        let counter = Counter()
        let cancellable = DatabaseRegionObservation(tracking: SongRecord.all(), TransitionRecord.all(), SetlistRecord.all())
            .start(in: database.writer, onError: { _ in }, onChange: { _ in counter.add() })
        defer { cancellable.cancel() }
        let editor = database.editor
        let added = try editor.addSongs(songs, at: date(2))
        for transition in transitions {
            try editor.saveTransition(from: added.songIDs[transition.from] ?? transition.from, to: added.songIDs[transition.to] ?? transition.to, filling: transition, at: date(2))
        }
        try editor.createSetlist(name: "Friday", kind: .set, songIDs: songs.map(\.id), at: date(2))
        #expect(counter.value == 5)
    }

    @Test("A failure part way takes the whole import back: no songs, no transitions, no set")
    func allOrNothing() throws {
        let database = try StarhopDatabase.inMemory()
        // A set can't be written: whatever came before it has to go with it.
        try database.writer.write { db in
            try db.execute(sql: "CREATE TRIGGER noSets BEFORE INSERT ON setlist BEGIN SELECT RAISE(ABORT, 'no sets tonight'); END")
        }
        #expect(throws: (any Error).self) {
            try database.editor.importFile(songs: songs, transitions: transitions, sets: sets, at: date(2))
        }
        #expect(try database.songs.count() == 0)
        #expect(try database.transitions.count() == 0)
        #expect(try database.setlists.count() == 0)
        // Without the trigger, the same import goes in whole.
        try database.writer.write { db in try db.execute(sql: "DROP TRIGGER noSets") }
        _ = try database.editor.importFile(songs: songs, transitions: transitions, sets: sets, at: date(3))
        #expect(try database.songs.count() == 4)
        #expect(try database.transitions.count() == 3)
        #expect(try database.setlists.count() == 1)
    }

    // MARK: - What it writes

    @Test("It lands songs on the library's own, maps the transitions and set to them, and gives back each undo")
    func landsOnTheLibrary() throws {
        let database = try EditorFixture.library("Mine")
        let mine = EditorFixture.id("Mine")
        // "Mine" comes in again under another ID, as a library song would from another source.
        let again = Song(id: "csv:1", title: "Mine", artist: "", addedAt: date(1))
        let fresh = newSong("csv:2", title: "Brand New")
        let written = try database.editor.importFile(
            songs: [again, fresh],
            transitions: [planned("csv:1", "csv:2")],
            sets: [.init(name: "Both", songIDs: ["csv:1", "csv:2", "csv:1"])],
            at: date(2)
        )
        #expect(written.songs.songIDs["csv:1"] == mine)
        #expect(written.songs.songIDs["csv:2"] == "csv:2")
        let transition = try #require(written.transitions.first)
        #expect(transition.transition.from == mine)
        #expect(transition.transition.to == "csv:2")
        let set = try #require(written.setlists.first)
        // Each song once, by the ID it landed on.
        #expect(set.songIDs == [mine, "csv:2"])
        // The undo steps reverse it: the transition, then the new song.
        try database.editor.perform(try #require(transition.undo), at: date(3))
        #expect(try database.transitions.count() == 0)
        try database.editor.perform(try #require(written.songs.undo), at: date(4))
        #expect(try database.songs.song(id: "csv:2") == nil)
    }

    @Test("A transition whose ends turn out to be one song, or aren't songs, is left out and the rest goes in")
    func skipsBadTransitions() throws {
        let database = try StarhopDatabase.inMemory()
        let a = newSong("csv:a", title: "Same Song")
        let b = Song(id: "csv:b", title: "Same Song", artist: "Someone", addedAt: date(1))
        let c = newSong("csv:c")
        let written = try database.editor.importFile(
            songs: [a, b, c],
            transitions: [planned("csv:a", "csv:b"), planned("csv:a", "csv:c"), planned("csv:a", "csv:nowhere")],
            at: date(2)
        )
        // a and b are one song (same title and artist), so the first is skipped; the last has no end.
        #expect(written.songs.songIDs["csv:a"] == written.songs.songIDs["csv:b"])
        #expect(written.transitions.count == 1)
        #expect(try database.transitions.count() == 1)
    }

    @Test("It writes the same rows as the separate calls did")
    func sameAsSeparateCalls() throws {
        let together = try StarhopDatabase.inMemory()
        let apart = try StarhopDatabase.inMemory()
        _ = try together.editor.importFile(songs: songs, transitions: transitions, sets: sets, at: date(2))
        let editor = apart.editor
        let added = try editor.addSongs(songs, at: date(2))
        for transition in transitions {
            try editor.saveTransition(from: added.songIDs[transition.from] ?? transition.from, to: added.songIDs[transition.to] ?? transition.to, filling: transition, at: date(2))
        }
        try editor.createSetlist(name: "Friday", kind: .set, songIDs: songs.map(\.id), at: date(2))
        func summary(_ database: StarhopDatabase) throws -> [String] {
            try database.songs.songs().map(\.id).sorted() + database.transitions.all().map(\.id).sorted()
                + database.setlists.all().map { $0.name + ":" + $0.songIDs.joined(separator: ",") }
        }
        #expect(try summary(together) == summary(apart))
    }

    @Test("An empty import writes nothing")
    func empty() throws {
        let database = try StarhopDatabase.inMemory()
        let written = try database.editor.importFile(songs: [], at: date(2))
        #expect(written.songs.songIDs.isEmpty)
        #expect(written.transitions.isEmpty && written.setlists.isEmpty)
    }

    // MARK: - Undo after the backfill re-keyed songs

    private func catalogSong(_ id: String, title: String) -> CatalogCandidate {
        CatalogCandidate(
            appleMusicId: id, title: title, artist: "Someone", durationMs: 200_000,
            previewURL: "https://audio.example/\(id).m4a"
        )
    }

    @Test("Undo Import takes a song the backfill moved to its am: ID, with its transitions and its slot in the set")
    func undoFollowsAMovedSong() throws {
        let database = try EditorFixture.library("Mine")
        let mine = EditorFixture.id("Mine")
        let written = try database.editor.importFile(songs: songs, transitions: transitions, sets: sets, at: date(2))
        #expect(written.songs.songIDs.count == 4)
        let setID = try #require(written.setlists.first).id

        // Two seconds on, the backfill matches "w": it moves to its am: ID, its transition and slot with it.
        let outcome = try database.songs.applyCatalogMatch(catalogSong("111", title: "local:w"), toSong: "local:w", at: date(5))
        #expect(outcome == .rekeyed("am:111"))
        #expect(try database.songs.song(id: "am:111") != nil)
        #expect(try database.songs.song(id: "local:w") == nil)

        let undo = try #require(written.songs.undo)
        let redo = try #require(try database.editor.perform(undo, at: date(6)))
        #expect(try database.songs.songs().map(\.id) == [mine])
        #expect(try database.transitions.count() == 0)
        #expect(try EditorFixture.songIDs(database, set: setID) == [])

        // Redoing the undo brings them back; undoing that takes the moved one again, by the ID it lives under.
        let again = try #require(try database.editor.perform(redo, at: date(7)))
        #expect(try database.songs.song(id: "am:111") != nil)
        #expect(try database.transitions.count() == 3)
        try database.editor.perform(again, at: date(8))
        #expect(try database.songs.songs().map(\.id) == [mine])
    }

    @Test("Undo Import never takes a song the library had before: one the import's song merged into stays")
    func undoKeepsAMergedSong() throws {
        let database = try EditorFixture.library("Mine")
        let mine = EditorFixture.id("Mine")
        // The library already has the catalog song "x" turns out to be.
        let before = Song(candidate: catalogSong("222", title: "Already Here"), at: date(0))
        try database.songs.save(before)
        let written = try database.editor.importFile(songs: songs, transitions: transitions, sets: sets, at: date(2))

        let outcome = try database.songs.applyCatalogMatch(catalogSong("222", title: "local:x"), toSong: "local:x", at: date(5))
        #expect(outcome == .rekeyed("am:222"))
        #expect(try database.songs.song(id: "local:x") == nil)

        try database.editor.perform(try #require(written.songs.undo), at: date(6))
        // The three the import brought and never moved are gone; the song it merged into, and "Mine", stay.
        #expect(Set(try database.songs.songs().map(\.id)) == [mine, "am:222"])
        let kept = try #require(try database.songs.song(id: "am:222"))
        #expect(kept.addedAt == date(0))
        #expect(kept.title == "Already Here")
    }

    @Test("An ID that was never a song, or a re-keyed song whose new one the person deleted, deletes nothing")
    func undoSkipsWhatIsGone() throws {
        let database = try EditorFixture.library("Mine")
        let mine = EditorFixture.id("Mine")
        let written = try database.editor.importFile(songs: songs, transitions: transitions, sets: sets, at: date(2))
        _ = try database.songs.applyCatalogMatch(catalogSong("111", title: "local:w"), toSong: "local:w", at: date(5))
        try database.editor.deleteSongs(ids: ["am:111"], at: date(6))

        let undo = try #require(written.songs.undo)
        try database.editor.perform(undo, at: date(7))
        #expect(try database.songs.songs().map(\.id) == [mine])
        #expect(try database.songs.song(id: "am:111") == nil)
        #expect(try database.editor.perform(.deleteSongs(ids: ["local:nobody"]), at: date(8)) == nil)
    }
}
