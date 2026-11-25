import XCTest

/// The defects the 2026-11-18 code audit found in the feature screens (each a flow that went wrong, so each is
/// tested through the screens a person uses). Library: Back Up Library in the Sort menu. Song: Tap Tempo's
/// keys. The Booth, Jot and vanished-song cases are further down.
final class FeatureAuditTests: StarhopUITestCase {
    // MARK: - Library

    /// Back Up Library is in the Sort menu, outside its pickers, and a tap shares the backup: the system's
    /// share sheet comes up. It used to sit inside the sort Picker's content, one more choice that did nothing.
    @MainActor
    func testBackUpLibraryFromTheSortMenuShares() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        let sort = app.buttons["Sort"].firstMatch
        waitFor(sort, "the Library's Sort menu", settle: 0.5)
        sort.tap()
        let backup = byID(app, "library.backup")
        waitFor(backup, "Back Up Library in the Sort menu", settle: 0.5)
        XCTAssertTrue(backup.isHittable, "Back Up Library is on screen in the menu")
        backup.tap()
        XCTAssertTrue(waitForShareSheet(app), "a tap on Back Up Library brought up no share sheet")
    }

    /// Whether the system's share sheet is up: its activity list, its title bar, or its Copy action.
    func waitForShareSheet(_ app: XCUIApplication, timeout: TimeInterval = 20) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if app.otherElements["ActivityListView"].exists || app.collectionViews["ActivityListView"].exists
                || app.navigationBars["UIActivityContentView"].exists || app.buttons["Copy"].exists {
                return true
            }
            pause(0.5)
        }
        return false
    }

    // MARK: - Song

    /// Tap Tempo on a hardware keyboard: Escape closes the sheet (it was counted as a tap, like every key),
    /// and Return, once there's a tempo from four taps, uses it and closes. Any other key still taps.
    @MainActor
    func testTapTempoKeepsEscapeAndReturn() throws {
        try XCTSkipUnless(isPad, "Escape and Return are hardware keyboard keys")
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted")
        waitForSong(app)
        connectHardwareKeyboard(app)

        openTapTempo(app)
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(byID(app, "tapTempo.pad").waitForNonExistence(timeout: 5), "Escape didn't close Tap Tempo")

        openTapTempo(app)
        for _ in 0..<4 {
            app.typeKey("x", modifierFlags: [])
            pause(0.4)
        }
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(byID(app, "tapTempo.pad").waitForNonExistence(timeout: 5), "Return didn't use the tempo and close Tap Tempo")
    }

    private func openTapTempo(_ app: XCUIApplication) {
        let bpm = byID(app, "stat.bpm")
        waitFor(bpm, "the BPM column on Song", settle: 0.5)
        bpm.tap()
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tap Tempo")).firstMatch
        waitFor(item, "Tap Tempo in the BPM menu", settle: 0.5)
        item.tap()
        waitFor(byID(app, "tapTempo.pad"), "Tap Tempo's pad", settle: 0.8)
    }
}
