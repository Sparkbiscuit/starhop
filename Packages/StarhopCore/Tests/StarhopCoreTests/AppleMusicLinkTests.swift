import Foundation
import Testing
@testable import StarhopCore

@Suite("Apple Music links")
struct AppleMusicLinkTests {
    @Test("A playlist link")
    func playlist() {
        let link = AppleMusicLink("https://music.apple.com/us/playlist/friday-late/pl.u-8aAVXVeUQ3Y8pq")
        #expect(link == AppleMusicLink(kind: .playlist, id: "pl.u-8aAVXVeUQ3Y8pq", storefront: "us"))
    }

    @Test("An album link")
    func album() {
        let link = AppleMusicLink("https://music.apple.com/de/album/ritual/1445881918")
        #expect(link == AppleMusicLink(kind: .album, id: "1445881918", storefront: "de"))
    }

    @Test("An album link with ?i= is that one song")
    func songInAlbum() {
        let link = AppleMusicLink("https://music.apple.com/us/album/wasted-feat-matthew-koma/1445881918?i=1445881920&uo=4")
        #expect(link == AppleMusicLink(kind: .song, id: "1445881920", storefront: "us"))
    }

    @Test("A song link")
    func song() {
        #expect(AppleMusicLink("https://music.apple.com/us/song/ritual/1445881920") == AppleMusicLink(kind: .song, id: "1445881920", storefront: "us"))
    }

    @Test("A link with no storefront in the path has none")
    func noStorefront() {
        #expect(AppleMusicLink("https://music.apple.com/playlist/pl.abc123")?.storefront == nil)
        #expect(AppleMusicLink("https://music.apple.com/playlist/pl.abc123")?.id == "pl.abc123")
        #expect(AppleMusicLink("https://music.apple.com/album/ritual/12345")?.storefront == nil)
    }

    @Test("Pasted text: spaces around it, no https, the old iTunes host and its subdomains")
    func pasted() {
        #expect(AppleMusicLink("  https://music.apple.com/us/album/ritual/123  ")?.id == "123")
        #expect(AppleMusicLink("music.apple.com/us/album/ritual/123")?.id == "123")
        #expect(AppleMusicLink("https://itunes.apple.com/us/album/ritual/id123")?.id == "123")
        #expect(AppleMusicLink("https://itunes.apple.com/us/album/ritual/123")?.id == "123")
        #expect(AppleMusicLink("https://geo.music.apple.com/us/album/ritual/123")?.id == "123")
        #expect(AppleMusicLink("HTTPS://MUSIC.APPLE.COM/us/album/ritual/123")?.id == "123")
    }

    @Test("Things that aren't a song, album or playlist link")
    func notALink() {
        #expect(AppleMusicLink("") == nil)
        #expect(AppleMusicLink("Wasted by Tiësto") == nil)
        #expect(AppleMusicLink("https://open.spotify.com/track/abc") == nil)
        #expect(AppleMusicLink("https://notmusic.apple.com.evil.example/us/album/ritual/123") == nil)
        #expect(AppleMusicLink("https://evilmusic.apple.com/us/album/ritual/123") == nil)
        #expect(AppleMusicLink("https://music.apple.com/us/artist/tiesto/2562573") == nil)
        #expect(AppleMusicLink("https://music.apple.com/us/album") == nil)
        // A name where the ID should be.
        #expect(AppleMusicLink("https://music.apple.com/us/album/ritual") == nil)
        #expect(AppleMusicLink("https://music.apple.com/us/album/ritual/1 2 3") == nil)
    }

    @Test("From a URL")
    func url() throws {
        let url = try #require(URL(string: "https://music.apple.com/us/album/ritual/123"))
        #expect(AppleMusicLink(url)?.kind == .album)
    }
}
