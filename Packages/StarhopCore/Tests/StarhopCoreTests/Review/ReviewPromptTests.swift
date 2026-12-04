import Foundation
import Testing
@testable import StarhopCore

/// When to ask for a rating (ReviewPromptPolicy): after a night with three transitions, the third saved, a set of
/// eight finished or Try Next opened on a third song; never in a first session, never with onboarding or a
/// purchase up, once for each version.
@Suite("Review prompt: when to ask")
struct ReviewPromptTests {
    let policy = ReviewPromptPolicy.standard
    let day: TimeInterval = 24 * 60 * 60
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// A person on their third day: opened on the first, again on the second (a new session), and now.
    func experienced(sessions: Int = 3, firstOpen: Date? = nil, asked version: String? = nil) -> ReviewPromptRecord {
        ReviewPromptRecord(firstOpen: firstOpen ?? start, sessions: sessions, lastAskedVersion: version)
    }

    var later: Date { start.addingTimeInterval(2 * day) }
    let night = ReviewMoment.boothNightEnded(transitionsPlayed: 4)

    // MARK: - The moments

    @Test("A night needs three transitions played; the third saved transition is the other moment")
    func moments() {
        #expect(!policy.qualifies(.boothNightEnded(transitionsPlayed: 0)))
        #expect(!policy.qualifies(.boothNightEnded(transitionsPlayed: 2)))
        #expect(policy.qualifies(.boothNightEnded(transitionsPlayed: 3)))
        #expect(policy.qualifies(.boothNightEnded(transitionsPlayed: 20)))
        #expect(!policy.qualifies(.transitionSaved(total: 1)))
        #expect(!policy.qualifies(.transitionSaved(total: 2)))
        #expect(policy.qualifies(.transitionSaved(total: 3)))
        // Past three still counts: a library that grew by import first meets the moment at a later save.
        #expect(policy.qualifies(.transitionSaved(total: 14)))
    }

    @Test("1.1.1: three saved transitions are enough, where 1.1 wanted ten")
    func threeSaved() {
        #expect(policy.minimumTransitionsSaved == 3)
        #expect(!policy.shouldAsk(at: .transitionSaved(total: 2), record: experienced(), appVersion: "1.1.1", now: later))
        #expect(policy.shouldAsk(at: .transitionSaved(total: 3), record: experienced(), appVersion: "1.1.1", now: later))
        #expect(policy.shouldAsk(at: .transitionSaved(total: 9), record: experienced(), appVersion: "1.1.1", now: later))
    }

    @Test("Someone who has been around, at a good moment, is asked")
    func asks() {
        #expect(policy.shouldAsk(at: night, record: experienced(), appVersion: "1.0", now: later))
        #expect(policy.shouldAsk(at: .transitionSaved(total: 10), record: experienced(), appVersion: "1.0", now: later))
        #expect(policy.shouldAsk(at: .setFinished(songs: 8), record: experienced(), appVersion: "1.0", now: later))
        #expect(policy.shouldAsk(at: .tryNextOpened(songs: 3), record: experienced(), appVersion: "1.0", now: later))
    }

    @Test("A weak moment isn't asked after, however long they've been around")
    func weakMoment() {
        #expect(!policy.shouldAsk(at: .boothNightEnded(transitionsPlayed: 2), record: experienced(), appVersion: "1.0", now: later))
        #expect(!policy.shouldAsk(at: .transitionSaved(total: 2), record: experienced(), appVersion: "1.0", now: later))
        #expect(!policy.shouldAsk(at: .setFinished(songs: 7), record: experienced(), appVersion: "1.0", now: later))
        #expect(!policy.shouldAsk(at: .tryNextOpened(songs: 2), record: experienced(), appVersion: "1.0", now: later))
    }

    // MARK: - A set finished

    @Test("A finished set needs eight songs: seven is a chain, not a set worth asking after")
    func setFinishedNeedsEight() {
        #expect(policy.minimumSetSongs == 8)
        #expect(!policy.qualifies(.setFinished(songs: 0)))
        #expect(!policy.qualifies(.setFinished(songs: 7)))
        #expect(policy.qualifies(.setFinished(songs: 8)))
        #expect(policy.qualifies(.setFinished(songs: 40)))
    }

