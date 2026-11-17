import Foundation
import Testing
@testable import StarhopSources

@Suite("djay history to suggested transitions")
struct DjayHistoryTests {
    static let t0 = Date(timeIntervalSinceReferenceDate: 815_000_000)

    /// A play `at` seconds into the session, on `deck`, of song `n`, `length` seconds long.
    static func play(_ n: Int, deck: Int?, at seconds: Double, length: Double? = 200, session: String = "s1", item: String? = nil) -> DjayPlay {
        DjayPlay(
            itemID: item ?? "\(session)-\(seconds)", sessionID: session, titleID: titleID(n), deck: deck,
            startTime: t0.addingTimeInterval(seconds), duration: length
        )
    }

    @Test("A real mix: different decks, A played a while, B in before A ended")
    func realMix() {
        let suggestions = DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0), Self.play(2, deck: 2, at: 150)])
        #expect(suggestions.count == 1)
        #expect(suggestions.first?.fromTitleID == titleID(1))
        #expect(suggestions.first?.toTitleID == titleID(2))
        #expect(suggestions.first?.sessionCount == 1)
        #expect(suggestions.first?.playCount == 1)
        #expect(suggestions.first?.lastPlayed == Self.t0.addingTimeInterval(150))
    }

    @Test("The same deck is a swap while browsing, not a mix")
    func sameDeck() {
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0), Self.play(2, deck: 1, at: 150)]).isEmpty)
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: nil, at: 0), Self.play(2, deck: 2, at: 150)]).isEmpty)
    }

    @Test("The same song twice isn't a transition")
    func sameSong() {
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0), Self.play(1, deck: 2, at: 150)]).isEmpty)
    }

    @Test("A must play 60 seconds or 30% of its length")
    func minimumPlay() {
        // 200 seconds long: 30% is 60, so 59 is short.
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0), Self.play(2, deck: 2, at: 59)]).isEmpty)
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0), Self.play(2, deck: 2, at: 60)]).count == 1)
        // 150 seconds long: 30% is 45, under a minute, and enough on its own.
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0, length: 150), Self.play(2, deck: 2, at: 45)]).count == 1)
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0, length: 150), Self.play(2, deck: 2, at: 44)]).isEmpty)
        // 400 seconds long: 60 seconds is enough, though it's only 15%.
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0, length: 400), Self.play(2, deck: 2, at: 60)]).count == 1)
    }

    @Test("B must come in before A's length is up")
    func gapUnderLength() {
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0), Self.play(2, deck: 2, at: 199)]).count == 1)
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0), Self.play(2, deck: 2, at: 200)]).isEmpty)
        #expect(DjayHistory.suggestions(from: [Self.play(1, deck: 1, at: 0), Self.play(2, deck: 2, at: 900)]).isEmpty)
    }

    @Test("Without A's length there's no suggestion, unless the library knows it")
    func unknownLength() {
        let plays = [Self.play(1, deck: 1, at: 0, length: nil), Self.play(2, deck: 2, at: 100)]
        #expect(DjayHistory.suggestions(from: plays).isEmpty)
        #expect(DjayHistory.suggestions(from: plays, durations: [titleID(1): 300]).count == 1)
    }

    @Test("Only the next play counts: a browse in between breaks the pair")
    func consecutiveOnly() {
        let plays = [
            Self.play(1, deck: 1, at: 0),
            Self.play(3, deck: 1, at: 100), // loaded over song 1, then song 2 came in against it
            Self.play(2, deck: 2, at: 170),
        ]
        let suggestions = DjayHistory.suggestions(from: plays)
        #expect(suggestions.map(\.fromTitleID) == [titleID(3)])
        #expect(suggestions.map(\.toTitleID) == [titleID(2)])
    }

    @Test("Plays are ordered by time, whatever order they arrive in, and never paired across sessions")
    func ordering() {
        let plays = [
            Self.play(2, deck: 2, at: 150, session: "a"),
            Self.play(1, deck: 1, at: 0, session: "a"),
            Self.play(3, deck: 1, at: 160, session: "b"),
        ]
        let suggestions = DjayHistory.suggestions(from: plays)
        #expect(suggestions.count == 1)
        #expect(suggestions.first?.toTitleID == titleID(2))
    }

    @Test("Ranked by sessions, then plays, then the most recent")
    func ranking() {
        var plays: [DjayPlay] = []
        // 1 then 2 in three sessions.
        for session in ["s1", "s2", "s3"] {
            plays += [Self.play(1, deck: 1, at: 0, session: session), Self.play(2, deck: 2, at: 100, session: session)]
        }
        // 3 then 4 four times, in one session.
        for round in 0..<4 {
            let base = 1000.0 * Double(round + 1)
            plays += [Self.play(3, deck: 1, at: base, session: "s4"), Self.play(4, deck: 2, at: base + 100, session: "s4")]
        }
        // 5 then 6 and 7 then 8 once each, 7 then 8 later.
        plays += [Self.play(5, deck: 1, at: 0, session: "s5"), Self.play(6, deck: 2, at: 100, session: "s5")]
        plays += [Self.play(7, deck: 1, at: 0, length: 600, session: "s6"), Self.play(8, deck: 2, at: 500, session: "s6")]

        let suggestions = DjayHistory.suggestions(from: plays)
        #expect(suggestions.map(\.fromTitleID) == [titleID(1), titleID(3), titleID(7), titleID(5)])
        #expect(suggestions[0].sessionCount == 3 && suggestions[0].playCount == 3)
        #expect(suggestions[1].sessionCount == 1 && suggestions[1].playCount == 4)
        #expect(suggestions[1].firstPlayed == Self.t0.addingTimeInterval(1100))
        #expect(suggestions[1].lastPlayed == Self.t0.addingTimeInterval(4100))
    }

    @Test("The rules can be tuned")
    func customRules() {
        let plays = [Self.play(1, deck: 1, at: 0), Self.play(2, deck: 2, at: 30)]
        #expect(DjayHistory.suggestions(from: plays).isEmpty)
        #expect(DjayHistory.suggestions(from: plays, rules: DjayHistoryRules(minimumPlay: 30, minimumShare: 1)).count == 1)
    }
}
