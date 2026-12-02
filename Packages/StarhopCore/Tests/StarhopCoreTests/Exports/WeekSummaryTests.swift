import Foundation
import Testing
@testable import StarhopCore

@Suite("Week summary")
struct WeekSummaryTests {
    /// Monday Dec 1 2026, 21:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_796_158_800)
    private let hour: TimeInterval = 3600

    private func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * hour) }

    private func song(_ id: String, added: Date, deleted: Bool = false) -> Song {
        Song(id: id, title: id.capitalized, artist: "Artist", addedAt: added, deletedAt: deleted ? added : nil)
    }

    private func mix(
        _ from: String, _ to: String, made: Date, status: TransitionStatus = .idea, rating: Rating = .unrated,
        deleted: Bool = false
    ) -> Transition {
        Transition(from: from, to: to, rating: rating, status: status, createdAt: made, deletedAt: deleted ? made : nil)
    }

    private var oldSongs: [Song] {
        ["a", "b", "c", "d", "e"].map { song($0, added: ago(24 * 30)) }
    }

    @Test func theWeekIsSevenTimesTwentyFourHoursEndingNow() {
        let transitions = [
            mix("a", "b", made: ago(168)), // exactly seven days ago: in
            mix("b", "c", made: ago(168.001)), // a moment before: out
            mix("c", "d", made: now), // now: in
            mix("d", "e", made: now.addingTimeInterval(60)), // after now: out
        ]
        let songs = oldSongs + [song("f", added: ago(168)), song("g", added: ago(169))]
        let sets = [
            Setlist(name: "In", createdAt: ago(167)),
            Setlist(name: "Out", createdAt: ago(169)),
        ]
        let week = WeekSummary(songs: songs, transitions: transitions, setlists: sets, now: now)
        #expect(week.start == ago(168))
        #expect(week.saved.map(\.from) == ["a", "c"])
        #expect(week.songsAdded == ["f"])
        #expect(week.setsMade == 1)
        #expect(WeekSummary.hasSave(in: transitions, now: now) { _ in true })
        #expect(!WeekSummary.hasSave(in: [transitions[1], transitions[3]], now: now) { _ in true })
    }

    @Test func theDaysAreTheSevenEndingToday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let days = WeekSummary.days(endingAt: now, in: calendar)
        let format = Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day()
        #expect(days.first.formatted(format) == "2026-11-25")
        #expect(days.last.formatted(format) == "2026-12-01")
    }

    @Test func aWeekWithNothingHasNothingToShare() {
        let transitions = [mix("a", "b", made: ago(24 * 9), status: .played, rating: 5)]
        let sets = [Setlist(name: "Old", createdAt: ago(24 * 8))]
        let week = WeekSummary(songs: oldSongs, transitions: transitions, setlists: sets, now: now)
        #expect(!week.hasSave)
        #expect(week.savedCount == 0)
        #expect(week.tried == 0)
        #expect(week.songsAdded.isEmpty)
        #expect(week.setsMade == 0)
        #expect(week.best == nil)
        #expect(week.litSongIDs.isEmpty)
        #expect(!WeekSummary.hasSave(in: transitions, now: now) { _ in true })
        let empty = WeekSummary(songs: [], transitions: [], setlists: [], now: now)
        #expect(!empty.hasSave)
    }

    @Test func songsAndSetsAloneAreNoSave() {
        let songs = oldSongs + [song("new", added: ago(2))]
        let week = WeekSummary(songs: songs, transitions: [], setlists: [Setlist(name: "Friday", createdAt: ago(3))], now: now)
        #expect(!week.hasSave)
        #expect(week.songsAdded == ["new"])
        #expect(week.setsMade == 1)
    }

    @Test func savedCountsIdeasAndTriedCountsTheStatusNow() {
        let transitions = [
            mix("a", "b", made: ago(1), status: .idea),
            mix("b", "c", made: ago(2), status: .heard),
            mix("c", "d", made: ago(3), status: .tested),
            mix("d", "e", made: ago(4), status: .played),
            // Tried this week, but saved in an older one: never this week's.
            mix("e", "a", made: ago(24 * 10), status: .played),
            // Deleted, and one whose song isn't in the library (yet): neither counts.
            mix("a", "c", made: ago(5), status: .played, deleted: true),
            mix("a", "ghost", made: ago(6), status: .played),
        ]
        let week = WeekSummary(songs: oldSongs, transitions: transitions, setlists: [], now: now)
        #expect(week.savedCount == 4)
        #expect(week.tried == 2)
        #expect(week.saved.map(\.from) == ["d", "c", "b", "a"])
        #expect(week.litSongIDs == ["a", "b", "c", "d", "e"])
        #expect(!WeekSummary.hasSave(in: [transitions[6]], now: now) { $0 != "ghost" })
    }

    @Test func deletedSongsAndChainsDontCount() {
        let songs = oldSongs + [song("gone", added: ago(1), deleted: true), song("kept", added: ago(1))]
        let sets = [
            Setlist(kind: .set, name: "Set", createdAt: ago(1)),
            Setlist(kind: .chain, name: "Chain", createdAt: ago(1)),
            Setlist(kind: .set, name: "Deleted", createdAt: ago(1), deletedAt: ago(1)),
        ]
        let week = WeekSummary(songs: songs, transitions: [], setlists: sets, now: now)
        #expect(week.songsAdded == ["kept"])
        #expect(week.setsMade == 1)
    }

    @Test func theBestNewMixIsTheHighestRatedTiesToTheNewest() {
        let transitions = [
            mix("a", "b", made: ago(30), status: .played, rating: 4),
            mix("b", "c", made: ago(20), status: .tested, rating: 4),
            mix("c", "d", made: ago(10), status: .played, rating: 3),
            // Rated higher, but saved last week.
            mix("d", "e", made: ago(24 * 8), status: .played, rating: 5),
        ]
        let week = WeekSummary(songs: oldSongs, transitions: transitions, setlists: [], now: now)
        #expect(week.best?.from == "b")
        #expect(week.best?.to == "c")
    }

    @Test func theBestNewMixNeedsThreePoints() {
        let two = [
            mix("a", "b", made: ago(3), status: .played, rating: 2),
            mix("b", "c", made: ago(2), status: .idea, rating: 0),
        ]
        #expect(WeekSummary(songs: oldSongs, transitions: two, setlists: [], now: now).best == nil)
        // An idea rated three points can be the best: the rating is the rating.
        let three = two + [mix("c", "d", made: ago(1), status: .idea, rating: 3)]
        #expect(WeekSummary(songs: oldSongs, transitions: three, setlists: [], now: now).best?.from == "c")
    }

    @Test func aFirstWeekLightsEverything() {
        let songs = ["a", "b", "c", "d"].map { song($0, added: ago(5)) }
        let transitions = [
            mix("a", "b", made: ago(4), status: .played, rating: 5),
            mix("b", "c", made: ago(3), status: .idea),
        ]
        let week = WeekSummary(songs: songs, transitions: transitions, setlists: [], now: now)
        #expect(week.litSongIDs == ["a", "b", "c", "d"])
        #expect(week.songsAdded.count == 4)
        #expect(week.tried == 1)
        #expect(week.best?.rating == 5)
    }
}