    @Test("A finished set keeps every guard: not in a first session, not on the first day, not held, once a version")
    func setFinishedKeepsTheGuards() {
        let moment = ReviewMoment.setFinished(songs: 12)
        let firstSession = policy.becameActive(ReviewPromptRecord(), at: start, coldLaunch: true)
        #expect(!policy.shouldAsk(at: moment, record: firstSession, appVersion: "1.1.1", now: later))
        #expect(!policy.shouldAsk(at: moment, record: experienced(sessions: 2), appVersion: "1.1.1", now: start.addingTimeInterval(day - 60)))
        for blocker in ReviewBlocker.allCases {
            #expect(!policy.shouldAsk(at: moment, record: experienced(), appVersion: "1.1.1", now: later, blockers: [blocker]))
        }
        let asked = policy.asked(experienced(), appVersion: "1.1.1", at: later)
        #expect(!policy.shouldAsk(at: moment, record: asked, appVersion: "1.1.1", now: later.addingTimeInterval(day)))
        #expect(policy.shouldAsk(at: moment, record: experienced(), appVersion: "1.1.1", now: later))
    }

    // MARK: - A verdict on every pair

    /// A set of `count` songs, s0 to s(count - 1), in order.
    func set(_ count: Int, name: String = "Friday") -> Setlist {
        Setlist(name: name, items: (0..<count).map { SetItem(songID: "s\($0)") })
    }

    /// A transition from `from` into `to` with a rating and a status.
    func link(_ from: String, _ to: String, rating: Int = 0, status: TransitionStatus = .idea) -> Transition {
        Transition(from: from, to: to, rating: Rating(rating), status: status)
    }

    /// The saved transitions as the set page finds one for a pair.
    func finder(_ transitions: [Transition]) -> (String, String) -> Transition? {
        { from, to in transitions.first { $0.from == from && $0.to == to } }
    }

    @Test("A verdict is a rating, or Tested or Played; an idea or a pair only heard has none")
    func verdicts() {
        #expect(!PairVerdicts.isJudged(link("a", "b")))
        #expect(!PairVerdicts.isJudged(link("a", "b", status: .heard)))
        #expect(PairVerdicts.isJudged(link("a", "b", status: .tested)))
        #expect(PairVerdicts.isJudged(link("a", "b", status: .played)))
        #expect(PairVerdicts.isJudged(link("a", "b", rating: 3)))
        #expect(PairVerdicts.isJudged(link("a", "b", rating: 1, status: .heard)))
        #expect(PairVerdicts.isVerdict(status: .idea, rating: 2))
        #expect(!PairVerdicts.isVerdict(status: .heard, rating: 0))
    }

    @Test("The last pair of an eight-song set getting its verdict finishes the set")
    func lastPairFinishesTheSet() {
        let friday = set(8)
        var links = (0..<7).map { link("s\($0)", "s\($0 + 1)", rating: 4) }
        let songs = PairVerdicts.finishedSetSongs(holding: "s6", "s7", in: [friday], isLive: { _ in true }, saved: finder(links))
        #expect(songs == 8)
        #expect(policy.qualifies(.setFinished(songs: songs ?? 0)))

        // One pair still an idea: not finished.
        links[3] = link("s3", "s4")
        #expect(PairVerdicts.finishedSetSongs(holding: "s6", "s7", in: [friday], isLive: { _ in true }, saved: finder(links)) == nil)
        // Tested with no rating is a verdict too.
        links[3] = link("s3", "s4", status: .tested)
        #expect(PairVerdicts.finishedSetSongs(holding: "s6", "s7", in: [friday], isLive: { _ in true }, saved: finder(links)) == 8)
    }

    @Test("A pair with nothing saved has no verdict, so the set isn't finished")
    func unsavedPair() {
        let links = (0..<7).filter { $0 != 2 }.map { link("s\($0)", "s\($0 + 1)", rating: 3) }
        #expect(PairVerdicts.finishedSetSongs(holding: "s0", "s1", in: [set(8)], isLive: { _ in true }, saved: finder(links)) == nil)
    }

