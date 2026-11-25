import Foundation
import GRDB
import StarhopCore
import Synchronization
import Testing
@testable import StarhopStore

private func date(_ seconds: Double) -> Date {
    EditorFixture.date(seconds)
}

private let a = EditorFixture.id("A"), b = EditorFixture.id("B"), c = EditorFixture.id("C"), d = EditorFixture.id("D")

// MARK: - Transitions

@Suite("Editing transitions in the database")
struct TransitionEditorTests {
    @Test("Adding returns the transition as stored, and whether it was there already")
    func adding() throws {
        let database = try EditorFixture.library("A", "B")
        let added = try database.editor.addTransition(from: a, to: b, filling: Transition(from: a, to: b, rating: 3), at: date(1))
        #expect(!added.existed)
        #expect(try database.transitions.transition(id: added.transition.id) == added.transition)
        #expect(added.transition.createdAt == date(1) && added.transition.rating == 3)

        let again = try database.editor.addTransition(from: a, to: b, at: date(2))
        #expect(again.existed && again.transition == added.transition)
        #expect(try database.transitions.count() == 1)
    }

    @Test("Re-adding a deleted pair revives the row, fresh, under the same ID")
    func reAddingDeletedPair() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let old = try editor.addTransition(from: a, to: b, filling: Transition(from: a, to: b, rating: 5, notes: "Old", status: .played),
                                           at: date(1)).transition
        try editor.deleteTransition(id: old.id, at: date(2))
        let again = try editor.addTransition(from: a, to: b, filling: Transition(from: a, to: b, rating: 1), at: date(3))
        #expect(!again.existed)
        #expect(again.transition.id == old.id)
        let row = try #require(try database.transitions.transition(id: old.id))
        #expect(row.rating == 1 && row.notes.isEmpty && row.status == .idea)
        #expect(row.createdAt == date(3) && row.deletedAt == nil)
        #expect(try database.reader.read { db in try TransitionRecord.fetchCount(db) } == 1, "one row per pair, tombstones included")
    }

    @Test("Undo after re-adding the pair does nothing")
    func undoAfterReAdd() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let old = try editor.addTransition(from: a, to: b, filling: Transition(from: a, to: b, rating: 5), at: date(1)).transition
        let entry = try #require(try editor.deleteTransition(id: old.id, at: date(2)))
        try editor.addTransition(from: a, to: b, filling: Transition(from: a, to: b, rating: 1), at: date(3))
        let before = try EditorFixture.rows(database.reader)
        #expect(try !editor.undo(entry, at: date(4)))
        #expect(try EditorFixture.rows(database.reader) == before)
        #expect(try database.transitions.transition(id: old.id)?.rating == 1)
    }

    @Test("A mashup is found from either side")
    func mashupEitherSide() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let first = try editor.addTransition(from: a, to: b, kind: .mashup, filling: Transition(from: a, to: b, outAt: 30), at: date(1))
        let second = try editor.addTransition(from: b, to: a, kind: .mashup, filling: Transition(from: b, to: a, outAt: 40, inAt: 12),
                                              at: date(2))
        #expect(!first.existed && second.existed)
        #expect(second.transition.id == first.transition.id)
        #expect(second.transition.from == a && second.transition.outAt == 30 && second.transition.inAt == 40)
        #expect(try database.transitions.count() == 1)
        #expect(try database.transitions.from(songID: b).map(\.id) == [first.transition.id])

        let directed = try editor.addTransition(from: b, to: a, at: date(3))
        #expect(!directed.existed, "a transition the other way is its own")
        #expect(try database.transitions.count() == 2)
    }

    @Test("The status never drops through add, and moves forward through it")
    func statusThroughAdd() throws {
        let database = try EditorFixture.library("A", "B", "C")
        let editor = database.editor
        let played = try editor.addTransition(from: a, to: b, filling: Transition(from: a, to: b, status: .played), at: date(1)).transition
        let tested = Transition(from: a, to: b, status: .tested)
        #expect(try editor.addTransition(from: a, to: b, filling: tested, at: date(2)).transition.status == .played)
        #expect(try database.transitions.transition(id: played.id)?.status == .played)

        try editor.addTransition(from: b, to: c, at: date(3))
        let advanced = try editor.addTransition(from: b, to: c, filling: Transition(from: b, to: c, status: .tested), at: date(4))
        #expect(advanced.transition.status == .tested && advanced.transition.updatedAt == date(4))
    }

    @Test("A song into itself, or a song that isn't live, is refused")
    func refusals() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        #expect(throws: LibraryEditorError.sameSong) { try editor.addTransition(from: a, to: a) }
        #expect(throws: LibraryEditorError.missingSong("local:zed")) { try editor.addTransition(from: a, to: "local:zed") }
        try editor.deleteSongs(ids: [b], at: date(1))
        #expect(throws: LibraryEditorError.missingSong(b)) { try editor.addTransition(from: b, to: a) }
        #expect(try database.transitions.count() == 0)
    }

    @Test("An edit changes what it's given and stamps updatedAt; one that changes nothing writes nothing")
    func updating() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let edited = try #require(try editor.updateTransition(id: t.id, at: date(2)) {
            $0.rating = 4
            $0.technique = .filter
            $0.outAt = 200
            $0.inAt = 16
            $0.notes = "Filter the bass"
            $0.status = .tested
            $0.starred = true
        })
        #expect(try database.transitions.transition(id: t.id) == edited)
        #expect(edited.updatedAt == date(2) && edited.createdAt == date(1))

        let same = try editor.updateTransition(id: t.id, at: date(3)) { $0.notes = "Filter the bass" }
        #expect(same == edited)
        #expect(try database.transitions.transition(id: t.id)?.updatedAt == date(2))

        #expect(try editor.updateTransition(id: t.id, at: date(4)) { $0.deletedAt = date(4) }?.deletedAt == nil,
                "deleting goes through deleteTransition, which makes an undo")
        #expect(try editor.updateTransition(id: "tr:none") { $0.rating = 1 } == nil)
        try editor.deleteTransition(id: t.id, at: date(5))
        #expect(try editor.updateTransition(id: t.id) { $0.rating = 1 } == nil)
    }

    @Test("Deleting stamps the row and returns an undo naming the songs")
    func deleting() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let entry = try #require(try editor.deleteTransition(id: t.id, at: date(2)))
        #expect(entry.action == .deleteTransition(kind: .transition, fromTitle: "A", toTitle: "B"))
        #expect(entry.transitionIDs == [t.id] && entry.date == date(2))
        let row = try database.reader.read { db in try TransitionRepository.row(db, id: t.id) }
        #expect(row?.deletedAt == date(2) && row?.updatedAt == date(2))
        #expect(try editor.deleteTransition(id: t.id, at: date(3)) == nil)
    }
}

