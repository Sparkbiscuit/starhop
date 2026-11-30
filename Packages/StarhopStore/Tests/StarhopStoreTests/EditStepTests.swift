import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

private func date(_ seconds: Double) -> Date {
    EditorFixture.date(seconds)
}

private let a = EditorFixture.id("A"), b = EditorFixture.id("B"), c = EditorFixture.id("C"), d = EditorFixture.id("D")

/// Undoes with `step`, redoes with what that returns, and returns the step that undoes again. Fails the test
/// when any of them is nil.
private func undoThenRedo(_ editor: LibraryEditor, _ step: EditStep?, at seconds: Double) throws -> EditStep {
    let undo = try #require(step)
    let redo = try #require(try editor.perform(undo, at: date(seconds)))
    return try #require(try editor.perform(redo, at: date(seconds + 1)))
}

// MARK: - Edits

@Suite("Edit steps: undo and redo of edits")
struct EditStepFieldTests {
    @Test("A transition edit undoes to the old values and redoes to the new")
    func transitionEditRoundTrip() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let undo = try #require(try editor.editTransition(id: t.id, at: date(2)) {
            $0.rating = 3
            $0.status = .tested
        })
        let redo = try #require(try editor.perform(undo, at: date(3)))
        let undone = try #require(try database.transitions.transition(id: t.id))
        #expect(undone.rating == 0 && undone.status == .idea && undone.updatedAt == date(3))

        let again = try #require(try editor.perform(redo, at: date(4)))
        #expect(try database.transitions.transition(id: t.id)?.rating == 3)
        #expect(try database.transitions.transition(id: t.id)?.status == .tested)
        #expect(again == undo.withDates(of: again), "the redo hands back the same undo")
    }

    @Test("Undo puts back only the fields its edit changed, so later edits survive")
    func laterEditsSurvive() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let rating = try #require(try editor.editTransition(id: t.id, at: date(2)) { $0.rating = 4 })
        try editor.editTransition(id: t.id, at: date(3)) {
            $0.notes = "Loop the intro"
            $0.technique = .loop
        }
        #expect(try editor.perform(rating, at: date(4)) != nil)
        let row = try #require(try database.transitions.transition(id: t.id))
        #expect(row.rating == 0 && row.notes == "Loop the intro" && row.technique == .loop)
    }

    @Test("A field edited again since is left alone, and a second undo does nothing")
    func fieldEditedSinceIsLeftAlone() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let first = try #require(try editor.editTransition(id: t.id, at: date(2)) { $0.rating = 2 })
        try editor.editTransition(id: t.id, at: date(3)) { $0.rating = 5 }
        let before = try EditorFixture.rows(database.reader)
        #expect(try editor.perform(first, at: date(4)) == nil)
        #expect(try EditorFixture.rows(database.reader) == before, "nothing written")

        let second = try #require(try editor.editTransition(id: t.id, at: date(5)) { $0.starred = true })
        #expect(try editor.perform(second, at: date(6)) != nil)
        let after = try EditorFixture.rows(database.reader)
        #expect(try editor.perform(second, at: date(7)) == nil)
        #expect(try EditorFixture.rows(database.reader) == after)
    }

    @Test("An edit that changes nothing, or of a transition that isn't live, has no step")
    func noStep() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        #expect(try editor.editTransition(id: t.id, at: date(2)) { $0.notes = "" } == nil)
        #expect(try editor.editTransition(id: "tr:none") { $0.rating = 1 } == nil)
        let undo = try #require(try editor.editTransition(id: t.id, at: date(3)) { $0.rating = 1 })
        try editor.deleteTransition(id: t.id, at: date(4))
        #expect(try editor.perform(undo, at: date(5)) == nil, "a deleted transition takes no field step")
    }

    @Test("A text field's drafts coalesce into one step back to the value before the first")
    func draftsCoalesce() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, filling: Transition(from: a, to: b, notes: "Old"), at: date(1)).transition
        var run = try #require(try editor.editTransition(id: t.id, at: date(2)) { $0.notes = "Lo" })
        // A flame tapped while the field is focused is its own step, outside the run.
        let flame = try #require(try editor.editTransition(id: t.id, at: date(3)) { $0.rating = 3 })
        for (index, text) in ["Loop", "Loop the intro"].enumerated() {
            let draft = try #require(try editor.editTransition(id: t.id, at: date(4 + Double(index))) { $0.notes = text })
            run = try #require(run.coalescing(draft))
        }

        let redo = try #require(try editor.perform(run, at: date(10)))
        var row = try #require(try database.transitions.transition(id: t.id))
        #expect(row.notes == "Old" && row.rating == 3, "the run goes back to before its first draft; the flame stays")

        try editor.perform(redo, at: date(11))
        row = try #require(try database.transitions.transition(id: t.id))
        #expect(row.notes == "Loop the intro")
        #expect(try editor.perform(flame, at: date(12)) != nil)
        #expect(try database.transitions.transition(id: t.id)?.rating == 0)
    }

    @Test("Coalescing keeps a field the earlier draft changed and the later one didn't")
    func coalescingAcrossFields() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let earlier = try #require(try editor.editTransition(id: t.id, at: date(2)) { $0.outAt = 90 })
        let later = try #require(try editor.editTransition(id: t.id, at: date(3)) { $0.inAt = 16 })
        let both = try #require(earlier.coalescing(later))
        try editor.perform(both, at: date(4))
        let row = try #require(try database.transitions.transition(id: t.id))
        #expect(row.outAt == nil && row.inAt == nil)

        let set = try editor.createSetlist(name: "S", kind: .set, at: date(5))
        let rename = try #require(try editor.editSetlist(id: set.id, at: date(6)) { $0.name = "Friday" })
        #expect(rename.coalescing(earlier) == nil, "steps for different rows don't coalesce")
        #expect(EditStep.deleteSetlist(id: set.id).coalescing(rename) == nil)
    }

    @Test("A set rename undoes and redoes; its slots never change through a field edit")
    func setRename() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let set = try editor.createSetlist(name: "Untitled Set", kind: .set, songIDs: [a, b], at: date(1))
        let undo = try #require(try editor.editSetlist(id: set.id, at: date(2)) {
            $0.name = "Friday Late"
            $0.items.removeAll()
        })
        #expect(try database.setlists.setlist(id: set.id)?.name == "Friday Late")
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b], "slots have their own steps")

        try editor.addToSetlist(id: set.id, songIDs: [a], at: date(3))
        let again = try undoThenRedo(editor, undo, at: 4)
        #expect(try database.setlists.setlist(id: set.id)?.name == "Friday Late")
        try editor.perform(again, at: date(6))
        #expect(try database.setlists.setlist(id: set.id)?.name == "Untitled Set")
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b, a], "the slot added since survives")
    }
}

