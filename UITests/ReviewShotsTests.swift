import XCTest

/// Not checks: the App Review screenshots for the three in-app purchases (App Store Connect asks for one each),
/// of the plans screen with real prices (the StarhopUITests scheme's StoreKit configuration), portrait on
/// iPhone. `review-plans-monthly`, `-yearly` and `-lifetime`.
final class ReviewShotsTests: StarhopUITestCase {
    @MainActor
    func testPlansForReview() throws {
        try XCTSkipIf(isPad, "iPhone only")
        let app = try launch(.madeUp, "-StarhopPro", "free", "-StarhopPlans", "upgrade")
        waitFor(byID(app, "plans.title"), "the plans screen", settle: 1)
        waitForPrices(app)

        func card(_ name: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        }
        let monthly = card("Starhop Pro Monthly")
        let yearly = card("Starhop Pro Yearly")
        XCTAssertTrue(monthly.waitForExistence(timeout: 10), "the Monthly card")
        XCTAssertTrue(yearly.exists, "the Yearly card")

        // Lifetime is its own purchase button above the cards: scrolled to where it shows whole, for all three shots.
        let lifetime = byID(app, "plans.lifetime")
        for _ in 0..<6 where !(lifetime.exists && lifetime.frame.maxY <= yearly.frame.minY + 2) {
            app.swipeUp()
            pause(0.6)
        }
        monthly.tap()
        attachShot("review-plans-monthly", settle: 0.8)
        yearly.tap()
        attachShot("review-plans-yearly", settle: 0.8)
        // Lifetime has no card to select; the shot is the same screen with its price showing.
        attachShot("review-plans-lifetime", settle: 0.8)
    }
}
