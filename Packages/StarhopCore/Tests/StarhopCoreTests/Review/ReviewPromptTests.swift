import Foundation
import Testing
@testable import StarhopCore

/// When to ask for a rating (ReviewPromptPolicy): after a night with three transitions or the tenth saved, never
/// in a first session, never with onboarding or a purchase up, once for each version.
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

    @Test("A night needs three transitions played; the tenth saved transition is the other moment")
    func moments() {
        #expect(!policy.qualifies(.boothNightEnded(transitionsPlayed: 0)))
        #expect(!policy.qualifies(.boothNightEnded(transitionsPlayed: 2)))
        #expect(policy.qualifies(.boothNightEnded(transitionsPlayed: 3)))
        #expect(policy.qualifies(.boothNightEnded(transitionsPlayed: 20)))
        #expect(!policy.qualifies(.transitionSaved(total: 1)))
        #expect(!policy.qualifies(.transitionSaved(total: 9)))
        #expect(policy.qualifies(.transitionSaved(total: 10)))
        // Past ten still counts: a library that grew by import first meets the moment at a later save.
        #expect(policy.qualifies(.transitionSaved(total: 14)))
    }

    @Test("Someone who has been around, at a good moment, is asked")
    func asks() {
        #expect(policy.shouldAsk(at: night, record: experienced(), appVersion: "1.0", now: later))
        #expect(policy.shouldAsk(at: .transitionSaved(total: 10), record: experienced(), appVersion: "1.0", now: later))
    }

    @Test("A weak moment isn't asked after, however long they've been around")
    func weakMoment() {
        #expect(!policy.shouldAsk(at: .boothNightEnded(transitionsPlayed: 2), record: experienced(), appVersion: "1.0", now: later))
        #expect(!policy.shouldAsk(at: .transitionSaved(total: 9), record: experienced(), appVersion: "1.0", now: later))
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
