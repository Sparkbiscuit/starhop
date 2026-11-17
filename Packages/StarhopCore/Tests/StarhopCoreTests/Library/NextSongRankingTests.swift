import Foundation
import Testing
@testable import StarhopCore

@Suite("NextSongRanking: the Song Picker's best matches")
struct NextSongRankingTests {
    private static func song(
        _ title: String, artist: String = "Artist", bpm: Double? = nil, key: String? = nil, id: String? = nil,
        bpmOverride: Double? = nil
    ) -> Song {
        let date = Date(timeIntervalSince1970: 0)
        return Song(
            id: id ?? "am:\(title)",
            title: title,
            artist: artist,
            bpm: bpm.map { ResolvedValue(value: $0, source: .previewEstimate, confidence: 0.5, date: date) },
            key: key.flatMap(Camelot.parseKey).map { ResolvedValue(value: $0, source: .previewEstimate, confidence: 0.5, date: date) },
            bpmOverride: bpmOverride,
            addedAt: date
        )
    }

    /// Wasted: 10B at 112.
    private static let base = song("Wasted", artist: "Tiësto", bpm: 112, key: "10B")

    private func titles(
        _ songs: [Song], from base: Song? = base, _ direction: NextSongRanking.Direction, excluding: Set<String> = []
    ) -> [String] {
        NextSongRanking.ranked(songs, relativeTo: base, direction: direction, excluding: excluding).map(\.title)
    }

    // MARK: - Order

    /// All at 112 BPM, so only the key decides. From 10B: same 1, up one 0.92, relative 0.88, up two 0.62,
    /// down two 0.55, a clash 0.12.
    private static let byKey: [Song] = [
        song("Clash 4B", bpm: 112, key: "4B"),
        song("Drop 8B", bpm: 112, key: "8B"),
        song("Relative 10A", bpm: 112, key: "10A"),
        song("Same 10B", bpm: 112, key: "10B"),
        song("Boost 12B", bpm: 112, key: "12B"),
        song("Up 11B", bpm: 112, key: "11B"),
    ]

    @Test("Next: best fit first, scored from the base song into each")
    func nextOrder() {
        #expect(titles(Self.byKey, .next) == ["Same 10B", "Up 11B", "Relative 10A", "Boost 12B", "Drop 8B", "Clash 4B"])
    }

    @Test("Before: scored from each song into the base, so up two and down two swap places")
    func beforeOrder() {
        // 12B into 10B is down two (0.55); 8B into 10B is up two (0.62).
        let songs = [
            Self.song("Down 12B", bpm: 112, key: "12B"),
            Self.song("Same 10B", bpm: 112, key: "10B"),
            Self.song("Clash 4B", bpm: 112, key: "4B"),
            Self.song("Up 8B", bpm: 112, key: "8B"),
        ]
        #expect(titles(songs, .before) == ["Same 10B", "Up 8B", "Down 12B", "Clash 4B"])
        // The same songs after the base song go the other way round.
        #expect(titles(songs, .next) == ["Same 10B", "Down 12B", "Up 8B", "Clash 4B"])
    }