// MARK: - Sets

@Suite("Editing sets in the database")
struct SetlistEditorTests {
    @Test("A new set or chain holds the live songs it's given, in order")
    func creating() throws {
        let database = try EditorFixture.library("A", "B", "C")
        try database.editor.deleteSongs(ids: [c], at: date(1))
        let chain = try database.editor.createSetlist(name: "Peak run", kind: .chain, songIDs: [b, "local:zed", a, c, b], at: date(2))
        #expect(chain.kind == .chain && chain.name == "Peak run")
        #expect(chain.songIDs == [b, a, b])
        #expect(Set(chain.items.map(\.itemID)).count == 3)
        #expect(chain.createdAt == date(2) && chain.updatedAt == date(2))
        #expect(try database.setlists.setlist(id: chain.id) == chain)
        #expect(try database.editor.createSetlist(name: "Empty", kind: .set, at: date(3)).items.isEmpty)
    }

    @Test("Move and insert at an index")
    func moveAndInsert() throws {
        let database = try EditorFixture.library("A", "B", "C", "D")
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b, c], at: date(1))
        try editor.addToSetlist(id: set.id, songIDs: [d], index: 1, at: date(2))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, d, b, c])
        try editor.addToSetlist(id: set.id, songIDs: [a], at: date(3))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, d, b, c, a])
        try editor.addToSetlist(id: set.id, songIDs: [b, "local:zed"], index: 99, at: date(4))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, d, b, c, a, b])

        try editor.moveInSetlist(id: set.id, from: 0, to: 2, at: date(5))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [d, b, a, c, a, b])
        try editor.moveInSetlist(id: set.id, from: 5, to: 0, at: date(6))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [b, d, b, a, c, a])
        // SwiftUI's onMove: the first slot dropped in front of the fourth.
        try editor.moveInSetlist(id: set.id, from: 0, to: Setlist.destination(movingFrom: 0, toOffset: 3), at: date(7))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [d, b, b, a, c, a])
        #expect(try database.setlists.setlist(id: set.id)?.updatedAt == date(7))

        try editor.moveInSetlist(id: set.id, from: 2, to: 2, at: date(8))
        try editor.moveInSetlist(id: set.id, from: 40, to: 0, at: date(8))
        try editor.addToSetlist(id: set.id, songIDs: ["local:zed"], at: date(8))
        #expect(try database.setlists.setlist(id: set.id)?.updatedAt == date(7), "nothing changed, so nothing written")
    }

    @Test("A set that isn't live takes no edits")
    func deletedSetIgnoresEdits() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b], at: date(1))
        try editor.deleteSetlist(id: set.id, at: date(2))
        let before = try EditorFixture.rows(database.reader)
        try editor.addToSetlist(id: set.id, songIDs: [a], at: date(3))
        try editor.moveInSetlist(id: set.id, from: 0, to: 1, at: date(3))
        #expect(try editor.removeFromSetlist(id: set.id, itemID: set.items[0].itemID, at: date(3)) == nil)
        #expect(try editor.updateSetlist(id: set.id, at: date(3)) { $0.name = "T" } == nil)
        #expect(try editor.deleteSetlist(id: set.id, at: date(3)) == nil)
        #expect(try EditorFixture.rows(database.reader) == before)
    }

    @Test("An edit renames and stamps a set but can't move its ID; one that changes nothing writes nothing")
    func updating() throws {
        let database = try EditorFixture.library("A")
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a], at: date(1))
        let renamed = try #require(try editor.updateSetlist(id: set.id, at: date(2)) {
            $0.name = "Friday"
            $0.kind = .chain
            $0.id = "set:other"
        })
        #expect(renamed.id == set.id && renamed.name == "Friday" && renamed.kind == .chain && renamed.updatedAt == date(2))
        #expect(try database.setlists.all() == [renamed])
        #expect(try editor.updateSetlist(id: set.id, at: date(3)) { $0.name = "Friday" } == renamed)
        #expect(try database.setlists.setlist(id: set.id)?.updatedAt == date(2))
    }

    @Test("Removing a slot and deleting a set return undos naming them")
    func entries() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let chain = try editor.createSetlist(name: "Run", kind: .chain, songIDs: [a, b], at: date(1))
        let removal = try #require(try editor.removeFromSetlist(id: chain.id, itemID: chain.items[1].itemID, at: date(2)))
        #expect(removal.action == .removeFromSetlist(setlistName: "Run", kind: .chain, songTitle: "B"))
        #expect(removal.removedSlots == [chain.id: [Setlist.RemovedItem(index: 1, item: chain.items[1])]])
        #expect(try editor.removeFromSetlist(id: chain.id, itemID: "nope", at: date(3)) == nil)

        let deletion = try #require(try editor.deleteSetlist(id: chain.id, at: date(4)))
        #expect(deletion.action == .deleteSetlist(name: "Run", kind: .chain))
        #expect(deletion.setlistIDs == [chain.id])
        #expect(try database.setlists.count() == 0)
        let row = try database.reader.read { db in try SetlistRepository.row(db, id: chain.id) }
        #expect(row?.deletedAt == date(4) && row?.songIDs == [a])
    }

    @Test("Deleting an idea tombstones it; deleting it again does nothing")
    func deletingIdea() throws {
        let database = try StarhopDatabase.inMemory()
        try database.ideas.save(Idea(id: "idea:1", text: "Mystery Artist", kind: .artist, createdAt: date(0)), at: date(0))
        try database.editor.deleteIdea(id: "idea:1", at: date(1))
        #expect(try database.ideas.count() == 0)
        let row = try database.reader.read { db in try IdeaRecord.fetchOne(db, key: "idea:1") }
        #expect(row?.deletedAt == date(1) && row?.updatedAt == date(1))
        try database.editor.deleteIdea(id: "idea:1", at: date(2))
        try database.editor.deleteIdea(id: "idea:none", at: date(2))
        #expect(try database.reader.read { db in try IdeaRecord.fetchOne(db, key: "idea:1") }?.deletedAt == date(1))
    }
}

