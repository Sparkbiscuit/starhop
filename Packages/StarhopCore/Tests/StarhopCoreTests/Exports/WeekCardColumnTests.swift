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

    @Test func fourAndFiveLinesAt15PointKeepTheRoomAndTheBand() {
        // Two 45-character titles take four lines at 15 pt (the gate, 2026-12-02); five is the most.
        let descent15 = 15 * 0.2402
        for lines in 4...WeekCardColumn.bestMostLines {
            for details in [false, true] {
                let column = WeekCardColumn(
                    hasDetails: details, bestLines: lines, bestDescent: descent15, countCapHeight: countCap,
                    footerBaseline: footerBaseline, footerCapHeight: footerCap
                )
                let room = footerBaseline - footerCap - ((column.lastBestBaseline ?? 0) + descent15)
                #expect(abs(room - 24) < 0.001, "details \(details), \(lines) lines")
                // The band still has most of its height: its top is 24 pt under the dates' 126 pt baseline.
                #expect(column.bandBottom - 150 > 150, "details \(details), \(lines) lines")
                #expect(abs(column.bestBaseline - column.countBaseline - (details ? 48 : 26)) < 0.001)
            }
        }
    }

    @Test func theBestMixStepsDownTo15PointThenTakesUpToFiveLines() {
        // Three lines or fewer: 17 pt.
        #expect(WeekCardColumn.bestSize(largest: 17, smallest: 15) { _ in 3 } == 17)
        #expect(WeekCardColumn.bestSize(largest: 17, smallest: 15) { _ in 1 } == 17)
        // Four at 17, three at 16: 16 pt.
        #expect(WeekCardColumn.bestSize(largest: 17, smallest: 15) { $0 >= 17 ? 4 : 3 } == 16)
        // Four lines even at 15 pt: it stays at 15 and takes them, and five.
        #expect(WeekCardColumn.bestSize(largest: 17, smallest: 15) { $0 >= 16 ? 5 : 4 } == 15)
        #expect(WeekCardColumn.bestSize(largest: 17, smallest: 15) { _ in 5 } == 15)
        // Six at 15 pt: the line is left out whole.
        #expect(WeekCardColumn.bestSize(largest: 17, smallest: 15) { _ in 6 } == nil)
        // Never under 15 pt.
        var asked: [Double] = []
        _ = WeekCardColumn.bestSize(largest: 17, smallest: 15) { asked.append($0); return 9 }
        #expect(asked == [17, 16, 15])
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
