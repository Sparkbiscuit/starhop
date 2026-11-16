import Foundation
import Testing
@testable import StarhopCore

@Suite("LibraryOrder")
struct LibraryOrderTests {
    private static func song(
        _ title: String, _ artist: String = "Artist", bpm: Double? = nil, key: String? = nil, energy: Int? = nil,
        added: Double = 0
    ) -> Song {
        let date = Date(timeIntervalSince1970: 0)
        return Song(
            id: "am:\(title)",
            title: title,
            artist: artist,
            bpm: bpm.map { ResolvedValue(value: $0, source: .web, confidence: 1, date: date) },
            key: key.flatMap(Camelot.parseKey).map { ResolvedValue(value: $0, source: .web, confidence: 1, date: date) },
            energy: energy.map { ResolvedValue(value: $0, source: .web, confidence: 1, date: date) },
            addedAt: Date(timeIntervalSince1970: added)
        )
    }

    private func titles(_ songs: [Song], _ field: LibraryOrder.Field, ascending: Bool, links: [String: Int] = [:]) -> [String] {
        LibraryOrder(field: field, ascending: ascending).sorted(songs) { links[$0] ?? 0 }.map(\.title)
    }

    @Test("Keys sort round the wheel, 1A, 1B, 2A, then 12B, with a missing key last")
    func keys() {
        let songs = [
            Self.song("12B", key: "12B"), Self.song("None"), Self.song("2A", key: "2A"), Self.song("1B", key: "1B"),
            Self.song("10A", key: "10A"), Self.song("1A", key: "1A"), Self.song("2B", key: "2B"),
        ]
        #expect(titles(songs, .key, ascending: true) == ["1A", "1B", "2A", "2B", "10A", "12B", "None"])
        #expect(titles(songs, .key, ascending: false) == ["12B", "10A", "2B", "2A", "1B", "1A", "None"])
    }

    @Test("Songs in the same key sort by tempo")
    func sameKeyByTempo() {
        let songs = [Self.song("Fast", bpm: 130, key: "8A"), Self.song("Slow", bpm: 120, key: "8A"), Self.song("Unknown", key: "8A")]
        #expect(titles(songs, .key, ascending: true) == ["Slow", "Fast", "Unknown"])
    }

    @Test("A missing BPM or energy goes last both ways")
    func missingLast() {
        let songs = [Self.song("A", bpm: 128, energy: 3), Self.song("B"), Self.song("C", bpm: 98.7, energy: 8)]
        #expect(titles(songs, .bpm, ascending: true) == ["C", "A", "B"])
        #expect(titles(songs, .bpm, ascending: false) == ["A", "C", "B"])
        #expect(titles(songs, .energy, ascending: true) == ["A", "C", "B"])
        #expect(titles(songs, .energy, ascending: false) == ["C", "A", "B"])
    }

    @Test("Titles sort as shown, ignoring case and accents, numbers in number order, Ł under L")
    func titlesSort() {
        let songs = [
            Self.song("brand new chanel$"), Self.song("Wasted (feat. Matthew Koma)"), Self.song("3am"),
            Self.song("Batman Theme"), Self.song("Écho"), Self.song("10 Songs"), Self.song("Łódź"), Self.song("Mango"),
        ]
        #expect(titles(songs, .title, ascending: true) == [
            "3am", "10 Songs", "Batman Theme", "brand new chanel$", "Écho", "Łódź", "Mango", "Wasted (feat. Matthew Koma)",
        ])
        #expect(titles(songs, .title, ascending: false).first == "Wasted (feat. Matthew Koma)")
    }

    @Test("Artists sort by the artist line, featured credits included, then by title")
    func artists() {
        let songs = [
            Self.song("B", "Tiësto"), Self.song("A", "Tiësto"), Self.song("Song (feat. Zed)", "Abba"), Self.song("C", "abba"),
        ]
        #expect(titles(songs, .artist, ascending: true) == ["C", "Song (feat. Zed)", "A", "B"])
    }

    @Test("Date added, newest first or oldest first")
    func dateAdded() {
        let songs = [Self.song("Old", added: 10), Self.song("New", added: 30), Self.song("Middle", added: 20)]
        #expect(titles(songs, .dateAdded, ascending: false) == ["New", "Middle", "Old"])
        #expect(titles(songs, .dateAdded, ascending: true) == ["Old", "Middle", "New"])
    }

    @Test("Links count in and out; ties fall back to the title")
    func links() {
        let songs = [Self.song("Two"), Self.song("None"), Self.song("Three"), Self.song("Also two")]
        let counts = ["am:Two": 2, "am:Three": 3, "am:Also two": 2]
        #expect(titles(songs, .links, ascending: false, links: counts) == ["Three", "Also two", "Two", "None"])
        #expect(titles(songs, .links, ascending: true, links: counts) == ["None", "Also two", "Two", "Three"])
    }

    @Test("Ties keep a stable order whichever way the sort runs")
    func ties() {
        let songs = [Self.song("B", bpm: 120), Self.song("A", bpm: 120), Self.song("C", bpm: 120)]
        #expect(titles(songs, .bpm, ascending: true) == ["A", "B", "C"])
        #expect(titles(songs, .bpm, ascending: false) == ["A", "B", "C"])
    }

    @Test("Which way each field first sorts")
    func defaults() {
        #expect(LibraryOrder.Field.title.ascendsByDefault)
        #expect(LibraryOrder.Field.key.ascendsByDefault)
        #expect(!LibraryOrder.Field.dateAdded.ascendsByDefault)
        #expect(!LibraryOrder.Field.links.ascendsByDefault)
    }

    @Test("compare agrees with sorted")
    func compare() {
        let order = LibraryOrder(field: .bpm, ascending: true)
        let a = Self.song("A", bpm: 100), b = Self.song("B")
        #expect(order.compare(a, b) == .orderedAscending)
        #expect(order.compare(b, a) == .orderedDescending)
        #expect(LibraryOrder(field: .links, ascending: false).compare(a, b, linksA: 1, linksB: 4) == .orderedDescending)
    }
}