// MARK: - Adding and deleting

@Suite("Edit steps: adding, deleting and restoring")
struct EditStepLifecycleTests {
    @Test("Undoing a new transition deletes it; redo brings the same row back")
    func newTransition() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let saved = try editor.saveTransition(from: a, to: b, at: date(1))
        #expect(!saved.existed && saved.undo == .deleteTransition(id: saved.transition.id))
        try editor.editTransition(id: saved.transition.id, at: date(2)) { $0.rating = 4 }

        let undo = try #require(saved.undo)
        let redo = try #require(try editor.perform(undo, at: date(3)))
        #expect(try database.transitions.count() == 0)
        guard case .restore = redo else {
            Issue.record("the redo of a delete is a restore")
            return
        }
        try editor.perform(redo, at: date(4))
        #expect(try database.transitions.transition(id: saved.transition.id)?.rating == 4)
    }

    @Test("Saving a pair already saved fills its gaps, and undo empties only those")
    func savingExistingPair() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let first = try editor.saveTransition(from: a, to: b, filling: Transition(from: a, to: b, notes: "Mine"), at: date(1))
        let again = try editor.saveTransition(
            from: a, to: b, filling: Transition(from: a, to: b, rating: 3, notes: "Theirs", status: .tested), at: date(2)
        )
        #expect(again.existed)
        let row = try #require(try database.transitions.transition(id: first.transition.id))
        #expect(row.notes == "Mine" && row.rating == 3 && row.status == .tested)

        let undo = try #require(again.undo)
        try editor.perform(undo, at: date(3))
        let undone = try #require(try database.transitions.transition(id: first.transition.id))
        #expect(undone.notes == "Mine" && undone.rating == 0 && undone.status == .idea)

        let same = try editor.saveTransition(from: a, to: b, at: date(4))
        #expect(same.existed && same.undo == nil, "picking a saved pair changes nothing")
    }

    @Test("Deleting through a step restores on undo and deletes again on redo")
    func deleteRestoreDelete() throws {
        let database = try EditorFixture.library("A", "B", "C")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, filling: Transition(from: a, to: b, rating: 4), at: date(1)).transition
        let set = try editor.createSetlist(name: "S", kind: .chain, songIDs: [a, b], at: date(1))
        try database.ideas.save(Idea(id: "idea:1", text: "Mystery Artist", kind: .artist, createdAt: date(0)), at: date(0))

        for (index, delete) in [EditStep.deleteTransition(id: t.id), .deleteSetlist(id: set.id), .deleteIdea(id: "idea:1")]
            .enumerated() {
            let seconds = 10 * Double(index + 1)
            let restore = try #require(try editor.perform(delete, at: date(seconds)), "\(delete)")
            let redo = try #require(try editor.perform(restore, at: date(seconds + 1)), "\(delete)")
            #expect(redo == delete)
            #expect(try editor.perform(redo, at: date(seconds + 2)) != nil, "\(delete)")
            #expect(try editor.perform(restore, at: date(seconds + 3)) == nil, "the old restore's stamp is gone: \(delete)")
        }
        #expect(try database.transitions.count() == 0)
        #expect(try database.setlists.count() == 0)
        #expect(try database.ideas.count() == 0)
    }

    @Test("A restore that brings nothing back has no redo, so redo can't delete later work")
    func restoreOfNothing() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let restore = try #require(try editor.perform(.deleteTransition(id: t.id), at: date(2)))
        // Saved again, fresh, in another window.
        try editor.addTransition(from: a, to: b, filling: Transition(from: a, to: b, rating: 5), at: date(3))
        #expect(try editor.perform(restore, at: date(4)) == nil)
        #expect(try database.transitions.transition(id: t.id)?.rating == 5)
    }

    @Test("Deleting songs through a step comes back whole, and redo deletes them again")
    func deleteSongs() throws {
        let database = try EditorFixture.library("A", "B", "C")
        let editor = database.editor
        try editor.addTransition(from: a, to: b, at: date(1))
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b, c], at: date(1))
        let again = try undoThenRedo(editor, try editor.perform(.deleteSongs(ids: [b]), at: date(2)), at: 3)
        #expect(try database.songs.song(id: b) == nil)
        try editor.perform(again, at: date(5))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b, c])
        #expect(try database.transitions.count() == 1)
    }

    // The Library's Delete Song (LibraryActions.deleteSong): its dialog counts what goes, and undo is the
    // restore of the entry the delete returns.
    @Test("Deleting one song takes the transitions its dialog counted, and undo brings every one back")
    func deleteSongAsTheLibraryDoes() throws {
        let database = try EditorFixture.library("A", "B", "C", "D")
        let editor = database.editor
        try editor.addTransition(from: a, to: b, at: date(1))
        try editor.addTransition(from: c, to: b, kind: .mashup, at: date(1))
        try editor.addTransition(from: b, to: d, at: date(1))
        try editor.addTransition(from: a, to: c, at: date(1))
        let gone = try editor.addTransition(from: d, to: b, at: date(1)).transition
        try editor.deleteTransition(id: gone.id, at: date(2))
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b, c], at: date(2))
        let before = try database.transitions.all()
        #expect(Transition.count(touching: b, in: before) == 3)

        let entry = try #require(try editor.deleteSongs(ids: [b], at: date(3)))
        #expect(entry.transitionIDs.count == 3, "the dialog's count is what goes")
        #expect(try database.songs.song(id: b) == nil)
        #expect(try database.transitions.all().map(\.from) == [a])
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, c])

        let redo = try #require(try editor.perform(.restore(entry), at: date(4)))
        #expect(redo == .deleteSongs(ids: [b]))
        #expect(try database.songs.song(id: b) != nil)
        #expect(try Set(database.transitions.all().map(\.id)) == Set(before.map(\.id)))
        #expect(try database.transitions.transition(id: gone.id) == nil, "one deleted before stays deleted")
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b, c])
    }

    @Test("A new idea undoes and redoes; deleting one returns an undo that names it")
    func ideas() throws {
        let database = try StarhopDatabase.inMemory()
        let editor = database.editor
        let idea = try editor.createIdea(text: "Mystery Artist", kind: .artist, at: date(1))
        #expect(try database.ideas.all() == [idea] && idea.createdAt == date(1))
        let entry = try #require(try editor.deleteIdea(id: idea.id, at: date(2)))
        #expect(entry.action == .deleteIdea(text: "Mystery Artist") && entry.ideaIDs == [idea.id])
        #expect(try editor.deleteIdea(id: idea.id, at: date(3)) == nil, "nothing live to delete")
        #expect(try editor.undo(entry, at: date(4)))
        #expect(try database.ideas.all().map(\.id) == [idea.id])
        let row = try database.reader.read { db in try IdeaRecord.fetchOne(db, key: idea.id) }
        #expect(row?.deletedAt == nil && row?.updatedAt == date(4))
        #expect(try !editor.undo(entry, at: date(5)))
    }

    @Test("Duplicating copies a set's details with new slot IDs, and undo deletes the copy")
    func duplicate() throws {
        let database = try EditorFixture.library("A", "B", "C")
        let editor = database.editor
        let set = try editor.createSetlist(name: "Friday Late", kind: .chain, songIDs: [a, b, c], at: date(1))
        try editor.updateSetlist(id: set.id, at: date(2)) {
            $0.notes = "Warm up"
            $0.venue = "Basement"
            $0.targetMinutes = 60
        }
        let original = try #require(try database.setlists.setlist(id: set.id))
        let copy = try #require(try editor.duplicateSetlist(id: set.id, name: "Friday Late Copy", at: date(3)))
        #expect(copy.id != set.id && copy.name == "Friday Late Copy" && copy.kind == .chain)
        #expect(copy.notes == "Warm up" && copy.venue == "Basement" && copy.targetMinutes == 60)
        #expect(copy.songIDs == [a, b, c])
        #expect(Set(copy.items.map(\.itemID)).isDisjoint(with: original.items.map(\.itemID)))
        #expect(copy.createdAt == date(3) && copy.updatedAt == date(3))
        #expect(try database.setlists.setlist(id: copy.id) == copy)
        #expect(try database.setlists.setlist(id: set.id) == original, "the original is untouched")

        try editor.perform(.deleteSetlist(id: copy.id), at: date(4))
        #expect(try database.setlists.all().map(\.id) == [set.id])
        #expect(try editor.duplicateSetlist(id: "set:none", name: "X") == nil)
    }
}

