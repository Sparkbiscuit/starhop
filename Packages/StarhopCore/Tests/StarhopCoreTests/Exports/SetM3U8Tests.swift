import Foundation
import Testing
@testable import StarhopCore

@Suite("Set M3U8")
struct SetM3U8Tests {
    typealias Fixture = ExportFixture

    @Test("The playlist, exactly: header, name, then a length and name line and a where line per song")
    func golden() {
        let expected = """
        #EXTM3U
        #PLAYLIST:Friday
        #EXTINF:201,Glass Harbor - Night Drive
        https://music.apple.com/us/song/101
        #EXTINF:184,Glass Harbor - Low Tide
        Glass Harbor - Low Tide
        #EXTINF:-1,Warehouse Edit
        Warehouse Edit

        """
        #expect(SetM3U8.playlist(Fixture.friday()) == expected)
    }

    @Test("A song with a file on this device is written as its path, ahead of its link")
    func fileLocations() {
        var options = SetM3U8.Options()
        options.fileLocations = [
            "am:101": URL(fileURLWithPath: "/Users/dj/Music/Night  Drive.mp3"),
            "local:abc": URL(fileURLWithPath: "/Users/dj/Music/Łaszewo (Edit).wav"),
        ]
        let expected = """
        #EXTM3U
        #PLAYLIST:Friday
        #EXTINF:201,Glass Harbor - Night Drive
        /Users/dj/Music/Night  Drive.mp3
        #EXTINF:184,Glass Harbor - Low Tide
        Glass Harbor - Low Tide
        #EXTINF:-1,Warehouse Edit
        /Users/dj/Music/Łaszewo (Edit).wav

        """
        #expect(SetM3U8.playlist(Fixture.friday(), options: options) == expected, "a path keeps its double space")
    }

    @Test("The length is whole seconds, rounded, and unknown or zero is -1")
    func lengths() {
        let songs = [
            Song(id: "a", title: "A", artist: "X", durationMs: 200_499, addedAt: Fixture.added),
            Song(id: "b", title: "B", artist: "X", durationMs: 200_500, addedAt: Fixture.added),
            Song(id: "c", title: "C", artist: "X", durationMs: 0, addedAt: Fixture.added),
            Song(id: "d", title: "D", artist: "X", addedAt: Fixture.added),
        ]
        let lines = SetM3U8.playlist(Fixture.plain(songs)).split(separator: "\n").filter { $0.hasPrefix("#EXTINF") }
        #expect(lines == ["#EXTINF:200,X - A", "#EXTINF:201,X - B", "#EXTINF:-1,X - C", "#EXTINF:-1,X - D"])
    }

    @Test("Ampersands, commas and accents are written as they are, in UTF-8")
    func nonASCII() {
        let song = Song(id: "a", title: "Łaszewo, Pt. 2", artist: "Tiësto & Friends", durationMs: 60_000, addedAt: Fixture.added)
        let text = SetM3U8.playlist(Fixture.plain([song], name: "Wieczór"))
        #expect(text == "#EXTM3U\n#PLAYLIST:Wieczór\n#EXTINF:60,Tiësto & Friends - Łaszewo, Pt. 2\nTiësto & Friends - Łaszewo, Pt. 2\n")
        #expect(String(bytes: Array(text.utf8), encoding: .utf8) == text)
    }

    @Test("A line break in a name or link can't end the entry")
    func lineBreaks() {
        let song = Song(
            id: "a", title: "One\nTwo", artist: "A\r\nB", url: "https://example.com/x\ny", addedAt: Fixture.added
        )
        let text = SetM3U8.playlist(Fixture.plain([song], name: "Late\nnight"))
        #expect(text == "#EXTM3U\n#PLAYLIST:Late night\n#EXTINF:-1,A B - One Two\nhttps://example.com/x y\n")
    }

    @Test("A song with no artist is just its title")
    func noArtist() {
        let text = SetM3U8.playlist(Fixture.plain([Fixture.warehouse]))
        #expect(text.contains("#EXTINF:-1,Warehouse Edit\nWarehouse Edit\n"))
    }

    @Test("An empty set is the two header lines")
    func empty() {
        #expect(SetM3U8.playlist(Fixture.plain([], name: "Nothing yet")) == "#EXTM3U\n#PLAYLIST:Nothing yet\n")
    }

    @Test("A chain reads like a set")
    func chain() {
        let text = SetM3U8.playlist(Fixture.friday(name: "Warm up", kind: .chain))
        #expect(text.hasPrefix("#EXTM3U\n#PLAYLIST:Warm up\n#EXTINF:201,"))
        #expect(text.split(separator: "\n").count == 8)
    }
}
