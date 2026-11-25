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
    @MainActor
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

    @MainActor
    private func openTapTempo(_ app: XCUIApplication) {
        let bpm = byID(app, "stat.bpm")
        waitFor(bpm, "the BPM column on Song", settle: 0.5)
        bpm.tap()
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tap Tempo")).firstMatch
        waitFor(item, "Tap Tempo in the BPM menu", settle: 0.5)
        item.tap()
        waitFor(byID(app, "tapTempo.pad"), "Tap Tempo's pad", settle: 0.8)
    }

    // MARK: - Booth

    /// iPad with a keyboard: Booth's search takes N and a digit as typing. Add Next (N) and the ratings (0 to
    /// 5) are plain-key menu shortcuts, off while a field has focus (`AppModel.isEditingText`); Booth's
    /// search never set it, so the keys went to the page behind the night and the field stayed empty.
    @MainActor
    func testBoothSearchTakesPlainKeysAsTyping() throws {
        try XCTSkipUnless(isPad, "plain-key shortcuts are a hardware keyboard's")
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopSong", "Low Tide", "-StarhopBooth", "Low Tide")
        waitFor(byID(app, "booth.now"), "Booth's Now, on Low Tide", settle: 1)
        connectHardwareKeyboard(app)
        byID(app, "booth.request").tap()
        let field = byID(app, "booth.search")
        waitFor(field, "Request's search", settle: 1)
        field.tap()
        app.typeKey("n", modifierFlags: [])
        app.typeKey("5", modifierFlags: [])
        pause(0.6)
        XCTAssertEqual(field.value as? String, "n5", "N and 5 should be typed into Booth's search, not taken by the menu")
    }

    /// iPad with a keyboard: with Booth up and no field focused, N does nothing at all. It used to ask the
    /// page behind the cover for the Song Picker, which came up when End Night closed Booth.
    @MainActor
    func testPlainKeysDoNothingBehindBooth() throws {
        try XCTSkipUnless(isPad, "plain-key shortcuts are a hardware keyboard's")
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopSong", "Low Tide", "-StarhopBooth", "Low Tide")
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on Low Tide", settle: 1)
        connectHardwareKeyboard(app)
        app.typeKey("n", modifierFlags: [])
        pause(1)
        endTheNight(app)
        XCTAssertTrue(now.waitForNonExistence(timeout: 8), "End Night closes Booth")
        pause(2)
        XCTAssertFalse(isPickerUp(app), "N pressed in Booth opened the Song Picker behind it")
    }

    /// Jot asked for during a night (⌘N on iPad, `starhop://jot` as the Action button and Control Center send
    /// it on iPhone) comes up inside Booth. A sheet from the window under the cover never presented, and came
    /// up after End Night. Closing it leaves the night where it was, and End Night leaves no Jot behind.
    @MainActor
    func testJotComesUpInsideBooth() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopBooth", "Low Tide")
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on Low Tide", settle: 1)
        if isPad {
            connectHardwareKeyboard(app)
            app.typeKey("n", modifierFlags: .command)
        } else {
            app.open(try XCTUnwrap(URL(string: "starhop://jot")))
        }
        waitFor(byID(app, "jot.from"), "Jot's From field, over Booth", settle: 1, timeout: 20)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(byID(app, "jot.from").waitForNonExistence(timeout: 8), "Cancel closes Jot")
        waitFor(now, "Booth's Now, still the night's", settle: 0.5)
        endTheNight(app)
        XCTAssertTrue(now.waitForNonExistence(timeout: 8), "End Night closes Booth")
        pause(2)
        XCTAssertFalse(byID(app, "jot.from").exists, "Jot came up again after End Night")
    }

    /// End, then End Night, from Booth's own buttons.
    @MainActor
    private func endTheNight(_ app: XCUIApplication) {
        byID(app, "booth.end").tap()
        let endNight = byID(app, "booth.end.endNight")
        waitFor(endNight, "the end sheet", settle: 0.5)
        endNight.tap()
    }
}
