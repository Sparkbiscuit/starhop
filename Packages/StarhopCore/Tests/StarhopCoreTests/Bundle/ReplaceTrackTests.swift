import Foundation
import Testing
@testable import StarhopCore

@Suite("Changing a match")
struct ReplaceTrackTests {
    let day = Date(timeIntervalSince1970: 1_763_164_800)
    var later: Date { day.addingTimeInterval(3600) }

    func placeholder(_ id: String, _ title: String) -> Song {
        Song(id: id, title: title, artist: "", origin: SongOrigin(kind: .notes, raw: title.lowercased(), confidence: .check), addedAt: day)
    }

    // Ported from web/src/lib/state.test.ts, "changing a match". The undo half belongs to the app's
    // actions (M1); here the alias is what lets the change be followed.
    @Test("keeps links and set slots")
    func keepsLinksAndSlots() throws {
        let a = placeholder("local:a", "3am"), b = placeholder("local:b", "Messy")
        let link = Transition(from: a.id, to: b.id, createdAt: day)
        let set = Setlist(id: "set:s", name: "S", items: [SetItem(itemID: "i1", songID: a.id), SetItem(itemID: "i2", songID: b.id)], createdAt: day)
        var library = LibrarySnapshot(songs: [a, b], transitions: [link], setlists: [set])

        let match = Song(candidate: CatalogCandidate(appleMusicId: "1819048276", title: "3am", artist: "Łaszewo"), addedAt: later)
        let result = library.replaceSong(a.id, with: match, at: later)
        let replacement = try #require(result)
        let n = replacement.song.id
        #expect(n == "am:1819048276")

        #expect(library.transitions.count == 1)
        let moved = try #require(library.transitions.first)
        #expect(moved.from == n && moved.to == b.id)
        #expect(moved.id == TransitionID.make(from: n, to: b.id, kind: .transition))
        #expect(moved.createdAt == link.createdAt && moved.updatedAt == later)
        #expect(library.transition(id: link.id) == nil)
        #expect(replacement.removedTransitionIDs == [link.id])

        #expect(library.setlist(id: set.id)?.items[0].songID == n)
        #expect(library.setlist(id: set.id)?.items[0].itemID == "i1")
        #expect(library.setlist(id: set.id)?.updatedAt == later)

        #expect(library.song(id: a.id) == nil)
        #expect(library.aliases == [SongAlias(oldID: a.id, newID: n, createdAt: later)])
        #expect(SongAliasMap(library.aliases).resolve(a.id) == n)
    }

    @Test("A fresh match carries the old song's details and origin, marked exact")
    func freshMatchCarriesDetails() throws {
        var old = placeholder("local:a", "Warehouse Edit")
        old.notes = "Find the vinyl rip"
        old.tags = ["peak"]
        old.rating = 2
        old.cues = SongCues(mixIn: 4)
        old.bpmOverride = 127
        var library = LibrarySnapshot(songs: [old])
        let match = Song(candidate: CatalogCandidate(appleMusicId: "55", title: "Warehouse Edit", artist: "Glass Harbor",
                                                     previewURL: "https://example.com/55.m4a"), addedAt: later)
        let result = library.replaceSong(old.id, with: match, at: later)
        let song = try #require(result).song
        #expect(song.title == "Warehouse Edit" && song.artist == "Glass Harbor")
        #expect(song.appleMusicId == "55" && song.previewURL == "https://example.com/55.m4a")
        #expect(song.notes == "Find the vinyl rip" && song.tags == ["peak"] && song.rating == 2)
        #expect(song.cues == SongCues(mixIn: 4))
        #expect(song.bpmOverride == 127)
        #expect(song.addedAt == day && song.updatedAt == later)
        #expect(song.origin?.confidence == .exact)
        #expect(song.origin?.raw == "warehouse edit")
        #expect(library.songs.map(\.id) == ["am:55"])
    }

    @Test("A song already in the library keeps its own notes and takes the rest")
    func existingTargetKeepsItsOwn() throws {
        var old = placeholder("local:a", "Low Tide")
        old.notes = "Old notes"
        old.tags = ["peak", "vocal"]
        old.rating = 4
        var target = Song(id: "am:7", title: "Low Tide", artist: "Glass Harbor", addedAt: day.addingTimeInterval(-86400))
        target.tags = ["vocal", "summer"]
        var library = LibrarySnapshot(songs: [old, target])

        var result = library.replaceSong(old.id, with: target, at: later)
        var song = try #require(result).song
        #expect(song.notes == "Old notes", "the target had none, so the old notes carry over")
        #expect(song.tags == ["vocal", "summer", "peak"])
        #expect(song.rating == 4)
        #expect(song.addedAt == target.addedAt)

        target.notes = "Target notes"
        old = placeholder("local:c", "Low Tide")
        old.notes = "Other notes"
        library = LibrarySnapshot(songs: [old, target])
        result = library.replaceSong(old.id, with: target, at: later)
        song = try #require(result).song
        #expect(song.notes == "Target notes")
        #expect(library.songs.count == 1)
    }

