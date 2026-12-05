import XCTest

/// Onboarding (docs/design/onboarding.md), through its own screens: four pages over the sample sky, then the
/// plans screen once. `-StarhopOnboarding YES` shows it whatever the library and `auto` keeps the real rules
/// (once, on an empty library); without either a UI test never sees it. Each page passes the audit and is
/// attached as a shot (`onboarding-1` to `onboarding-4`), and the plans screen it ends on as
/// `onboarding-plans`.
final class OnboardingTests: StarhopUITestCase {
    /// The free plan, Continue through the four pages, Not Now: the empty Star Map, and no plans screen over it
    /// (1.1.1: the plans wait for the first songs, as after a way in). Then the first songs come in through Paste
    /// Notes with a set made of them, and its summary's Open Set opens the set's page: the plans screen comes over
    /// that page, never over the import's sheet, with prices, and its Continue Free leaves the set's page as it was.
    /// The notes are made-up songs as typed (`-StarhopSlowCatalog` stands in for Apple Music and never finds them).
    @MainActor
    func testContinueThroughToTheMap() throws {
        let app = try launch(
            .empty, "-StarhopOnboarding", "YES", "-StarhopPro", "free", "-StarhopSlowCatalog", "10",
            "-StarhopPasteNotesText", "Tidewater > Glasshouse|Glasshouse > Low Orbit", "-StarhopPasteNotesRead", "YES"
        )
        let pages = [
            "Your transitions, mapped.",
            "Find the way to any request.",
            "Every song gets its BPM and key.",
            "Bring your songs.",
        ]
        for (index, title) in pages.enumerated() {
            let page = index + 1
            let heading = app.staticTexts.matching(identifier: "onboarding.title").matching(NSPredicate(format: "label == %@", title)).firstMatch
            // Page 1's stars come in, the route draws on page 2, the sky turns into the wheel on page 3.
            waitFor(heading, "page \(page)'s title, \(title)", settle: page == 1 ? 3 : 2.5)
            attachShot("onboarding-\(page)", settle: 0.3)
            if !byID(app, "onboarding.sky").exists {
                let tree = try screen(app).elements.map { "\($0.type.rawValue) '\($0.identifier)' '\($0.label.prefix(60))' \(NSCoder.string(for: $0.frame))" }
                print("TREE page \(page):\n" + tree.joined(separator: "\n"))
            }
            XCTAssertTrue(byID(app, "onboarding.sky").exists, "page \(page) has the sample sky")
            try audit(app, "onboarding page \(page)", known: [.onboardingSky], modal: true)
            if page < 4 {
                let next = byID(app, "onboarding.continue")
                XCTAssertTrue(next.isHittable, "page \(page)'s Continue")
                next.tap()
            }
        }
        // Page 4's ways in, in the house order; djay is the Mac's. Read Screenshots (1.1) was dropped once by a
        // merge that rewrote the list, so every way in is checked here, then Explore a Sample Sky last.
        for way in ["jot", "appleMusic", "pasteNotes", "screenshots", "file", "sample"] {
            XCTAssertTrue(byID(app, "onboarding.row.\(way)").exists, "page 4 offers \(way)")
        }
        XCTAssertFalse(byID(app, "onboarding.row.djay").exists, "djay is only on the Mac")
        XCTAssertFalse(byID(app, "onboarding.skip").exists, "page 4 has no Skip")
        XCTAssertFalse(byID(app, "onboarding.continue").exists, "page 4 has no Continue")

        notNowThenFirstSongs(app, shots: "")
    }

