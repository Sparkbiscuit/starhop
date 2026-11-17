import Foundation

/// The Song Picker's order with nothing typed (docs/design/m1-screens.md, Adding a transition): every
/// song but the one in question, best fit first, as the web's `LinkPicker` orders its crate.
///
/// The fit is `Camelot.compatScore`, tempo first (within about 8%, allowing double and half time), then
/// key. It's asked in the direction the transition runs: for a song that comes **next**, from the base song
/// into it; for one that comes **before**, from it into the base song. The two differ, since a key move
/// isn't the same both ways (up two on the wheel scores 0.62, down two 0.55).
///
/// A song missing its key or its tempo goes after every song that has both, whatever its score: the web's
/// score gives a song with no tempo and the right key 0.45, which would otherwise rank above a song that
/// has both and clashes. Inside each of the two groups the order is the score, best first, then the
/// Library's title order (title, artist, ID), so the list never shuffles between launches.
///
/// With no base song (an empty set, a song deleted while the picker was open) there's nothing to fit
/// against, so the songs come in the Library's title order.
///
/// It returns values only; the picker draws them.
public enum NextSongRanking {
    /// Which side of the base song the picked song goes on.
    public enum Direction: Sendable, Hashable {
        /// The picked song follows the base song: scored from the base into it.
        case next
        /// The picked song leads into the base song: scored from it into the base.
        case before
    }

    /// How well `song` fits beside `base` in `direction`, 0 to 1 (`Camelot.compatScore`).
    public static func score(_ song: Song, relativeTo base: Song, direction: Direction) -> Double {
        switch direction {
        case .next:
            Camelot.compatScore(base.effectiveKey, song.effectiveKey, base.effectiveBPM, song.effectiveBPM)
        case .before:
            Camelot.compatScore(song.effectiveKey, base.effectiveKey, song.effectiveBPM, base.effectiveBPM)
        }
    }

    /// True when `song` has a key and a tempo, so its score means something.
    public static func hasKeyAndTempo(_ song: Song) -> Bool {
        guard song.effectiveKey != nil, let bpm = song.effectiveBPM else { return false }
        return bpm > 0 && !bpm.isNaN
    }

    /// `songs` best fit first, without the base song and without `excluded`.
    public static func ranked(
        _ songs: [Song], relativeTo base: Song?, direction: Direction, excluding excluded: Set<String> = []
    ) -> [Song] {
        let candidates = songs.filter { $0.id != base?.id && !excluded.contains($0.id) }
        // The Library's title order (title, artist, ID), with each song's names folded once and only when a
        // tie needs them: a library with no keys or tempos yet ties on every song.
        var names: [String: LibraryOrder.SortKey] = [:]
        func titleFirst(_ a: Song, _ b: Song) -> Bool {
            func key(_ song: Song) -> LibraryOrder.SortKey {
                if let known = names[song.id] { return known }
                let made = LibraryOrder.SortKey(song, links: 0)
                names[song.id] = made
                return made
            }
            let (ka, kb) = (key(a), key(b))
            for result in [LibraryOrder.compareText(ka.title, kb.title), LibraryOrder.compareText(ka.artists, kb.artists)]
            where result != .orderedSame {
                return result == .orderedAscending
            }
            return a.id < b.id
        }
        guard let base else {
            return candidates.sorted(by: titleFirst)
        }
        let scored = candidates.map { song in
            Scored(song: song, isComplete: hasKeyAndTempo(song), score: score(song, relativeTo: base, direction: direction))
        }
        return scored
            .sorted { a, b in
                if a.isComplete != b.isComplete { return a.isComplete }
                if a.score != b.score { return a.score > b.score }
                return titleFirst(a.song, b.song)
            }
            .map(\.song)
    }

    private struct Scored {
        let song: Song
        let isComplete: Bool
        let score: Double
    }

    /// The saved transitions that run the picker's way, by the other song's ID: for `.next`, the base song's
    /// transitions out, keyed by where they go; for `.before`, its transitions in, keyed by where they come
    /// from. Those are the songs the picker marks "Saved", and picking one opens that transition rather than
    /// making another.
    ///
    /// Only plain transitions count. A mashup between the pair is a different transition (its ID differs),
    /// so a song joined to the base song by one alone isn't saved in this direction. The graph's edges are
    /// best first, so a pair with two transitions out would keep the better; there's one a pair in practice,
    /// since a transition's ID comes from its two songs.
    public static func saved(in graph: TransitionGraph, relativeTo baseID: String, direction: Direction) -> [String: Transition] {
        var saved: [String: Transition] = [:]
        switch direction {
        case .next:
            for edge in graph.outEdges(baseID) where edge.transition.kind == .transition && saved[edge.to] == nil {
                saved[edge.to] = edge.transition
            }
        case .before:
            for edge in graph.inEdges(baseID) where edge.transition.kind == .transition && saved[edge.from] == nil {
                saved[edge.from] = edge.transition
            }
        }
        return saved
    }
}
