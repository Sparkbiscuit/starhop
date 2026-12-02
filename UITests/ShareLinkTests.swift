import XCTest

/// The shared sheet (docs/design/share-links.md): a share link's set opens over the window, says what each song
/// is to this library, and Add brings it in. `-StarhopOpenShare` makes the link from the made-up library's
/// songs and asks no catalog (App/Debug/SharedLinkDebug.swift).
final class ShareLinkTests: StarhopUITestCase {
    /// "Late at Harbour": the three library songs, two Apple Music songs and two that Apple Music hasn't got, in
    /// turn. Each row says which; Add brings the four new songs and six ideas in and closes the sheet.
    @MainActor
    func testSharedSetSaysWhatEachSongIsAndAdds() throws {
        let app = try launch(.madeUp, "-StarhopOpenShare", "mix")
        let title = byID(app, "shared.title")
        waitFor(title, "the shared sheet")
        XCTAssertEqual(title.label, "Late at Harbour")

        let add = byID(app, "shared.add")
        let matched = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: add)
        XCTAssertEqual(XCTWaiter.wait(for: [matched], timeout: 15), .completed, "Add waits for the songs to match")

        // Rows in turn: in the library, New (nothing under the artist), in the library, Not in Apple Music.
        XCTAssertTrue(byID(app, "shared.row.0").label.contains("In your library"))
        let new = byID(app, "shared.row.1").label
        XCTAssertFalse(new.contains("In your library") || new.contains("Not in Apple Music"), new)
        XCTAssertTrue(byID(app, "shared.row.2").label.contains("In your library"))
        XCTAssertTrue(byID(app, "shared.row.3").label.contains("Not in Apple Music"))
        XCTAssertEqual(byID(app, "shared.adds").label, "Adds 4 new songs and 6 transitions as ideas.")

        add.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10), "Add closes the sheet")
    }

    /// A link cut short shows only the night and two lines, with Cancel and no Add.
    @MainActor
    func testBrokenLinkSaysSo() throws {
        let app = try launch(.madeUp, "-StarhopOpenShare", "broken")
        let problem = byID(app, "shared.problem")
        waitFor(problem, "the broken link's sheet")
        XCTAssertEqual(problem.label, "This link didn't come through whole")
        XCTAssertFalse(byID(app, "shared.add").exists)
        byID(app, "shared.cancel").tap()
        XCTAssertTrue(problem.waitForNonExistence(timeout: 5), "Cancel closes the sheet")
    }
}
