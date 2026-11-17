import Foundation
import Testing
@testable import StarhopCore

@Suite("A song from a catalog candidate")
struct SongFromCandidateTests {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private let released = Date(timeIntervalSince1970: 1_416_211_200)

    private var wasted: CatalogCandidate {
        CatalogCandidate(
            appleMusicId: "1445881920", title: "Wasted (feat. Matthew Koma)", artist: "Tiësto", album: "Wasted - Single",
            artworkURL: "https://a/{w}x{h}bb.jpg", durationMs: 188_090, previewURL: "https://a/p.m4a",
            url: "https://music.apple.com/us/song/1445881920", isrc: "nlz541400123", genres: ["Dance"], releaseDate: released, explicit: true
        )
    }

    @Test("A catalog song is am:<ID>, with everything the catalog said")
    func catalogSong() {
        let song = Song(candidate: wasted, at: date)
        #expect(song.id == "am:1445881920")
        #expect(song.appleMusicId == "1445881920")
        #expect(song.title == "Wasted (feat. Matthew Koma)")
        #expect(song.artist == "Tiësto")
        #expect(song.album == "Wasted - Single")
        #expect(song.artworkURL == "https://a/{w}x{h}bb.jpg")
        #expect(song.previewURL == "https://a/p.m4a")
        #expect(song.url == "https://music.apple.com/us/song/1445881920")
        #expect(song.genres == ["Dance"])
        #expect(song.releaseDate == released)
        #expect(song.explicit)
        #expect(song.addedAt == date)
        #expect(song.updatedAt == date)
        #expect(song.bpm == nil && song.key == nil && song.energy == nil)
        #expect(song.origin == nil)
    }

    @Test("The length is Apple's, and the ISRC is stored plain")
    func lengthAndISRC() {
        let song = Song(candidate: wasted, at: date)
        #expect(song.durationMs == 188_090)
        #expect(song.durationSource == .appleMusic)
        #expect(song.isrc == "NLZ541400123")
    }

    @Test("No length, no source")
    func noLength() {
        var candidate = wasted
        candidate.durationMs = nil
        #expect(Song(candidate: candidate).durationSource == nil)
        candidate.durationMs = 0
        let song = Song(candidate: candidate)
        #expect(song.durationMs == nil)
        #expect(song.durationSource == nil)
    }

    @Test("A candidate with no catalog ID but an ISRC is isrc:<code>")
    func isrcOnly() {
        var candidate = wasted
        candidate.appleMusicId = ""
        let song = Song(candidate: candidate)
        #expect(song.id == "isrc:NLZ541400123")
        #expect(song.appleMusicId == nil)
    }

    @Test("A candidate with neither is a local placeholder, a new one each time")
    func localOnly() {
        var candidate = wasted
        candidate.appleMusicId = ""
        candidate.isrc = nil
        let song = Song(candidate: candidate)
        #expect(SongID.scheme(of: song.id) == .local)
        #expect(song.isrc == nil)
        #expect(Song(candidate: candidate).id != song.id)
    }

    @Test("Empty text is no text")
    func emptyText() {
        var candidate = wasted
        candidate.artworkURL = ""
        candidate.previewURL = ""
        candidate.url = ""
        candidate.album = nil
        let song = Song(candidate: candidate)
        #expect(song.artworkURL == nil && song.previewURL == nil && song.url == nil)
        #expect(song.album == "")
    }

    @Test("The origin goes on as given")
    func origin() {
        let origin = SongOrigin(kind: .applePlaylist, label: "Friday Late", confidence: .exact)
        #expect(Song(candidate: wasted, origin: origin).origin == origin)
    }

    @Test("The song round-trips through the backup format")
    func roundTrip() throws {
        let song = Song(candidate: wasted, origin: SongOrigin(kind: .notes, raw: "wasted tiesto", confidence: .check, alternatives: [wasted]), at: date)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        #expect(try decoder.decode(Song.self, from: encoder.encode(song)) == song)
    }
}
