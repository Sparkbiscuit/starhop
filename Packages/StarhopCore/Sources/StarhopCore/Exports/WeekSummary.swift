import Foundation

/// A week of work in the library, for the week card (docs/design/week-card.md, What it counts): what was saved,
/// added and made in the seven days ending `now`, from the dates the library already records. Never a streak, a
/// goal or a total: a week, said plainly. The app supplies the words.
///
/// - **The week** is `now` less 7 × 24 hours, through `now`, so Monday's card isn't a one-day week.
/// - **Transitions saved:** live transitions created in the week (`createdAt`), ideas and mashups included, whose
///   two songs are both in the library (a transition that arrived by sync before its songs shows nowhere yet).
/// - **Tried:** of those, the ones tested or played now. The library doesn't record when a mix was tried, so a
///   mix saved in an older week never counts as tried this week.
/// - **Songs added** (`addedAt`) and **sets made** (`createdAt`; sets, not chains, as the Sets screen counts).
/// - **The best new mix:** the highest-rated transition saved this week, ties to the newest, when it's rated
///   `bestMinimum` points or more.
public struct WeekSummary: Sendable, Hashable {
    /// Seven days of 24 hours.
    public static let length: TimeInterval = 7 * 24 * 60 * 60
    /// The fewest points the best new mix can have.
    public static let bestMinimum = 3

    /// The week's first moment, `now` less `length`.
    public let start: Date
    public let now: Date
    /// The transitions saved this week, oldest first.
    public let saved: [Transition]
    /// How many of `saved` are tested or played now.
    public let tried: Int
    /// The songs added this week, by ID, oldest first.
    public let songsAdded: [String]
    /// How many sets were made this week.
    public let setsMade: Int
    /// The highest-rated transition saved this week, if one has `bestMinimum` points or more.
    public let best: Transition?

    public init(songs: [Song], transitions: [Transition], setlists: [Setlist], now: Date) {
        let start = now.addingTimeInterval(-Self.length)
        self.start = start
        self.now = now
        func inWeek(_ date: Date) -> Bool { date >= start && date <= now }
        let live = Set(songs.lazy.filter { !$0.isDeleted }.map(\.id))
        saved = transitions
            .filter { !$0.isDeleted && inWeek($0.createdAt) && live.contains($0.from) && live.contains($0.to) }
            .sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        tried = saved.count(where: { $0.status >= .tested })
        songsAdded = songs
            .filter { !$0.isDeleted && inWeek($0.addedAt) }
            .sorted { ($0.addedAt, $0.id) < ($1.addedAt, $1.id) }
            .map(\.id)
        setsMade = setlists.count(where: { !$0.isDeleted && $0.kind == .set && inWeek($0.createdAt) })
        best = saved
            .filter { $0.rating.value >= Self.bestMinimum }
            .max { ($0.rating, $0.createdAt, $0.id) < ($1.rating, $1.createdAt, $1.id) }
    }

    public var savedCount: Int { saved.count }

    /// Whether there's anything to share: the card is offered only when the week has a save.
    public var hasSave: Bool { !saved.isEmpty }

    /// Whether any of `transitions` counts as saved in the week ending `now` (`songIsLive` says whether a song is
    /// in the library), without the rest of the count: the menus' test for offering the card, which they ask on
    /// every redraw.
    public static func hasSave(in transitions: [Transition], now: Date, songIsLive: (String) -> Bool) -> Bool {
        let start = now.addingTimeInterval(-length)
        return transitions.contains {
            !$0.isDeleted && $0.createdAt >= start && $0.createdAt <= now && songIsLive($0.from) && songIsLive($0.to)
        }
    }

    /// The stars the week lights: the songs added this week, and both songs of every transition saved this week.
    public var litSongIDs: Set<String> {
        Set(songsAdded).union(saved.flatMap { [$0.from, $0.to] })
    }

    /// The week's first and last day as the card names them ("Nov 25 to Dec 1"): the day six days before `now`'s,
    /// and `now`'s own, in `calendar`.
    public static func days(endingAt now: Date, in calendar: Calendar) -> (first: Date, last: Date) {
        let today = calendar.startOfDay(for: now)
        return (calendar.date(byAdding: .day, value: -6, to: today) ?? today.addingTimeInterval(-6 * 86_400), today)
    }
}