// MARK: - Slots

@Suite("Edit steps: slots")
struct EditStepSlotTests {
    @Test("Adding songs returns the new slots; undo takes them out and redo puts them back in place")
    func addSongs() throws {
        let database = try EditorFixture.library("A", "B", "C", "D")
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, d], at: date(1))
        let added = try editor.addToSetlist(id: set.id, songIDs: [b, "local:zed", c], index: 1, at: date(2))
        #expect(added.map(\.songID) == [b, c], "only live songs get slots")
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b, c, d])
        #expect(try editor.addToSetlist(id: set.id, songIDs: ["local:zed"], at: date(3)).isEmpty)

        let undo = EditStep.removeSlots(setlistID: set.id, itemIDs: added.map(\.itemID))
        let redo = try #require(try editor.perform(undo, at: date(4)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, d])
        try editor.perform(redo, at: date(5))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, b, c, d])
        #expect(try database.setlists.setlist(id: set.id)?.items.map(\.itemID).contains(added[0].itemID) == true)
    }

    @Test("Removing several slots makes one undo that puts each back at its index")
    func removeSeveral() throws {
        let database = try EditorFixture.library("A", "B", "C", "D")
        let editor = database.editor
        let set = try editor.createSetlist(name: "Run", kind: .chain, songIDs: [a, b, c, d], at: date(1))
        let ids = set.items.map(\.itemID)
        let entry = try #require(try editor.removeFromSetlist(id: set.id, itemIDs: [ids[3], ids[1], "slot:none"], at: date(2)))
        #expect(entry.action == .removeFromSetlist(setlistName: "Run", kind: .chain, songTitle: nil))
        #expect(entry.removedSlots[set.id]?.map(\.index) == [1, 3])
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, c])
        #expect(try editor.removeFromSetlist(id: set.id, itemIDs: ["slot:none"], at: date(3)) == nil)
        #expect(try editor.undo(entry, at: date(4)))
        #expect(try database.setlists.setlist(id: set.id)?.items.map(\.itemID) == ids)
    }

    @Test("A move undoes back to its index and redoes, following the slot by its ID")
    func moveFollowsSlot() throws {
        let database = try EditorFixture.library("A", "B", "C", "D")
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b, c], at: date(1))
        let slotA = set.items[0].itemID
        let undo = try #require(try editor.perform(.moveSlot(setlistID: set.id, itemID: slotA, index: 2), at: date(2)))
        #expect(undo == .moveSlot(setlistID: set.id, itemID: slotA, index: 0))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [b, c, a])

        try editor.addToSetlist(id: set.id, songIDs: [d], index: 0, at: date(3))
        let redo = try #require(try editor.perform(undo, at: date(4)))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [a, d, b, c], "the slot goes back to its index; D stays")
        try editor.perform(redo, at: date(5))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [d, b, c, a], "redo puts it back where the undo found it")

        #expect(try editor.perform(.moveSlot(setlistID: set.id, itemID: slotA, index: 3), at: date(6)) == nil, "already there")
        #expect(try editor.perform(.moveSlot(setlistID: set.id, itemID: "slot:none", index: 0), at: date(6)) == nil)
    }

    @Test("SwiftUI's onMove offset converts to the step's index")
    func onMoveOffset() throws {
        let database = try EditorFixture.library("A", "B", "C")
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: [a, b, c], at: date(1))
        // Dragging A below C: onMove reports offset 3, counted before the move.
        let index = Setlist.destination(movingFrom: 0, toOffset: 3)
        try editor.perform(.moveSlot(setlistID: set.id, itemID: set.items[0].itemID, index: index), at: date(2))
        #expect(try EditorFixture.songIDs(database, set: set.id) == [b, c, a])
    }
}

