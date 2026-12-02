import XCTest

/// Share This Week (docs/design/week-card.md, Where it's offered): in the Library's More menu after Sort, only while
/// the week has a transition saved, and a tap brings up the share sheet with the week card. The card's picture is
/// checked through `-StarhopWeekCard` (WeekCardDebug) and the art director's gate.
final class WeekCardTests: StarhopUITestCase {
    /// The made-up library's two transitions were saved on November 16 2026, so no week since holds a save and the
    /// menu has no Share This Week: no dead control, no "0 transitions".
    @MainActor
    func testShareThisWeekIsOnlyOfferedWithASaveThisWeek() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        let more = byID(app, "library.more")
        waitFor(more, "the Library's More menu", settle: 0.5)
        more.tap()
        waitFor(byID(app, "library.sort"), "Sort in the More menu", settle: 0.5)
        XCTAssertFalse(byID(app, "library.shareWeek").exists, "no Share This Week with nothing saved this week")
    }

    /// A transition saved now (`-StarhopDemoTransitions 3` adds an idea to the made-up library's two) puts Share This
    /// Week in the More menu, and a tap brings up the share sheet.
    @MainActor
    func testShareThisWeekSharesTheCard() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopDemoTransitions", "3")
        waitForLibrary(app)
        let more = byID(app, "library.more")
        waitFor(more, "the Library's More menu", settle: 0.5)
        more.tap()
        let share = byID(app, "library.shareWeek")
        waitFor(share, "Share This Week in the More menu", settle: 0.5)
        XCTAssertTrue(share.isHittable, "Share This Week is on screen in the menu")
        XCTAssertEqual(share.label, "Share This Week")
        attachShot("week-card-menu", settle: 0.3)
        share.tap()
        XCTAssertTrue(waitForShareSheet(app), "a tap on Share This Week brought up no share sheet")
    }

    /// Whether the system's share sheet is up: its activity list, its title bar, or its Copy action.
    @MainActor
    private func waitForShareSheet(_ app: XCUIApplication, timeout: TimeInterval = 20) -> Bool {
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
