import Foundation
import Testing
@testable import StarhopCore

@Suite("GoToSongSearch: Go to Song's results, best first")
struct GoToSongSearchTests {
    private static func song(_ title: String, _ artist: String, bpm: Double, key: String) -> Song {
        LibraryQueryTests.song(title, artist, bpm: bpm, key: key)
    }

    /// In library order, with the artist matches ahead of the title matches, so only ranking can put the
    /// titles first.
    static let library: [Song] = [
        song("Pretty Fly (For a White Guy)", "The Offspring", bpm: 133, key: "6B"),
        song("Dancing in the Dark", "Bruce Springsteen", bpm: 149, key: "4B"),
        song("Offspring Anthem", "Someone", bpm: 120, key: "1A"),
        song("Hot Spring Nights", "Somebody", bpm: 122, key: "3A"),
        song("Springtime", "Nobody", bpm: 124, key: "5A"),
        song("Spring", "Paul Kalkbrenner", bpm: 125, key: "8A"),
        song("Wasted (feat. Matthew Koma)", "Tiësto", bpm: 112, key: "10B"),
        song("Ritual", "Tiësto, Jonas Blue & Rita Ora", bpm: 115, key: "2B"),
        song("Tiesto Tribute", "Cover Band", bpm: 128, key: "8A"),
        song("Cops & Robbers", "Sammy Virji & Skepta", bpm: 136, key: "1A"),
        song("HE'S SO GROSS", "samxemma", bpm: 128, key: "5B"),
    ]

    private func titles(_ query: String) -> [String] {
        GoToSongSearch.results(Self.library, query: query).map(\.title)
    }

    @Test("'spring': the title that is the query, then titles that start with it, start a word with it, hold it; artists last")
    func spring() {
        #expect(titles("spring") == [
            "Spring", "Springtime", "Hot Spring Nights", "Offspring Anthem", "Dancing in the Dark",
            "Pretty Fly (For a White Guy)",
        ])
        // Return picks the first: Spring, not Pretty Fly (KEYS.md bug 3).
        #expect(GoToSongSearch.results(Self.library, query: "Spring").first?.title == "Spring")
    }

    @Test("'tiesto': accents and case ignored; a title match ranks above the artist's songs, which keep library order")
    func tiesto() {
        #expect(titles("tiesto") == ["Tiesto Tribute", "Wasted (feat. Matthew Koma)", "Ritual"])
        #expect(titles("TIËSTO") == titles("tiesto"))
        #expect(titles("Tiës") == titles("tiesto"))
    }

    @Test("A featured credit counts as an artist, as the cards show it")
    func featuredCredit() {
        #expect(titles("koma") == ["Wasted (feat. Matthew Koma)"])
        // "feat." itself is only in the stored title: still found, last.
        #expect(titles("feat") == ["Wasted (feat. Matthew Koma)"])
        // The display title is "Wasted": an exact match.
        #expect(GoToSongSearch.tier(of: Self.library[6], query: "wasted", folded: "wasted") == .exactTitle)
    }

    @Test("A word-start match beats a match inside a word, in titles and in artists")
    func wordStarts() {
        // "fly" starts a word of "Pretty Fly (For a White Guy)".
        #expect(GoToSongSearch.tier(of: Self.library[0], query: "fly", folded: "fly") == .titleWordPrefix)
        // "ring" is inside "Spring": a title substring, below "Springtime"'s prefix for "spr".
        #expect(GoToSongSearch.tier(of: Self.library[5], query: "ring", folded: "ring") == .titleSubstring)
        #expect(GoToSongSearch.tier(of: Self.library[4], query: "spr", folded: "spr") == .titlePrefix)
        // "spring" starts "Springsteen" but sits inside "Offspring".
        #expect(GoToSongSearch.tier(of: Self.library[1], query: "spring", folded: "spring") == .artistWordPrefix)
        #expect(GoToSongSearch.tier(of: Self.library[0], query: "spring", folded: "spring") == .artistSubstring)
    }

    @Test("'&' reads as 'and', apostrophes drop, and spaces collapse, as in the Library's search")
    func folding() {
        #expect(titles("cops and robbers") == ["Cops & Robbers"])
        #expect(titles("cops & rob") == ["Cops & Robbers"])
        #expect(titles("hes so") == ["HE'S SO GROSS"])
    }

    @Test("A key or a tempo still puts those songs first, nearest tempo first, each song once")
    func keysAndTempos() {
        // 8A: Spring and Tiesto Tribute, in library order; nothing else holds "8a".
        #expect(titles("8A") == ["Spring", "Tiesto Tribute"])
        // 125 ± 3: Spring (125), then Springtime and HE'S SO GROSS... nearest first.
        let tempo = titles("125")
        #expect(tempo.first == "Spring")
        #expect(Set(tempo) == ["Spring", "Springtime", "Tiesto Tribute", "HE'S SO GROSS", "Hot Spring Nights"])
        #expect(tempo.count == Set(tempo).count)
    }

    @Test("An empty or blank query finds nothing; one that matches nothing finds nothing")
    func empty() {
        #expect(titles("").isEmpty)
        #expect(titles("   ").isEmpty)
        #expect(titles("beyonce").isEmpty)
    }

    @Test("Every song the old filter found is still found")
    func noneLost() {
        for query in ["spring", "tiesto", "a", "o", "&", "(", "fly", "the", "feat", "ma"] {
            let old = Self.library.filter { $0.title.localizedStandardContains(query) || $0.artist.localizedStandardContains(query) }
            let new = GoToSongSearch.results(Self.library, query: query)
            #expect(Set(old.map(\.id)).isSubset(of: Set(new.map(\.id))), "\(query)")
        }
    }
}