    @Test("The score is the web's compatScore, in the direction asked")
    func scoreIsCompatScore() {
        let other = Self.song("Other", bpm: 118, key: "11A")
        #expect(NextSongRanking.score(other, relativeTo: Self.base, direction: .next)
            == Camelot.compatScore(Self.base.effectiveKey, other.effectiveKey, 112, 118))
        #expect(NextSongRanking.score(other, relativeTo: Self.base, direction: .before)
            == Camelot.compatScore(other.effectiveKey, Self.base.effectiveKey, 118, 112))
    }

    @Test("Tempo outweighs key, as compatScore does: a near tempo in a worse key beats a far one in the same key")
    func tempoFirst() {
        let songs = [
            Self.song("Same key, 40% faster", bpm: 157, key: "10B"),
            Self.song("Boost key, same tempo", bpm: 112, key: "12B"),
        ]
        #expect(titles(songs, .next) == ["Boost key, same tempo", "Same key, 40% faster"])
    }

    @Test("Double and half time count as near: a 224 BPM song fits a 112 BPM base")
    func doubleTime() {
        let songs = [
            Self.song("Slower", bpm: 100, key: "10B"),
            Self.song("Double time", bpm: 224, key: "10B"),
        ]
        #expect(titles(songs, .next) == ["Double time", "Slower"])
    }

    @Test("The order doesn't depend on the order the songs come in")
    func inputOrderDoesntMatter() {
        let expected = titles(Self.byKey, .next)
        #expect(titles(Self.byKey.reversed(), .next) == expected)
        var generator = Seeded(seed: 7)
        #expect(titles(Self.byKey.shuffled(using: &generator), .next) == expected)
    }

    @Test("A song's own override wins over its estimate, as everywhere else")
    func overridesCount() {
        // 90 estimated, 112 by the user: the same tempo as the base.
        let overridden = Self.song("Overridden", bpm: 90, key: "10B", bpmOverride: 112)
        let near = Self.song("Near", bpm: 116, key: "10B")
        #expect(titles([near, overridden], .next) == ["Overridden", "Near"])
    }

    // MARK: - Exclusions

    @Test("The base song is never in its own list, even when it's in the songs given")
    func baseExcluded() {
        let songs = Self.byKey + [Self.base]
        let ranked = titles(songs, .next)
        #expect(!ranked.contains("Wasted"))
        #expect(ranked.count == Self.byKey.count)
    }

    @Test("Excluded IDs are left out, in both directions")
    func excludedIDs() {
        let excluded: Set<String> = ["am:Same 10B", "am:Clash 4B"]
        let expected = ["Up 11B", "Relative 10A", "Boost 12B", "Drop 8B"]
        #expect(titles(Self.byKey, .next, excluding: excluded) == expected)
        #expect(!titles(Self.byKey, .before, excluding: excluded).contains("Same 10B"))
        #expect(titles(Self.byKey, .before, excluding: excluded).count == 4)
    }

    @Test("Excluding everything, or giving no songs, gives nothing")
    func nothingLeft() {
        #expect(titles(Self.byKey, .next, excluding: Set(Self.byKey.map(\.id))).isEmpty)
        #expect(titles([], .next).isEmpty)
        #expect(titles([Self.base], .before).isEmpty)
    }

    // MARK: - Missing key or tempo

    @Test("A song missing its key or tempo comes after every song that has both, whatever the scores")
    func missingLast() {
        // compatScore gives "No tempo" 0.45 and "No key" 0.535, and this clash at a far tempo 0.006. It still
        // goes first: it has both.
        let songs = [
            Self.song("No data"),
            Self.song("No tempo, same key", key: "10B"),
            Self.song("No key, same tempo", bpm: 112),
            Self.song("Clash, far tempo", bpm: 150, key: "4B"),
        ]
        let farScore = NextSongRanking.score(songs[3], relativeTo: Self.base, direction: .next)
        let noTempoScore = NextSongRanking.score(songs[1], relativeTo: Self.base, direction: .next)
        #expect(farScore < noTempoScore)
        #expect(titles(songs, .next) == ["Clash, far tempo", "No key, same tempo", "No tempo, same key", "No data"])
        #expect(titles(songs, .before).first == "Clash, far tempo")
    }

    @Test("The songs missing a value still rank among themselves by what they have, then by title")
    func missingGroupOrder() {
        let songs = [
            Self.song("Zed", key: "10B"),
            Self.song("Bee", key: "10B"),
            Self.song("Nada"),
            Self.song("Ay", key: "4B"),
        ]
        // No tempo, so 0.45 times the key score: 10B is 0.45 (Bee and Zed tie, so by title), no key at all 0.1125,
        // a clash 0.054.
        #expect(titles(songs, .next) == ["Bee", "Zed", "Nada", "Ay"])
    }

    @Test("A tempo of zero counts as missing")
    func zeroTempo() {
        let songs = [
            Self.song("Zero tempo", bpm: 0, key: "10B"),
            Self.song("Far clash", bpm: 150, key: "4B"),
        ]
        #expect(!NextSongRanking.hasKeyAndTempo(songs[0]))
        #expect(titles(songs, .next) == ["Far clash", "Zero tempo"])
    }

    @Test("A base song with no key or tempo still ranks the rest, by what they share with it")
    func baseMissingValues() {
        let noKey = Self.song("Base, no key", bpm: 112)
        let songs = [
            Self.song("Far tempo", bpm: 140, key: "10B"),
            Self.song("Same tempo", bpm: 112, key: "3A"),
        ]
        #expect(titles(songs, from: noKey, .next) == ["Same tempo", "Far tempo"])
    }

    // MARK: - Ties

    @Test("Equal scores go by title, ignoring case and accents")
    func titleTies() {
        let songs = [
            Self.song("Zebra", bpm: 112, key: "10B"),
            Self.song("apple", bpm: 112, key: "10B"),
            Self.song("Álvaro", bpm: 112, key: "10B"),
        ]
        #expect(titles(songs, .next) == ["Álvaro", "apple", "Zebra"])
        #expect(titles(songs, .before) == ["Álvaro", "apple", "Zebra"])
    }

    @Test("Up one and down one score the same into the base song, so they go by title")
    func wheelNeighboursTie() {
        // 9B into 10B and 11B into 10B are both one step: 0.92.
        let songs = [Self.song("Zulu 9B", bpm: 112, key: "9B"), Self.song("Alpha 11B", bpm: 112, key: "11B")]
        #expect(titles(songs, .before) == ["Alpha 11B", "Zulu 9B"])
    }

    @Test("Songs with the same title go by artist, then ID, so the order never shuffles")
    func sameTitle() {
        let songs = [
            Self.song("Echo", artist: "Zed", bpm: 112, key: "10B", id: "am:3"),
            Self.song("Echo", artist: "Amy", bpm: 112, key: "10B", id: "am:2"),
            Self.song("Echo", artist: "Amy", bpm: 112, key: "10B", id: "am:1"),
        ]
        #expect(NextSongRanking.ranked(songs, relativeTo: Self.base, direction: .next).map(\.id) == ["am:1", "am:2", "am:3"])
        #expect(NextSongRanking.ranked(songs.reversed(), relativeTo: Self.base, direction: .next).map(\.id) == ["am:1", "am:2", "am:3"])
    }

    // MARK: - No base song

    @Test("With no base song the songs come in title order, none held back for missing values")
    func noBase() {
        let songs = [
            Self.song("Zed"),
            Self.song("alpha", bpm: 128, key: "8A"),
            Self.song("Mid", bpm: 90, key: "1A"),
        ]
        #expect(titles(songs, from: nil, .next) == ["alpha", "Mid", "Zed"])
        #expect(titles(songs, from: nil, .before, excluding: ["am:Mid"]) == ["alpha", "Zed"])
    }

    // MARK: - Size

    @Test("Ranking 5,000 songs is quick, even when none has a key or tempo yet")
    func bigLibraries() {
        let keys = ["1A", "5B", "8A", "10B", "12A"]
        let noData = (0..<5_000).map { Self.song("Song \($0 * 7 % 5_000) (feat. Guest)", artist: "Artist \($0 % 40)") }
        let mixed = (0..<5_000).map { index in
            Self.song(
                "Track \(index)", artist: "Artist \(index % 40)",
                bpm: index % 9 == 0 ? nil : 90 + Double(index % 70), key: index % 11 == 0 ? nil : keys[index % keys.count]
            )
        }
        let clock = ContinuousClock()
        var results: [[Song]] = []
        let elapsed = clock.measure {
            results.append(NextSongRanking.ranked(noData, relativeTo: Self.base, direction: .next))
            results.append(NextSongRanking.ranked(mixed, relativeTo: Self.base, direction: .before))
        }
        #expect(results[0].count == 5_000)
        #expect(results[1].count == 5_000)
        // All tied: the Library's title order, "Song 0" before "Song 1" before "Song 10", numbers as numbers.
        #expect(results[0].prefix(3).map(\.title) == ["Song 0 (feat. Guest)", "Song 1 (feat. Guest)", "Song 2 (feat. Guest)"])
        #expect(elapsed < .seconds(2), "ranking 10,000 songs took \(elapsed)")
    }

    // MARK: - Saved

    private static func transition(
        _ from: String, _ to: String, kind: TransitionKind = .transition, rating: Int = 0, deleted: Bool = false
    ) -> Transition {
        Transition(
            from: from, to: to, kind: kind, rating: Rating(rating),
            deletedAt: deleted ? Date(timeIntervalSince1970: 5) : nil
        )
    }

    private static let graph = TransitionGraph([
        transition("a", "b", rating: 3),
        transition("a", "c", kind: .mashup),
        transition("d", "a", rating: 5),
        transition("a", "e", deleted: true),
        transition("f", "a", kind: .mashup),
        transition("b", "g"),
    ])

    @Test("Next marks the songs the base song already has a transition into")
    func savedNext() {
        let saved = NextSongRanking.saved(in: Self.graph, relativeTo: "a", direction: .next)
        #expect(Set(saved.keys) == ["b"])
        #expect(saved["b"]?.from == "a" && saved["b"]?.to == "b")
        #expect(saved["b"]?.rating.value == 3)
    }

    @Test("Before marks the songs that already have a transition into the base song")
    func savedBefore() {
        let saved = NextSongRanking.saved(in: Self.graph, relativeTo: "a", direction: .before)
        #expect(Set(saved.keys) == ["d"])
        #expect(saved["d"]?.from == "d" && saved["d"]?.to == "a")
        #expect(saved["d"]?.rating.value == 5)
    }

    @Test("A mashup or a deleted transition doesn't make a song saved, and neither does the other direction")
    func savedIgnores() {
        let next = NextSongRanking.saved(in: Self.graph, relativeTo: "a", direction: .next)
        #expect(next["c"] == nil)
        #expect(next["e"] == nil)
        #expect(next["d"] == nil)
        let before = NextSongRanking.saved(in: Self.graph, relativeTo: "a", direction: .before)
        #expect(before["f"] == nil)
        #expect(before["b"] == nil)
    }

    @Test("A song with no transitions, or one the graph doesn't know, marks nothing")
    func savedNothing() {
        #expect(NextSongRanking.saved(in: Self.graph, relativeTo: "g", direction: .next).isEmpty)
        #expect(NextSongRanking.saved(in: Self.graph, relativeTo: "nobody", direction: .before).isEmpty)
        #expect(NextSongRanking.saved(in: TransitionGraph([]), relativeTo: "a", direction: .next).isEmpty)
    }
}

/// A fixed shuffle, so a failing order reproduces.
private struct Seeded: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed &+ 0x9E37_79B9_7F4A_7C15
    }

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
