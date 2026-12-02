import Testing
import StarhopCore

/// The share card's own type, never "…" (docs/design/share-card.md, The title and The list). Type here is a fixed
/// width a character, as the card measures it.
@Suite("Share card type")
struct ShareCardTypeTests {
    /// The title at 24 pt bold: about 13 pt a character, so a 316 pt line holds 24.
    static func title(_ text: String) -> Double { Double(text.count) * 13 }

    static let remix = "Riverbank Strobe (Tide Index Extended Remix)"

    @Test func aShortTitleIsOneLine() {
        #expect(ShareCardType.title("Copper Sun to Low Orbit", destination: "Low Orbit", width: 316, limit: 3, measure: Self.title)
            == ["Copper Sun to Low Orbit"])
    }

    @Test func aPathBreaksAfterToSoItsEndStartsALine() throws {
        let lines = try #require(ShareCardType.title(
            "Lemonade Lido to Last Tram Home", destination: "Last Tram Home", width: 316, limit: 3, measure: Self.title
        ))
        #expect(lines == ["Lemonade Lido to", "Last Tram Home"])
        // A long destination wraps under its own first line, whole: three lines, no "…".
        let long = try #require(ShareCardType.title(
            "Low Orbit to " + Self.remix, destination: Self.remix, width: 316, limit: 3, measure: Self.title
        ))
        #expect(long.first == "Low Orbit to")
        #expect(long.count == 3)
        #expect(long.dropFirst().joined(separator: " ") == Self.remix)
        #expect(!long.joined().contains("…"))
    }

    @Test func aPathTitlePastThreeLinesBecomesFindAPath() {
        let title = Self.remix + " to " + Self.remix
        #expect(ShareCardType.title(title, destination: Self.remix, width: 316, limit: 3, measure: Self.title) == nil)
    }

    @Test func aSetsNameTakesTheLinesItNeeds() throws {
        let name = "Friday at Kiln, the long warm-up into the late room, with everything we played after two"
        let lines = try #require(ShareCardType.title(name, destination: nil, width: 316, limit: nil, measure: Self.title))
        #expect(lines.count > 3)
        #expect(lines.joined(separator: " ") == name)
        #expect(lines.allSatisfy { Self.title($0) <= 316 })
    }

    @Test func aWordWiderThanItsLineBreaksBetweenCharacters() {
        let lines = ShareCardType.wrap("Dub SUPERSTRATOSPHERICALLYLONG Mix", width: 140, measure: Self.title)
        #expect(lines.first == "Dub")
        #expect(lines.allSatisfy { Self.title($0) <= 140 })
        #expect(lines.joined().filter { $0 != " " } == "DubSUPERSTRATOSPHERICALLYLONGMix")
    }

    // MARK: - The list

    /// A path at 17 pt: 28 pt apart, the last row 36 pt over the footer's 536 pt baseline, the band from 146 pt.
    private func path(_ lines: [Int], limit: Int? = nil) -> ShareCardType.List {
        ShareCardType.list(
            rowLines: lines, limit: limit ?? lines.count, pitch: 28, lastBaseline: 500, bandTop: 146, capHeight: 12
        )
    }

    @Test func oneLineRowsSitAsBefore() {
        let list = path([1, 1, 1, 1])
        #expect(list.listed == 4)
        #expect(list.baselines == [416, 444, 472, 500])
        #expect(list.moreBaseline == nil)
        #expect(list.bandBottom == 416 - 12 - 24)
    }

    @Test func aWrappedRowGrowsByItsPitchAndTheListRisesIntoTheBand() {
        let list = path([1, 3, 1, 1])
        #expect(list.listed == 4)
        // The second row's three lines take 416 + 28 to 444 + 56; the rows under it follow.
        #expect(list.baselines == [360, 388, 472, 500])
        #expect(list.bandBottom == 360 - 12 - 24)
        #expect(list.bandBottom - 146 >= ShareCardType.bandFloor)
    }

    @Test func aPathRowsOwnLinesSitAtTheTypesLeading() {
        // The 17 pt type's 22 pt leading inside a row, 28 pt between rows (the gate, 2026-12-02).
        let list = ShareCardType.list(
            rowLines: [1, 2, 1, 1], limit: 4, pitch: 28, linePitch: 22, lastBaseline: 500, bandTop: 146, capHeight: 12
        )
        #expect(list.baselines == [394, 422, 472, 500])
        // The wrapped row's second line, at 422 + 22, sits 28 over the next row's 472.
        #expect(list.baselines[2] - (list.baselines[1] + 22) == 28)
        #expect(list.bandBottom == 394 - 12 - 24)
        // With "and N more" after a wrapped last row.
        let more = ShareCardType.list(
            rowLines: [1, 3, 1], limit: 2, pitch: 28, linePitch: 22, lastBaseline: 500, bandTop: 146, capHeight: 12
        )
        #expect(more.baselines == [400, 428])
        // The wrapped row's three lines (428, 450, 472), then a pitch.
        #expect(more.moreBaseline == 500.0)
    }

    @Test func pastTheBandsFloorTheListEndsWithAndNMore() {
        // Six rows of three lines: 18 lines would leave the band far under 160 pt.
        let list = path([3, 3, 3, 3, 3, 3])
        #expect(list.listed < 6)
        #expect(list.remaining == 6 - list.listed)
        #expect(list.bandBottom - 146 >= ShareCardType.bandFloor)
        let last = list.baselines.last! + 3 * 28
        #expect(list.moreBaseline == last)
        #expect(list.moreBaseline == 500)
        // One row more, with "and N more" under it, would have taken the band under its floor.
        let lines = 3 * (list.listed + 1) + 1
        #expect(500 - Double(lines - 1) * 28 - 12 - 24 - 146 < ShareCardType.bandFloor)
    }

    @Test func aLongSetUnderATallNameKeepsTheListItHad() {
        // 11 rows and "and 3 more" at 15 pt apart, under a band already 139 pt tall with every row on one line.
        let rows = Array(repeating: 1, count: 14)
        let list = ShareCardType.list(rowLines: rows, limit: 11, pitch: 15, lastBaseline: 512, bandTop: 174, capHeight: 10)
        #expect(list.listed == 11)
        #expect(list.remaining == 3)
        #expect(list.moreBaseline == 512)
        // A wrapped row in it takes nothing more from the band: the list ends a row sooner.
        var wrapped = rows
        wrapped[2] = 2
        let shorter = ShareCardType.list(rowLines: wrapped, limit: 11, pitch: 15, lastBaseline: 512, bandTop: 174, capHeight: 10)
        #expect(shorter.listed == 10)
        #expect(shorter.bandBottom >= list.bandBottom - 1e-9)
    }

    // MARK: - A long set's name

    /// A list (15 pt apart, over the footer's 512) under a set's name of `lines` lines: the band's top 28 pt lower for
    /// each line past the first, from 146 pt. A long set lists 11 rows and "and N more".
    private func setList(nameLines lines: Int, rows: Int = 20) -> ShareCardType.List {
        ShareCardType.list(
            rowLines: Array(repeating: 1, count: rows), limit: rows > 12 ? 11 : rows, pitch: 15, lastBaseline: 512,
            bandTop: 146 + Double(lines - 1) * 28, nameFloor: ShareCardType.nameBandFloor, capHeight: 10
        )
    }

    @Test func aSetsNameOfOneOrTwoLinesKeepsTheListItHad() {
        for lines in [1, 2] {
            let named = setList(nameLines: lines)
            let before = ShareCardType.list(
                rowLines: Array(repeating: 1, count: 20), limit: 11, pitch: 15, lastBaseline: 512,
                bandTop: 146 + Double(lines - 1) * 28, capHeight: 10
            )
            #expect(named == before, "\(lines) lines")
            #expect(named.listed == 11)
            #expect(named.keepsFloor)
        }
        // The card-names gate's 139 pt band under a two-line name.
        #expect(setList(nameLines: 2).bandBottom - 174 == ShareCardType.nameBandFloor)
    }

    @Test func aLongNameNeverTakesTheBandUnder139() {
        var listed = 11
        for lines in 3...7 {
            let list = setList(nameLines: lines)
            let band = list.bandBottom - (146 + Double(lines - 1) * 28)
            // The band keeps 139 pt; the list gives up rows, and still says how many it left out.
            #expect(band >= ShareCardType.nameBandFloor - 1e-9, "\(lines) lines: a \(band) pt band")
            #expect(list.keepsFloor)
            #expect(list.listed < listed, "\(lines) lines")
            #expect(list.remaining == 20 - list.listed)
            #expect(list.moreBaseline == 512)
            listed = list.listed
        }
        // Seven lines (about 175 characters) leave room for one row and "and 19 more".
        #expect(listed == 1)
        // An eighth can't keep the band over even one row: the card leaves the name out (`ShareCardLayout`).
        let eight = setList(nameLines: 8)
        #expect(eight.listed == 1)
        #expect(!eight.keepsFloor)
    }

    @Test func aShortSetUnderALongNameKeepsItsRowsWhileTheBandHolds() {
        // Four songs under six lines: a 147 pt band, every row listed, as before.
        let six = setList(nameLines: 6, rows: 4)
        #expect(six.listed == 4)
        #expect(six.bandBottom - (146 + 5 * 28) == 147)
        #expect(six == ShareCardType.list(
            rowLines: [1, 1, 1, 1], limit: 4, pitch: 15, lastBaseline: 512, bandTop: 146 + 5 * 28, capHeight: 10
        ))
        // Under seven the band would be 119 pt: the list gives up rows until it has 139 again.
        let seven = setList(nameLines: 7, rows: 4)
        #expect(seven.listed < 4)
        #expect(seven.bandBottom - (146 + 6 * 28) >= ShareCardType.nameBandFloor - 1e-9)
    }
}
