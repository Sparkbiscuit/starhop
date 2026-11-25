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
}