// MARK: - Undo

@Suite("Undo on tombstones")
struct EditorUndoTests {
    @Test("A delete stamps one millisecond on everything it removes, and the entry keeps it")
    func oneStamp() throws {
        let database = try EditorFixture.library("A", "B", "C")
        let editor = database.editor
        try editor.addTransition(from: a, to: b, at: date(1))
        try editor.addTransition(from: c, to: b, kind: .mashup, at: date(1))
        try editor.addTransition(from: a, to: c, at: date(1))
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [b, a, b], at: date(1))
        let when = date(2).addingTimeInterval(0.000_4)
        let entry = try #require(try editor.deleteSongs(ids: [b, "local:zed", b], at: when))
        let stamp = EpochMilliseconds.normalized(when)
        #expect(entry.date == stamp)
        #expect(entry.action == .deleteSongs(titles: ["B"]))
        #expect(entry.songIDs == [b])
        #expect(entry.transitionIDs.count == 2)
        #expect(entry.removedSlots[set.id]?.map(\.index) == [0, 2])

        let stamps = try database.reader.read { db in
            [try SongRepository.row(db, id: b)?.deletedAt]
                + (try entry.transitionIDs.map { try TransitionRepository.row(db, id: $0)?.deletedAt })
                + [try SetlistRepository.setlist(db, id: set.id)?.updatedAt]
        }
        #expect(stamps == [stamp, stamp, stamp, stamp])
        #expect(try database.transitions.all().map(\.from) == [a])
        #expect(try editor.deleteSongs(ids: [b, "local:zed"], at: date(3)) == nil)
    }

    @Test("Restores stamp updatedAt with the undo's date")
    func restoreStamps() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b], at: date(1))
        let entry = try #require(try editor.deleteSongs(ids: [b], at: date(2)))
        #expect(try editor.undo(entry, at: date(3)))
        #expect(try database.songs.song(id: b)?.updatedAt == date(3))
        #expect(try database.transitions.transition(id: t.id)?.updatedAt == date(3))
        #expect(try database.setlists.setlist(id: set.id)?.updatedAt == date(3))
    }

    @Test("Undoing an entry twice does nothing the second time")
    func undoTwice() throws {
        let database = try EditorFixture.library("A", "B", "C")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        try editor.addTransition(from: b, to: c, at: date(1))
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b, c], at: date(1))
        let chain = try editor.createSetlist(name: "C", kind: .chain, songIDs: [c, a], at: date(1))

        let entries = [
            try #require(try editor.deleteTransition(id: t.id, at: date(2))),
            try #require(try editor.removeFromSetlist(id: chain.id, itemID: chain.items[0].itemID, at: date(3))),
            try #require(try editor.deleteSongs(ids: [b], at: date(4))),
            try #require(try editor.deleteSetlist(id: set.id, at: date(5))),
        ]
        for (step, entry) in entries.reversed().enumerated() {
            #expect(try editor.undo(entry, at: date(10 + Double(step))))
            let after = try EditorFixture.rows(database.reader)
            #expect(try !editor.undo(entry, at: date(20 + Double(step))), "\(entry.action)")
            #expect(try EditorFixture.rows(database.reader) == after, "\(entry.action)")
        }
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b, c])
        #expect(try EditorFixture.songIDs(database, set: chain.id) == [c, a])
        #expect(try database.transitions.count() == 2)
    }

    @Test("A transition isn't restored while either song is gone")
    func transitionNeedsBothSongs() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let deleteTransition = try #require(try editor.deleteTransition(id: t.id, at: date(2)))
        let deleteSong = try #require(try editor.deleteSongs(ids: [b], at: date(3)))
        #expect(deleteSong.transitionIDs.isEmpty, "the transition was already gone")

        #expect(try !editor.undo(deleteTransition, at: date(4)))
        #expect(try database.transitions.count() == 0)
        let row = try database.reader.read { db in try TransitionRepository.row(db, id: t.id) }
        #expect(row?.deletedAt == date(2), "still the first delete's tombstone")

        #expect(try editor.undo(deleteSong, at: date(5)))
        #expect(try database.transitions.count() == 0, "the song's delete didn't remove it, so its undo doesn't bring it")
        #expect(try editor.undo(deleteTransition, at: date(6)), "both songs are back now")
        #expect(try database.transitions.transition(id: t.id)?.updatedAt == date(6))
    }

    @Test("A deleted set comes back without slots whose songs are gone")
    func setWithoutGoneSongs() throws {
        let database = try EditorFixture.library("A", "B", "C")
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b, c, b], at: date(1))
        let deleteSet = try #require(try editor.deleteSetlist(id: set.id, at: date(2)))
        try editor.deleteSongs(ids: [b], at: date(3))
        #expect(try editor.undo(deleteSet, at: date(4)))
        let back = try #require(try database.setlists.setlist(id: set.id))
        #expect(back.songIDs == [a, c])
        #expect(back.items == [set.items[0], set.items[2]])
        #expect(back.deletedAt == nil && back.updatedAt == date(4) && back.createdAt == date(1))
    }

    @Test("A removed slot comes back only into a live set, and only with its song")
    func slotNeedsSetAndSong() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b], at: date(1))
        let removeB = try #require(try editor.removeFromSetlist(id: set.id, itemID: set.items[1].itemID, at: date(2)))
        let deleteB = try #require(try editor.deleteSongs(ids: [b], at: date(3)))
        #expect(try !editor.undo(removeB, at: date(4)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a])
        #expect(try editor.undo(deleteB, at: date(5)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a], "deleting B found no slot to take")
        #expect(try editor.undo(removeB, at: date(6)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b])

        let removeA = try #require(try editor.removeFromSetlist(id: set.id, itemID: set.items[0].itemID, at: date(7)))
        try editor.deleteSetlist(id: set.id, at: date(8))
        #expect(try !editor.undo(removeA, at: date(9)))
        #expect(try database.reader.read { db in try SetlistRepository.row(db, id: set.id) }?.songIDs == [b])
    }

    @Test("Deleted songs' slots go back at their old index, or the end of a shorter order, and skip a set deleted since")
    func slotsAtOldIndex() throws {
        let database = try EditorFixture.library("A", "B", "C", "D")
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b, c, d], at: date(1))
        let other = try editor.createSetlist(name: "T", kind: .set, songIDs: [c, a], at: date(1))
        let entry = try #require(try editor.deleteSongs(ids: [c, d], at: date(2)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b])
        for item in set.items.prefix(2) {
            try editor.removeFromSetlist(id: set.id, itemID: item.itemID, at: date(3))
        }
        try editor.deleteSetlist(id: other.id, at: date(4))
        let otherRow = try database.reader.read { db in try SetlistRepository.row(db, id: other.id) }

        #expect(try editor.undo(entry, at: date(5)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [c, d])
        #expect(try database.reader.read { db in try SetlistRepository.row(db, id: other.id) } == otherRow)
    }

    @Test("A song an import brought back since is left as the import left it; its slots still come back")
    func neverOverNewer() throws {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importData(StoreFixture.data(), at: StoreFixture.importDate)
        let entry = try #require(try database.editor.deleteSongs(ids: ["am:202"], at: date(100_000)))
        #expect(entry.transitionIDs == [StoreFixture.first, StoreFixture.second].sorted())
        #expect(try EditorFixture.songIDs(database, set: "set:fri") == ["am:101", "local:abc"])

        try database.importer.importData(StoreFixture.data(), at: date(200_000))
        let revived = try #require(try database.songs.song(id: "am:202"))
        #expect(try database.transitions.count() == 3)
        #expect(try EditorFixture.songIDs(database, set: "set:fri") == ["am:101", "local:abc"], "an import never reorders a set")

        #expect(try database.editor.undo(entry, at: date(300_000)))
        #expect(try database.songs.song(id: "am:202") == revived)
        #expect(try database.transitions.transition(id: StoreFixture.first)?.updatedAt == date(200_000))
        #expect(try EditorFixture.songIDs(database, set: "set:fri") == ["am:101", "am:202", "local:abc"])
    }
}

