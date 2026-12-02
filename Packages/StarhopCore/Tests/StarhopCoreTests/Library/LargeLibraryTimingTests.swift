import Foundation
import Testing
@testable import StarhopCore

/// How long the paths that run while typing, searching and importing take over a 5,000-song library
/// (`LargeLibrary`). A harness, not a gate: it prints each path's median and best of several runs and
/// checks nothing, so it's off unless `STARHOP_TIMING=1` is set:
///
///     STARHOP_TIMING=1 swift test -c release -Xswiftc -enable-testing --filter LargeLibraryTiming
///
/// (release, as TestFlight builds are; leave out `-c release ...` for the Debug build's numbers).
/// `STARHOP_TIMING_SONGS=10000` times a library of that many songs instead.
@Suite("Timing over a big library", .serialized, .enabled(if: ProcessInfo.processInfo.environment["STARHOP_TIMING"] != nil))
struct LargeLibraryTimingTests {
    static let count = ProcessInfo.processInfo.environment["STARHOP_TIMING_SONGS"].flatMap(Int.init) ?? 5_000
    /// In title order, as the app's library hands them out (`SongRepository.songs(_:order: .title)`).
    static let songs = LargeLibrary.songs(count).sorted { ($0.title, $0.id) < ($1.title, $1.id) }
    static let transitions = LargeLibrary.transitions(among: songs)

    private func time(_ label: String, runs: Int = 7, _ body: () -> Any) {
        let clock = ContinuousClock()
        var times: [Duration] = []
        var first = Duration.zero
        for run in 0..<runs {
            let start = clock.now
            let value = body()
            times.append(clock.now - start)
            if run == 0 { first = times[0] }
            withExtendedLifetime(value) {}
        }
        times.sort()
        func ms(_ duration: Duration) -> String {
            String(format: "%7.2f ms", Double(duration.components.attoseconds) / 1e15 + Double(duration.components.seconds) * 1e3)
        }
        print("TIMING \(label.padding(toLength: 58, withPad: " ", startingAt: 0)) median \(ms(times[times.count / 2]))  best \(ms(times[0]))  first \(ms(first))")
    }

    @Test("Library: the sort and the search, as the Library screen's body runs them on every keystroke")
    func library() {
        let songs = Self.songs
        let graph = TransitionGraph(Self.transitions)
        let links: (String) -> Int = { id in
            let degree = graph.degree(of: id)
            return degree.incoming + degree.outgoing
        }
        for (field, ascending) in [(LibraryOrder.Field.dateAdded, false), (.title, true), (.artist, true), (.key, true), (.links, false)] {
            let order = LibraryOrder(field: field, ascending: ascending)
            time("Library sort, \(field) \(ascending ? "up" : "down")") { order.sorted(songs, links: links) }
        }
        let sorted = LibraryOrder(field: .dateAdded, ascending: false).sorted(songs, links: links)
        for text in ["t", "ti", "tie", "zoe", "lantern zoe", "8A", "Am", "128"] {
            let query = LibraryQuery(text)
            time("Library search filter \"\(text)\"") { query.filter(sorted) }
        }
    }

    @Test("Jot: the notes matcher's build, and what each keystroke runs")
    func jot() {
        let songs = Self.songs
        time("NoteMatching(librarySongs:) build") { NoteMatching(librarySongs: songs) }
        time("LibraryMembership(songs:) build") { LibraryMembership(songs: songs) }
        let matcher = NoteMatching(librarySongs: songs)
        for text in ["w", "lantern", "lantern zoe", "harbor keeping"] {
            guard let ref = NotesParser.parse(text).refs.first else { continue }
            time("NoteMatching.libraryMatch \"\(text)\"") { matcher.libraryMatch(for: ref) }
        }
        for text in ["w", "wa", "lantern", "lantern zoe", "8A", "128"] {
            time("GoToSongSearch.results \"\(text)\"") { GoToSongSearch.results(songs, query: text) }
        }
        time("localizedStandardContains, every title and artist") {
            songs.filter { $0.title.localizedStandardContains("lantern") || $0.artist.localizedStandardContains("lantern") }
        }
        time("songs.sorted by addedAt (empty field, as it was)") { songs.sorted { $0.addedAt > $1.addedAt } }
        time("RecentSongs.newest, 14") { RecentSongs.newest(songs, count: 14) }
        time("Set of Apple Music IDs") { Set(songs.compactMap(\.appleMusicId)) }
        time("NextSongRanking.ranked (Into, empty)") { NextSongRanking.ranked(songs, relativeTo: songs[17], direction: .next) }
    }

