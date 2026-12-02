import XCTest

/// Both image shares are available on the free plan, including on a set with a locked flow chart.
final class ShareCardTests: StarhopUITestCase {
    @MainActor
    func testFindAPathCanShareItsImageOnFree() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopRoute", "Ritual|Spring", "-StarhopPro", "free")
        waitFor(byID(app, "route.saveChain"), "the path in Find a Path")
        let share = byID(app, "route.share")
        waitFor(share, "Find a Path's Share button", settle: 0)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: share)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
    }

    @MainActor
    func testStarMapImageComesFirstInTheSetShareMenuOnFree() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopDemoMixSet", "YES", "-StarhopSet", "Mix check", "-StarhopPro", "free")
        waitFor(byID(app, "set.flow.locked"), "the free plan's second set")
        let title = app.navigationBars.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Mix check")).firstMatch
        waitFor(title, "the set's title menu")
        // The card renders ahead from when the page opens (after a 400 ms settle); give it time before the menu,
        // whose items don't refresh while it's open.
        Thread.sleep(forTimeInterval: 3)
        title.tap()
        // A menu inside the title menu is a UIKit menu: SwiftUI's identifiers don't reach it, so find it by its words.
        let share = app.buttons["Share"].firstMatch
        waitFor(share, "the set's Share menu", settle: 0.4, timeout: 5)
        share.tap()

        let image = app.buttons["Star Map (Image)"].firstMatch
        waitFor(image, "the Star Map image export", settle: 0.4, timeout: 5)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: image)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed, "the Star Map image is ready to share")
        let sheet = app.buttons["Set Sheet (Text)"].firstMatch
        waitFor(sheet, "the text set sheet export", settle: 0)
        XCTAssertLessThan(image.frame.minY, sheet.frame.minY, "the image is above the existing exports")
    }
}
