import Foundation
import Testing
@testable import StarhopCore

private let searchJSON = """
{
  "resultCount": 4,
  "results": [
    {
      "wrapperType": "track", "kind": "song", "artistId": 1, "trackId": 1445881920,
      "artistName": "Tiësto", "trackName": "Wasted (feat. Matthew Koma)", "collectionName": "Wasted (feat. Matthew Koma) - Single",
      "trackViewUrl": "https://music.apple.com/us/album/wasted-feat-matthew-koma/1445881918?i=1445881920&uo=4",
      "previewUrl": "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview/v4/wasted.m4a",
      "artworkUrl100": "https://is1-ssl.mzstatic.com/image/thumb/Music/v4/ab/cd/ef/source/100x100bb.jpg",
      "releaseDate": "2014-11-17T08:00:00Z", "trackTimeMillis": 188090, "primaryGenreName": "Dance",
      "trackExplicitness": "notExplicit"
    },
    {
      "wrapperType": "track", "kind": "song", "trackId": 2, "artistName": "Juice WRLD", "trackName": "Wasted",
      "trackExplicitness": "explicit", "primaryGenreName": "", "artworkUrl100": "https://example.com/art.png"
    },
    { "wrapperType": "collection", "collectionId": 9, "collectionName": "An album" },
    { "wrapperType": "track", "kind": "music-video", "trackId": 3, "artistName": "A", "trackName": "A video" }
  ]
}
"""

@Suite("iTunes Search API")
struct ITunesAPITests {
    @Test("A search keeps the songs and maps them as the web does")
    func searchMapping() throws {
        let songs = try ITunesAPI.searchResults(in: Data(searchJSON.utf8))
        #expect(songs.map(\.appleMusicId) == ["1445881920", "2"])
        let wasted = songs[0]
        #expect(wasted.title == "Wasted (feat. Matthew Koma)")
        #expect(wasted.artist == "Tiësto")
        #expect(wasted.album == "Wasted (feat. Matthew Koma) - Single")
        #expect(wasted.durationMs == 188_090)
        #expect(wasted.genres == ["Dance"])
        #expect(wasted.explicit == false)
        #expect(wasted.isrc == nil)
        #expect(wasted.previewURL == "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview/v4/wasted.m4a")
        #expect(wasted.artworkURL == "https://is1-ssl.mzstatic.com/image/thumb/Music/v4/ab/cd/ef/source/{w}x{h}bb.jpg")
        // The store's click tag comes off the link.
        #expect(wasted.url == "https://music.apple.com/us/album/wasted-feat-matthew-koma/1445881918?i=1445881920")
        #expect(wasted.releaseDate == Date(timeIntervalSince1970: 1_416_211_200))
        #expect(songs[1].explicit)
        #expect(songs[1].genres.isEmpty)
        // A URL with no size in it stays as it is.
        #expect(songs[1].artworkURL == "https://example.com/art.png")
    }

    @Test("A lookup keeps every track, whatever its kind")
    func lookupMapping() throws {
        let songs = try ITunesAPI.lookupResults(in: Data(searchJSON.utf8))
        #expect(songs.map(\.appleMusicId) == ["1445881920", "2", "3"])
    }

    @Test("A row that won't read is skipped, not an error")
    func lenient() throws {
        let json = """
        { "results": [ { "wrapperType": "track", "kind": "song", "trackId": "not a number", "trackName": "X", "artistName": "Y" },
                       { "wrapperType": "track", "kind": "song", "trackId": 5, "trackName": "Good", "artistName": "Artist" },
                       { "wrapperType": "track", "kind": "song", "trackId": 6, "artistName": "No name" } ] }
        """
        #expect(try ITunesAPI.searchResults(in: Data(json.utf8)).map(\.title) == ["Good"])
        #expect(try ITunesAPI.searchResults(in: Data("{}".utf8)).isEmpty)
        #expect(throws: (any Error).self) { try ITunesAPI.searchResults(in: Data("<html>busy</html>".utf8)) }
    }