    /// Typing into Jot as `JotSheet` does on each keystroke: the notes matcher's library match for the line,
    /// then Go to Song's search, with the names remembered from the keystrokes before. Each word typed is a new
    /// line; the slowest keystroke is what a person feels.
    @Test("Jot: typing, keystroke by keystroke")
    func jotTyping() {
        let songs = Self.songs
        let matcher = NoteMatching(librarySongs: songs)
        let clock = ContinuousClock()
        func ms(_ duration: Duration) -> Double {
            Double(duration.components.attoseconds) / 1e15 + Double(duration.components.seconds) * 1e3
        }
        for pass in 1...3 {
            var times: [Double] = []
            for line in ["lantern zoe", "love fire", "harbor keeping up", "summer night dance", "kalomi"] {
                for end in 1...line.count {
                    let text = String(line.prefix(end))
                    let start = clock.now
                    let matched = NotesParser.parse(text).refs.first.map { matcher.libraryMatch(for: $0) }
                    let searched = GoToSongSearch.results(songs, query: text)
                    times.append(ms(clock.now - start))
                    withExtendedLifetime((matched, searched)) {}
                }
            }
            let sorted = times.sorted()
            print(String(
                format: "TIMING Jot typing, %d songs, pass %d: %d keystrokes, median %6.2f ms, 90th %6.2f ms, slowest %6.2f ms",
                songs.count, pass, times.count, sorted[sorted.count / 2], sorted[sorted.count * 9 / 10], sorted.last ?? 0
            ))
        }
        print("TIMING MatchText names remembered: \(MatchText.rememberedCount)")
    }

    /// The Library's search as `LibraryScreen` runs it on each keystroke, over the order worked out once.
    @Test("Library: searching, keystroke by keystroke")
    func librarySearchTyping() {
        let songs = Self.songs
        let graph = TransitionGraph(Self.transitions)
        let sorted = LibraryOrder(field: .dateAdded, ascending: false).sorted(songs) { id in
            let degree = graph.degree(of: id)
            return degree.incoming + degree.outgoing
        }
        let clock = ContinuousClock()
        for pass in 1...3 {
            var times: [Double] = []
            for line in ["lantern zoe", "love fire", "harbor", "8A", "128"] {
                for end in 1...line.count {
                    let query = LibraryQuery(String(line.prefix(end)))
                    let start = clock.now
                    let found = query.filter(sorted)
                    let elapsed = clock.now - start
                    times.append(Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1e3)
                    withExtendedLifetime(found) {}
                }
            }
            let sortedTimes = times.sorted()
            print(String(
                format: "TIMING Library search, %d songs, pass %d: median %6.2f ms, slowest %6.2f ms",
                songs.count, pass, sortedTimes[sortedTimes.count / 2], sortedTimes.last ?? 0
            ))
        }
    }

    @Test("Try Next: the widget's picks, and what runs on the main actor around them")
    func tryNext() {
        let songs = Self.songs
        let graph = TransitionGraph(Self.transitions)
        let context = MixCheck.Context(graph: graph)
        time("TryNextPicks.picks (off the main actor)", runs: 3) { TryNextPicks.picks(songs: songs, graph: graph, context: context) }
        time("TryNextPicks.shortfall (main actor)") { TryNextPicks.shortfall(songs: songs) }
        time("songs.filter(!isDeleted) (main actor)") { songs.filter { !$0.isDeleted } }
    }
}
