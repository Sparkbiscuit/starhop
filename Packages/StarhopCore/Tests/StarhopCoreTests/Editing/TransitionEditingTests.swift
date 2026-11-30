import Foundation
import Testing
@testable import StarhopCore

@Suite("Editing transitions")
struct TransitionEditingTests {
    let day = Date(timeIntervalSince1970: 1_763_164_800)
    var later: Date { day.addingTimeInterval(60) }

    @Test("A new pair is a fresh transition with the filling's details, created now")
    func addingNew() {
        let filling = Transition(from: "x", to: "y", rating: 4, technique: .echo, bars: 16, outAt: 170, inAt: 4,
                                 notes: "Echo out", status: .tested, source: .notes, starred: true, createdAt: day)
        let addition = Transition.adding(from: "a", to: "b", filling: filling, existing: nil, at: later)
        #expect(!addition.existed && addition.changed)
        let t = addition.transition
        #expect(t.id == TransitionID.make(from: "a", to: "b", kind: .transition))
        #expect(t.from == "a" && t.to == "b" && t.kind == .transition, "the filling's own ends are ignored")
        #expect(t.rating == 4 && t.technique == .echo && t.bars == 16 && t.outAt == 170 && t.inAt == 4)
        #expect(t.notes == "Echo out" && t.status == .tested && t.source == .notes && t.starred)
        #expect(t.createdAt == later && t.updatedAt == later && t.deletedAt == nil)

        let bare = Transition.adding(from: "a", to: "b", kind: .mashup, existing: nil, at: later).transition
        #expect(bare == Transition(from: "a", to: "b", kind: .mashup, createdAt: later))
        #expect(bare.rating == .unrated && bare.status == .idea && bare.source == .manual)
    }

    // web/src/lib/state.test.ts, "importing again", through addLink.
    @Test("Adding a saved pair again fills gaps but never overwrites what was set in the app")
    func addingAgainNeverOverwrites() {
        let filling = Transition(from: "a", to: "b", rating: 3, notes: "In G♭", status: .tested, createdAt: day)
        var edited = Transition.adding(from: "a", to: "b", filling: filling, existing: nil, at: day).transition
        edited.rating = 5
        edited.status = .played
        edited.notes = "Loop the intro"
        let again = Transition.adding(from: "a", to: "b", filling: filling, existing: edited, at: later)
        #expect(again.existed && !again.changed)
        #expect(again.transition.rating == 5)
        #expect(again.transition.status == .played)
        #expect(again.transition.notes == "Loop the intro")
        #expect(again.transition == edited, "nothing to write, so not even updatedAt moves")
    }

