import Testing
@testable import StarhopCore

@Suite("Week card column")
struct WeekCardColumnTests {
    /// SF Pro's capitals and descenders, as the card measures them: the count at 34 pt, the best new mix at 17 and
    /// "Made with" at 14 on its 536 pt baseline.
    private let countCap = 34 * 0.7046
    private let bestDescent = 17 * 0.2402
    private let footerBaseline = 536.0
    private let footerCap = 14 * 0.7046

    private func column(details: Bool, lines: Int) -> WeekCardColumn {
        WeekCardColumn(
            hasDetails: details, bestLines: lines, bestDescent: bestDescent, countCapHeight: countCap,
            footerBaseline: footerBaseline, footerCapHeight: footerCap
        )
    }

    /// The room between the bottom of the best new mix's last line and "Made with"'s capitals.
    private func room(_ column: WeekCardColumn) -> Double {
        footerBaseline - footerCap - ((column.lastBestBaseline ?? 0) + bestDescent)
    }

    @Test func aTypicalWeekSitsWhereTheSpecPutsIt() {
        // "Best new mix: Tidewater into" / "Glasshouse ★" under "5 tried · 8 new songs · 1 set".
        let typical = column(details: true, lines: 2)
        #expect(typical.lift == 0)
        #expect(typical.countBaseline == 420)
        #expect(typical.detailsBaseline == 446)
        #expect(typical.bestBaseline == 468)
        #expect(typical.lastBestBaseline == 490)
        #expect(abs(typical.bandBottom - (420 - countCap - 24)) < 0.001)
        #expect(room(typical) >= 24)
    }

    @Test func threeLinesKeep24PointsAboveTheFooterByRaisingTheCount() {
        // The long-title demo: three lines under what else ran to 14 pt from "Made with"'s baseline.
        let long = column(details: true, lines: 3)
        #expect(abs(room(long) - 24) < 0.001)
        #expect(long.lift > 0)
        #expect(abs(long.countBaseline - (420 - long.lift)) < 0.001)
        // The column rises whole: its gaps are the spec's.
        #expect(abs(long.detailsBaseline - long.countBaseline - 26) < 0.001)
        #expect(abs(long.bestBaseline - long.detailsBaseline - 22) < 0.001)
        #expect(abs((long.lastBestBaseline ?? 0) - long.bestBaseline - 44) < 0.001)
        // The band's bottom rises with the count; its top and the footer are the caller's and don't move.
        let typical = column(details: true, lines: 2)
        #expect(abs(typical.bandBottom - long.bandBottom - long.lift) < 0.001)
        #expect(abs(long.bandBottom - (long.countBaseline - countCap - 24)) < 0.001)
    }

    @Test func everyShapeKeepsTheRoom() {
        for details in [false, true] {
            for lines in 1...WeekCardColumn.bestLineLimit {
                #expect(room(column(details: details, lines: lines)) >= 24 - 0.001, "details \(details), \(lines) lines")
            }
        }
    }

    @Test func withoutWhatElseTheBestMixTakesItsPlace() {
        let first = column(details: false, lines: 3)
        #expect(first.lift == 0)
        #expect(first.bestBaseline == 446)
        #expect(first.lastBestBaseline == 490)
    }

    @Test func aQuietWeekHasNoBestMixAndNoLift() {
        let quiet = column(details: false, lines: 0)
        #expect(quiet.lift == 0)
        #expect(quiet.countBaseline == 420)
        #expect(quiet.lastBestBaseline == nil)
    }
}