    @Test("Only a set holding the judged pair side by side counts, and a deleted set never does")
    func onlyTheSetsHoldingThePair() {
        let links = (0..<7).map { link("s\($0)", "s\($0 + 1)", rating: 4) }
        // The pair is in the set, but the other way round: not this pair.
        #expect(PairVerdicts.finishedSetSongs(holding: "s1", "s0", in: [set(8)], isLive: { _ in true }, saved: finder(links)) == nil)
        // Both songs are in the set, not side by side.
        #expect(PairVerdicts.finishedSetSongs(holding: "s0", "s2", in: [set(8)], isLive: { _ in true }, saved: finder(links)) == nil)
        var gone = set(8)
        gone.deletedAt = start
        #expect(PairVerdicts.finishedSetSongs(holding: "s0", "s1", in: [gone], isLive: { _ in true }, saved: finder(links)) == nil)
    }

    @Test("Songs gone from the library leave the set as its page shows it: their pairs close up")
    func goneSongs() {
        // s4 was deleted: the page shows s3 then s5, so that's the pair, and seven songs are left.
        var links = (0..<7).filter { $0 != 3 && $0 != 4 }.map { link("s\($0)", "s\($0 + 1)", rating: 4) }
        links.append(link("s3", "s5", rating: 2))
        let live: (String) -> Bool = { $0 != "s4" }
        let songs = PairVerdicts.finishedSetSongs(holding: "s3", "s5", in: [set(8)], isLive: live, saved: finder(links))
        #expect(songs == 7)
        #expect(!policy.qualifies(.setFinished(songs: songs ?? 0)), "seven songs left: short of a set worth asking after")
    }

    @Test("With the pair in two finished sets, the bigger one is the moment")
    func biggestSet() {
        let links = (0..<11).map { link("s\($0)", "s\($0 + 1)", rating: 4) }
        let songs = PairVerdicts.finishedSetSongs(
            holding: "s2", "s3", in: [set(5, name: "Short"), set(12, name: "Long")], isLive: { _ in true }, saved: finder(links)
        )
        #expect(songs == 12)
    }

    // MARK: - Try Next on three songs

    @Test("Try Next opened on three different songs is the moment; the same song again doesn't count twice")
    func tryNextOnThreeSongs() {
        var record = experienced()
        record = policy.openedTryNext(record, on: "glasshouse")
        record = policy.openedTryNext(record, on: "glasshouse")
        #expect(record.tryNextSongs == ["glasshouse"])
        #expect(!policy.shouldAsk(at: .tryNextOpened(songs: record.tryNextSongs.count), record: record, appVersion: "1.1.1", now: later))
        record = policy.openedTryNext(record, on: "low-orbit")
        #expect(!policy.shouldAsk(at: .tryNextOpened(songs: record.tryNextSongs.count), record: record, appVersion: "1.1.1", now: later))
        record = policy.openedTryNext(record, on: "tidewater")
        #expect(record.tryNextSongs == ["glasshouse", "low-orbit", "tidewater"])
        #expect(policy.shouldAsk(at: .tryNextOpened(songs: record.tryNextSongs.count), record: record, appVersion: "1.1.1", now: later))
    }

    @Test("The record keeps only as many songs as the moment needs, and no empty ID")
    func tryNextRecordStaysSmall() {
        var record = ReviewPromptRecord()
        for id in ["a", "b", "c", "d", "e", ""] { record = policy.openedTryNext(record, on: id) }
        #expect(record.tryNextSongs == ["a", "b", "c"])
        #expect(policy.qualifies(.tryNextOpened(songs: record.tryNextSongs.count)))
    }

