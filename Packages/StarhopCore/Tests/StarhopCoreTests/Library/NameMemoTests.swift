import Foundation
import Testing
@testable import StarhopCore

/// The names the sort, the searches and the matcher remember (`NameMemo`) are the names they used to work
/// out every time: over a 5,000-song library (`LargeLibrary`) and the awkward names, every remembered value,
/// sort key, search result and match is the one the plain work gives.
@Suite("Remembered names: the same answers as working them out each time")
struct NameMemoTests {
    static let songs = LargeLibrary.songs()

    /// Names that fold or split oddly: credits, accents, scripts the web's normalize drops, symbols only.
    static let awkward: [(title: String, artist: String)] = [
        ("Lantern (feat. Marcus Vale)", "Zoë"), ("Łódź", "Kölsch"), ("HE'S", "Cops & Robbers"),
        ("Кино", "Группа крови"), ("夜に駆ける", "YOASOBI"), ("Ωmega", "Ελληνικά"), ("", ""), ("!!!", "???"),
        ("Straße [with Mädchen]", "Ofenbach"), ("(feat. Only Credit)", "Someone"), ("２０１４", "Ｗｉｄｅ"),
        ("Prism", ""), ("a", "b"), ("ab", "c"),
    ]

    static var names: [(title: String, artist: String)] {
        songs.map { ($0.title, $0.artist) } + awkward
    }

    // MARK: - The memo

    @Test("A value is made once per key, and keys never share one")
    func memo() {
        let made = Counter()
        let memo = NameMemo<NamePair, String> { title, artist in
            made.add()
            return title + "|" + artist
        }
        #expect(memo(title: "a", artist: "bc") == "a|bc")
        #expect(memo(title: "ab", artist: "c") == "ab|c")
        #expect(memo(title: "a", artist: "bc") == "a|bc")
        #expect(made.value == 2)
    }

    @Test("Past its limit it starts again, and still answers right")
    func memoLimit() {
        let memo = NameMemo<String, Int> { $0.count }
        for n in 0..<(DisplayTitle.cacheLimit + 50) {
            #expect(memo(String(repeating: "x", count: n % 40) + String(n)) == n % 40 + String(n).count)
        }
    }

    // MARK: - What each remembers

    @Test("The Library's sort keys are the folded display names")
    func sortKeys() {
        for (title, artist) in Self.names {
            let song = Song(id: "x", title: title, artist: artist)
            let key = LibraryOrder.SortKey(song, links: 0)
            let display = DisplayTitle.split(title: title, artist: artist)
            #expect(key.title == LibraryQuery.fold(display.title))
            #expect(key.artists == LibraryQuery.fold(display.artists))
        }
    }

    @Test("The Library's search words are the title's and the artist's, folded")
    func searchWords() {
        for (title, artist) in Self.names {
            #expect(LibraryQuery.nameWords(title: title, artist: artist) == LibraryQuery.words(in: title) + LibraryQuery.words(in: artist))
        }
    }

    @Test("Go to Song's names are the display and stored names, normalized")
    func goToSongNames() {
        for (title, artist) in Self.names {
            let names = GoToSongSearch.names(title: title, artist: artist)
            let parts = DisplayTitle.split(title: title, artist: artist)
            #expect(names.title == GoToSongSearch.normalized(parts.title))
            #expect(names.artists == GoToSongSearch.normalized(parts.artists))
            #expect(names.storedTitle == GoToSongSearch.normalized(title))
            #expect(names.storedArtist == GoToSongSearch.normalized(artist))
        }
    }

    @Test("Matching's normalize is the web's, or the one that keeps letters, as before")
    func normalize() {
        for (title, artist) in Self.names {
            for text in [title, artist] {
                let plain = TextNormalizer.dropsLetters(text) ? TextNormalizer.normalizeKeepingLetters(text) : TextNormalizer.normalize(text)
                #expect(MatchText.normalize(text) == plain)
                #expect(MatchText.normalize(text) == plain, "asked twice")
            }
        }
    }

