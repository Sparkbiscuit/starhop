import Foundation
import StarhopCore
import Testing
@testable import StarhopStore

/// Adding a shared set or path (docs/design/share-links.md, Adding): songs in, transitions as ideas with the
/// link's technique and no rating, a set named so it doesn't clash, all in one transaction with its undo.
@Suite("Adding a shared set")
struct SharedAddTests {
    private func date(_ seconds: Double) -> Date { EditorFixture.date(seconds) }

    private func shared(_ id: String, _ title: String) -> Song {
        Song(id: id, title: title, artist: "Someone", keyOverride: MusicalKey(tonic: 5, mode: .major), addedAt: date(1))
    }

    @Test("New songs land, the library's are used, and each new pair comes in as an unrated idea with its technique")
    func addsIdeas() throws {
        let database = try EditorFixture.library("Mine")
        let mine = EditorFixture.id("Mine")
        let written = try database.editor.addShared(
            songs: [shared("am:101", "Lemonade Lido"), shared("local:new", "Last Tram Home")],
            order: ["am:101", mine, "local:new"],
            links: [.init(from: 0, to: 1, technique: .blend), .init(from: 1, to: 2)],
            setName: nil, at: date(2)
        )
        #expect(written.songIDs == ["am:101", mine, "local:new"])
        #expect(written.newSongs == 2)
        #expect(written.transitions == 2)
        #expect(written.setlist == nil)
        let first = try #require(try database.transitions.transition(id: TransitionID.make(from: "am:101", to: mine, kind: .transition)))
        #expect(first.status == .idea)
        #expect(first.rating == .unrated)
        #expect(first.technique == .blend)
        #expect(first.notes.isEmpty)
        let second = try #require(try database.transitions.transition(id: TransitionID.make(from: mine, to: "local:new", kind: .transition)))
        #expect(second.technique == nil)
        #expect(second.status == .idea)
    }

    @Test("A pair already saved is left as it is and isn't counted")
    func keepsSaved() throws {
        let database = try EditorFixture.library("A", "B")
        let a = EditorFixture.id("A"), b = EditorFixture.id("B")
        let mine = Transition(from: a, to: b, rating: Rating(4), notes: "mine", status: .played, createdAt: date(0))
        try database.transitions.save(mine)
        let written = try database.editor.addShared(
            songs: [], order: [a, b], links: [.init(from: 0, to: 1, technique: .echo)], setName: nil, at: date(2)
        )
        #expect(written.transitions == 0)
        let kept = try #require(try database.transitions.transition(id: mine.id))
        #expect(kept.technique == nil)
        #expect(kept.rating == Rating(4))
        #expect(kept.status == .played)
        #expect(written.undo.isEmpty)
    }

    @Test("A set comes in named as shared, and a second one takes the next number")
    func setNames() throws {
        let database = try EditorFixture.library("A", "B")
        let a = EditorFixture.id("A"), b = EditorFixture.id("B")
        let links = [SharedSelection.Link(from: 0, to: 1)]
        let one = try database.editor.addShared(songs: [], order: [a, b], links: links, setName: "Friday at Kiln", at: date(2))
        #expect(one.setlist?.name == "Friday at Kiln")
        #expect(one.setlist?.songIDs == [a, b])
        let two = try database.editor.addShared(songs: [], order: [b, a], links: links, setName: "Friday at Kiln", at: date(3))
        #expect(two.setlist?.name == "Friday at Kiln 2")
        #expect(try database.setlists.count() == 2)
    }

    @Test("At the free plan's limit only the transitions that fit come in, in order")
    func transitionLimit() throws {
        let database = try EditorFixture.library("A", "B", "C", "D")
        let ids = ["A", "B", "C", "D"].map(EditorFixture.id)
        let links = (0..<3).map { SharedSelection.Link(from: $0, to: $0 + 1) }
        let written = try database.editor.addShared(songs: [], order: ids, links: links, setName: nil, transitionLimit: 2, at: date(2))
        #expect(written.transitions == 2)
        #expect(try database.transitions.count() == 2)
        #expect(try database.transitions.transition(id: TransitionID.make(from: ids[2], to: ids[3], kind: .transition)) == nil)
    }

    @Test("Undoing every step takes the songs, ideas and set back out")
    func undo() throws {
        let database = try EditorFixture.library("Mine")
        let mine = EditorFixture.id("Mine")
        let written = try database.editor.addShared(
            songs: [shared("am:101", "Lemonade Lido")], order: ["am:101", mine], links: [.init(from: 0, to: 1)],
            setName: "Shared", at: date(2)
        )
        for step in written.undo.reversed() {
            try database.editor.perform(step, at: date(3))
        }
        #expect(try database.songs.count() == 1)
        #expect(try database.transitions.count() == 0)
        #expect(try database.setlists.count() == 0)
    }

    @Test("Set names: free as given, else the next number, ignoring case")
    func uniqueNames() {
        #expect(SetNames.unique("Friday", among: ["Saturday"]) == "Friday")
        #expect(SetNames.unique("Friday", among: ["friday"]) == "Friday 2")
        #expect(SetNames.unique("Friday ", among: ["Friday", "Friday 2", "Friday 3"]) == "Friday 4")
    }
}