    @Test("Try Next's songs count across sessions, as the record keeps them; the guards still hold")
    func tryNextAcrossSessions() {
        var record = policy.becameActive(ReviewPromptRecord(), at: start, coldLaunch: true)
        record = policy.openedTryNext(record, on: "a")
        record = policy.openedTryNext(record, on: "b")
        record = policy.openedTryNext(record, on: "c")
        #expect(!policy.shouldAsk(at: .tryNextOpened(songs: 3), record: record, appVersion: "1.1.1", now: start.addingTimeInterval(600)),
                "three songs in the first session: still the first session")
        record = policy.left(record, at: start.addingTimeInterval(3600))
        let data = try? JSONEncoder().encode(record)
        var back = data.flatMap { try? JSONDecoder().decode(ReviewPromptRecord.self, from: $0) } ?? ReviewPromptRecord()
        back = policy.becameActive(back, at: start.addingTimeInterval(day + 60), coldLaunch: true)
        #expect(back.tryNextSongs == ["a", "b", "c"])
        #expect(policy.shouldAsk(at: .tryNextOpened(songs: back.tryNextSongs.count), record: back, appVersion: "1.1.1", now: start.addingTimeInterval(day + 60)))
    }

    // MARK: - Never in a first session

    @Test("Never in a first session, whatever happens in it")
    func firstSession() {
        var record = policy.becameActive(ReviewPromptRecord(), at: start, coldLaunch: true)
        #expect(record.sessions == 1)
        // Three hours in, still the first session (it never went to the background): a great night.
        let evening = start.addingTimeInterval(3 * 60 * 60)
        #expect(!policy.shouldAsk(at: night, record: record, appVersion: "1.0", now: evening))
        // Even a day later, if it's still the one session (left open since).
        #expect(!policy.shouldAsk(at: night, record: record, appVersion: "1.0", now: start.addingTimeInterval(2 * day)))
        // A second window coming forward hours on is the same session.
        record = policy.becameActive(record, at: evening)
        #expect(record.sessions == 1)
    }

    @Test("A second session on the same day is still too early")
    func sameDay() {
        var record = policy.becameActive(ReviewPromptRecord(), at: start, coldLaunch: true)
        record = policy.left(record, at: start.addingTimeInterval(600))
        let back = start.addingTimeInterval(3 * 60 * 60)
        record = policy.becameActive(record, at: back, coldLaunch: false)
        #expect(record.sessions == 2)
        #expect(!policy.shouldAsk(at: night, record: record, appVersion: "1.0", now: back))
    }

    @Test("The first day must have passed: 23 hours is early, 24 is not")
    func firstDay() {
        let record = experienced(sessions: 2)
        #expect(!policy.shouldAsk(at: night, record: record, appVersion: "1.0", now: start.addingTimeInterval(day - 3600)))
        #expect(policy.shouldAsk(at: night, record: record, appVersion: "1.0", now: start.addingTimeInterval(day)))
    }

    @Test("Without a first open on record there's nothing to measure from, so no")
    func noFirstOpen() {
        let record = ReviewPromptRecord(firstOpen: nil, sessions: 5)
        #expect(!policy.shouldAsk(at: night, record: record, appVersion: "1.0", now: later))
    }

    // MARK: - Counting sessions

    @Test("Leaving for more than half an hour starts a new session; a short break doesn't")
    func sessions() {
        var record = policy.becameActive(ReviewPromptRecord(), at: start, coldLaunch: true)
        #expect(record.sessions == 1 && record.firstOpen == start)

        record = policy.left(record, at: start.addingTimeInterval(300))
        record = policy.becameActive(record, at: start.addingTimeInterval(300 + 29 * 60))
        #expect(record.sessions == 1, "29 minutes away is a short break")

        record = policy.left(record, at: start.addingTimeInterval(3600))
        record = policy.becameActive(record, at: start.addingTimeInterval(3600 + 31 * 60))
        #expect(record.sessions == 2, "31 minutes away is a new session")
        #expect(record.firstOpen == start, "the first open never moves")
    }

    @Test("A launch is a new session when the app never went to the background, and not when it just did")
    func coldLaunch() {
        // Closed from the front (or crashed): no exit on record.
        var record = ReviewPromptRecord(firstOpen: start, sessions: 1, lastLeft: nil)
        record = policy.becameActive(record, at: start.addingTimeInterval(day), coldLaunch: true)
        #expect(record.sessions == 2)

        // The system ended it in the background ten minutes ago, and it's opened again: the same session.
        let backgrounded = ReviewPromptRecord(firstOpen: start, sessions: 1, lastLeft: start.addingTimeInterval(1000))
        let reopened = policy.becameActive(backgrounded, at: start.addingTimeInterval(1600), coldLaunch: true)
        #expect(reopened.sessions == 1)
    }

    @Test("Coming forward clears the last exit, so a window that joins later is the same session")
    func windowJoins() {
        var record = policy.becameActive(ReviewPromptRecord(), at: start, coldLaunch: true)
        record = policy.left(record, at: start.addingTimeInterval(60))
        record = policy.becameActive(record, at: start.addingTimeInterval(120))
        #expect(record.lastLeft == nil)
        // Hours in the front, then another window: no exit since, so no new session.
        record = policy.becameActive(record, at: start.addingTimeInterval(5 * 60 * 60))
        #expect(record.sessions == 1)
    }

    // MARK: - In the way

    @Test("Onboarding or a purchase up: not now, for each on its own")
    func blockers() {
        for blocker in ReviewBlocker.allCases {
            #expect(!policy.shouldAsk(at: night, record: experienced(), appVersion: "1.0", now: later, blockers: [blocker]), "\(blocker)")
        }
        #expect(!policy.shouldAsk(at: night, record: experienced(), appVersion: "1.0", now: later, blockers: [.onboarding, .purchase]))
        #expect(policy.shouldAsk(at: night, record: experienced(), appVersion: "1.0", now: later, blockers: []))
    }

    // MARK: - Once for each version

    @Test("Once asked for a version, never again for it; a new version can ask")
    func oncePerVersion() {
        var record = experienced()
        #expect(policy.shouldAsk(at: night, record: record, appVersion: "1.0", now: later))
        record = policy.asked(record, appVersion: "1.0", at: later)
        #expect(record.lastAskedVersion == "1.0" && record.lastAskedAt == later)
        #expect(!policy.shouldAsk(at: night, record: record, appVersion: "1.0", now: later.addingTimeInterval(30 * day)))
        #expect(!policy.shouldAsk(at: .transitionSaved(total: 40), record: record, appVersion: "1.0", now: later.addingTimeInterval(90 * day)))
        #expect(policy.shouldAsk(at: night, record: record, appVersion: "1.1", now: later.addingTimeInterval(30 * day)))
    }

    @Test("A build number alone isn't a version: the marketing version is what's compared")
    func buildsOfOneVersion() {
        let record = policy.asked(experienced(), appVersion: "1.0", at: later)
        #expect(!policy.shouldAsk(at: night, record: record, appVersion: "1.0", now: later.addingTimeInterval(day)))
    }

    // MARK: - The record

    @Test("The record survives being written and read back")
    func codable() throws {
        let record = ReviewPromptRecord(
            firstOpen: start, sessions: 4, lastLeft: start.addingTimeInterval(9), lastAskedVersion: "1.0", lastAskedAt: later
        )
        let data = try JSONEncoder().encode(record)
        #expect(try JSONDecoder().decode(ReviewPromptRecord.self, from: data) == record)
        let withSongs = ReviewPromptRecord(firstOpen: start, sessions: 2, tryNextSongs: ["a", "b"])
        #expect(try JSONDecoder().decode(ReviewPromptRecord.self, from: JSONEncoder().encode(withSongs)) == withSongs)
    }

    @Test("A record 1.1 wrote, with no Try Next songs, still reads: its sessions and first open survive the update")
    func oldRecordReads() throws {
        let old = try JSONEncoder().encode(OldRecord(firstOpen: start, sessions: 4, lastAskedVersion: "1.0"))
        let read = try JSONDecoder().decode(ReviewPromptRecord.self, from: old)
        #expect(read.firstOpen == start && read.sessions == 4 && read.lastAskedVersion == "1.0")
        #expect(read.tryNextSongs.isEmpty)
    }

    /// The record as 1.1 kept it.
    struct OldRecord: Codable {
        var firstOpen: Date?
        var sessions: Int
        var lastLeft: Date?
        var lastAskedVersion: String?
        var lastAskedAt: Date?
    }

    @Test("A person's whole first week: asked once, on the second day, at the first night worth it")
    func firstWeek() {
        var record = ReviewPromptRecord()
        var asks = 0
        func session(at date: Date, moments: [ReviewMoment]) {
            record = policy.becameActive(record, at: date, coldLaunch: true)
            for moment in moments where policy.shouldAsk(at: moment, record: record, appVersion: "1.0", now: date) {
                record = policy.asked(record, appVersion: "1.0", at: date)
                asks += 1
            }
            record = policy.left(record, at: date.addingTimeInterval(3600))
        }
        session(at: start, moments: [.transitionSaved(total: 12), .boothNightEnded(transitionsPlayed: 6)])
        #expect(asks == 0, "day one: a lot of good moments, none of them asked after")
        session(at: start.addingTimeInterval(day + 60), moments: [.boothNightEnded(transitionsPlayed: 1), .boothNightEnded(transitionsPlayed: 5)])
        #expect(asks == 1, "day two: the night with five")
        session(at: start.addingTimeInterval(3 * day), moments: [.boothNightEnded(transitionsPlayed: 8), .transitionSaved(total: 30)])
        #expect(asks == 1, "never twice for one version")
    }
}
