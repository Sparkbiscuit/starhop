import XCTest

/// Onboarding (docs/design/onboarding.md), through its own screens: four pages over the sample sky, then the
/// plans screen once. `-StarhopOnboarding YES` shows it whatever the library and `auto` keeps the real rules
/// (once, on an empty library); without either a UI test never sees it. Each page passes the audit and is
/// attached as a shot (`onboarding-1` to `onboarding-4`), and the plans screen it ends on as
/// `onboarding-plans`.
final class OnboardingTests: StarhopUITestCase {
    /// The free plan, Continue through the four pages, Not Now: the empty Star Map, then the plans screen
    /// with prices, and its Continue Free lands back on the map.
    @MainActor
    func testContinueThroughToTheMap() throws {
        let app = try launch(.empty, "-StarhopOnboarding", "YES", "-StarhopPro", "free")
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

        byID(app, "onboarding.notNow").tap()
        XCTAssertTrue(byID(app, "onboarding").waitForNonExistence(timeout: 5), "Not Now closes onboarding")
        let continueFree = byID(app, "plans.continueFree")
        waitFor(continueFree, "the plans screen's Continue Free, right after Not Now", settle: 2)
        XCTAssertEqual(byID(app, "plans.title").label, "Starhop Pro", "the onboarding headline")
        XCTAssertFalse(byID(app, "plans.close").exists, "onboarding's plans screen has Continue Free, not the close")
        waitForPrices(app)
        attachShot("onboarding-plans", settle: 0.3)

        continueFree.tap()
        XCTAssertTrue(continueFree.waitForNonExistence(timeout: 5), "Continue Free closes the plans screen")
        waitFor(app.buttons["empty.jot"].firstMatch, "the empty Star Map after Continue Free", settle: 0.5)
        pause(2.5)
        XCTAssertFalse(byID(app, "plans").exists, "the plans screen comes once")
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
    /// yearly's $29.99, monthly's $4.99 and Lifetime's $79.99.
    func waitForPrices(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for price in ["$29.99", "$4.99", "$79.99"] {
            let shown = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", price)).firstMatch
            if !shown.waitForExistence(timeout: 15) {
                let labels = app.staticTexts.allElementsBoundByIndex.prefix(60).map(\.label)
                XCTFail("the plans screen never showed \(price); it read: \(labels)", file: file, line: line)
            }
        }
        pause(0.5)
    }
}