@Suite("Ending a night marks its transitions Played")
struct NightEndTests {
    @Test("Each saved transition the night went through becomes Played, none moves back, and the rest are left alone")
    func markPlayed() throws {
        let database = try EditorFixture.library("A", "B", "C", "D")
        let editor = database.editor
        let ab = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let bc = try editor.addTransition(from: b, to: c, at: date(1)).transition
        let cd = try editor.addTransition(from: c, to: d, at: date(1)).transition
        try editor.editTransition(id: bc.id, at: date(2)) { $0.status = .played }
        try editor.editTransition(id: cd.id, at: date(2)) { $0.status = .tested }
        func status(_ id: String) throws -> TransitionStatus? { try database.transitions.transition(id: id)?.status }
        #expect(try status(ab.id) == .idea)

        // The night: A into B into C, then C into a song with no saved link. A to B and B to C were saved.
        var night = BoothNight.song(a, at: date(10))
        night.choose(b, source: .proven)
        night.mixIn(at: date(20), in: nil)
        night.choose(c, source: .proven)
        night.mixIn(at: date(30), in: nil)
        let went = night.transitionIDsGoneThrough(in: TransitionGraph(try database.transitions.all()))
        #expect(Set(went) == [ab.id, bc.id])

        #expect(try editor.markPlayed(transitionIDs: went, at: date(40)) == 1, "only A to B moved: B to C was Played already")
        #expect(try status(ab.id) == .played)
        #expect(try status(bc.id) == .played)
        #expect(try status(cd.id) == .tested, "a transition the night didn't go through keeps its status")
        #expect(try editor.markPlayed(transitionIDs: went + ["transition:none"], at: date(41)) == 0, "again changes nothing; a missing one is skipped")
    }

