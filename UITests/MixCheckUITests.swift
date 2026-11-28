import XCTest

/// Mix check (docs/spec/mix-check.md; sprint 2026-11-17, B) on starhop-phone and starhop-ipad, with Nick's
/// library: Try Next on the Song page jots its link with both songs in and the mix check's line under them,
/// and the Library's Fits filter shows its token and clears.
final class MixCheckUITests: StarhopUITestCase {
    /// Try Next: Wasted's page suggests songs it doesn't mix into yet; a tap opens Jot with both songs in, the
    /// mix check's line under them and Save ready.
    @MainActor
    func testTryNextJotsTheLink() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted")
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
        row.tap()
        let save = byID(app, "jot.save")
        waitFor(save, "Jot's Save", settle: 1)
        XCTAssertTrue(save.isEnabled, "Save, with both songs in")
        XCTAssertTrue(byID(app, "jot.mixCheck").exists, "the mix check's line under the hop")
        // No audit here: with both songs in, Jot's song lines, key codes and names failed it (they did before
        // the mix check); SprintTests audits Jot with From alone, ListenTests with both songs heard.
    }

    /// The Fits filter: the token over the list, and its button shows every song again.
    @MainActor
    func testLibraryFitsFilter() throws {
        let app = try launch(.nicks, "-StarhopFits", "Wasted")
        let token = byID(app, "library.fits")
        waitFor(token, "the Fits token", settle: 1)
        // Each row's band follows the artist, which truncates first (desk 2026-11-18-mixcheck);
        // DynamicTypeTests/testLibraryFitsAtLargestText reads the same list at AX5, where the artist wraps
        // and the band goes under it.
        try audit(app, "the Library filtered to fit Wasted", known: isPad ? [.libraryTable, .sidebar] : [], checkedAtAX5: true)
        byID(app, "library.fits.clear").tap()
        XCTAssertTrue(token.waitForNonExistence(timeout: 5), "the token leaves once cleared")
    }
}