    @Test("The notes matcher's words are the title's and the artist's tokens")
    func noteTokens() {
        for (title, artist) in Self.names {
            #expect(NoteMatching.tokens(title: title, artist: artist) == MatchText.tokens(title) + MatchText.tokens(artist))
        }
    }

    // MARK: - Whole results over a big library

    static let queries = [
        "t", "zoe", "Zoë", "lantern zoe", "lanter", "glide", "Łódź", "hes", "cops & robbers", "feat", "8A", "Am",
        "128", "2014", "E", "ü", "  night  ",
    ]

    @Test("The Library's search finds the songs it found before, in the same order")
    func libraryFilter() {
        let sorted = LibraryOrder(field: .dateAdded, ascending: false).sorted(Self.songs)
        for text in Self.queries {
            let query = LibraryQuery(text)
            #expect(query.filter(sorted).map(\.id) == Self.referenceFilter(query, sorted).map(\.id), "\(text)")
        }
    }

    @Test("Go to Song finds the songs it found before, in the same order")
    func goToSong() {
        for text in Self.queries {
            #expect(GoToSongSearch.results(Self.songs, query: text).map(\.id) == Self.referenceGoToSong(Self.songs, query: text).map(\.id), "\(text)")
        }
    }

    // MARK: - The plain work, as it was before it was remembered

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var value: Int { lock.withLock { count } }
        func add() { lock.withLock { count += 1 } }
    }

    static func referenceFilter(_ query: LibraryQuery, _ songs: [Song]) -> [Song] {
        guard !query.isEmpty else { return songs }
        return songs.filter { song in
            if let key = query.key, song.effectiveKey == key { return true }
            if let bpm = query.bpm, let songBPM = song.effectiveBPM, (songBPM - bpm).magnitude <= LibraryQuery.bpmTolerance { return true }
            guard !query.words.isEmpty else { return false }
            let haystack = LibraryQuery.words(in: song.title) + LibraryQuery.words(in: song.artist)
            return query.words.allSatisfy { word in haystack.contains { $0.hasPrefix(word) } }
        }
    }

    static func referenceGoToSong(_ songs: [Song], query: String) -> [Song] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        var first: [Song] = []
        if q.count >= 2, let key = Camelot.parseKey(q) {
            first = songs.filter { $0.effectiveKey == key }
        } else if let bpm = Double(q.replacingOccurrences(of: ",", with: ".")), bpm > 0 {
            first = songs.filter { song in song.effectiveBPM.map { abs($0 - bpm) <= LibraryQuery.bpmTolerance } ?? false }
                .sorted { abs(($0.effectiveBPM ?? 0) - bpm) < abs(($1.effectiveBPM ?? 0) - bpm) }
        }
        let firstIDs = Set(first.map(\.id))
        let folded = GoToSongSearch.normalized(q)
        var tiers = [[Song]](repeating: [], count: GoToSongSearch.Tier.allCases.count)
        for song in songs where !firstIDs.contains(song.id) {
            if let tier = referenceTier(song, query: q, folded: folded) { tiers[tier.rawValue].append(song) }
        }
        return first + tiers.joined()
    }

    static func referenceTier(_ song: Song, query: String, folded: String) -> GoToSongSearch.Tier? {
        if !folded.isEmpty {
            let parts = DisplayTitle.split(song)
            let title = GoToSongSearch.normalized(parts.title)
            if title == folded { return .exactTitle }
            if title.hasPrefix(folded) { return .titlePrefix }
            if GoToSongSearch.startsWord(folded, in: title) { return .titleWordPrefix }
            if title.contains(folded) { return .titleSubstring }
            let artists = GoToSongSearch.normalized(parts.artists)
            if GoToSongSearch.startsWord(folded, in: artists) { return .artistWordPrefix }
            if artists.contains(folded) { return .artistSubstring }
            if GoToSongSearch.normalized(song.title).contains(folded) || GoToSongSearch.normalized(song.artist).contains(folded) {
                return .storedName
            }
        }
        if song.title.localizedStandardContains(query) || song.artist.localizedStandardContains(query) {
            return .storedName
        }
        return nil
    }
}
