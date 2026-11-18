import XCTest

/// The Apple Music backfill made visible (2026-11-18: Nick's 240 imported songs sat bare with nothing saying
/// whether anything was happening). With `-StarhopFakeBackfill 3` the backfill takes two seconds over each of
/// the made-up library's three songs and finds nothing, so these run without Apple Music.
final class LibraryProgressTests: StarhopUITestCase {
    /// The Library's subtitle says it's finding songs in Apple Music, counting down, with the ring on iPad
    /// once the first song is done (at 0% the words carry it alone); once it's done, the line and the ring
    /// leave.
    @MainActor
    func testLibrarySaysWhileFindingSongs() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopFakeBackfill", "3")
        waitForLibrary(app)
        let finding = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "songs · finding")).firstMatch
        XCTAssertTrue(finding.waitForExistence(timeout: 15), "the Library's subtitle says it's finding songs in Apple Music")
        XCTAssertTrue(finding.label.hasPrefix("3 songs · finding "), "the count, then the work: \(finding.label)")
        if isPad {
            XCTAssertTrue(byID(app, "library.work.ring").waitForExistence(timeout: 10),
                          "the ring in the toolbar once the first song is done")
        }
        attachShot("library-finding", settle: 0.3)
        XCTAssertTrue(finding.waitForNonExistence(timeout: 30), "the line leaves once every song has been looked up")
        if isPad {
            XCTAssertFalse(byID(app, "library.work.ring").exists, "the ring leaves with it")
        }
    }

    /// A song still waiting for its preview says so under its stats instead of leaving the question marks
    /// bare, and the line leaves when the lookup is done.
    @MainActor
    func testSongSaysWhileReading() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopSong", "Warehouse Edit", "-StarhopFakeBackfill", "3")
        waitForSong(app)
        let reading = byID(app, "stat.reading")
        XCTAssertTrue(reading.waitForExistence(timeout: 15), "Warehouse Edit's page says its BPM and key are on the way")
        XCTAssertEqual(reading.label, "Reading BPM and key…")
        attachShot("song-reading", settle: 0.3)
        XCTAssertTrue(reading.waitForNonExistence(timeout: 30), "the line leaves once the lookup is done")
    }
}
