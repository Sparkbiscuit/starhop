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

    /// The whole trip through the real Spotlight: the library is indexed at launch, Home Screen search finds
    /// Warehouse Edit, and tapping the result opens its page in Starhop.
    @MainActor
    func testHomeScreenSearchFindsASongAndOpensIt() throws {
        let app = try launch(.madeUp, "-StarhopSection", "map")
        waitFor(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Map around ")).firstMatch,
                "the map")
        // The index takes a moment once the library is in.
        pause(4)
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 10), "the Home Screen")
        pause(1)
        // The Home Screen's Search pill (above the dock), or a swipe down, opens search with the keyboard up.
        let pill = springboard.descendants(matching: .any).matching(identifier: "spotlight-pill").firstMatch
        if pill.waitForExistence(timeout: 3) {
            pill.tap()
        } else {
            springboard.swipeDown()
        }
        let field = springboard.descendants(matching: .any).matching(NSPredicate(
            format: "elementType == %d OR elementType == %d",
            XCUIElement.ElementType.searchField.rawValue, XCUIElement.ElementType.textField.rawValue
        )).firstMatch
        if !field.waitForExistence(timeout: 5) {
            print(springboard.debugDescription)
            XCTFail("Home Screen search didn't open")
            return
        }
        pause(1)
        springboard.typeText("Warehouse Edit")
        let result = springboard.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@ AND elementType != %d AND elementType != %d",
            "Warehouse Edit", XCUIElement.ElementType.searchField.rawValue, XCUIElement.ElementType.textField.rawValue
        )).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 20), "Warehouse Edit in Home Screen search")
        result.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "Starhop, after the result's tap")
        waitForSong(app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "Warehouse Edit")).firstMatch.exists,
                      "Warehouse Edit's page, after its Spotlight result")
    }
}
