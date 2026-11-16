import Testing
@testable import StarhopCore

@Suite("DisplayTitle")
struct DisplayTitleTests {
    @Test("Featured credits move to the artist line", arguments: [
        ("Wasted (feat. Matthew Koma)", "Tiësto", "Wasted", "Tiësto, Matthew Koma"),
        ("Stay (with Justin Bieber)", "The Kid LAROI", "Stay", "The Kid LAROI, Justin Bieber"),
        ("Ritual [feat. Rita Ora]", "Tiësto", "Ritual", "Tiësto, Rita Ora"),
        ("Song (Feat. A & B)", "C", "Song", "C, A & B"),
        ("Song (ft. A)", "C", "Song", "C, A"),
        ("Song (featuring A)", "C", "Song", "C, A"),
        ("Song (feat. A) [Extended Mix]", "C", "Song [Extended Mix]", "C, A"),
        ("Song (feat. A) (with B)", "C", "Song", "C, A, B"),
    ])
    func moves(title: String, artist: String, expectedTitle: String, expectedArtists: String) {
        let parts = DisplayTitle.split(title: title, artist: artist)
        #expect(parts.title == expectedTitle)
        #expect(parts.artists == expectedArtists)
    }

    @Test("Everything else is left alone", arguments: [
        "Wasted",
        "Stay (With Me)",
        "Song (Remix)",
        "Song [Extended Mix]",
        "Featherweight",
        "Song (feat.)",
        "(feat. A)",
    ])
    func unchanged(title: String) {
        let parts = DisplayTitle.split(title: title, artist: "Artist")
        #expect(parts.title == title)
        #expect(parts.artists == "Artist")
    }

    @Test("A credit already in the artist line isn't repeated")
    func noRepeat() {
        let parts = DisplayTitle.split(title: "Wasted (feat. Matthew Koma)", artist: "Tiësto & Matthew Koma")
        #expect(parts.title == "Wasted")
        #expect(parts.artists == "Tiësto & Matthew Koma")
    }

    @Test("A song's own fields go through the same split")
    func song() {
        let song = Song(id: "am:1", title: "Wasted (feat. Matthew Koma)", artist: "Tiësto")
        #expect(DisplayTitle.split(song) == DisplayTitle.Parts(title: "Wasted", artists: "Tiësto, Matthew Koma"))
        #expect(song.title == "Wasted (feat. Matthew Koma)", "the stored title never changes")
    }
}