    @Test("A link between the two songs disappears rather than looping")
    func dropsSelfLink() throws {
        let old = placeholder("local:a", "A")
        let target = Song(id: "am:1", title: "A", artist: "X", addedAt: day)
        let between = Transition(from: old.id, to: target.id, createdAt: day)
        var library = LibrarySnapshot(songs: [old, target], transitions: [between])
        let result = library.replaceSong(old.id, with: target, at: later)
        let replacement = try #require(result)
        #expect(replacement.transitions.isEmpty)
        #expect(replacement.removedTransitionIDs == [between.id])
        #expect(library.transitions.isEmpty)
    }

    @Test("Two transitions that land on one merge, keeping the best of both")
    func collisionsMerge() throws {
        let old = placeholder("local:a", "A")
        let target = Song(id: "am:1", title: "A", artist: "X", addedAt: day)
        let next = Song(id: "am:2", title: "B", artist: "Y", addedAt: day)
        let fromOld = Transition(from: old.id, to: next.id, rating: 2, notes: "Echo out", status: .played, createdAt: day)
        let fromTarget = Transition(from: target.id, to: next.id, rating: 4, status: .tested, starred: true, createdAt: later)
        var library = LibrarySnapshot(songs: [old, target, next], transitions: [fromOld, fromTarget])

        let result = library.replaceSong(old.id, with: target, at: later.addingTimeInterval(60))
        let replacement = try #require(result)
        #expect(library.transitions.count == 1)
        let merged = try #require(library.transitions.first)
        #expect(merged.id == fromTarget.id)
        #expect(merged.rating == 4 && merged.status == .played && merged.notes == "Echo out" && merged.starred)
        #expect(merged.createdAt == day)
        #expect(merged.updatedAt == later.addingTimeInterval(60))
        #expect(replacement.removedTransitionIDs == [fromOld.id])
    }

    @Test("Earlier aliases follow the song to its newest ID")
    func aliasChains() throws {
        let a = placeholder("local:a", "A")
        let b = Song(id: "isrc:USX9P2400101", title: "A", artist: "X", addedAt: day)
        let c = Song(id: "am:3", title: "A", artist: "X", addedAt: day)
        var library = LibrarySnapshot(songs: [a])
        library.replaceSong(a.id, with: b, at: day)
        library.replaceSong(b.id, with: c, at: later)
        #expect(Set(library.aliases.map { "\($0.oldID)>\($0.newID)" }) == ["local:a>am:3", "isrc:USX9P2400101>am:3"])
        #expect(SongAliasMap(library.aliases).resolve("local:a") == "am:3")
        #expect(library.songs.map(\.id) == ["am:3"])
    }

    @Test("Re-keying onto an ID that an alias pointed away from retires that alias")
    func aliasAwayFromNewIDRetires() throws {
        // isrc:X moved to am:3, then a placeholder is matched to isrc:X, so isrc:X is a live song again.
        let isrc = Song(id: "isrc:USX9P2400101", title: "A", artist: "X", addedAt: day)
        let catalog = Song(id: "am:3", title: "A", artist: "X", addedAt: day)
        var library = LibrarySnapshot(songs: [isrc])
        library.replaceSong(isrc.id, with: catalog, at: day)
        library.songs.append(placeholder("local:a", "A"))
        library.replaceSong("local:a", with: isrc, at: later)
        #expect(Set(library.songs.map(\.id)) == ["am:3", "isrc:USX9P2400101"])
        #expect(library.aliases.map { "\($0.oldID)>\($0.newID)" } == ["local:a>isrc:USX9P2400101"])
        let map = SongAliasMap(library.aliases)
        #expect(map.resolve("local:a") == "isrc:USX9P2400101")
        #expect(map.resolve("isrc:USX9P2400101") == "isrc:USX9P2400101")
    }

    @Test("Nothing changes when the ID wouldn't")
    func sameID() {
        let song = Song(id: "am:1", title: "A", artist: "X", addedAt: day)
        var library = LibrarySnapshot(songs: [song])
        #expect(library.replaceSong("am:1", with: song, at: later) == nil)
        #expect(library.replaceSong("am:missing", with: song, at: later) == nil)
        #expect(library.songs == [song])
    }

    @Test("Alias lookups follow chains and stop on a cycle")
    func aliasMap() {
        let map = SongAliasMap([
            SongAlias(oldID: "a", newID: "b", createdAt: day),
            SongAlias(oldID: "b", newID: "c", createdAt: day),
            SongAlias(oldID: "x", newID: "y", createdAt: day),
            SongAlias(oldID: "y", newID: "x", createdAt: day),
            SongAlias(oldID: "s", newID: "s", createdAt: day),
        ])
        #expect(map.resolve("a") == "c")
        #expect(map.resolve("c") == "c")
        #expect(map.resolve("x") == "y")
        #expect(map.resolve("s") == "s")
        #expect(map.resolve("unknown") == "unknown")
    }
}