// MARK: - Observations

/// Counts the transactions that touched songs or transitions: what the map's graph observes.
private final class ChangeCounter: Sendable {
    private let count = Mutex(0)

    var value: Int {
        count.withLock { $0 }
    }

    func increment() {
        count.withLock { $0 += 1 }
    }
}

@MainActor
private final class MainActorDraft {
    var notes = "Loop the intro"
}

@Suite("The editor and the map's observation")
struct EditorObservationTests {
    @Test("Set and idea edits, and edits that change nothing, never touch songs or transitions")
    func setEditsLeaveTheGraphAlone() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        try database.ideas.save(Idea(id: "idea:1", text: "x", kind: .note, createdAt: date(0)), at: date(0))

        let counter = ChangeCounter()
        let cancellable = DatabaseRegionObservation(tracking: SongRecord.all(), TransitionRecord.all())
            .start(in: database.writer, onError: { _ in }, onChange: { _ in counter.increment() })
        defer { cancellable.cancel() }

        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b], at: date(2))
        try editor.addToSetlist(id: set.id, songIDs: [a], index: 0, at: date(3))
        try editor.moveInSetlist(id: set.id, from: 0, to: 2, at: date(4))
        try editor.updateSetlist(id: set.id, at: date(5)) { $0.name = "Friday" }
        let removal = try #require(try editor.removeFromSetlist(id: set.id, itemID: set.items[0].itemID, at: date(6)))
        try editor.undo(removal, at: date(7))
        let deletion = try #require(try editor.deleteSetlist(id: set.id, at: date(8)))
        try editor.undo(deletion, at: date(9))
        try editor.deleteIdea(id: "idea:1", at: date(10))
        try editor.updateTransition(id: t.id, at: date(11)) { $0.rating = .unrated }
        try editor.addTransition(from: a, to: b, at: date(12))
        #expect(counter.value == 0)

        try editor.updateTransition(id: t.id, at: date(13)) { $0.rating = 3 }
        #expect(counter.value == 1)
    }

    @MainActor
    @Test("The app calls the editor synchronously from the main actor, and it's Sendable off it")
    func fromTheMainActor() async throws {
        // The app's kind of database: a pool on disk.
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-editor-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let database = try StarhopDatabase.open(at: folder.appending(path: "Library.sqlite"))
        #expect(database.writer is DatabasePool)
        try EditorFixture.add(["A", "B"], to: database)
        let editor = database.editor
        let added = try editor.addTransition(from: a, to: b)
        // An edit closure may read main-actor state, as a screen's draft is.
        let draft = MainActorDraft()
        let edited = try editor.updateTransition(id: added.transition.id) { $0.notes = draft.notes }
        #expect(edited?.notes == "Loop the intro")
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a])
        #expect(try editor.updateSetlist(id: set.id) { $0.name = draft.notes }?.name == "Loop the intro")
        let entry = try #require(try editor.deleteTransition(id: added.transition.id))
        #expect(try editor.undo(entry))
        let fromElsewhere = try await Task.detached { try editor.addTransition(from: b, to: a).existed }.value
        #expect(!fromElsewhere)
        let undone = try await Task.detached { try editor.undo(entry) }.value
        #expect(!undone)
        #expect(try database.transitions.count() == 2)
    }
}

