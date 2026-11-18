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

        app.launchArguments = ["-StarhopAppearance", "dark", "-StarhopMute", "YES", "-StarhopNoTips", "YES",
                               "-StarhopSection", "library"]
        app.launch()
        waitForLibrary(app)
        XCTAssertFalse(now.exists, "Booth stays closed until it's asked for")
        app.open(try XCTUnwrap(URL(string: "starhop://booth")))
        waitFor(now, "Booth's Now, after starhop://booth")
        XCTAssertTrue(now.label.contains("Low Tide"), "Now is the night's song, not the empty state: \(now.label)")
    }

    /// `starhop://map` (the medium Home Screen widget's Star Map row) from the Library: the Star Map, with
    /// its view control.
    @MainActor
    func testMapLinkOpensStarMap() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        app.open(try XCTUnwrap(URL(string: "starhop://map")))
        waitFor(viewControl(app), "the Star Map's view control, after starhop://map")
        XCTAssertFalse(app.searchFields["Title, artist, key or BPM"].firstMatch.exists, "the Library has gone")
    }

    /// iPhone: `starhop://map` with a Song page pushed on the Map tab lands on the map itself, the tab at
    /// its root.
    @MainActor
    func testMapLinkOpensTheMapTabAtItsRoot() throws {
        guard !isPad else { throw XCTSkip("the iPhone's Map tab; iPad has no stack on the map") }
        let app = try launch(.madeUp, "-StarhopSection", "map", "-StarhopSong", "Low Tide")
        waitForSong(app)
        app.open(try XCTUnwrap(URL(string: "starhop://map")))
        waitFor(viewControl(app), "the Star Map's view control, after starhop://map")
        XCTAssertFalse(app.buttons["Show in Star Map"].firstMatch.exists, "the Song page is off the Map tab's stack")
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

    /// The real index: once the library is in, Core Spotlight holds its songs. `-StarhopSpotlightFind` asks
    /// Spotlight for the app's item titled Warehouse Edit, as Home Screen search does, and opens the link
    /// the item carries: the song's page.
    @MainActor
    func testSpotlightIndexHoldsTheLibrary() throws {
        let app = try launch(.madeUp, "-StarhopSection", "map", "-StarhopSpotlightFind", "Warehouse Edit")
        waitFor(app.buttons["Show in Star Map"].firstMatch, "Song's actions, after Spotlight found the song", timeout: 30)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "Warehouse Edit")).firstMatch.exists,
                      "Warehouse Edit's page, from its item in the index")
    }
}
