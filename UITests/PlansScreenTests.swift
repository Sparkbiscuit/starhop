import XCTest

/// The plans screen (docs/design/plans-screen.md) for each reason, opened by `-StarhopPlans <reason>` on the
/// free plan. Its prices come from the StoreKit configuration the StarhopUITests scheme's test action runs
/// with (project.yml), so a run without it fails here rather than shooting an empty screen. Each checks the
/// headline, the three prices, Restore Purchases, Redeem Code, the Terms of Use and Privacy Policy links, and
/// the close, passes the audit, and is attached as `plans-<reason>`. The UI tests never sync
/// (`-StarhopSyncOff`), so iCloud sync is never listed, as in a Release build before sync ships.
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

    /// Restore Purchases asks the App Store, which on a simulator with no Apple Account asks to sign in.
    /// Cancelling that says nothing: no alert of ours, the sheet stays, and Restore Purchases is back. (What a
    /// restore finds, or doesn't, needs a signed-in sandbox account on a device.) Nothing is ever typed into
    /// the sign-in.
    @MainActor
    func testRestoreAsksTheAppStore() throws {
        let app = try launch(.madeUp, "-StarhopPro", "free", "-StarhopPlans", "upgrade")
        let restore = byID(app, "plans.restore")
        waitFor(restore, "Restore Purchases", settle: 1)
        XCTAssertTrue(restore.isHittable, "Restore Purchases is on screen")
        restore.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // "Sign in to Apple Account", matched on its start: the whole title didn't match as typed (a no-break
        // space in "Apple Account", most likely).
        let signIn = springboard.alerts.matching(NSPredicate(format: "label BEGINSWITH %@", "Sign in to Apple")).firstMatch
        let cancel = springboard.alerts.buttons.matching(NSPredicate(format: "label == %@", "Cancel")).firstMatch
        // Left up, the sign-in would sit over every test after this one.
        addTeardownBlock { @MainActor in
            if cancel.exists { cancel.tap() }
        }
        pause(3)
        attachShot("plans-restore-signin")
        waitFor(signIn, "the App Store's sign-in after Restore Purchases", settle: 0.5)
        cancel.tap()
        XCTAssertTrue(signIn.waitForNonExistence(timeout: 5), "Cancel closes the sign-in")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: restore)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed, "Restore Purchases again, not its spinner")
        pause(1)
        XCTAssertFalse(app.alerts.firstMatch.exists, "a cancelled sign-in says nothing")
        XCTAssertTrue(byID(app, "plans").exists, "and the plans screen stays")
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
            // Sync's own reason leads with its row, which only the sync line's See Plans asks for; so the
            // query that finds it missing on the other reasons finds it here.
            XCTAssertEqual(syncRow(app).exists, reason == "sync", "iCloud sync is listed for \(reason)'s screen only if that's the reason")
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
        XCTAssertTrue(byID(app, "plans.continueFree").isHittable, "Continue Free stays in the bar, not its overflow menu")
        XCTAssertTrue(byID(app, "plans.restore").isHittable, "and Restore Purchases beside it")
        attachShot("plans-onboarding-ax5", settle: 0.3)
    }

    /// Lifetime scrolls clear of the pinned plans: scrolled to the end it sits wholly above the cards, and nothing
    /// of it shows through them (`plans-onboarding-scrolled`).
    @MainActor
    func testLifetimeScrollsClearOfThePlans() throws {
        let app = try launch(.madeUp, "-StarhopPro", "free", "-StarhopPlans", "onboarding")
        waitFor(byID(app, "plans.title"), "the plans screen", settle: 1)
        waitForPrices(app)
        let yearly = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Starhop Pro Yearly")).firstMatch
        let lifetime = byID(app, "plans.lifetime")
        XCTAssertTrue(yearly.waitForExistence(timeout: 5), "the Yearly card")
        for _ in 0..<6 where !(lifetime.exists && lifetime.frame.maxY <= yearly.frame.minY + 2) {
            app.swipeUp()
            pause(0.6)
        }
        attachShot("plans-onboarding-scrolled", settle: 0.3)
        XCTAssertLessThanOrEqual(lifetime.frame.maxY, yearly.frame.minY + 2, "Lifetime scrolls to above the plans")
        XCTAssertTrue(lifetime.isHittable, "and can be tapped")
    }

    // MARK: -

    /// The plans screen's iCloud sync row, by its words (the iPad sidebar's "iCloud sync is off" line shows
    /// beside the sheet).
    @MainActor
    private func syncRow(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "iCloud sync across iPhone, iPad and Mac")).firstMatch
    }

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
        XCTAssertFalse(syncRow(app).exists, "iCloud sync isn't listed on a launch that doesn't sync", file: file, line: line)
        for words in ["Restore", "Redeem", "Terms", "Privacy"] {
            let control = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
            XCTAssertTrue(control.exists, "the plans screen has \(words)", file: file, line: line)
        }
        attachShot("plans-\(reason.replacingOccurrences(of: ":143", with: ""))", settle: 0.3)
        try audit(app, "the plans screen, \(reason)", known: [.storeKitControls], modal: true, file: file, line: line)
        return app
    }
}
