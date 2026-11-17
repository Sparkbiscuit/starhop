import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

/// Songs typed in by hand, as the web's tests make them with `addCustomTrack`, and helpers for the editor's
/// suites.
enum EditorFixture {
    static func date(_ seconds: Double) -> Date {
        StoreFixture.date(seconds)
    }

    /// The ID a hand-typed song gets here: `local:` and its title in lowercase.
    static func id(_ title: String) -> String {
        "local:" + title.lowercased()
    }

    static func library(_ titles: String...) throws -> StarhopDatabase {
        let database = try StarhopDatabase.inMemory()
        try add(titles, to: database)
        return database
    }

    @discardableResult
    static func add(_ titles: [String], to database: StarhopDatabase, at seconds: Double = 0) throws -> [String] {
        try titles.map { title in
            try database.songs.save(Song(id: id(title), title: title, artist: "", addedAt: date(seconds)))
            return id(title)
        }
    }

    static func songIDs(_ database: StarhopDatabase, set id: String) throws -> [String]? {
        try database.setlists.setlist(id: id)?.songIDs
    }

    /// Every row of every table, tombstones included, as stored.
    static func rows(_ reader: any DatabaseReader) throws -> [String: [Row]] {
        try reader.read { db in
            try Dictionary(uniqueKeysWithValues: ["song", "transition", "setlist", "idea", "syncedSettings", "songAlias"].map {
                ($0, try Row.fetchAll(db, sql: "SELECT * FROM \($0) ORDER BY rowid"))
            })
        }
    }
}

/// web/src/lib/state.test.ts, case for case, against the store. The fifth case, "changing a match", keeps
/// its forward half in `ReplaceSongTests`; its undo waits for Apple Music (docs/plans/m1-step1.md).
@Suite("Undo and importing again, ported from the web")
struct EditorWebParityTests {
    let a = EditorFixture.id("A"), b = EditorFixture.id("B"), c = EditorFixture.id("C")

    func date(_ seconds: Double) -> Date {
        EditorFixture.date(seconds)
    }

    @Test("restores a deleted link without losing work done afterwards")
    func restoresDeletedLink() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let l = try editor.addTransition(from: a, to: b, filling: Transition(from: a, to: b, rating: 4), at: date(1)).transition
        let entry = try #require(try editor.deleteTransition(id: l.id, at: date(2)))
        let added = try EditorFixture.add(["C"], to: database, at: 3)
        #expect(try editor.undo(entry, at: date(4)))
        #expect(try database.transitions.transition(id: l.id)?.rating == 4)
        #expect(try database.songs.song(id: added[0]) != nil)
    }

    @Test("puts deleted songs back with their links and set slots")
    func restoresDeletedSongs() throws {
        let database = try EditorFixture.library("A", "B", "C")
        let editor = database.editor
        try editor.addTransition(from: a, to: b, at: date(1))
        try editor.addTransition(from: b, to: c, at: date(1))
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b, c], at: date(2))
        let entry = try #require(try editor.deleteSongs(ids: [b], at: date(3)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, c])
        let d = try EditorFixture.add(["D"], to: database, at: 4)[0]
        #expect(try editor.undo(entry, at: date(5)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b, c])
        #expect(try database.setlists.setlist(id: set.id)?.items == set.items, "the same slots, not new ones")
        #expect(try database.transitions.count() == 2)
        #expect(try database.songs.song(id: d) != nil)
    }

    @Test("restores a removed set slot in place")
    func restoresRemovedSlot() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b], at: date(1))
        let entry = try #require(try editor.removeFromSetlist(id: set.id, itemID: set.items[0].itemID, at: date(2)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [b])
        #expect(try editor.undo(entry, at: date(3)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b])
    }

    @Test("importing again fills gaps but never overwrites what was set in the app")
    func neverOverwrites() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let imported = Transition(from: a, to: b, rating: 3, notes: "In G♭", status: .tested)
        let l = try editor.addTransition(from: a, to: b, filling: imported, at: date(1)).transition
        try editor.updateTransition(id: l.id, at: date(2)) {
            $0.rating = 5
            $0.status = .played
            $0.notes = "Loop the intro"
        }
        let again = try editor.addTransition(from: a, to: b, filling: imported, at: date(3))
        #expect(again.existed)
        let x = try #require(try database.transitions.transition(id: l.id))
        #expect(x.rating == 5)
        #expect(x.status == .played)
        #expect(x.notes == "Loop the intro")
        #expect(x.updatedAt == date(2), "nothing to fill, so nothing written")
    }
}
