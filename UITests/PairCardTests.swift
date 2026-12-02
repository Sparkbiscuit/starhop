import XCTest

/// The pair card (docs/design/pair-card.md) is offered on the free plan: the transition page's Share, and Share
/// as Image first in a Try Next row's context menu. The Mac's Transition menu isn't covered here.
final class PairCardTests: StarhopUITestCase {
    /// Wasted to Ritual, an unrated idea: Share is on (its band, not Proven), with nothing rendered until a
    /// destination asks for the file. A sheet on iPhone, the inspector's top row on iPad.
    @MainActor
    func testTransitionPageCanShareItsImageOnFree() throws {
        let app = try launch(.nicks, "-StarhopTransition", "Wasted|Ritual", "-StarhopPro", "free")
        waitFor(byID(app, "transition.editor"), "the transition page", settle: 0.5)
        let share = byID(app, "transition.share")
        waitFor(share, "the transition page's Share button", settle: 0)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: share)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed, "the pair card is ready to share")
    }

    /// A long press on a Try Next row on Wasted's page: Share as Image heads the menu.
    @MainActor
    func testTryNextRowMenuOffersShareAsImageFirstOnFree() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted", "-StarhopPro", "free")
        waitForSong(app)
        let row = byIDPrefix(app, "song.tryNext.")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Try Next on Wasted's page")
        // Drag the page (on iPad, the inspector: the row's own column) up until the row is on screen.
        for _ in 0..<6 where !row.isHittable {
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: row.frame.midX, dy: app.frame.height * 0.75))
            start.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: row.frame.midX, dy: app.frame.height * 0.35)))
            pause(0.5)
        }
        XCTAssertTrue(row.exists && row.isHittable, "a Try Next row on Wasted's page")
        row.press(forDuration: 1.2)
        let share = app.buttons["Share as Image"].firstMatch
        waitFor(share, "Share as Image in the row's context menu", settle: 0.4, timeout: 5)
        XCTAssertTrue(share.isEnabled, "Share as Image is on, free")
        // The menu's items, top to bottom: Share as Image is the first.
        // Only the menu's own items: the buttons in Share as Image's column (on iPad the list behind is a collection
        // view too, and its rows aren't the menu's).
        let column = share.frame
        let items = app.collectionViews.buttons.allElementsBoundByIndex.filter {
            $0.exists && $0.frame.height > 0 && abs($0.frame.minX - column.minX) < 2 && abs($0.frame.width - column.width) < 2
        }
        if let first = items.min(by: { $0.frame.minY < $1.frame.minY }) {
            XCTAssertEqual(first.label, "Share as Image", "Share as Image heads the menu")
        }
    }
}