// MARK: - A build 65 library

@Suite("Opening a build 65 library")
struct Build65LibraryTests {
    /// A library as build 65 leaves it on disk: schema v2, a pool in WAL mode, with a tombstone in it.
    static func build65Library(at url: URL) throws {
        let database = try StarhopDatabase.open(at: url)
        try database.importer.importData(StoreFixture.data(), at: StoreFixture.importDate)
        try database.songs.delete(id: "local:abc", at: date(90_000))
        try database.setlists.save(Setlist(id: "set:chain", kind: .chain, name: "Run", items: [SetItem(itemID: "c1", songID: "am:101")],
                                           createdAt: date(90_001)))
    }

    static func everything(_ reader: any DatabaseReader) throws -> [String: [Row]] {
        var rows = try EditorFixture.rows(reader)
        rows["grdb_migrations"] = try reader.read { db in try Row.fetchAll(db, sql: "SELECT * FROM grdb_migrations ORDER BY rowid") }
        rows["sqlite_master"] = try reader.read { db in try Row.fetchAll(db, sql: "SELECT type, name, sql FROM sqlite_master ORDER BY name") }
        return rows
    }

    @Test("A build 65 library opens through v3 with no row changed, and the editor works on it")
    func opensUnchanged() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-editor-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Starhop").appending(path: "Library.sqlite")
        try Self.build65Library(at: url)
        let before = try Self.everything(DatabaseQueue(path: url.path))

