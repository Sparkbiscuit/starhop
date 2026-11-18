import Foundation
import StarhopCore
import Testing
@testable import StarhopStore

/// Listen's save (docs/design/listen.md, Saving): a pair both heard with Shazam goes through Jot's own path,
/// `saveTransition(filling:)`, as Heard from Shazam with its dated note.
@Suite("Listen: a heard pair saves through Jot's path")
struct HeardSaveTests {
    private let a = EditorFixture.id("A"), b = EditorFixture.id("B")

    private func heard(_ from: String, _ to: String) -> Transition {
        Transition(from: from, to: to, notes: "Heard Nov 18", status: .heard, source: .shazam)
    }

    @Test("A new heard pair is stored as Heard from Shazam, reads back so, and one undo takes it away")
    func newHeardPair() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let saved = try editor.saveTransition(from: a, to: b, filling: heard(a, b), at: EditorFixture.date(1))
        let row = try #require(try database.transitions.transition(id: saved.transition.id))
        #expect(row.status == .heard)
        #expect(row.source == .shazam)
        #expect(row.notes == "Heard Nov 18")
        #expect(row.rating == 0)
        try editor.perform(try #require(saved.undo), at: EditorFixture.date(2))
        #expect(try database.transitions.count() == 0)
    }

    @Test("Hearing a pair saved as an Idea moves it on to Heard; one he's tested stays Tested")
    func statusOnlyMovesForward() throws {
        let database = try EditorFixture.library("A", "B")
        let editor = database.editor
        let idea = try editor.saveTransition(from: a, to: b, at: EditorFixture.date(1))
        let again = try editor.saveTransition(from: a, to: b, filling: heard(a, b), at: EditorFixture.date(2))
        #expect(again.existed)
        #expect(try database.transitions.transition(id: idea.transition.id)?.status == .heard)

        try editor.editTransition(id: idea.transition.id, at: EditorFixture.date(3)) { $0.status = .tested }
        _ = try editor.saveTransition(from: a, to: b, filling: heard(a, b), at: EditorFixture.date(4))
        #expect(try database.transitions.transition(id: idea.transition.id)?.status == .tested)
    }
}
