import XCTest

/// Starhop Pro's free plan (docs/spec/monetization.md, Gating): 20 transitions, then the plans sheet. The
/// made-up library is topped up to the limit (`-StarhopDemoTransitions`) and is free or Pro by the debug flag
/// (`-StarhopPro`), so StoreKit isn't asked.
final class ProGateTests: StarhopUITestCase {
    /// Free with 20 transitions: Add brings the plans sheet, leading with the 21st transition, and not Jot.
    /// Its close goes back to the Library, where nothing changed.
    @MainActor
    func testFreeAtTheLimitGetsThePlans() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopPro", "free", "-StarhopDemoTransitions", "20")
        waitForLibrary(app)
        let add = byID(app, "toolbar.add")
        waitFor(add, "Add in the toolbar")
        add.tap()
        let close = byID(app, "plans.close")
        waitFor(close, "the plans sheet's close, after Add at 20 transitions")
        let headline = byID(app, "plans.title")
        waitFor(headline, "the plans sheet's headline")
        XCTAssertTrue(headline.label.contains("21st"), "it leads with the 21st transition: \(headline.label)")
        XCTAssertFalse(byID(app, "jot.from").exists, "Jot doesn't open with the free plan full")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "the plans sheet closes")
        XCTAssertFalse(byID(app, "jot.from").exists, "and Jot doesn't follow it")
    }

    /// Pro with the same 20: Add opens Jot, and no plans sheet.
    @MainActor
    func testProAtTheLimitJots() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopPro", "pro", "-StarhopDemoTransitions", "20")
        waitForLibrary(app)
        let add = byID(app, "toolbar.add")
        waitFor(add, "Add in the toolbar")
        add.tap()
        waitFor(byID(app, "jot.from"), "Jot's From field, on Pro at 20 transitions")
        XCTAssertFalse(byID(app, "plans.close").exists, "no plans sheet on Pro")
    }

    /// Free with 19: the 20th still fits, so Add opens Jot.
    @MainActor
    func testFreeUnderTheLimitJots() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopPro", "free", "-StarhopDemoTransitions", "19")
        waitForLibrary(app)
        let add = byID(app, "toolbar.add")
        waitFor(add, "Add in the toolbar")
        add.tap()
        waitFor(byID(app, "jot.from"), "Jot's From field, on the free plan at 19 transitions")
        XCTAssertFalse(byID(app, "plans.close").exists, "no plans sheet under the limit")
    }

    /// Free with two sets: the flow chart is the first set's, and the second's is locked, with See Plans.
    @MainActor
    func testFreeLocksTheFlowChartPastTheFirstSet() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopDemoMixSet", "YES", "-StarhopSet", "Mix check", "-StarhopPro", "free")
        waitFor(byID(app, "set.flow.locked"), "the locked flow chart on the free plan's second set", settle: 1)
        attachShot("set-flow-locked")
        XCTAssertFalse(byID(app, "set.flow").exists, "the second set doesn't draw the chart on the free plan")
    }
}