        let database = try StarhopDatabase.open(at: url)
        #expect(StarhopSchema.migrationIDs == ["v1", "v2", "v3", "v4", "v5", "v6", "v7"])
        #expect(try database.reader.read { db in try StarhopSchema.migrator.appliedIdentifiers(db) } == ["v1", "v2", "v3", "v4", "v5", "v6", "v7"])
        #expect(try Self.everything(database.reader) == before)

        let entry = try #require(try database.editor.deleteSongs(ids: ["am:202"], at: date(100_000)))
        #expect(entry.transitionIDs == [StoreFixture.first, StoreFixture.second].sorted())
        #expect(try database.editor.undo(entry, at: date(100_001)))
        // Build 65's delete left local:abc's transitions and slot as they were, but the song is gone, so the
        // echo out of am:202 into it stays out.
        #expect(Set(try database.transitions.all().map(\.id)) == [StoreFixture.first, StoreFixture.mashup])
        #expect(try EditorFixture.songIDs(database, set: "set:fri") == ["am:101", "am:202", "local:abc"])
    }

    @Test("On Nick's library, deleting and undoing everything gives back the same library",
          .enabled(if: StoreFixture.exists(StoreFixture.realLibrary)))
    func nicksLibrary() throws {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importFile(at: StoreFixture.realLibrary, at: StoreFixture.importDate)
        let editor = database.editor
        let songs = try database.songs.songs()
        let transitions = try database.transitions.all()
        func degree(_ song: Song) -> Int {
            transitions.filter { $0.from == song.id || $0.to == song.id }.count
        }
        let busiest = try #require(songs.max { degree($0) < degree($1) })
        let quiet = try #require(songs.first { $0.id != busiest.id && degree($0) > 0 })
        let elsewhere = try #require(transitions.first { ![$0.from, $0.to].contains(busiest.id) && ![$0.from, $0.to].contains(quiet.id) })
        let chain = try editor.createSetlist(name: "Everything", kind: .chain, songIDs: songs.map(\.id), at: date(1))
        let before = try database.exporter.snapshot()

        let entries = [
            try #require(try editor.deleteTransition(id: elsewhere.id, at: date(2))),
            try #require(try editor.removeFromSetlist(id: chain.id, itemID: chain.items[3].itemID, at: date(3))),
            try #require(try editor.deleteSongs(ids: [busiest.id, quiet.id], at: date(4))),
            try #require(try editor.deleteSetlist(id: chain.id, at: date(5))),
        ]
        let touching = transitions.filter { !Set([$0.from, $0.to]).isDisjoint(with: [busiest.id, quiet.id]) }.count
        let gone = try database.exporter.snapshot()
        #expect(gone.songs.count == songs.count - 2 && gone.setlists.isEmpty)
        #expect(gone.transitions.count == transitions.count - 1 - touching)

        for (step, entry) in entries.reversed().enumerated() {
            #expect(try editor.undo(entry, at: date(10 + Double(step))))
        }
        // Compared as a Bool, so a failure never prints a song.
        let same = Self.ignoringUpdatedAt(try database.exporter.snapshot()) == Self.ignoringUpdatedAt(before)
        #expect(same)
    }

    static func ignoringUpdatedAt(_ snapshot: LibrarySnapshot) -> LibrarySnapshot {
        var snapshot = snapshot
        let zero = Date(timeIntervalSince1970: 0)
        snapshot.songs = snapshot.songs.map { var song = $0; song.updatedAt = zero; return song }
        snapshot.transitions = snapshot.transitions.map { var transition = $0; transition.updatedAt = zero; return transition }
        snapshot.setlists = snapshot.setlists.map { var setlist = $0; setlist.updatedAt = zero; return setlist }
        return snapshot
    }
}