    /// Not Now on page 4, then the first songs through Paste Notes with a set made of them, then Open Set: the plans
    /// screen comes over the set's page and nowhere before it, with prices, and once (testContinueThroughToTheMap's
    /// second half). The launch passes the Paste Notes text and the stand-in catalog. `shots` ends each shot's name.
    @MainActor
    func notNowThenFirstSongs(_ app: XCUIApplication, shots suffix: String) {
        byID(app, "onboarding.notNow").tap()
        XCTAssertTrue(byID(app, "onboarding").waitForNonExistence(timeout: 5), "Not Now closes onboarding")
        waitFor(app.buttons["empty.jot"].firstMatch, "the empty Star Map after Not Now", settle: 0.5)
        attachShot("onboarding-not-now" + suffix, settle: 0.3)
        pause(3.5)
        XCTAssertFalse(byID(app, "plans").exists, "no plans screen over the empty map: the plans wait for the first songs")

        // The first songs: Paste Notes from the empty map's ways in, read at once (the debug text), a set made of them.
        app.buttons["empty.pasteNotes"].firstMatch.tap()
        let makeSet = byID(app, "pasteNotes.makeSet")
        waitFor(makeSet, "Paste Notes' review", timeout: 30)
        XCTAssertEqual(makeSet.value as? String, "0", "Make a set starts off: the notes read transitions")
        let importButton = byID(app, "pasteNotes.import")
        let matched = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: importButton)
        XCTAssertEqual(XCTWaiter.wait(for: [matched], timeout: 40), .completed, "Import, once every line is matched")
        makeSet.tap()
        if makeSet.value as? String != "1" { makeSet.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
        pause(0.6)
        XCTAssertEqual(makeSet.value as? String, "1", "Make a set, turned on (the free plan has room for one set)")
        importButton.tap()
        let openSet = byID(app, "pasteNotes.openSet")
        waitFor(openSet, "the summary's Open Set", settle: 0.5)
        pause(2.5)
        XCTAssertFalse(byID(app, "plans").exists, "the songs are in, but the plans never cover the import's sheet")
        attachShot("onboarding-first-songs-done" + suffix, settle: 0)
        let made = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Made a set: ")).firstMatch
        XCTAssertTrue(made.exists, "the summary names the set it made")
        let setName = String(made.label.dropFirst("Made a set: ".count))
        let setPage = app.navigationBars[setName]

        openSet.tap()
        waitFor(setPage, "the set's page after Open Set", settle: 0)
        let continueFree = byID(app, "plans.continueFree")
        waitFor(continueFree, "the plans screen's Continue Free, over the set's page", settle: 2)
        XCTAssertEqual(byID(app, "plans.title").label, "Starhop Pro", "the onboarding headline")
        XCTAssertFalse(byID(app, "plans.close").exists, "onboarding's plans screen has Continue Free, not the close")
        waitForPrices(app)
        attachShot("onboarding-plans" + suffix, settle: 0.3)

        continueFree.tap()
        XCTAssertTrue(continueFree.waitForNonExistence(timeout: 5), "Continue Free closes the plans screen")
        waitFor(setPage, "the set's page after Continue Free", settle: 1.5)
        assertSetPageBar(app, named: setName)
        // The payoff the plans followed, for the gate (under the plans it can't be shot: they come 1.2 s after it).
        attachShot("onboarding-set-page" + suffix, settle: 0.5)
        pause(2.5)
        XCTAssertFalse(byID(app, "plans").exists, "the plans screen comes once")
    }

    /// The same at AX3, for the art director's gate (shots `onboarding-*-ax3`): Skip to page 4, then Not Now, the first
    /// songs, the set's page and the plans over it.
    @MainActor
    func testNotNowThenFirstSongsAtAX3() throws {
        let app = try launch(
            .empty, arguments: ["-StarhopOnboarding", "YES", "-StarhopPro", "free", "-StarhopSlowCatalog", "10",
                                "-StarhopPasteNotesText", "Tidewater > Glasshouse|Glasshouse > Low Orbit", "-StarhopPasteNotesRead", "YES"],
            textSize: .ax3
        )
        let skip = byID(app, "onboarding.skip")
        waitFor(skip, "page 1's Skip at AX3", settle: 1)
        skip.tap()
        let notNow = byID(app, "onboarding.notNow")
        waitFor(notNow, "page 4's Not Now at AX3", settle: 1)
        for _ in 0..<6 where !notNow.isHittable { app.swipeUp() }
        notNowThenFirstSongs(app, shots: "-ax3")
    }