    @Test("The artist for a phrase: the same letters, or at least five that begin the name")
    func artistMatching() throws {
        let json = """
        { "results": [ { "wrapperType": "artist", "artistId": 11, "artistName": "Wavedash Tribute Band" },
                       { "wrapperType": "artist", "artistId": 12, "artistName": "WAVEDASH" },
                       { "wrapperType": "artist", "artistId": 13, "artistName": "Ski Aggu" } ] }
        """
        let data = Data(json.utf8)
        // The exact name wins over a name that only starts with the phrase, though it comes second.
        #expect(try ITunesAPI.artistID(in: data, matching: "wavedash") == "12")
        // With no exact name, the first that starts with it.
        #expect(try ITunesAPI.artistID(in: data, matching: "wavedas") == "11")
        #expect(try ITunesAPI.artistID(in: data, matching: "Ski Aggu") == "13")
        #expect(try ITunesAPI.artistID(in: data, matching: "ski") == nil)
        #expect(try ITunesAPI.artistID(in: data, matching: "skiagg") == "13")
        #expect(try ITunesAPI.artistID(in: data, matching: "") == nil)
        #expect(try ITunesAPI.artistID(in: data, matching: "米津玄師") == nil)
    }

    @Test("Requests carry the term whole, whatever is in it")
    func urls() throws {
        let search = try #require(ITunesAPI.searchURL(term: "Rock & Roll #1 +more", limit: 15, country: "de"))
        #expect(search.absoluteString == "https://itunes.apple.com/search?term=Rock%20%26%20Roll%20%231%20%2Bmore&entity=song&limit=15&country=de")
        let components = try #require(URLComponents(url: search, resolvingAgainstBaseURL: false))
        #expect(components.queryItems?.first { $0.name == "term" }?.value == "Rock & Roll #1 +more")
        #expect(ITunesAPI.lookupURL(ids: ["1", "2", "3"])?.absoluteString == "https://itunes.apple.com/lookup?id=1%2C2%2C3&country=us&entity=song")
        #expect(ITunesAPI.lookupURL(isrc: "NLZ541900123")?.absoluteString == "https://itunes.apple.com/lookup?isrc=NLZ541900123&country=us&entity=song")
        #expect(ITunesAPI.artistSearchURL(phrase: "Ski Aggu")?.absoluteString == "https://itunes.apple.com/search?term=Ski%20Aggu&entity=musicArtist&limit=3&country=us")
        #expect(ITunesAPI.artistSongsURL(artistID: "42")?.absoluteString == "https://itunes.apple.com/lookup?id=42&entity=song&limit=200&sort=recent&country=us")
        #expect(ITunesAPI.albumSongsURL(albumID: "7")?.absoluteString == "https://itunes.apple.com/lookup?id=7&entity=song&country=us&limit=200")
    }

    @Test("The tracking tag comes off a link wherever it sits")
    func trackingTag() {
        #expect(ITunesAPI.withoutTrackingParameter("https://m/x?i=1&uo=4") == "https://m/x?i=1")
        #expect(ITunesAPI.withoutTrackingParameter("https://m/x?uo=4&i=1") == "https://m/x?i=1")
        #expect(ITunesAPI.withoutTrackingParameter("https://m/x?uo=4") == "https://m/x")
        #expect(ITunesAPI.withoutTrackingParameter("https://m/x") == "https://m/x")
    }

    @Test("An artwork template takes the size from the URL")
    func artwork() {
        #expect(ArtworkTemplate.make(from: "https://a/b/100x100bb.jpg") == "https://a/b/{w}x{h}bb.jpg")
        #expect(ArtworkTemplate.make(from: "https://a/b/600x600.png") == "https://a/b/{w}x{h}bb.jpg")
        #expect(ArtworkTemplate.make(from: "https://a/b/cover.jpg") == "https://a/b/cover.jpg")
    }
}
