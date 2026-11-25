import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

/// The catalog backfill against the store (2026-11-18): which songs it picks, and what writing a match does.
@Suite("Catalog backfill in the database")
struct CatalogBackfillStoreTests {
    let addedAt = StoreFixture.date(0)
    let foundAt = StoreFixture.date(100_000)

    func match(_ id: String = "1440818797", durationMs: Int = 181_000) -> CatalogCandidate {
        CatalogCandidate(
            appleMusicId: id, title: "All I Need", artist: "RICHIE ROZEX", album: "All I Need - Single",
            artworkURL: "https://is1.mzstatic.com/\(id)/{w}x{h}bb.jpg", durationMs: durationMs,
            previewURL: "https://audio-ssl.itunes.apple.com/\(id).m4a", url: "https://music.apple.com/us/song/\(id)",
            isrc: "QZES72412345", genres: ["House"]
        )
    }

    /// A song as the Mac's playlist import left it: what the library said, and no more.
    func bare(_ id: String, appleMusicId: String? = nil, title: String = "All I Need", origin: SongOrigin.Kind? = .applePlaylist) -> Song {
        Song(
            id: id, title: title, artist: "RICHIE ROZEX", durationMs: 180_000, durationSource: .appleMusic,
            appleMusicId: appleMusicId, origin: origin.map { SongOrigin(kind: $0, label: "House") }, addedAt: addedAt
        )
    }

    @Test("It picks bare playlist songs and songs with an ID to look up, never complete ones or djay's")
    func picks() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(bare("local:a"))
        try database.songs.save(bare("am:2705067781991102266", appleMusicId: "2705067781991102266", title: "1992 (Sped Up Mix)"))
        try database.songs.save(bare("am:-1269548172834888142", appleMusicId: "-1269548172834888142", title: "Negative"))
        try database.songs.save(bare("am:555", appleMusicId: "555", origin: .djay))
        try database.songs.save(bare("local:djay", origin: .djay))
        try database.songs.save(Song(candidate: match("777"), origin: SongOrigin(kind: .applePlaylist), at: addedAt))
        var deleted = bare("local:gone")
        deleted.deletedAt = foundAt
        try database.songs.save(deleted)