    /// Skip goes to page 4, not out; Paste Notes there opens Paste Notes over the app once onboarding has gone.
    @MainActor
    func testSkipThenPasteNotes() throws {
        let app = try launch(.empty, "-StarhopOnboarding", "YES", "-StarhopPro", "pro")
        let skip = byID(app, "onboarding.skip")
        waitFor(skip, "page 1's Skip", settle: 1)
        skip.tap()
        let bring = app.staticTexts.matching(identifier: "onboarding.title").matching(NSPredicate(format: "label == %@", "Bring your songs.")).firstMatch
        waitFor(bring, "page 4 after Skip", settle: 1)
        // Skip leaves the sky on Links: framed above the words, its names gone (Page 4 with six ways in).
        attachShot("onboarding-4-skipped", settle: 0.3)
        byID(app, "onboarding.row.pasteNotes").tap()
        XCTAssertTrue(byID(app, "onboarding").waitForNonExistence(timeout: 5), "picking a way in closes onboarding")
        waitFor(byID(app, "pasteNotes.text"), "Paste Notes, opened from page 4", settle: 0.5)
        XCTAssertFalse(byID(app, "plans").exists, "no plans screen over a way in, nor on Pro")
    }

    /// The real rules: shown on the first launch with an empty library, and not on the launch after.
    @MainActor
    func testOncePerInstall() throws {
        let app = try launch(.empty, "-StarhopOnboarding", "auto", "-StarhopPro", "pro")
        let skip = byID(app, "onboarding.skip")
        waitFor(skip, "onboarding on the first launch", settle: 1)
        skip.tap()
        let notNow = byID(app, "onboarding.notNow")
        waitFor(notNow, "page 4's Not Now", settle: 1)
        notNow.tap()
        waitFor(app.buttons["empty.jot"].firstMatch, "the empty Star Map", settle: 1)

        // The same install, launched again without the reset.
        app.terminate()
        var arguments = app.launchArguments
        if let reset = arguments.firstIndex(of: "-StarhopReset") { arguments.removeSubrange(reset...reset + 1) }
        app.launchArguments = arguments
        app.launch()
        waitFor(app.buttons["empty.jot"].firstMatch, "the empty Star Map on the second launch", settle: 2)
        XCTAssertFalse(byID(app, "onboarding").exists, "onboarding shows once per install")
    }

