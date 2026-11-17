import Foundation
import Testing
@testable import StarhopCore

@Suite("ExportedSet")
struct ExportedSetTests {
    typealias Fixture = ExportFixture

    @Test("Rows follow the running order, numbered from 1, with each song's start time")
    func rowsInOrder() {
        let set = Fixture.friday()
        #expect(set.rows.map(\.position) == [1, 2, 3])
        #expect(set.rows.map(\.song.id) == ["am:101", "am:202", "local:abc"])
        #expect(set.rows.map(\.startSeconds) == [0, 201, 384.5], "a song with no length adds nothing")
        #expect(set.name == "Friday" && set.kind == .set && set.date == Fixture.utc(2026, 11, 20))
    }

    @Test("Each row holds the saved transition into the next song, and the last holds none")
    func transitionsBetween() {
        let set = Fixture.friday()
        #expect(set.rows.map(\.transition?.id) == [Fixture.blend.id, Fixture.echo.id, nil])
    }

    @Test("A mashup joins a pair from either side; a plain transition wins over it")
    func mashups() {
        let mashup = Transition(from: "am:202", to: "am:101", kind: .mashup, rating: 5, createdAt: Fixture.added)
        let both = ExportedSet(
            setlist: Fixture.setlist(), songs: Fixture.songs, transitions: [mashup, Fixture.blend], untitledName: "Untitled"
        )
        #expect(both.rows[0].transition == Fixture.blend)

        let only = ExportedSet(setlist: Fixture.setlist(), songs: Fixture.songs, transitions: [mashup], untitledName: "Untitled")
        #expect(only.rows[0].transition == mashup, "101 into 202, with the mashup saved as 202 and 101")
        #expect(only.rows[1].transition == nil, "a mashup only joins its own pair")

        let backwards = Fixture.setlist(songs: [Fixture.lowTide, Fixture.nightDrive])
        let reversed = ExportedSet(setlist: backwards, songs: Fixture.songs, transitions: [Fixture.blend], untitledName: "Untitled")
        #expect(reversed.rows[0].transition == nil, "a plain transition has a direction")
    }

    @Test("Deleted transitions and deleted or missing songs leave nothing behind")
    func gone() {
        var dead = Fixture.blend
        dead.deletedAt = Fixture.added
        let withDead = ExportedSet(setlist: Fixture.setlist(), songs: Fixture.songs, transitions: [dead, Fixture.echo], untitledName: "Untitled")
        #expect(withDead.rows.map(\.transition?.id) == [nil, Fixture.echo.id, nil])

        // The middle song is deleted: its slot shows nothing, and the two either side are next to each other.
        var tombstone = Fixture.lowTide
        tombstone.deletedAt = Fixture.added
        let bridge = Transition(from: "am:101", to: "local:abc", technique: .cut, createdAt: Fixture.added)
        let skipped = ExportedSet(
            setlist: Fixture.setlist(),
            songs: [Fixture.nightDrive, tombstone, Fixture.warehouse],
            transitions: [Fixture.blend, Fixture.echo, bridge],
            untitledName: "Untitled"
        )
        #expect(skipped.rows.map(\.song.id) == ["am:101", "local:abc"])
        #expect(skipped.rows.map(\.position) == [1, 2])
        #expect(skipped.rows[0].transition == bridge)
        #expect(skipped.rows[1].startSeconds == 201)

        // A song that was never in the library is skipped the same way.
        let missing = ExportedSet(setlist: Fixture.setlist(), songs: [Fixture.nightDrive], transitions: [], untitledName: "Untitled")
        #expect(missing.rows.map(\.song.id) == ["am:101"])
    }

    @Test("The same song twice is two rows")
    func twice() {
        let set = Fixture.plain([Fixture.nightDrive, Fixture.lowTide, Fixture.nightDrive])
        #expect(set.rows.map(\.song.id) == ["am:101", "am:202", "am:101"])
        #expect(set.rows.map(\.startSeconds) == [0, 201, 384.5])
    }

    @Test("A set with no name takes the untitled name; the file name falls back to it too")
    func untitled() {
        #expect(Fixture.friday(name: "").name == "Untitled")
        #expect(Fixture.friday(name: "  \n ").name == "Untitled")
        #expect(Fixture.friday(name: "Friday").untitledName == "Untitled")
    }

    @Test("A chain exports like a set")
    func chain() {
        let chain = Fixture.friday(name: "Warm up", kind: .chain)
        #expect(chain.kind == .chain)
        #expect(chain.rows.count == 3)
    }
}
