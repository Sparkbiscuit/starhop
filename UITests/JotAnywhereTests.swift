import XCTest

/// Jot from anywhere (docs/plans/sprint-2026-11-17.md, item D): the ways into Starhop from outside a window.
/// The Lock Screen widget opens `starhop://jot`, which the system hands to the app here as it does for the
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
