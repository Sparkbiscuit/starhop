import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

private func date(_ seconds: Double) -> Date {
    StoreFixture.date(seconds)
}

/// A library with Ritual (`am:1`) and Saving Up (`am:2`), a transition between them, and Ritual deleted.
private func libraryWithRitualDeleted() throws -> (database: StarhopDatabase, entry: UndoEntry) {
    let database = try StarhopDatabase.inMemory()
    var ritual = catalogSong(1, title: "Ritual", artist: "Tiësto", isrc: "NLZ541900123", at: date(0))
    ritual.notes = "Peak time"
    try database.songs.save(ritual)
    try database.songs.save(catalogSong(2, title: "Saving Up", artist: "Dom Dolla", at: date(0)))
    try database.editor.addTransition(from: "am:1", to: "am:2", at: date(0))
    let entry = try #require(try database.editor.deleteSongs(ids: ["am:1"], at: date(1)))
    return (database, entry)
}

/// The song Apple Music hands back for Ritual: its catalog details, with a preview the library lacked.
private func ritualFromAppleMusic(at seconds: Double) -> Song {
    var song = catalogSong(1, title: "Ritual", artist: "Tiësto", isrc: "NLZ541900123", at: date(seconds))
    song.previewURL = "https://audio.example/ritual.m4a"
    song.notes = "From the search"
    return song
}

@Suite("Adding a deleted song again")
struct ReviveSongTests {
    @Test("Added on purpose, a deleted song comes back with its gaps filled, and undo puts the tombstone back")
    func revivesAndUndoes() throws {
        let (database, _) = try libraryWithRitualDeleted()
        let editor = database.editor

        let added = try editor.addSongs([ritualFromAppleMusic(at: 2)], reviving: true, at: date(2))
        #expect(added.songIDs == ["am:1": "am:1"])
        #expect(added.revivedSongIDs == ["am:1"])
        #expect(added.keptDeleted == 0)
        #expect(added.undo == .deleteSongs(ids: ["am:1"]))

        let song = try #require(try database.songs.song(id: "am:1"))
        #expect(song.deletedAt == nil)
        #expect(song.updatedAt == date(2), "stamped as changed after the delete, so sync carries it")
        #expect(song.previewURL == "https://audio.example/ritual.m4a", "a gap is filled")
        #expect(song.notes == "Peak time", "what the song had stays")
        #expect(song.addedAt == date(0))
        #expect(try database.transitions.count() == 0, "its old transitions stay deleted")

        let undo = try #require(added.undo)
        let redo = try #require(try editor.perform(undo, at: date(3)))
        #expect(try database.songs.song(id: "am:1") == nil)
        let row = try database.reader.read { db in try SongRepository.row(db, id: "am:1") }
        #expect(row?.deletedAt == date(3), "the tombstone is back, stamped after the revive so it wins on other devices too")
        #expect(row?.previewURL == "https://audio.example/ritual.m4a", "nothing is lost: the row keeps what it was given")

        try editor.perform(redo, at: date(4))
        #expect(try database.songs.song(id: "am:1")?.deletedAt == nil)
    }

    @Test("Without reviving, a deleted song stays deleted, writes nothing and is counted")
    func bulkKeepsDeleted() throws {
        let (database, _) = try libraryWithRitualDeleted()
        let before = try EditorFixture.rows(database.reader)

        let added = try database.editor.addSongs([ritualFromAppleMusic(at: 2)], at: date(2))
        #expect(added.songIDs.isEmpty)
        #expect(added.undo == nil)
        #expect(added.revivedSongIDs.isEmpty)
        #expect(added.keptDeleted == 1)
        #expect(try EditorFixture.rows(database.reader) == before)
    }

    @Test("A revive is stamped after its delete even when this device's clock is behind")
    func clockBehindTheDelete() throws {
        let (database, _) = try libraryWithRitualDeleted()
        try database.editor.addSongs([ritualFromAppleMusic(at: 0)], reviving: true, at: date(0.5))
        let song = try #require(try database.songs.song(id: "am:1"))
        #expect(song.updatedAt == EpochMilliseconds.date(EpochMilliseconds.milliseconds(date(1)) + 1))
    }

    @Test("A typed song that matches the deleted one by title and artist brings that one back")
    func revivesByName() throws {
        let (database, _) = try libraryWithRitualDeleted()
        let typed = Song(id: "local:ritual", title: "RITUAL", artist: "Tiesto", addedAt: date(2))
        let added = try database.editor.addSongs([typed, typed], reviving: true, at: date(2))
        #expect(added.songIDs == ["local:ritual": "am:1"])
        #expect(added.revivedSongIDs == ["am:1"], "revived once, however many lines name it")
        #expect(added.undo == .deleteSongs(ids: ["am:1"]))
        #expect(try database.songs.count() == 2)
        #expect(try database.reader.read { db in try SongRepository.row(db, id: "local:ritual") } == nil)
    }