    @Test("Songs re-keyed during the night keep their place in it, and End Night still marks their transitions Played")
    func markPlayedAfterReKeys() throws {
        let database = try EditorFixture.library("A", "B", "C")
        let editor = database.editor
        let ab = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let bc = try editor.addTransition(from: b, to: c, at: date(1)).transition
        func status(_ id: String) throws -> TransitionStatus? { try database.transitions.transition(id: id)?.status }

        // The night, written down with the IDs the songs had when it began.
        var night = BoothNight.song(a, at: date(10))
        night.choose(b, source: .proven)
        night.mixIn(at: date(20), in: nil)
        night.choose(c, source: .proven)
        night.mixIn(at: date(30), in: nil)

        // The Apple Music backfill re-keys A and then C (in the store, as it does: the transitions move to the
        // new IDs, the old songs are tombstoned, and an alias records each move).
        let freshA = Song(candidate: CatalogCandidate(appleMusicId: "101", title: "A", artist: "x"), at: date(100))
        let freshC = Song(candidate: CatalogCandidate(appleMusicId: "103", title: "C", artist: "x"), at: date(101))
        let newA = try #require(try database.songs.replace(a, with: freshA, at: date(100))).song.id
        let newC = try #require(try database.songs.replace(c, with: freshC, at: date(101))).song.id
        #expect(try database.songs.song(id: a) == nil, "the old ID isn't a live song any more (the old code read that as deleted)")

        // What `LibraryModel.liveSongID(for:)` answers: the ID while it's live, the alias's target once moved.
        func live(_ id: String) -> String? {
            if (try? database.songs.song(id: id)) != nil { return id }
            let moved = (try? database.aliases.resolve(id)) ?? id
            return moved != id && (try? database.songs.song(id: moved)) != nil ? moved : nil
        }
        #expect(live(a) == newA && live(b) == b && live(c) == newC)

        var followed = night
        followed.followSongs(live)
        #expect(followed.played.map(\.songID) == [newA, b, newC], "the same songs in the same order")
        #expect(followed.nowID == newC, "Now is the song it was")

        let graph = TransitionGraph(try database.transitions.all())
        #expect(night.transitionIDsGoneThrough(in: graph).isEmpty, "by the old IDs the hops find nothing")
        let went = night.transitionIDsGoneThrough(in: graph, following: live)
        #expect(went.count == 2)
        let movedAB = TransitionID.make(from: newA, to: b, kind: .transition)
        let movedBC = TransitionID.make(from: b, to: newC, kind: .transition)
        #expect(Set(went) == [movedAB, movedBC])
        #expect(try status(movedAB) == .idea)

        #expect(try editor.markPlayed(transitionIDs: went, at: date(200)) == 2)
        #expect(try status(movedAB) == .played)
        #expect(try status(movedBC) == .played)
        _ = (ab, bc)
    }
}

