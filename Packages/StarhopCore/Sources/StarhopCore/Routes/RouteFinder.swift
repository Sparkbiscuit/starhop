/// Suggests a way to hop between any two songs through songs in the library: a route of songs, each hop
/// scored with the reasons behind the score.
///
/// - **Harmony, tempo, energy and saved transitions** score each hop (`RouteScoring`). The key relation
///   and tempo relation are the Camelot ones the rest of the app uses, so half and double time count. A
///   song with no key or tempo can be used, and scores lower for it.
/// - **A route never repeats a song,** and never passes through a song that's been deleted.
/// - **The seed shakes the choices a little,** like a temperature, so asking again with the next seed gives
///   another good route. The same seed on the same library gives the same routes, whatever order the songs
///   arrive in. A route is only ever returned if it's good and close to the best one the search found; the
///   seed can pick among good routes, never into a bad one.
/// - **The hop count** is the number of steps: two for one song in between. With `hops` nil it's the
///   shortest length that has good routes, starting at two (one song in between, since a pair that already
///   mixes needs no route) and going up to `autoMaxHops`; when no length is good, the best routes found.
///   With a range, the best routes of any length in it, and a range of one number pins the length.
///
/// It returns values only (`Route`); the Star Map draws them and the app writes the reasons in words.
public enum RouteFinder {
    /// The longest route asked for, in hops.
    public static let maxHops = 10
    /// The longest route the automatic hop count tries.
    public static let autoMaxHops = 6

    /// Up to `count` distinct routes from `fromID` to `toID`. The first is the suggestion (usually the best
    /// there is, by the seed sometimes another good one) and the rest are alternatives, in the order drawn;
    /// each route's `score` says how they compare. With `hops` nil, shorter routes come before longer ones.
    /// Fewer come back when the library has fewer good ones, and none when either song is missing or
    /// deleted, the songs are the same, or the library has no room for the hop count asked.
    ///
    /// - Parameters:
    ///   - songs: The library. Deleted songs are ignored.
    ///   - transitions: Saved transitions; a tombstoned one is ignored.
    ///   - hops: How many hops, as a range (`3...3` for exactly three); nil lets the search choose.
    ///   - seed: The same seed gives the same routes; step it for another set.
    public static func routes(
        from fromID: String, to toID: String, songs: [Song], transitions: [Transition],
        hops: ClosedRange<Int>? = nil, seed: UInt64, count: Int = 3
    ) -> [Route] {
        guard count > 0, let search = RouteSearch(from: fromID, to: toID, songs: songs, transitions: transitions, seed: seed) else {
            return []
        }
        // A route of `k` hops passes through `k - 1` songs, all different.
        let roomForHops = search.middles.count + 1
        var chosen: [RouteSearch.Candidate] = []

        if let hops {
            let low = max(1, hops.lowerBound)
            let high = min(hops.upperBound, maxHops, roomForHops)
            guard low <= high else { return [] }
            var pool: [RouteSearch.Candidate] = []
            for length in low...high {
                pool += search.candidates(hops: length)
            }
            chosen = search.pick(pool, count: count)
        } else {
            let high = min(autoMaxHops, roomForHops)
            guard high >= 2 else { return [] }
            var everything: [RouteSearch.Candidate] = []
            for length in 2...high {
                let found = search.candidates(hops: length)
                everything += found
                chosen += search.pick(found.filter(\.isGood), count: count - chosen.count)
                if chosen.count >= count { break }
            }
            // No length has a good route: the best there is, shortest first.
            if chosen.isEmpty, let top = everything.map(\.score).max() {
                for length in 2...high where chosen.count < count {
                    let group = everything.filter { $0.path.count == length + 1 && $0.score >= top - RouteSearch.margin }
                    chosen += search.pick(group, count: count - chosen.count)
                }
            }
        }
        return chosen.map(search.route)
    }
}
