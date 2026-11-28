import XCTest

/// The plans screen (docs/design/plans-screen.md) for each reason, opened by `-StarhopPlans <reason>` on the
/// free plan. Its prices come from the StoreKit configuration the StarhopUITests scheme's test action runs
/// with (project.yml), so a run without it fails here rather than shooting an empty screen. Each checks the
/// headline, the three prices, Restore Purchases, Redeem Code, the Terms of Use and Privacy Policy links, and
/// the close, passes the audit, and is attached as `plans-<reason>`.
final class PlansScreenTests: StarhopUITestCase {
    @MainActor
    func testOnboarding() throws {
        let app = try openPlans("onboarding", headline: "Starhop Pro")
        XCTAssertTrue(byID(app, "plans.continueFree").exists, "onboarding's close is Continue Free")
        XCTAssertFalse(byID(app, "plans.close").exists, "and not the system's close")
    }

    @MainActor
    func testTransitionLimit() throws {
        let app = try openPlans("transitionLimit", headline: "Save your 21st transition.")
        XCTAssertTrue(byID(app, "plans.close").exists, "the system's close")
    }

    @MainActor
    func testBigImport() throws {
        let app = try openPlans("bigImport:143", headline: "Keep all 143 transitions.")
        XCTAssertTrue(byID(app, "plans.close").exists, "the system's close")
    }

    /// Starhop Pro… from About or the menus. Also the App Review screenshot (`iap-review`): on iPhone 17 Pro,
    /// 1206 × 2622, the store as a reviewer meets it.
    @MainActor
    func testUpgrade() throws {
        let app = try openPlans("upgrade", headline: "Starhop Pro")
        let close = byID(app, "plans.close")
        XCTAssertTrue(close.exists, "the system's close")
        if !isPad { attachShot("iap-review", settle: 0.3) }
        close.tap()
        XCTAssertTrue(byID(app, "plans").waitForNonExistence(timeout: 5), "the close closes it")
    }

    /// The other reasons: each one's headline over the same store.
    @MainActor
    func testEveryOtherReason() throws {
        let reasons = [
            ("setLimit", "Make your second set."),
            ("paths", "Find the way to any request."),
            ("booth", "Take Starhop to the decks."),
            ("export", "Take your set anywhere."),
            ("sync", "Your library, on every device."),
        ]
        for (reason, headline) in reasons {
            let app = try launch(.madeUp, "-StarhopPro", "free", "-StarhopPlans", reason)
            let title = byID(app, "plans.title")
            waitFor(title, "the plans screen for \(reason)", settle: 1)
            XCTAssertEqual(title.label, headline, "\(reason)'s headline")
            XCTAssertTrue(byID(app, "plans.close").exists, "\(reason) has the system's close")
            // plans-screen.md's own shots: booth on iPhone, paths on iPad.
            if reason == "booth" || reason == "paths" { attachShot("plans-\(reason)") }
            app.terminate()
        }
    }

    /// AX5: the headline wraps whole, the rows wrap under their glyphs, the pinned plans stay usable.
    @MainActor
    func testLargestText() throws {
        let app = try launch(.madeUp, "-StarhopPro", "free", "-StarhopPlans", "onboarding", largestText: true)
        waitFor(byID(app, "plans.title"), "the plans screen at AX5", settle: 1)
        waitForPrices(app)
        attachShot("plans-onboarding-ax5", settle: 0.3)
    }

    // MARK: -

    /// Opens the plans screen for `reason` and checks what every one has; returns the app with it up.
    @MainActor
    private func openPlans(_ reason: String, headline: String, file: StaticString = #filePath, line: UInt = #line) throws -> XCUIApplication {
        let app = try launch(.madeUp, "-StarhopPro", "free", "-StarhopPlans", reason)
        let title = byID(app, "plans.title")
        waitFor(title, "the plans screen for \(reason)", settle: 1, file: file, line: line)
        XCTAssertEqual(title.label, headline, "\(reason)'s headline", file: file, line: line)
        waitForPrices(app, file: file, line: line)
        XCTAssertTrue(byID(app, "plans.reassurance").exists, "the reassurance", file: file, line: line)
        XCTAssertTrue(byID(app, "plans.lifetime").exists, "Lifetime under the rows", file: file, line: line)
        for words in ["Restore", "Redeem", "Terms", "Privacy"] {
            let control = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
            XCTAssertTrue(control.exists, "the plans screen has \(words)", file: file, line: line)
        }
        attachShot("plans-\(reason.replacingOccurrences(of: ":143", with: ""))", settle: 0.3)
        try audit(app, "the plans screen, \(reason)", known: [.storeKitControls], modal: true, file: file, line: line)
        return app
    }
}