    /// An update onto a library that has songs: nothing to teach, so no onboarding. The first launch imports
    /// the library (onboarding off) and the second opens onto it with the real rules, as an update does.
    @MainActor
    func testNotOverALibrary() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        app.terminate()
        app.launchArguments = ["-StarhopAppearance", "dark", "-StarhopMute", "YES", "-StarhopNoTips", "YES",
                               "-StarhopSyncOff", "YES", "-StarhopPro", "free", "-StarhopOnboarding", "auto",
                               "-StarhopSection", "library"]
        app.launch()
        waitForLibrary(app)
        pause(1.5)
        XCTAssertFalse(byID(app, "onboarding").exists, "no onboarding over a library with songs")
        XCTAssertFalse(byID(app, "plans").exists, "and no plans screen")
    }

    /// Show Welcome (the Library's More menu; Help on the Mac) over a library with songs: page 4 lists the ways in
    /// but not Explore a Sample Sky, which comes in only over an empty library (`SampleSky.canExplore`). It used to be
    /// listed there and did nothing. Over Nick's library where this Mac has it (the seed), else the made-up one; shot
    /// `welcome-replay`. Not Now closes it (onto the Star Map, as any ending does), with no plans screen.
    @MainActor
    func testShowWelcomeOverALibraryHasNoSample() throws {
        let app: XCUIApplication
        do {
            app = try launch(.nicks, "-StarhopSection", "library", "-StarhopPro", "free")
        } catch is XCTSkip {
            app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopPro", "free")
        }
        waitForLibrary(app)
        let more = byID(app, "library.more")
        waitFor(more, "the Library's More menu", settle: 0.5)
        more.tap()
        let showWelcome = byID(app, "library.showWelcome")
        waitFor(showWelcome, "Show Welcome in the More menu", settle: 0.5)
        showWelcome.tap()
        let skip = byID(app, "onboarding.skip")
        waitFor(skip, "page 1's Skip after Show Welcome", settle: 1)
        skip.tap()
        let bring = app.staticTexts.matching(identifier: "onboarding.title").matching(NSPredicate(format: "label == %@", "Bring your songs.")).firstMatch
        waitFor(bring, "page 4 after Skip", settle: 1)
        for way in ["jot", "appleMusic", "pasteNotes", "screenshots", "file"] {
            XCTAssertTrue(byID(app, "onboarding.row.\(way)").exists, "page 4 offers \(way)")
        }
        XCTAssertFalse(byID(app, "onboarding.row.sample").exists, "no Explore a Sample Sky over a library with songs")
        attachShot("welcome-replay", settle: 0.3)
        let notNow = byID(app, "onboarding.notNow")
        for _ in 0..<6 where !notNow.isHittable { app.swipeUp() }
        notNow.tap()
        XCTAssertTrue(byID(app, "onboarding").waitForNonExistence(timeout: 5), "Not Now closes onboarding")
        pause(1.5)
        XCTAssertFalse(byID(app, "plans").exists, "Show Welcome ends without the plans screen")
    }

    /// The largest text: page 1's words scroll under a shorter sky and page 4's rows scroll under the title.
    @MainActor
    func testLargestText() throws {
        let app = try launch(.empty, "-StarhopOnboarding", "YES", "-StarhopOnboardingPage", "1", largestText: true)
        waitFor(byID(app, "onboarding.continue"), "page 1 at AX5", settle: 2)
        attachShot("onboarding-1-ax5", settle: 0.3)
        try audit(app, "onboarding page 1 at AX5", modal: true)
        for page in 2...3 {
            byID(app, "onboarding.continue").tap()
            waitFor(byID(app, "onboarding.continue"), "page \(page) at AX5", settle: 1.5)
            attachShot("onboarding-\(page)-ax5", settle: 0.3)
        }
        byID(app, "onboarding.continue").tap()
        waitFor(byID(app, "onboarding.row.jot"), "page 4 at AX5", settle: 1.5)
        attachShot("onboarding-4-ax5", settle: 0.3)
        try audit(app, "onboarding page 4 at AX5", modal: true)
        // Not Now is at the foot of the scrolling page: it scrolls into reach.
        let notNow = byID(app, "onboarding.notNow")
        for _ in 0..<6 where !notNow.isHittable { app.swipeUp() }
        XCTAssertTrue(notNow.isHittable, "Not Now is reachable on page 4 at AX5")
        attachShot("onboarding-4-ax5-end", settle: 0.3)
    }

    /// iPad upright: Over and under, the sky above and the column under it.
    @MainActor
    func testPadUpright() throws {
        guard isPad else { throw XCTSkip("Over and under is the iPad's upright layout") }
        let app = try launch(.empty, "-StarhopOnboarding", "YES", "-StarhopOnboardingPage", "1", portrait: true)
        waitFor(byID(app, "onboarding.continue"), "page 1 upright", settle: 2.5)
        attachShot("onboarding-1-portrait", settle: 0.3)
        try audit(app, "onboarding page 1 upright", known: [.onboardingSky], modal: true)
        byID(app, "onboarding.skip").tap()
        waitFor(byID(app, "onboarding.row.jot"), "page 4 upright", settle: 1.5)
        attachShot("onboarding-4-portrait", settle: 0.3)
        // Page 3 upright, its nameplates beside their stars (the group A gate): -StarhopOrientation can't turn
        // the iPad for shoot.sh (rows.md, For the shots kit).
        let wheel = try launch(.empty, "-StarhopOnboarding", "YES", "-StarhopOnboardingPage", "3", portrait: true)
        waitFor(byID(wheel, "onboarding.continue"), "page 3 upright", settle: 3)
        attachShot("onboarding-3-portrait", settle: 0.3)
    }
}

@MainActor
extension StarhopUITestCase {
    /// The plans screen's prices, from the StoreKit configuration the test action runs with (project.yml):
    /// yearly's $29.99, monthly's $7.99 and Lifetime's $79.99.
    func waitForPrices(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for price in ["$29.99", "$7.99", "$79.99"] {
            let shown = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", price)).firstMatch
            if !shown.waitForExistence(timeout: 15) {
                let labels = app.staticTexts.allElementsBoundByIndex.prefix(60).map(\.label)
                XCTFail("the plans screen never showed \(price); it read: \(labels)", file: file, line: line)
            }
        }
        pause(0.5)
    }
}