        let picked = try database.reader.read { try SongRepository.wantingCatalogDetails($0) }.map(\.id)
        #expect(Set(picked) == ["local:a", "am:2705067781991102266", "am:-1269548172834888142", "am:555"])
    }

    @Test("A match fills the gaps and keeps what the user set")
    func fills() throws {
        let database = try StarhopDatabase.inMemory()
        var song = bare("am:1440818797", appleMusicId: "1440818797")
        song.notes = "Opener"
        song.bpmOverride = 125
        song.title = "All I Need (my name for it)"
        try database.songs.save(song)

        let outcome = try database.songs.applyCatalogMatch(match(), toSong: song.id, at: foundAt)
        #expect(outcome == .filled)
        let stored = try #require(try database.songs.song(id: song.id))
        #expect(stored.previewURL == "https://audio-ssl.itunes.apple.com/1440818797.m4a")
        #expect(stored.artworkURL == "https://is1.mzstatic.com/1440818797/{w}x{h}bb.jpg")
        #expect(stored.isrc == "QZES72412345")
        #expect(stored.genres == ["House"])
        #expect(stored.title == "All I Need (my name for it)")
        #expect(stored.notes == "Opener")
        #expect(stored.bpmOverride == 125)
        #expect(stored.durationMs == 180_000)
        #expect(stored.updatedAt == foundAt)
        #expect(!stored.wantsCatalogDetails)

        // Again: nothing left to add, nothing written.
        #expect(try database.songs.applyCatalogMatch(match(), toSong: song.id, at: foundAt.addingTimeInterval(60)) == .unchanged)
        #expect(try database.songs.song(id: song.id)?.updatedAt == foundAt)
        #expect(try database.songs.applyCatalogMatch(match(), toSong: "local:nobody", at: foundAt) == nil)
    }

    @Test("A playlist placeholder moves to its am: ID, and its set slot and transitions go with it")
    func rekeys() throws {
        let database = try StarhopDatabase.inMemory()
        let placeholder = bare("local:a")
        let other = Song(candidate: match("999"), at: addedAt)
        try database.songs.save(placeholder)
        try database.songs.save(other)
        try database.transitions.save(Transition(from: placeholder.id, to: other.id, createdAt: addedAt))
        try database.setlists.save(Setlist(id: "set:house", name: "House", items: [
            SetItem(itemID: "i1", songID: placeholder.id), SetItem(itemID: "i2", songID: other.id),
        ], createdAt: addedAt))

        let outcome = try database.songs.applyCatalogMatch(match(), toSong: placeholder.id, at: foundAt)
        #expect(outcome == .rekeyed("am:1440818797"))
        #expect(try database.songs.song(id: placeholder.id) == nil)
        let moved = try #require(try database.songs.song(id: "am:1440818797"))
        #expect(moved.appleMusicId == "1440818797")
        #expect(moved.previewURL != nil)
        #expect(moved.title == "All I Need")
        #expect(moved.origin?.kind == .applePlaylist)
        #expect(moved.addedAt == addedAt)
        #expect(try database.setlists.setlist(id: "set:house")?.items.map(\.songID) == ["am:1440818797", other.id])
        #expect(try database.transitions.all().filter { !$0.isDeleted }.map(\.from) == ["am:1440818797"])
        #expect(try database.aliases.resolve(placeholder.id) == "am:1440818797")
    }

    @Test("A song under a Mac library ID becomes the library's own copy when it has one")
    func mergesDuplicate() throws {
        let database = try StarhopDatabase.inMemory()
        var original = Song(candidate: match(), origin: SongOrigin(kind: .backup), at: addedAt)
        original.notes = "From the seed"
        try database.songs.save(original)
        var duplicate = bare("am:2705067781991102266", appleMusicId: "2705067781991102266")
        duplicate.tags = ["house"]
        try database.songs.save(duplicate)
        try database.setlists.save(Setlist(id: "set:house", name: "House", items: [SetItem(itemID: "i1", songID: duplicate.id)], createdAt: addedAt))

        let outcome = try database.songs.applyCatalogMatch(match(), toSong: duplicate.id, at: foundAt)
        #expect(outcome == .rekeyed("am:1440818797"))
        #expect(try database.songs.songs().map(\.id) == ["am:1440818797"])
        let kept = try #require(try database.songs.song(id: "am:1440818797"))
        #expect(kept.notes == "From the seed")
        #expect(kept.tags == ["house"])
        #expect(try database.setlists.setlist(id: "set:house")?.items.map(\.songID) == ["am:1440818797"])
    }

    @Test("A file or CSV song the catalog has no match for is marked asked, so the next launch asks nothing")
    func notFoundIsRemembered() throws {
        let database = try StarhopDatabase.inMemory()
        let crate = bare("file:a", title: "Crate Track", origin: .file)
        try database.songs.save(crate)
        try database.songs.save(bare("csv:b", title: "Other Track", origin: .csv))
        #expect(try database.reader.read { try SongRepository.wantingCatalogDetails($0) }.count == 2)

        #expect(try database.songs.markCatalogNotFound("file:a", at: foundAt))
        #expect(try database.songs.markCatalogNotFound("csv:b", at: foundAt))
        let stored = try #require(try database.songs.song(id: "file:a"))
        #expect(stored.origin?.confidence == .check)
        #expect(stored.origin?.kind == .file)
        #expect(stored.updatedAt == foundAt)
        #expect(stored.title == "Crate Track")
        // What the next launch would ask about: nothing.
        #expect(try database.reader.read { try SongRepository.wantingCatalogDetails($0) }.isEmpty)
        // And marking again changes nothing.
        #expect(try database.songs.markCatalogNotFound("file:a", at: foundAt.addingTimeInterval(60)) == false)
        #expect(try database.songs.song(id: "file:a")?.updatedAt == foundAt)
    }

    @Test("Marking leaves alone a song matched or chosen meanwhile, an Apple Music one, and one that isn't there")
    func markingKeepsWhatWasChosen() throws {
        let database = try StarhopDatabase.inMemory()
        var chosen = bare("file:chosen", origin: .file)
        chosen.origin?.confidence = .exact
        try database.songs.save(chosen)
        try database.songs.save(bare("am:playlist", origin: .applePlaylist))
        var deleted = bare("file:gone", origin: .file)
        deleted.deletedAt = foundAt
        try database.songs.save(deleted)

        #expect(try database.songs.markCatalogNotFound("file:chosen", at: foundAt) == false)
        #expect(try database.songs.markCatalogNotFound("am:playlist", at: foundAt) == false)
        #expect(try database.songs.markCatalogNotFound("file:gone", at: foundAt) == false)
        #expect(try database.songs.markCatalogNotFound("file:nobody", at: foundAt) == false)
        #expect(try database.songs.song(id: "file:chosen")?.origin?.confidence == .exact)
        #expect(try database.songs.song(id: "file:chosen")?.updatedAt == addedAt)
        #expect(try database.songs.song(id: "am:playlist")?.origin?.confidence == nil)
    }
}
