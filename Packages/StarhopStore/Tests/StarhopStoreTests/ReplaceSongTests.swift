import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

@Suite("Changing a match in the database")
struct ReplaceSongTests {
    let changedAt = StoreFixture.date(100_000)
    let match = Song(candidate: CatalogCandidate(appleMusicId: "555", title: "Warehouse Edit", artist: "Glass Harbor",
                                                 previewURL: "https://example.com/555.m4a"),
                     addedAt: StoreFixture.date(100_000))

    func imported() throws -> StarhopDatabase {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importData(StoreFixture.data(), at: StoreFixture.importDate)
        return database
    }

    // Ported from web/src/lib/state.test.ts, "changing a match", against the store.
    @Test("keeps links and set slots")
    func keepsLinksAndSlots() throws {
        let database = try StarhopDatabase.inMemory()
        let a = Song(id: "local:a", title: "3am", artist: "", addedAt: StoreFixture.date(0))
        let b = Song(id: "local:b", title: "Messy", artist: "", addedAt: StoreFixture.date(1))
        try database.songs.save(a)
        try database.songs.save(b)
        let link = Transition(from: a.id, to: b.id, createdAt: StoreFixture.date(2))
        try database.transitions.save(link)
        try database.setlists.save(Setlist(id: "set:s", name: "S", items: [SetItem(itemID: "i1", songID: a.id), SetItem(itemID: "i2", songID: b.id)],
                                           createdAt: StoreFixture.date(3)))

        let fresh = Song(candidate: CatalogCandidate(appleMusicId: "1819048276", title: "3am", artist: "Łaszewo"), addedAt: changedAt)
        let replacement = try #require(try database.songs.replace(a.id, with: fresh, at: changedAt))
        let n = replacement.song.id
        #expect(n == "am:1819048276")
        let moved = try #require(try database.transitions.all().first)
        #expect(moved.from == n && moved.to == b.id)
        #expect(try database.setlists.setlist(id: "set:s")?.items.map(\.songID) == [n, b.id])
        #expect(try database.songs.song(id: a.id) == nil)
        #expect(try database.aliases.resolve(a.id) == n)
    }

    @Test("Transitions and set slots move, the old records are tombstoned, an alias is left")
    func movesEverything() throws {
        let database = try imported()
        let replacement = try #require(try database.songs.replace("local:abc", with: match, at: changedAt))
        #expect(replacement.removedTransitionIDs.sorted() == [StoreFixture.second, StoreFixture.mashup].sorted())

        #expect(try database.songs.songs().map(\.id) == ["am:202", "am:101", "am:555"])
        let song = try #require(try database.songs.song(id: "am:555"))
        #expect(song.notes == "Find the vinyl rip")
        #expect(song.previewURL == "https://example.com/555.m4a")
        #expect(song.addedAt == StoreFixture.date(2))
        #expect(song.updatedAt == changedAt)

        let movedEcho = TransitionID.make(from: "am:202", to: "am:555", kind: .transition)
        let movedMashup = TransitionID.make(from: "am:555", to: "am:101", kind: .mashup)
        #expect(Set(try database.transitions.all().map(\.id)) == [StoreFixture.first, movedEcho, movedMashup])
        let echo = try #require(try database.transitions.transition(id: movedEcho))
        #expect(echo.technique == .echo && echo.bars == 16 && echo.status == .played && echo.starred)
        #expect(echo.createdAt == StoreFixture.date(11) && echo.updatedAt == changedAt)
        #expect(try database.transitions.to(songID: "am:555").map(\.id) == [movedEcho, movedMashup])

        #expect(try database.setlists.setlist(id: "set:fri")?.items.map(\.songID) == ["am:101", "am:202", "am:555"])
        #expect(try database.aliases.all() == [SongAlias(oldID: "local:abc", newID: "am:555", createdAt: changedAt)])

        let tombstones = try database.reader.read { db in
            [
                try SongRepository.row(db, id: "local:abc")?.deletedAt,
                try TransitionRepository.row(db, id: StoreFixture.second)?.deletedAt,
                try TransitionRepository.row(db, id: StoreFixture.mashup)?.deletedAt,
            ]
        }
        #expect(tombstones == [changedAt, changedAt, changedAt])
    }

    @Test("Importing the old file again lands on the new ID instead of bringing the old song back")
    func reimportFollowsAlias() throws {
        let database = try imported()
        try database.songs.replace("local:abc", with: match, at: changedAt)
        let summary = try database.importer.importData(StoreFixture.data(), at: StoreFixture.date(200_000))
        #expect(summary.songs == .init(unchanged: 3))
        #expect(summary.transitions == .init(unchanged: 3))
        #expect(summary.setlists == .init(unchanged: 1))
        #expect(try database.songs.song(id: "local:abc") == nil)
        #expect(try database.songs.count() == 3)
        #expect(try database.transitions.count() == 3)
    }