@Suite("Dragging songs in a set")
struct DragMoveTests {
    @Test("A drag the whole length of a set is one write, and its undo puts the order back; several dragged are one write each, undone in reverse")
    func dragIsOneWritePerDraggedSong() throws {
        let titles = (0..<31).map { "T\($0)" }
        let database = try StarhopDatabase.inMemory()
        let songIDs = try EditorFixture.add(titles, to: database)
        let editor = database.editor
        let set = try editor.createSetlist(name: "S", kind: .set, songIDs: songIDs, at: date(1))
        let original = set.items.map(\.itemID)

        // The first song to the end, as a List's onMove reports it: offset 31.
        let moves = Setlist.slotMoves(inOrder: original, fromOffsets: [0], toOffset: 31)
        #expect(moves.count == 1)
        var undos: [EditStep] = []
        var writes = 0
        for (offset, move) in moves.enumerated() {
            if let undo = try editor.perform(.moveSlot(setlistID: set.id, itemID: move.itemID, index: move.index), at: date(Double(2 + offset))) {
                undos.append(undo)
                writes += 1
            }
        }
        #expect(writes == 1, "one write, not thirty")
        #expect(try database.setlists.setlist(id: set.id)?.items.map(\.itemID) == Array(original.dropFirst()) + [original[0]])
        for undo in undos.reversed() { try editor.perform(undo, at: date(40)) }
        #expect(try database.setlists.setlist(id: set.id)?.items.map(\.itemID) == original, "undo restores the order")

        // Three at once, to the middle: three writes, undone last first.
        let several = Setlist.slotMoves(inOrder: original, fromOffsets: [0, 1, 2], toOffset: 20)
        undos = []
        for (offset, move) in several.enumerated() {
            if let undo = try editor.perform(.moveSlot(setlistID: set.id, itemID: move.itemID, index: move.index), at: date(Double(50 + offset))) {
                undos.append(undo)
            }
        }
        #expect(undos.count == 3)
        let moved = try #require(try database.setlists.setlist(id: set.id)).items.map(\.itemID)
        #expect(Array(moved[17...19]) == Array(original[0...2]), "the three land together in front of slot 20, in order")
        for undo in undos.reversed() { try editor.perform(undo, at: date(60)) }
        #expect(try database.setlists.setlist(id: set.id)?.items.map(\.itemID) == original)
    }
}

