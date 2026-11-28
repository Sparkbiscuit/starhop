import XCTest

/// Jot from anywhere (docs/plans/sprint-2026-11-17.md, item D): the ways into Starhop from outside a window.
/// The Lock Screen and Home Screen widgets open `starhop://jot`, and the medium Home Screen widget
/// `starhop://booth` and `starhop://map` too, which the system hands to the app here as it does for a
/// widget; a Spotlight result hands the app an activity naming a song or a transition, which
/// `-StarhopSpotlight` builds as the system does and sends down the same path. The Control Center control
/// runs JotTransitionIntent, as Siri and Shortcuts do, so it isn't here: a test can't tap Control Center.
final class JotAnywhereTests: StarhopUITestCase {
    /// `starhop://jot` while Starhop is open on the Library: Jot comes up, From ready to type.
    @MainActor
    func testJotLinkOpensJot() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        app.open(try XCTUnwrap(URL(string: "starhop://jot")))
        waitFor(byID(app, "jot.from"), "Jot's From field, after starhop://jot")
    }

    /// `starhop://jot` with Starhop not running, as the widget's first tap of the day: it opens on Jot.
    @MainActor
    func testJotLinkLaunchesIntoJot() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "Starhop quit")
        app.open(try XCTUnwrap(URL(string: "starhop://jot")))
        waitFor(byID(app, "jot.from"), "Jot's From field, after starhop://jot launched Starhop")
    }

    /// `starhop://booth` (the medium Home Screen widget's Booth row, Booth's Live Activity) with no night
    /// open: Booth's empty state, its search ready for what's playing.
    @MainActor
    func testBoothLinkOpensBoothEmpty() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        app.open(try XCTUnwrap(URL(string: "starhop://booth")))
        waitFor(byID(app, "booth.empty"), "Booth's empty state, after starhop://booth")
        XCTAssertTrue(byID(app, "booth.search").exists, "the empty state's search")
    }

    /// `starhop://booth` with a night open, after Starhop quit: Booth picks the night up on its song. The
    /// night starts on Low Tide (`-StarhopBooth`); the second launch keeps the library and the night (no
    /// `-StarhopReset`) and opens on the Library, with Booth closed.
    @MainActor
    func testBoothLinkResumesTheNight() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopBooth", "Low Tide")
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on Low Tide")
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "Starhop quit")

        app.launchArguments = ["-StarhopAppearance", "dark", "-StarhopMute", "YES", "-StarhopNoTips", "YES", "-StarhopPro", "pro",
                               "-StarhopSection", "library"]
        app.launch()
        waitForLibrary(app)
        XCTAssertFalse(now.exists, "Booth stays closed until it's asked for")
        app.open(try XCTUnwrap(URL(string: "starhop://booth")))
        waitFor(now, "Booth's Now, after starhop://booth")
        XCTAssertTrue(now.label.contains("Low Tide"), "Now is the night's song, not the empty state: \(now.label)")
    }

    /// `starhop://map` (the medium Home Screen widget's Star Map row) from the Library: the Star Map, its
    /// canvas read as "Map around" the focus (One Song, as these tests open it).
    ///
    /// The two map tests follow the link with `-StarhopLink`, through `AppModel.open`, where `RootView` sends
    /// a link's URL. A URL won't do here: `XCUIApplication.open` relaunched Starhop with its launch
    /// arguments, the map came up, and the relaunch's `-StarhopSection library` took the window back to the
    /// Library (the test's own screen recording, 2026-11-18). The URL's way in is the one starhop://jot and
    /// starhop://booth take above; the widget's Star Map row was tapped by hand from the Library on
    /// starhop-phone and landed on the map.
    @MainActor
    func testMapLinkOpensStarMap() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopLink", "starhop://map")
        waitFor(starMap(app), "the Star Map, after starhop://map")
        XCTAssertFalse(app.searchFields["Title, artist, key or BPM"].firstMatch.exists, "the Library has gone")
    }

    /// iPhone: `starhop://map` with a Song page pushed on the Map tab lands on the map itself, the tab at
    /// its root. `-StarhopLink` follows the link after `-StarhopSong` has pushed the page.
    @MainActor
    func testMapLinkOpensTheMapTabAtItsRoot() throws {
        guard !isPad else { throw XCTSkip("the iPhone's Map tab; iPad has no stack on the map") }
        let app = try launch(.madeUp, "-StarhopSection", "map", "-StarhopSong", "Low Tide",
                             "-StarhopLink", "starhop://map")
        waitFor(starMap(app), "the Star Map, after starhop://map", settle: 2)
        XCTAssertFalse(app.buttons["Show in Star Map"].firstMatch.exists, "the Song page is off the Map tab's stack")
    }

    /// The Star Map's canvas, around whichever song is the focus.
    private func starMap(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Map around '")).firstMatch
    }

    /// The Try Next widget's tap: the app writes its pairs into the App Group from Nick's library, and
    /// `-StarhopTryNextOpen` reads them back as the widget does and follows today's pair's link
    /// (`starhop://jot?from=&into=`). Jot opens with both songs in, the mix check under them and Save ready.
    @MainActor
    func testTryNextPairOpensJotFilled() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopTryNextOpen", "YES")
        let save = byID(app, "jot.save")
        waitFor(save, "Jot's Save, after Try Next's pair", settle: 1, timeout: 30)
        XCTAssertTrue(save.isEnabled, "Save, with both songs in")
        XCTAssertTrue(byID(app, "jot.mixCheck").exists, "the mix check's line under the hop")
    }

    /// A Spotlight result for a song: its page opens (pushed on the Map tab on iPhone, in the inspector on
    /// iPad). The map behind is the tree, whose cards each read as one element, so the only text that reads
    /// just "Low Tide" is the page's title.
    @MainActor
    func testSpotlightResultOpensSong() throws {
        let app = try launch(.madeUp, "-StarhopSection", "map", "-StarhopSpotlight", "Low Tide")
        waitForSong(app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "Low Tide")).firstMatch.exists,
                      "Low Tide's page, after its Spotlight result")
    }

    /// A Spotlight result for a transition: its editor opens.
    @MainActor
    func testSpotlightResultOpensTransition() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopSpotlight", "Night Drive|Low Tide")
        waitForTransitionEditor(app)
    }

    /// A song link while the window is on Ideas, which has no inspector: on iPad and the Mac it set the
    /// inspector and showed nothing (code audit, 2026-11-18). The page now opens in the Library. On iPhone,
    /// where Ideas is pushed on the Library, it always opened.
    @MainActor
    func testSongLinkFromIdeasOpensSong() throws {
        let app = try launch(.madeUp, "-StarhopSection", "ideas", "-StarhopSpotlight", "Low Tide")
        waitForSong(app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "Low Tide")).firstMatch.exists,
                      "Low Tide's page, after its link from Ideas")
    }

    /// A transition link while the window is on Add Songs, the other section with no inspector: the editor
    /// opens, on the Map beside it.
    @MainActor
    func testTransitionLinkFromAddSongsOpensEditor() throws {
        let app = try launch(.madeUp, "-StarhopSection", "import", "-StarhopSpotlight", "Night Drive|Low Tide")
        waitForTransitionEditor(app)
    }

    /// The real index: once the library is in, Core Spotlight holds its songs. `-StarhopSpotlightFind` asks
    /// Spotlight for the app's item titled Warehouse Edit, as Home Screen search does, and opens the link
    /// the item carries: the song's page.
    @MainActor
    func testSpotlightIndexHoldsTheLibrary() throws {
        let app = try launch(.madeUp, "-StarhopSection", "map", "-StarhopSpotlightFind", "Warehouse Edit")
        waitFor(app.buttons["Show in Star Map"].firstMatch, "Song's actions, after Spotlight found the song", timeout: 60)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "Warehouse Edit")).firstMatch.exists,
                      "Warehouse Edit's page, from its item in the index")
    }
}
