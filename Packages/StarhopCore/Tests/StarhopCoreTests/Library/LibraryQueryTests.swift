import Foundation
import Testing
@testable import StarhopCore

@Suite("LibraryQuery")
struct LibraryQueryTests {
    static func song(
        _ title: String, _ artist: String, bpm: Double? = nil, key: String? = nil, id: String? = nil
    ) -> Song {
        let date = Date(timeIntervalSince1970: 0)
        return Song(
            id: id ?? "am:\(title)",
            title: title,
            artist: artist,
            bpm: bpm.map { ResolvedValue(value: $0, source: .previewEstimate, confidence: 0.5, date: date) },
            key: key.flatMap(Camelot.parseKey).map { ResolvedValue(value: $0, source: .previewEstimate, confidence: 0.5, date: date) },
            addedAt: date
        )
    }

    static let library: [Song] = [
        song("Wasted (feat. Matthew Koma)", "Tiësto", bpm: 112, key: "10B"),
        song("Ritual", "Tiësto, Jonas Blue & Rita Ora", bpm: 115, key: "2B"),
        song("3am", "Łaszewo", bpm: 140, key: "8B"),
        song("HE'S SO GROSS", "samxemma", bpm: 128, key: "5B"),
        song("Danza 2014", "Lucky Chops", bpm: 124.1, key: "8A"),
        song("Cops & Robbers", "Sammy Virji & Skepta", bpm: 136, key: "1A"),
        song("Eminem Song", "Someone", bpm: 90, key: "3B"),
        song("Messy", "Lola Young", bpm: 109, key: "9A"),
        song("No Data", "Nobody"),
    ]

    private func titles(_ query: String) -> [String] {
        LibraryQuery(query).filter(Self.library).map(\.title)
    }

    @Test("An empty or blank query matches everything, in the order given")
    func empty() {
        #expect(LibraryQuery("").isEmpty)
        #expect(LibraryQuery("   ").isEmpty)
        #expect(titles("") == Self.library.map(\.title))
    }

    @Test("Names ignore accents and case: tiesto finds Tiësto, LASZEWO finds Łaszewo")
    func accents() {
        #expect(titles("tiesto") == ["Wasted (feat. Matthew Koma)", "Ritual"])
        #expect(titles("TIËSTO") == ["Wasted (feat. Matthew Koma)", "Ritual"])
        #expect(titles("laszewo") == ["3am"])
    }

    @Test("Every word has to start a word of the title or the artist")
    func words() {
        #expect(titles("tiesto rit") == ["Ritual"])
        #expect(titles("rita") == ["Ritual"])
        #expect(titles("koma") == ["Wasted (feat. Matthew Koma)"])
        // Inside a word isn't a match: "ted" doesn't find "Wasted".
        #expect(titles("ted").isEmpty)
        #expect(titles("wasted beyonce").isEmpty)
    }

    @Test("Apostrophes drop and & reads as and")
    func punctuation() {
        #expect(titles("hes so") == ["HE'S SO GROSS"])
        #expect(titles("he's") == ["HE'S SO GROSS"])
        #expect(titles("cops and robbers") == ["Cops & Robbers"])
        #expect(titles("cops & robbers") == ["Cops & Robbers"])
    }

    @Test("A key filters to that key, in any notation", arguments: [
        ("8A", "Danza 2014"), ("08A", "Danza 2014"), ("8a", "Danza 2014"), ("Am", "Danza 2014"),
        ("A minor", "Danza 2014"), ("1m", "Danza 2014"), ("10B", "Wasted (feat. Matthew Koma)"),
        ("D", "Wasted (feat. Matthew Koma)"), ("D major", "Wasted (feat. Matthew Koma)"),
        ("Abm", "Cops & Robbers"), ("G#m", "Cops & Robbers"), ("A♭ minor", "Cops & Robbers"),
    ])
    func key(query: String, expected: String) {
        let parsed = LibraryQuery(query)
        if query != "D" {
            #expect(parsed.key != nil)
            #expect(titles(query) == [expected])
        } else {
            // A bare note letter is a word, not a key: "d" starts "Danza" and "Data".
            #expect(parsed.key == nil)
            #expect(titles(query) == ["Danza 2014", "No Data"])
        }
    }

    @Test("A key that's also the start of a name keeps the name: Em finds E minor songs and Eminem")
    func keyAndName() {
        // E minor is 9A, Messy's key.
        #expect(LibraryQuery("Em").key == Camelot.parseKey("9A"))
        #expect(titles("Em") == ["Eminem Song", "Messy"])
        // "3a" is the key 3A and the start of "3am"; nothing's in 3A, so it finds 3am.
        #expect(titles("3a") == ["3am"])
    }

    @Test("A number filters to BPM within 3 either way", arguments: [
        ("112", ["Wasted (feat. Matthew Koma)", "Ritual", "Messy"]),
        ("115", ["Wasted (feat. Matthew Koma)", "Ritual"]),
        ("109", ["Wasted (feat. Matthew Koma)", "Messy"]),
        ("127", ["HE'S SO GROSS", "Danza 2014"]),
        ("122", ["Danza 2014"]),
        ("121", []),
        ("120.9", []),
        ("124,1", ["Danza 2014"]),
        ("60", []),
    ])
    func bpm(query: String, expected: [String]) {
        #expect(LibraryQuery(query).bpm != nil)
        #expect(titles(query) == expected)
    }

    @Test("Numbers that aren't tempos are words: 2014 finds Danza 2014, and 3 finds 3am")
    func numbersAsWords() {
        #expect(LibraryQuery("2014").bpm == nil)
        #expect(titles("2014") == ["Danza 2014"])
        #expect(titles("3") == ["3am"])
        #expect(LibraryQuery("-5").bpm == nil)
        #expect(LibraryQuery("12.").bpm == nil)
        #expect(LibraryQuery("0").bpm == nil)
    }

    @Test("A song with no BPM or key never matches a tempo or key query")
    func missingValues() {
        let none = Self.library.first { $0.title == "No Data" }!
        #expect(!LibraryQuery("8A").matches(none))
        #expect(!LibraryQuery("120").matches(none))
        #expect(LibraryQuery("nobody").matches(none))
    }

    @Test("Folding spells out letters that don't decompose")
    func fold() {
        #expect(LibraryQuery.fold("Łaszewo") == "laszewo")
        #expect(LibraryQuery.fold("Straße") == "strasse")
        #expect(LibraryQuery.fold("Øyvind") == "oyvind")
        #expect(LibraryQuery.fold("Beyoncé") == "beyonce")
        #expect(LibraryQuery.fold("HE’S") == "hes")
    }
}
