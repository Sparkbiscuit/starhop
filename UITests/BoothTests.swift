import XCTest

/// Booth (docs/design/booth.md), on starhop-phone and starhop-ipad: reached the way a DJ reaches it, from a
/// set page's Booth button, then a night walked through once (pick an option, Mixed In, Back) with the
/// accessibility audit on Booth itself; and the empty state. Nick's library, as the other sprint tests. Each
/// step attaches a shot ("<device>-booth-...") for the gate: on the iPad these are the two columns, in
/// landscape.
final class BoothTests: StarhopUITestCase {
    /// From the set page's toolbar: Booth opens on the set's first song with In the Set leading the
    /// options. An option becomes Up Next, Mixed In makes it Now (Back's pill shows), Back takes it back,
    /// and End Night closes Booth.
    @MainActor
    func testBoothFromASet() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest chain")
        let booth = byID(app, "set.booth")
        waitFor(booth, "the set page's Booth button")
        booth.tap()
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now", settle: 1)
        let option = byID(app, "booth.option.set")
        waitFor(option, "In the Set's card")
        attachShot("booth-set")
        try audit(app, "Booth, from a set", known: [.boothType])

        option.tap()
        let mixedIn = byID(app, "booth.mixedIn")
        waitFor(mixedIn, "Mixed In, once there's an Up Next", settle: 0.8)
        XCTAssertTrue(byID(app, "booth.upNext").exists, "Up Next")
        attachShot("booth-upnext")
        try audit(app, "Booth, with Up Next", known: [.boothType])

        mixedIn.tap()
        let pill = byID(app, "booth.backPill")
        waitFor(pill, "Back's pill after Mixed In", settle: 0.5)
        XCTAssertTrue(byID(app, "booth.pickNext").exists, "Up Next collapses after Mixed In")
        attachShot("booth-mixed", settle: 0.3)
        byID(app, "booth.back").tap()
        waitFor(byID(app, "booth.upNext"), "the song mixed in, back as Up Next", settle: 0.8)

        byID(app, "booth.end").tap()
        let endNight = byID(app, "booth.end.endNight")
        waitFor(endNight, "the end sheet")
        attachShot("booth-end")
        try audit(app, "Booth's end sheet", modal: true)
        endNight.tap()
        XCTAssertTrue(now.waitForNonExistence(timeout: 5), "End Night closes Booth")
    }

    /// With no song on, Booth asks what's playing above its search, and a pick begins the night.
    @MainActor
    func testBoothEmptyState() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopBooth", "empty")
        let field = byID(app, "booth.search")
        waitFor(field, "the empty state's search")
        attachShot("booth-empty")
        try audit(app, "Booth's empty state", known: [.boothType])
        field.tap()
        field.typeText("Wasted")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Wasted'")).firstMatch
        waitFor(row, "Wasted in the results", settle: 0.5)
        row.tap()
        waitFor(byID(app, "booth.now"), "Now, once a song is picked", settle: 0.5)
    }
}

extension KnownIssue {
    /// Booth's type. docs/design/booth.md sets every size in points (Now 40, the bar 20, the clock 17) and
    /// scales each with Dynamic Type through one `@ScaledMetric` relative to `.title`, so it grows at every
    /// text size (AX3 in the gate's shots: Now and Up Next wrap rather than cut). The audit reads text that
    /// scales that way as partial Dynamic Type, as it read Find a Path's chips before they moved to text
    /// styles; Booth keeps the spec's sizes.
    static var boothType: KnownIssue {
        KnownIssue(name: "Booth's point sizes, scaled by @ScaledMetric", types: .dynamicType, place: .anywhere)
    }
}
