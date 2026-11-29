import XCTest

/// Booth (docs/design/booth.md), on starhop-phone and starhop-ipad: reached the way a DJ reaches it, from a
/// set page's Booth button, then a night walked through once (pick an option, Mixed In, Back) with the
/// accessibility audit on Booth itself; and the empty state. Nick's library, as the other sprint tests. Each
/// step attaches a shot ("<device>-booth-...") for the gate: on the iPad these are the two columns, in
/// landscape.
final class BoothTests: StarhopUITestCase {
    /// From the set page's toolbar: Booth opens on the set's first song with In the Set leading the
    /// options, and Mixed In (the hop) there but disabled. An option becomes Up Next and Mixed In wakes, a
    /// field at least 136 by 84 that never covers Up Next; Mixed In makes it Now and Back's own words read
    /// "Back to" the song it left; Back takes it back, and End Night closes Booth.
    @MainActor
    func testBoothFromASet() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest chain")
        let booth = byID(app, "set.booth")
        waitFor(booth, "the set page's Booth button")
        XCTAssertTrue(booth.isHittable, "Booth in the set page's toolbar, not folded away")
        attachShot("set-page-booth")
        booth.tap()
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now", settle: 1)
        let option = byID(app, "booth.option.set")
        waitFor(option, "In the Set's row")
        let mixedIn = byID(app, "booth.mixedIn")
        XCTAssertTrue(mixedIn.exists, "Mixed In, the hop, is in the bottom row before anything's picked")
        XCTAssertFalse(mixedIn.isEnabled, "Mixed In is disabled with no Up Next")
        attachShot("booth-set")
        try audit(app, "Booth, from a set", known: [.boothType, .boothTruncation])

        option.tap()
        let upNext = byID(app, "booth.upNext")
        waitFor(upNext, "Up Next, once an option is picked", settle: 0.8)
        XCTAssertTrue(mixedIn.isEnabled, "Mixed In, once there's an Up Next")
        XCTAssertGreaterThanOrEqual(mixedIn.frame.width, 136, "Mixed In's field is at least 136pt wide")
        XCTAssertGreaterThanOrEqual(mixedIn.frame.height, 84, "Mixed In's field is at least 84pt tall")
        XCTAssertFalse(mixedIn.frame.intersects(upNext.frame), "Mixed In never covers Up Next: \(mixedIn.frame) over \(upNext.frame)")
        attachShot("booth-upnext")
        try audit(app, "Booth, with Up Next", known: [.boothType, .boothTruncation, .boothBandLine])
        try assertHitTargets(app, "Booth, with Up Next")

        // "Now, Wasted by Kiiara, …": the title runs to " by ".
        let left = now.label.dropFirst("Now, ".count).components(separatedBy: " by ").first ?? ""
        mixedIn.tap()
        let back = byID(app, "booth.back")
        let backTo = app.buttons.matching(NSPredicate(format: "identifier == 'booth.back' AND label BEGINSWITH 'Back to'")).firstMatch
        waitFor(backTo, "Back's words reading \"Back to …\" after Mixed In", settle: 0.5)
        XCTAssertTrue(backTo.label.contains(left), "Back reads Back to \(left): \(backTo.label)")
        XCTAssertFalse(byID(app, "booth.backPill").exists, "no pill: Back's own words say it")
        XCTAssertTrue(byID(app, "booth.pickNext").exists, "Up Next collapses after Mixed In")
        XCTAssertFalse(mixedIn.isEnabled, "Mixed In is disabled again, with no Up Next")
        attachShot("booth-mixed", settle: 0.3)
        back.tap()
        waitFor(byID(app, "booth.upNext"), "the song mixed in, back as Up Next", settle: 0.8)