    @Test("A file that still names the old match brings only the DJ's details, never the old match's catalog data")
    func reimportAfterChangingMatch() throws {
        let database = try imported()
        // am:101 was the wrong match; the right one comes with little catalog data of its own.
        let right = Song(candidate: CatalogCandidate(appleMusicId: "777", title: "Night Drive (Club Mix)", artist: "Glass Harbor"),
                         addedAt: changedAt)
        try database.songs.replace("am:101", with: right, at: changedAt)
        var song = try #require(try database.songs.song(id: "am:777"))
        song.notes = ""
        song.tags = []
        song.rating = nil
        song.updatedAt = StoreFixture.date(150_000)
        try database.songs.save(song)

        let summary = try database.importer.importData(StoreFixture.data(), at: StoreFixture.date(200_000))
        #expect(summary.songs == .init(updated: 1, unchanged: 2))
        let after = try #require(try database.songs.song(id: "am:777"))
        // The DJ's own details fill their gaps.
        #expect(after.notes == "Big intro" && after.tags == ["opener"] && after.rating == 4)
        // The old match's catalog data and analysis describe another recording, so none of it crosses.
        #expect(after.appleMusicId == "777")
        #expect(after.isrc == nil && after.previewURL == nil && after.artworkURL == nil && after.url == nil)
        #expect(after.album.isEmpty && after.genres.isEmpty && after.durationMs == nil && after.releaseDate == nil && !after.explicit)
        #expect(after.bpm == nil && after.key == nil && after.energy == nil)
        #expect(after.updatedAt == StoreFixture.date(200_000))
        #expect(try database.songs.song(id: "am:101") == nil)
    }

    @Test("A file naming a re-keyed song brings back the deleted new song as itself")
    func reimportRestoresNewSongAsItself() throws {
        let database = try imported()
        try database.songs.replace("local:abc", with: match, at: changedAt)
        try database.songs.delete(id: "am:555", at: StoreFixture.date(150_000))

        let summary = try database.importer.importData(StoreFixture.data(), at: StoreFixture.date(200_000))
        #expect(summary.songs == .init(added: 1, unchanged: 2))
        let song = try #require(try database.songs.song(id: "am:555"))
        #expect(song.appleMusicId == "555" && song.title == "Warehouse Edit" && song.artist == "Glass Harbor")
        #expect(song.previewURL == "https://example.com/555.m4a")
        #expect(song.notes == "Find the vinyl rip")
        #expect(song.deletedAt == nil && song.updatedAt == StoreFixture.date(200_000))
        #expect(try database.songs.song(id: "local:abc") == nil)
    }

    @Test("A backup's alias re-keys the same song in another library")
    func aliasesTravelInBackups() throws {
        let source = try imported()
        try source.songs.replace("local:abc", with: match, at: changedAt)
        let backup = try source.exporter.exportData(exportedAt: changedAt)

        let other = try imported()
        let summary = try other.importer.importData(backup, at: StoreFixture.date(200_000))
        #expect(summary.rekeyedSongs == 1)
        #expect(try other.songs.songs().map(\.id) == ["am:202", "am:101", "am:555"])
        #expect(try other.transitions.count() == 3)
        #expect(try other.setlists.setlist(id: "set:fri")?.items.map(\.songID) == ["am:101", "am:202", "am:555"])
        #expect(try other.aliases.resolve("local:abc") == "am:555")
        #expect(try other.songs.song(id: "am:555")?.notes == "Find the vinyl rip")
    }

    @Test("Re-keying onto a song already there merges into it")
    func ontoExistingSong() throws {
        let database = try imported()
        let target = try #require(try database.songs.song(id: "am:101"))
        let replacement = try #require(try database.songs.replace("local:abc", with: target, at: changedAt))
        #expect(replacement.song.id == "am:101")
        #expect(replacement.song.notes == "Big intro", "the target keeps its own notes")
        // The mashup between the two songs would now loop, so it goes.
        #expect(Set(try database.transitions.all().map(\.id)) == [
            StoreFixture.first, TransitionID.make(from: "am:202", to: "am:101", kind: .transition),
        ])
        #expect(try database.songs.count() == 2)
        #expect(try database.setlists.setlist(id: "set:fri")?.items.map(\.songID) == ["am:101", "am:202", "am:101"])
    }

    @Test("Nothing happens for a missing song or the same ID")
    func noOps() throws {
        let database = try imported()
        #expect(try database.songs.replace("local:missing", with: match, at: changedAt) == nil)
        let same = try #require(try database.songs.song(id: "am:101"))
        #expect(try database.songs.replace("am:101", with: same, at: changedAt) == nil)
        #expect(try database.aliases.all().isEmpty)
    }

    @Test("Moving a song back retires the alias that pointed away from it")
    func moveBack() throws {
        let database = try imported()
        try database.songs.replace("local:abc", with: match, at: changedAt)
        let before = try database.exporter.exportData(exportedAt: changedAt)
        let original = Song(id: "local:abc", title: "Warehouse Edit", artist: "", addedAt: StoreFixture.date(2))
        try database.songs.replace("am:555", with: original, at: StoreFixture.date(200_000))
        #expect(try database.aliases.all().map(\.oldID) == ["am:555"])
        #expect(try database.aliases.resolve("local:abc") == "local:abc")
        #expect(try database.songs.song(id: "local:abc") != nil)

        // A backup from before the move back still carries local:abc > am:555; the library's retired alias wins.
        let summary = try database.importer.importData(before, at: StoreFixture.date(300_000))
        #expect(summary.rekeyedSongs == 0)
        #expect(try database.aliases.resolve("local:abc") == "local:abc")
        #expect(try database.songs.song(id: "local:abc") != nil)
    }
}