    @Test("New and revived songs undo together, and a live match isn't touched")
    func mixedBatch() throws {
        let (database, _) = try libraryWithRitualDeleted()
        let fresh = catalogSong(3, title: "Losing It", artist: "Fisher", at: date(2))
        let live = catalogSong(2, title: "Saving Up", artist: "Dom Dolla", at: date(2))
        let added = try database.editor.addSongs([fresh, ritualFromAppleMusic(at: 2), live], reviving: true, at: date(2))
        #expect(added.undo == .deleteSongs(ids: ["am:3", "am:1"]))
        #expect(added.revivedSongIDs == ["am:1"])
        #expect(try database.songs.songs().map(\.id).sorted() == ["am:1", "am:2", "am:3"])
        try database.editor.perform(try #require(added.undo), at: date(3))
        #expect(try database.songs.songs().map(\.id) == ["am:2"])
    }

    // MARK: The app's paths, at the store

    /// Jot (`LibraryActions.jot`): new songs go in first, then the transition between where they landed.
    @Test("Jot: a transition into a song deleted before saves, where it used to throw missingSong")
    func jot() throws {
        let (database, _) = try libraryWithRitualDeleted()
        let editor = database.editor
        let newEnd = ritualFromAppleMusic(at: 2)

        // Without reviving, the song isn't live and the save is refused: the bug Jot hit.
        let kept = try editor.addSongs([newEnd], at: date(2))
        #expect(throws: LibraryEditorError.missingSong("am:1")) {
            try editor.saveTransition(from: "am:2", to: kept.songIDs[newEnd.id] ?? newEnd.id, at: date(2))
        }

        let added = try editor.addSongs([newEnd], reviving: true, at: date(3))
        let to = try #require(added.songIDs[newEnd.id])
        let saved = try editor.saveTransition(from: "am:2", to: to, at: date(3))
        #expect(saved.transition.to == "am:1")
        #expect(try database.transitions.count() == 1)
    }

    /// Booth's Request (`BoothSearch.add`): adds the Apple Music song, then picks the song it landed on.
    @Test("Booth: adding a deleted song lands on it, live")
    func booth() throws {
        let (database, _) = try libraryWithRitualDeleted()
        let song = ritualFromAppleMusic(at: 2)
        let landed = try #require(try database.editor.addSongs([song], reviving: true, at: date(2)).songIDs[song.id])
        #expect(try database.songs.song(id: landed) != nil)
    }

    /// Paste Notes (`LibraryActions.importNotes`): the plan's songs go in, then each planned transition between
    /// where its songs landed; a transition whose song isn't live is skipped.
    @Test("Paste Notes: transitions into a deleted song are saved, not skipped")
    func pasteNotes() throws {
        let (database, _) = try libraryWithRitualDeleted()
        let editor = database.editor
        let typed = Song(id: "local:notes-ritual", title: "Ritual", artist: "Tiësto", addedAt: date(2))
        let other = Song(id: "local:notes-losing-it", title: "Losing It", artist: "Fisher", addedAt: date(2))
        let planned = [("local:notes-losing-it", "local:notes-ritual"), ("local:notes-ritual", "am:2")]

        let added = try editor.addSongs([typed, other], reviving: true, at: date(2))
        var saved = 0
        for (from, to) in planned {
            let fromID = added.songIDs[from] ?? from, toID = added.songIDs[to] ?? to
            guard (try? editor.saveTransition(from: fromID, to: toID, at: date(2))) != nil else { continue }
            saved += 1
        }
        #expect(saved == 2)
        #expect(try database.transitions.all().map(\.to).sorted() == ["am:1", "am:2"])
        if case let .deleteSongs(ids)? = added.undo {
            #expect(ids == ["am:1", "local:notes-losing-it"], "the app counts these as the songs new to the library")
        } else {
            Issue.record("expected a delete as the undo")
        }
    }

    @Test("A bulk source import still keeps a deleted song deleted")
    func sourceImportKeepsDeleted() throws {
        let (database, _) = try libraryWithRitualDeleted()
        let report = try database.sourceImporter.importSongs([ritualFromAppleMusic(at: 2)], at: date(2))
        #expect(report.keptDeleted == 1)
        #expect(report.revivedSongIDs.isEmpty)
        #expect(try database.songs.song(id: "am:1") == nil)
    }
}

@Suite("Adding a deleted song again, on two devices")
struct ReviveSongSyncTests {
    let cloud = FakeCloud()
    let clock = TestClock()

    @Test("A song deleted on the phone and added again on the Mac comes back on both; undo deletes it on both")
    func addAgainWins() async throws {
        let phone = try await Device.make("phone", cloud: cloud, clock: clock, batchSize: 50)
        let mac = try await Device.make("mac", cloud: cloud, clock: clock, batchSize: 50)
        try phone.editor.addSongs([catalogSong(1, title: "Ritual", at: clock.now), catalogSong(2, title: "Saving Up", at: clock.now)], at: clock.tick())
        try await settle(phone, mac)

        try phone.editor.deleteSongs(ids: ["am:1"], at: clock.tick())
        try await settle(phone, mac)
        #expect(try mac.liveSongIDs() == ["am:2"])

        let added = try mac.editor.addSongs([catalogSong(1, title: "Ritual", at: clock.now)], reviving: true, at: clock.tick())
        try await settle(mac, phone)
        #expect(try phone.liveSongIDs() == ["am:1", "am:2"])

        try mac.editor.perform(try #require(added.undo), at: clock.tick())
        try await settle(mac, phone)
        #expect(try phone.liveSongIDs() == ["am:2"])
        #expect(try mac.liveSongIDs() == ["am:2"])
    }
}