private extension EditStep {
    /// This field step with `other`'s values' dates, so two steps compare by their fields alone.
    func withDates(of other: EditStep) -> EditStep {
        guard case let .transitionFields(id, from, to) = self, case let .transitionFields(_, otherFrom, otherTo) = other else {
            return self
        }
        var fromCopy = from, toCopy = to
        fromCopy.updatedAt = otherFrom.updatedAt
        toCopy.updatedAt = otherTo.updatedAt
        return .transitionFields(id: id, from: fromCopy, to: toCopy)
    }
}

// MARK: - Adding songs

@Suite("Edit steps: adding songs from Jot")
struct AddSongsTests {
    @Test("New songs go in under their own IDs, and the undo deletes only them")
    func addsAndUndoes() throws {
        let database = try EditorFixture.library("A")
        let editor = database.editor
        let typed = Song(id: "local:typed-1", title: "Ritual", artist: "Tiësto", addedAt: date(1))
        let again = Song(id: "local:typed-2", title: "A", artist: "", addedAt: date(1))
        let result = try editor.addSongs([typed, again], at: date(1))
        #expect(result.songIDs["local:typed-1"] == "local:typed-1")
        #expect(result.songIDs["local:typed-2"] == a, "a song already in the library is matched, not added twice")
        #expect(result.undo == .deleteSongs(ids: ["local:typed-1"]))
        #expect(try database.songs.count() == 2)

        let undo = try #require(result.undo)
        let redo = try #require(try editor.perform(undo, at: date(2)))
        #expect(try database.songs.count() == 1)
        #expect(try database.songs.song(id: a) != nil)
        try editor.perform(redo, at: date(3))
        #expect(try database.songs.count() == 2)
    }