        byID(app, "booth.end").tap()
        let endNight = byID(app, "booth.end.endNight")
        waitFor(endNight, "the end sheet")
        attachShot("booth-end")
        try audit(app, "Booth's end sheet", known: [.boothType], modal: true)
        endNight.tap()
        XCTAssertTrue(now.waitForNonExistence(timeout: 5), "End Night closes Booth")
    }

    /// From a song (iPhone): the Song page's More menu, Start Booth Here, opened over the Library tab. Booth
    /// opens on that song with no set; Request finds a song and routes to it.
    @MainActor
    func testBoothFromASong() throws {
        guard !isPad else { throw XCTSkip("the Song page's More menu is the iPhone's; iPad opens Song in the inspector") }
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted")
        let more = byID(app, "song.more")
        waitFor(more, "the Song page's More menu")
        more.tap()
        let start = byID(app, "booth.startHere")
        waitFor(start, "Start Booth Here", settle: 0.5)
        start.tap()
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on Wasted", settle: 1)
        XCTAssertTrue(now.label.contains("Wasted"), "Now is the song Booth started from")
        byID(app, "booth.request").tap()
        let field = byID(app, "booth.search")
        waitFor(field, "Request's search", settle: 1)
        field.typeText("Spring")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Spring'")).firstMatch
        waitFor(row, "Spring in the results", settle: 0.5)
        row.tap()
        waitFor(byID(app, "booth.route"), "the route strip", settle: 1.5)
        waitFor(byID(app, "booth.upNext"), "the route's first song as Up Next", settle: 0.5)
        attachShot("booth-request")
        try audit(app, "Booth, with a request", known: [.boothType, .boothTruncation, .boothBandLine])
    }

    /// With no song on, Booth asks what's playing above its search, and a pick begins the night. Reached as
    /// a DJ would: a new, empty set, then its Booth button.
    @MainActor
    func testBoothEmptyState() throws {
        let app = try launch(.nicks, "-StarhopSection", "sets")
        let new = byID(app, "sets.new.empty")
        waitFor(new, "New Set on the empty Sets list", settle: 0.5)
        new.tap()
        waitFor(byID(app, "set.rename"), "the rename field", settle: 1.5)
        app.typeText("Friday\n")
        let booth = byID(app, "set.booth")
        waitFor(booth, "the set page's Booth button", settle: 0.8)
        booth.tap()
        let field = byID(app, "booth.search")
        waitFor(field, "the empty state's search")
        attachShot("booth-empty")
        try audit(app, "Booth's empty state", known: [.boothType, .boothTruncation])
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

    /// Booth's two truncations by design (docs/design/booth.md): Could Work's line of reasons is one line
    /// that ends in an ellipsis, and Up Next's note shows two lines with the rest a tap away. VoiceOver
    /// reads both whole, in the card's label.
    static var boothTruncation: KnownIssue {
        KnownIssue(name: "Could Work's reason line and Up Next's note, cut by design", types: .textClipped, place: .anywhere)
    }

    /// Could Work's second line is two colours, the band's word then the reason (usability-2, 8, addendum).
    /// The audit can't name its node and fails its contrast, though both runs carry resolved colours: on
    /// Booth's black the band's word is about 9:1 (bandTrick #FF9044) and the reason 13:1 (boothInk2). It
    /// appeared with the two-colour line (2026-11-18) and only on the rows it's on. The redesign (booth.md,
    /// 2026-11-28) added two more lines of two colours, read the same way: an untried Up Next's band and
    /// reason, and the path line ("Path to" in boothInk2 at 13:1, the song in boothInk). With a request,
    /// both show, and the audit fails two nodes it hadn't before. The exception is scoped by identifier to
    /// those three (`booth.option.predicted`, `booth.upNext`, `booth.route.line`), never the whole screen. The audit sometimes hands back no element at all for these
    /// (a nil element, which no identifier can place), and those are let through with them.
    static var boothBandLine: KnownIssue {
        KnownIssue(name: "The two-colour lines (Could Work's rows, an untried Up Next, the path line), by identifier", types: .contrast,
                   place: .identifiersOrUnnamed(#"^booth\.(option\.predicted|upNext(\.flat)?|route\.line)$"#))
    }
}
