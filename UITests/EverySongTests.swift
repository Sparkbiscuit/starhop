import XCTest

/// Every song in the sky, and never a "?" (docs/design/usability-1.md, 2), on Nick's library plus the songs
/// `-StarhopDemoKeyless` adds: eight with keys and no transitions, five with no key and no preview.
final class EverySongTests: StarhopUITestCase {
    /// The sky shows every song by default: a song with no key is a star under "No key yet", and the line
    /// over the view control says, in the Library's words, that keys are being read.
    @MainActor
    func testSkyShowsEverySongWhileKeysAreFound() throws {
        let app = try launch(
            .nicks, "-StarhopMapMode", "network", "-StarhopNetworkArrangement", "wheel", "-StarhopDemoKeyless", "pending"
        )
        let line = byID(app, "starMap.keyFinding")
        waitFor(line, "the line about keys", settle: 2)
        XCTAssertTrue(
            line.label.hasPrefix("Reading BPM and key, ") || line.label.hasPrefix("Finding "), "the line reads \(line.label)"
        )
        let caption = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "No key yet")).firstMatch
        XCTAssertTrue(caption.exists, "No key yet, over the cluster")
        let keyless = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Neon Weather,")).firstMatch
        XCTAssertTrue(keyless.exists, "a song with no key is a star")
        XCTAssertTrue(keyless.label.contains("Key unknown"), "its star says Key unknown: \(keyless.label)")
        let unlinked = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Harbour Lights,")).firstMatch
        XCTAssertTrue(unlinked.exists, "a song with no transitions is a star")
        try audit(app, "the sky with every song", known: isPad ? [.sidebar] : [])
    }

    /// Nothing will find these keys (no preview, and Apple Music doesn't know them): once the backfill has
    /// tried, the line says so, and points at the song's page.
    @MainActor
    func testSkySaysWhichSongsHaveNoKey() throws {
        let app = try launch(.nicks, "-StarhopMapMode", "network", "-StarhopNetworkArrangement", "constellations", "-StarhopDemoKeyless", "YES")
        let line = byID(app, "starMap.keyFinding")
        // The queues look a few seconds after launch; until they've tried, nothing is called keyless for good.
        waitFor(line, "the line about keys", settle: 1, timeout: 30)
        // Nick's 32 songs are read first (about 70 seconds on the simulator), then the five are looked for.
        let deadline = Date().addingTimeInterval(180)
        while !line.label.hasSuffix("Set one on the song's page."), Date() < deadline { pause(0.5) }
        XCTAssertTrue(line.label.hasSuffix("Set one on the song's page."), "the line reads \(line.label)")
    }

    /// The Library never says "?": a song with no key has an empty badge, spoken "Key unknown", and its BPM is
    /// blank.
    @MainActor
    func testLibraryHasNoQuestionMarks() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopDemoKeyless", "pending", "-StarhopSearch", "Neon")
        waitForLibrary(app)
        pause(2)
        let marks = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "?"))
        XCTAssertEqual(marks.count, 0, "no ? anywhere in the Library")
        let unknown = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Key unknown"))
        XCTAssertGreaterThan(unknown.count, 0, "an empty key badge says Key unknown")
    }
}