    @Test("Songs that all match the library have no undo")
    func allMatchedHasNoUndo() throws {
        let database = try EditorFixture.library("A", "B")
        let result = try database.editor.addSongs([Song(id: "local:x", title: "B", artist: "", addedAt: date(1))], at: date(1))
        #expect(result.undo == nil)
        #expect(result.songIDs["local:x"] == b)
    }
}

// MARK: - Song corrections

@Suite("Edit steps: correcting a song's BPM, key and energy")
struct SongFieldTests {
    @Test("An energy correction undoes to the estimate and redoes")
    func energyRoundTrip() throws {
        let database = try EditorFixture.library("A")
        let editor = database.editor
        let undo = try #require(try editor.editSong(id: a, at: date(1)) { $0.energyOverride = 5 })
        #expect(try database.songs.song(id: a)?.energyOverride == 5)
        let redo = try #require(try editor.perform(undo, at: date(2)))
        #expect(try database.songs.song(id: a)?.energyOverride == nil)
        try editor.perform(redo, at: date(3))
        #expect(try database.songs.song(id: a)?.effectiveEnergy == 5)
    }

    @Test("Only the corrections change: a title edited in the closure is dropped")
    func onlyOverrides() throws {
        let database = try EditorFixture.library("A")
        try database.editor.editSong(id: a, at: date(1)) {
            $0.title = "Changed"
            $0.bpmOverride = 124
            $0.keyOverride = MusicalKey(tonic: 9, mode: .minor)
        }
        let song = try #require(try database.songs.song(id: a))
        #expect(song.title == "A" && song.bpmOverride == 124 && song.keyOverride == MusicalKey(tonic: 9, mode: .minor))
    }

    @Test("No change, no step")
    func noChange() throws {
        let database = try EditorFixture.library("A")
        #expect(try database.editor.editSong(id: a, at: date(1)) { _ in } == nil)
    }
}

// MARK: - Playing a song in another key

@Suite("Transitions: the key each song is played in")
struct TransitionKeyTests {
    @Test("A transition's played keys are stored, read back and undone like any field")
    func storedAndUndone() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let t = try editor.addTransition(from: a, to: b, at: date(1)).transition
        let gFlat = MusicalKey(tonic: 6, mode: .major)
        let undo = try #require(try editor.editTransition(id: t.id, at: date(2)) { $0.toKey = gFlat })
        #expect(try database.transitions.transition(id: t.id)?.toKey == gFlat)
        #expect(try database.transitions.transition(id: t.id)?.fromKey == nil)
        try editor.perform(undo, at: date(3))
        #expect(try database.transitions.transition(id: t.id)?.toKey == nil)
    }
}

@Suite("Migration v3: a web note's \"In G♭\" becomes the played key")
struct PlayedKeyMigrationTests {
    @Test("\"In G♭\" reads as G flat major, among other notes too")
    func reads() {
        #expect(StarhopSchema.playedKey(inNotes: "In G♭") == MusicalKey(tonic: 6, mode: .major))
        #expect(StarhopSchema.playedKey(inNotes: "Mix · In F♯m") == MusicalKey(tonic: 6, mode: .minor))
        #expect(StarhopSchema.playedKey(inNotes: "Into the drop") == nil)
        #expect(StarhopSchema.playedKey(inNotes: "Mix") == nil)
    }
}
