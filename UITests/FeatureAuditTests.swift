import XCTest

/// The defects the 2026-11-18 code audit found in the feature screens (each a flow that went wrong, so each is
/// tested through the screens a person uses). Library: Back Up Library in the Sort menu.
final class FeatureAuditTests: StarhopUITestCase {
    // MARK: - Library

    /// Back Up Library is in the Sort menu, outside its pickers, and a tap shares the backup: the system's
    /// share sheet comes up. It used to sit inside the sort Picker's content, one more choice that did nothing.
    @MainActor
    func testBackUpLibraryFromTheSortMenuShares() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        let sort = app.buttons["Sort"].firstMatch
        waitFor(sort, "the Library's Sort menu", settle: 0.5)
        sort.tap()
        let backup = byID(app, "library.backup")
        waitFor(backup, "Back Up Library in the Sort menu", settle: 0.5)
        XCTAssertTrue(backup.isHittable, "Back Up Library is on screen in the menu")
        backup.tap()
        XCTAssertTrue(waitForShareSheet(app), "a tap on Back Up Library brought up no share sheet")
    }

    /// Whether the system's share sheet is up: its activity list, its title bar, or its Copy action.
    func waitForShareSheet(_ app: XCUIApplication, timeout: TimeInterval = 20) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if app.otherElements["ActivityListView"].exists || app.collectionViews["ActivityListView"].exists
                || app.navigationBars["UIActivityContentView"].exists || app.buttons["Copy"].exists {
                return true
            }
            pause(0.5)
        }
        return false
    }
}