    @Test("Adding fills only gaps, and the status only moves forward")
    func addingFillsGaps() {
        let existing = Transition(from: "a", to: "b", notes: "Mine", status: .tested, createdAt: day)
        let filling = Transition(from: "a", to: "b", rating: 2, technique: .cut, notes: "Theirs", status: .idea, createdAt: day)
        let addition = Transition.adding(from: "a", to: "b", filling: filling, existing: existing, at: later)
        #expect(addition.existed && addition.changed)
        #expect(addition.transition.rating == 2 && addition.transition.technique == .cut)
        #expect(addition.transition.notes == "Mine")
        #expect(addition.transition.status == .tested, "an idea never pulls a tested transition back")
        #expect(addition.transition.createdAt == day && addition.transition.updatedAt == later)

        var played = existing
        played.status = .played
        #expect(Transition.adding(from: "a", to: "b", filling: Transition(from: "a", to: "b", status: .tested, createdAt: day),
                                  existing: played, at: later).transition.status == .played)
        let forward = Transition.adding(from: "a", to: "b", filling: Transition(from: "a", to: "b", status: .played, createdAt: day),
                                        existing: existing, at: later)
        #expect(forward.transition.status == .played && forward.changed)
    }

    @Test("A deleted pair comes back as a fresh row under the same ID")
    func addingDeletedPair() {
        var deleted = Transition(from: "a", to: "b", rating: 5, notes: "Old", status: .played, createdAt: day)
        deleted.deletedAt = day.addingTimeInterval(1)
        let addition = Transition.adding(from: "a", to: "b", filling: Transition(from: "a", to: "b", rating: 1, createdAt: day),
                                         existing: deleted, at: later)
        #expect(!addition.existed && addition.changed)
        #expect(addition.transition.id == deleted.id)
        #expect(addition.transition.rating == 1 && addition.transition.notes.isEmpty && addition.transition.status == .idea)
        #expect(addition.transition.createdAt == later && addition.transition.deletedAt == nil)
    }

    @Test("A mashup is found from either side, and the filling's cue points turn to match")
    func mashupEitherSide() {
        // outAt is seconds into `from`, inAt seconds into `to`.
        let existing = Transition(from: "a", to: "b", kind: .mashup, outAt: 30, createdAt: day)
        let reversed = Transition(from: "b", to: "a", kind: .mashup, outAt: 40, inAt: 12, createdAt: day)
        let addition = Transition.adding(from: "b", to: "a", kind: .mashup, filling: reversed, existing: existing, at: later)
        #expect(TransitionID.make(from: "b", to: "a", kind: .mashup) == existing.id)
        #expect(addition.existed && addition.changed)
        #expect(addition.transition.from == "a" && addition.transition.to == "b", "kept the way it was first saved")
        #expect(addition.transition.outAt == 30 && addition.transition.inAt == 40)

        let fresh = Transition.adding(from: "b", to: "a", kind: .mashup,
                                      filling: Transition(from: "a", to: "b", kind: .mashup, outAt: 30, inAt: 8, createdAt: day),
                                      existing: nil, at: later).transition
        #expect(fresh.from == "b" && fresh.to == "a")
        #expect(fresh.outAt == 8 && fresh.inAt == 30, "each cue point stays on its song")
    }

    @Test("An edit stamps the transition, can't move its creation or tombstone, and is nil when nothing changed")
    func editing() throws {
        let t = Transition(from: "a", to: "b", rating: 2, status: .played, createdAt: day)
        let rated = try #require(t.edited(at: later) { $0.rating = 5 })
        #expect(rated.rating == 5 && rated.updatedAt == later && rated.id == t.id)
        #expect(t.edited(at: later) { $0.rating = 2 } == nil)
        #expect(t.edited(at: later) { $0.updatedAt = later } == nil)

        let back = try #require(t.edited(at: later) { $0.status = .idea })
        #expect(back.status == .idea, "the editor may set any status")

        let pinned = try #require(t.edited(at: later) {
            $0.notes = "Loop it"
            $0.createdAt = later
            $0.deletedAt = later
        })
        #expect(pinned.notes == "Loop it" && pinned.createdAt == day && pinned.deletedAt == nil)
    }

    @Test("A deleted transition comes back only from its own delete, and only between live songs")
    func restoring() throws {
        let stamp = day.addingTimeInterval(10)
        var deleted = Transition(from: "a", to: "b", rating: 4, createdAt: day)
        deleted.deletedAt = stamp
        deleted.updatedAt = stamp

        let back = try #require(deleted.restored(stamp: stamp, liveSongIDs: ["a", "b"], at: later))
        #expect(back.deletedAt == nil && back.updatedAt == later && back.rating == 4 && back.createdAt == day)
        #expect(deleted.restored(stamp: stamp, liveSongIDs: ["a"], at: later) == nil, "b is gone")
        #expect(deleted.restored(stamp: stamp, liveSongIDs: ["b"], at: later) == nil, "a is gone")
        #expect(deleted.restored(stamp: stamp.addingTimeInterval(0.002), liveSongIDs: ["a", "b"], at: later) == nil,
                "deleted again since")
        #expect(back.restored(stamp: stamp, liveSongIDs: ["a", "b"], at: later) == nil, "already back")
    }

    @Test("Deleting a song counts every live transition out of it or into it, a mashup once, none tombstoned")
    func countTouching() {
        var gone = Transition(from: "a", to: "e", createdAt: day)
        gone.deletedAt = later
        let transitions = [
            Transition(from: "a", to: "b", createdAt: day),
            Transition(from: "c", to: "a", createdAt: day),
            Transition(from: "a", to: "d", kind: .mashup, createdAt: day),
            Transition(from: "b", to: "c", createdAt: day),
            gone,
        ]
        #expect(Transition.count(touching: "a", in: transitions) == 3)
        #expect(Transition.count(touching: "b", in: transitions) == 2)
        #expect(Transition.count(touching: "d", in: transitions) == 1, "a mashup counts once from either side")
        #expect(Transition.count(touching: "e", in: transitions) == 0, "a tombstoned transition isn't lost again")
        #expect(Transition.count(touching: "z", in: transitions) == 0)
        #expect(Transition.count(touching: "a", in: []) == 0)
    }
}
