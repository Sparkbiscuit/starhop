import Foundation
import Testing
@testable import StarhopCore

/// When the catalog backfill asks again about songs it couldn't ask (CatalogBackfillQueue).
@Suite("Backfill attempts: a failed lookup is retried when conditions change or on a short timer, never in a loop")
struct BackfillAttemptsTests {
    /// A run that asks `ids` and finds every ask failed.
    private func failedRun(_ attempts: inout BackfillAttempts, _ ids: [String]) {
        attempts.asking(ids)
        for id in ids { attempts.couldNotAsk(id) }
        attempts.runEnded()
    }

    @Test("A song that was asked, found or not, isn't asked again; one that failed waits")
    func askedOnce() {
        var attempts = BackfillAttempts()
        attempts.asking(["a", "b", "c"])
        attempts.answered("a")
        attempts.couldNotAsk("b")
        attempts.answered("c")
        #expect(attempts.wasAsked("a") && attempts.wasAsked("b") && attempts.wasAsked("c"))
        #expect(attempts.unanswered == ["b"])
        #expect(!attempts.wasAsked("d"))
    }

    @Test("A failed song is asked again once the conditions change, and the others stay done")
    func conditionsChangedFreesFailures() {
        var attempts = BackfillAttempts()
        attempts.asking(["a", "b"])
        attempts.answered("a")
        attempts.couldNotAsk("b")
        let result1 = attempts.conditionsChanged()
        #expect(result1)
        #expect(!attempts.wasAsked("b"))
        #expect(attempts.wasAsked("a"))
        #expect(attempts.unanswered.isEmpty)
        // Nothing left to free the next time.
        let result2 = attempts.conditionsChanged()
        #expect(!result2)
    }

    @Test("The timer frees them too, one round at a time, up to its limit, and then stops")
    func timerStops() {
        var attempts = BackfillAttempts()
        failedRun(&attempts, ["a", "b"])
        var rounds = 0
        while attempts.wantsTimer {
            let result3 = attempts.timerFired()
            #expect(result3)
            rounds += 1
            // Every round the songs fail again: a permanent failure.
            failedRun(&attempts, ["a", "b"])
            #expect(rounds <= BackfillAttempts.timerRetryLimit)
        }
        #expect(rounds == BackfillAttempts.timerRetryLimit)
        // The limit holds: the timer frees nothing more and wants no more time.
        #expect(!attempts.wantsTimer)
        let result4 = attempts.timerFired()
        #expect(!result4)
        #expect(attempts.wasAsked("a"))
        #expect(attempts.unanswered == ["a", "b"])
    }

    @Test("After the timer gives up, a change in the conditions starts it again, and only a change does")
    func changeRestartsTheTimer() {
        var attempts = BackfillAttempts()
        failedRun(&attempts, ["a"])
        for _ in 0..<BackfillAttempts.timerRetryLimit {
            attempts.timerFired()
            failedRun(&attempts, ["a"])
        }
        #expect(!attempts.wantsTimer)
        let result5 = attempts.conditionsChanged()
        #expect(result5)
        failedRun(&attempts, ["a"])
        #expect(attempts.wantsTimer)
        #expect(attempts.timerRounds == 0)
    }

    @Test("A round where everything answers starts the count over")
    func successResetsTheCount() {
        var attempts = BackfillAttempts()
        failedRun(&attempts, ["a", "b"])
        attempts.timerFired()
        // This time both answer.
        attempts.asking(["a", "b"])
        attempts.answered("a")
        attempts.answered("b")
        attempts.runEnded()
        #expect(attempts.timerRounds == 0)
        #expect(!attempts.wantsTimer)
        failedRun(&attempts, ["c"])
        #expect(attempts.wantsTimer)
    }

    @Test("Songs that no longer want anything stop being waited for")
    func forgetsFilledSongs() {
        var attempts = BackfillAttempts()
        failedRun(&attempts, ["a", "b"])
        attempts.keepUnanswered(among: ["b", "z"])
        #expect(attempts.unanswered == ["b"])
        attempts.keepUnanswered(among: [])
        #expect(!attempts.wantsTimer)
        let result6 = attempts.timerFired()
        #expect(!result6)
    }

    @Test("A failed ask that later answers is no longer unanswered")
    func laterAnswerClearsIt() {
        var attempts = BackfillAttempts()
        attempts.asking(["a"])
        attempts.couldNotAsk("a")
        attempts.answered("a")
        #expect(attempts.unanswered.isEmpty)
        let result7 = attempts.conditionsChanged()
        #expect(!result7)
    }
}
