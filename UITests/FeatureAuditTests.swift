import XCTest

/// The defects the 2026-11-18 code audit found in the feature screens (each a flow that went wrong, so each is
/// tested through the screens a person uses). Library: Back Up Library and Tempo Range in the Library's More menu. About:
/// Give a Friend Two Weeks of Pro (1.1). Song: Tap Tempo's keys. The Booth, Jot and vanished-song cases are further down.
final class FeatureAuditTests: StarhopUITestCase {
    // MARK: - Library

    /// Back Up Library is in the Library's More menu (…), outside the sort pickers, and a tap shares the backup: the system's
    /// share sheet comes up. It used to sit inside the sort Picker's content, one more choice that did nothing.
    @MainActor
    func testBackUpLibraryFromTheMoreMenuShares() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        let more = byID(app, "library.more")
        waitFor(more, "the Library's More menu", settle: 0.5)
        more.tap()
        let backup = byID(app, "library.backup")
        waitFor(backup, "Back Up Library in the More menu", settle: 0.5)
        XCTAssertTrue(backup.isHittable, "Back Up Library is on screen in the menu")
        backup.tap()
        XCTAssertTrue(waitForShareSheet(app), "a tap on Back Up Library brought up no share sheet")
    }

    /// Tempo Range, in the Library's More menu (iPhone and iPad have no Settings screen): picking 100 to 200
    /// moves an analyzer tempo under 100 up an octave in place, with no re-read. Dummo Loop's preview read
    /// 98.7 in the default 78 to 156; drum and bass's range makes it 197.4. The analyzer is off, so only the
    /// setting moves it.
    @MainActor
    func testTempoRangeFromTheMoreMenuMovesAnalyzerTempos() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSearch", "Dummo", "-StarhopNoBackground", "YES")
        waitForLibrary(app)
        func showing(_ text: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }
        waitFor(showing("98.7"), "Dummo Loop at 98.7 BPM", settle: 0.5)
        byID(app, "library.more").tap()
        let tempoRange = byID(app, "library.tempoRange")
        waitFor(tempoRange, "Tempo Range in the More menu", settle: 0.5)
        tempoRange.tap()
        let drumAndBass = byID(app, "library.tempoRange.100")
        waitFor(drumAndBass, "the drum and bass range in Tempo Range", settle: 0.8)
        attachShot("tempo-range-menu")
        drumAndBass.tap()
        XCTAssertTrue(showing("197.4").waitForExistence(timeout: 15), "Dummo Loop's tempo should move up an octave")
        XCTAssertFalse(showing("98.7").exists, "and not still read 98.7")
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

    /// The set page's Edit button keeps its identifier and reads Done once it's tapped (GateShotsFinal's
    /// testSetPageInEditMode lost it after the tap on iPhone). The message lists the bar's buttons.
    @MainActor
    func testSetPageEditButtonSurvivesEditMode() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest")
        waitFor(setRows(app).firstMatch, "the set page", settle: 2)
        // Edit in the bar on the iPad, or in the title's menu on an iPhone (the AD's call, 2026-12-05).
        tapSetEdit(app, title: "Longest chain")
        pause(1)
        let bar = app.navigationBars.allElementsBoundByIndex.flatMap { $0.buttons.allElementsBoundByIndex }
            .map { "\($0.identifier)|\($0.label)" }
        let after = byID(app, "set.edit")
        XCTAssertTrue(after.exists, "Edit's button is gone after the tap; the bar has \(bar)")
        XCTAssertEqual(after.label, "Done", "the button should read Done in Edit mode; the bar has \(bar)")
    }

    // MARK: - About

    /// Give a Friend Two Weeks of Pro (docs/design/gift-pro.md) is in About on the free plan, under the plan line,
    /// and a tap shares the offer: the system's share sheet comes up.
    @MainActor
    func testAboutOffersTheGiftOnTheFreePlan() throws {
        let app = try launch(.madeUp, "-StarhopPro", "free", "-StarhopAbout", "YES")
        let gift = byID(app, "about.gift")
        waitFor(gift, "Give a Friend Two Weeks of Pro in About", settle: 0.5)
        XCTAssertTrue(gift.isHittable, "the gift row is on screen")
        let plan = byID(app, "about.plan")
        XCTAssertTrue(plan.exists, "About's plan line")
        XCTAssertGreaterThan(gift.frame.minY, plan.frame.maxY, "the gift row is under the plan line")
        gift.tap()
        XCTAssertTrue(waitForShareSheet(app), "a tap on the gift row brought up no share sheet")
    }

    /// Once the offer has ended (`-StarhopGiftEnded YES`: today past its end date) About leaves the row out.
    @MainActor
    func testAboutLeavesTheGiftOutOnceTheOfferEnds() throws {
        let app = try launch(.madeUp, "-StarhopPro", "free", "-StarhopAbout", "YES", "-StarhopGiftEnded", "YES")
        waitFor(byID(app, "about.support"), "About's Support row", settle: 0.5)
        XCTAssertFalse(byID(app, "about.gift").exists, "no gift row once the offer has ended")
    }

    // MARK: - Song

    /// Tap Tempo on a hardware keyboard: any key taps, four of them make a tempo (the handler that Escape and
    /// Return are now let through). Return and Escape themselves aren't tested here: XCUITest's Return and
    /// Escape never reached the app on the iPad, even to close Booth's end sheet, whose Escape worked before
    /// (a probe, 2026-11-24), so they need a hand check on an iPad or Mac keyboard.
    @MainActor
    func testTapTempoKeysTap() throws {
        try XCTSkipUnless(isPad, "a hardware keyboard's keys")
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted")
        waitForSong(app)
        connectHardwareKeyboard(app)
        openTapTempo(app)
        let pad = byID(app, "tapTempo.pad")
        for _ in 0..<4 {
            app.typeKey("x", modifierFlags: [])
            pause(0.4)
        }
        XCTAssertFalse((pad.value as? String ?? "").isEmpty, "four keys should have made a tempo")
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

    /// Jot asked for while one of Booth's own sheets is up (Request here) closes it and comes up in its place.
    /// A second sheet can't open over the first, so the request used to wait.
    @MainActor
    func testJotComesUpOverBoothsOwnSheet() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopBooth", "Low Tide")
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on Low Tide", settle: 1)
        byID(app, "booth.request").tap()
        waitFor(byID(app, "booth.search"), "Request's search", settle: 1)
        if isPad {
            connectHardwareKeyboard(app)
            app.typeKey("n", modifierFlags: .command)
        } else {
            app.open(try XCTUnwrap(URL(string: "starhop://jot")))
        }
        waitFor(byID(app, "jot.from"), "Jot's From field, in place of Request", settle: 1, timeout: 20)
        XCTAssertFalse(byID(app, "booth.search").exists, "Request closed to make room")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(byID(app, "jot.from").waitForNonExistence(timeout: 8), "Cancel closes Jot")
        waitFor(now, "Booth's Now, still the night's", settle: 0.5)
    }

    /// End, then End Night, from Booth's own buttons.
    @MainActor
    private func endTheNight(_ app: XCUIApplication) {
        byID(app, "booth.end").tap()
        let endNight = byID(app, "booth.end.endNight")
        waitFor(endNight, "the end sheet", settle: 0.5)
        endNight.tap()
    }

    /// A night is open (the app was quit with it on) and a different set's Booth button is pressed: Booth asks
    /// before it starts a new night, and says the open one goes to Recent Nights. Start New Night does it. The
    /// ended nights come back from Booth's empty state under Recent Nights: Save as a Set, and Resume, which
    /// makes that night the open one again with all its songs.
    @MainActor
    func testReplacingANightAsksAndRecentNightsBringsItBack() throws {
        let app = try launch(
            .nicks, "-StarhopSection", "sets", "-StarhopDemoSet", "YES", "-StarhopDemoChain", "YES",
            "-StarhopBooth", "Longest chain", "-StarhopBoothMixed", "2"
        )
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on the longest chain", settle: 1)
        XCTAssertTrue(byID(app, "booth.constellation").label.contains("3 songs"), "the night has three songs played")
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "Starhop quit")

        // The library and the night stay (no -StarhopReset); the window opens on the chain "Into Ritual".
        app.launchArguments = ["-StarhopAppearance", "dark", "-StarhopMute", "YES", "-StarhopNoTips", "YES", "-StarhopPro", "pro", "-StarhopSyncOff", "YES",
                               "-StarhopSection", "sets", "-StarhopSet", "Into Ritual"]
        app.launch()
        let booth = byID(app, "set.booth")
        waitFor(booth, "the chain's Booth button", settle: 1)
        booth.tap()
        let start = app.buttons["Start New Night"].firstMatch
        waitFor(start, "the question before a new night replaces the open one", settle: 0.5)
        XCTAssertTrue(app.buttons["Go to Open Night"].firstMatch.exists, "the question offers the open night too")
        XCTAssertFalse(now.exists, "Booth waits for the answer")
        start.tap()
        waitFor(now, "Booth's Now, on the new night", settle: 1)
        XCTAssertTrue(now.label.contains("brand new chanel$"), "the new night starts on the chain's first song: \(now.label)")

        // End it: the replaced night is in Recent Nights in the end sheet, with Save as a Set and no Resume.
        byID(app, "booth.end").tap()
        let endNight = byID(app, "booth.end.endNight")
        waitFor(endNight, "the end sheet", settle: 0.8)
        var rows = elements(app, withIDPrefix: "booth.recent.row.")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), "the end sheet lists the night that was replaced")
        XCTAssertEqual(elements(app, withIDPrefix: "booth.recent.resume.").count, 0, "no Resume in the end sheet")
        endNight.tap()
        XCTAssertTrue(now.waitForNonExistence(timeout: 8), "End Night closes Booth")

        // Booth's empty state: the replaced night only. The new night, one song and nothing after it, isn't kept.
        app.open(try XCTUnwrap(URL(string: "starhop://booth")))
        waitFor(byID(app, "booth.empty"), "Booth's empty state", settle: 1)
        rows = elements(app, withIDPrefix: "booth.recent.row.")
        waitFor(rows.firstMatch, "Recent Nights under the search", settle: 0.5)
        XCTAssertEqual(rows.count, 1, "the replaced night; the one just ended had nothing mixed in")

        // Save it as a set, then resume it.
        let saves = elements(app, withIDPrefix: "booth.recent.saveSet.")
        saves.element(boundBy: 0).tap()
        pause(1)
        XCTAssertFalse(saves.element(boundBy: 0).isEnabled, "Save as a Set is done for that night")
        let resumes = elements(app, withIDPrefix: "booth.recent.resume.")
        resumes.element(boundBy: 0).tap()
        waitFor(now, "Booth's Now, on the resumed night", settle: 1)
        XCTAssertTrue(byID(app, "booth.constellation").label.contains("3 songs"), "the resumed night has its three songs")
    }

    /// A night with one song and nothing mixed in after it, open when the app was left, is replaced by a new
    /// night without the question (nothing worth keeping is lost), and ending a night like that keeps nothing
    /// in Recent Nights either.
    @MainActor
    func testANightWithNothingMixedInIsReplacedQuietlyAndNotKept() throws {
        let app = try launch(
            .nicks, "-StarhopSection", "sets", "-StarhopDemoSet", "YES", "-StarhopDemoChain", "YES", "-StarhopBooth", "Longest chain"
        )
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on the longest chain", settle: 1)
        XCTAssertTrue(byID(app, "booth.constellation").label.contains("1 song"), "the night has one song and nothing after it")
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "Starhop quit")

        app.launchArguments = ["-StarhopAppearance", "dark", "-StarhopMute", "YES", "-StarhopNoTips", "YES", "-StarhopPro", "pro", "-StarhopSyncOff", "YES",
                               "-StarhopSection", "sets", "-StarhopSet", "Into Ritual"]
        app.launch()
        let booth = byID(app, "set.booth")
        waitFor(booth, "the chain's Booth button", settle: 1)
        booth.tap()
        waitFor(now, "Booth's Now, on the new night, with no question first", settle: 1)
        XCTAssertFalse(app.buttons["Start New Night"].exists, "a night with nothing mixed in is replaced without asking")

        // Ending it keeps nothing: the empty state lists no Recent Nights.
        endTheNight(app)
        XCTAssertTrue(now.waitForNonExistence(timeout: 8), "End Night closes Booth")
        app.open(try XCTUnwrap(URL(string: "starhop://booth")))
        waitFor(byID(app, "booth.empty"), "Booth's empty state", settle: 1)
        pause(1)
        XCTAssertEqual(elements(app, withIDPrefix: "booth.recent.row.").count, 0, "neither one-song night was kept")
    }

    /// Each Recent Nights card says when its night started, in the user's time format ("Tonight, 9:40 PM" in
    /// the evening, "Today, 10:40 AM" by day), and its first and last song ("brand new chanel$ → Wasted"); the
    /// end sheet's own title ("Your Night") isn't the same word as a card's day.
    @MainActor
    func testRecentNightsSayWhenEachStartedAndTheEndSheetIsNotTonight() throws {
        let app = try launch(
            .nicks, "-StarhopSection", "sets", "-StarhopDemoSet", "YES", "-StarhopBooth", "Longest chain", "-StarhopBoothMixed", "1"
        )
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on the longest chain", settle: 1)
        endTheNight(app)
        XCTAssertTrue(now.waitForNonExistence(timeout: 8), "End Night closes Booth")
        // The library and the ended night stay; the launch flags that opened Booth don't come back with a link.
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "Starhop quit")
        app.launchArguments = ["-StarhopAppearance", "dark", "-StarhopMute", "YES", "-StarhopNoTips", "YES", "-StarhopPro", "pro", "-StarhopSyncOff", "YES",
                               "-StarhopSection", "sets"]
        app.launch()
        waitFor(byID(app, "sets.new"), "the Sets list", settle: 1)
        app.open(try XCTUnwrap(URL(string: "starhop://booth")))
        waitFor(byID(app, "booth.empty"), "Booth's empty state", settle: 1)
        let card = byID(app, "booth.recent").descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES %@", "(Today|Tonight), \\d{1,2}:\\d{2}.*")).firstMatch
        // "Tonight" from 5 PM to 5 AM, "Today" by day: which one depends on when this runs.
        waitFor(card, "a card that says \"Today, \" or \"Tonight, \" and a time", settle: 0.5)
        XCTAssertTrue(card.label.contains("brand new chanel$ → Wasted"), "the card names the night's first and last song: \(card.label)")
        attachShot("recent-nights-card")

        // A one-song night, then its end sheet: the card is still listed under it, and the title isn't "Tonight".
        let field = byID(app, "booth.search")
        field.tap()
        field.typeText("Wasted")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Wasted'")).firstMatch
        waitFor(row, "Wasted in the results", settle: 0.5)
        row.tap()
        waitFor(now, "Booth's Now, on Wasted", settle: 1)
        byID(app, "booth.end").tap()
        waitFor(byID(app, "booth.end.endNight"), "the end sheet", settle: 0.8)
        XCTAssertTrue(app.staticTexts["Your Night"].exists, "the end sheet is titled Your Night")
        XCTAssertFalse(app.staticTexts["Tonight"].exists, "no title or day that says only Tonight")
        XCTAssertTrue(card.exists, "the ended night's card is listed under the end sheet")
        attachShot("recent-nights-end-sheet")
    }

    // MARK: - A song that vanishes (another device deleted it)

    /// A Song page whose song is deleted while it's open goes (the pushed page on iPhone, the inspector on
    /// iPad), and the Library behind it keeps answering. It used to stay up, blank.
    @MainActor
    func testSongPageClosesWhenItsSongVanishes() throws {
        let app = try launch(
            .nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted", "-StarhopVanish", "Wasted", "-StarhopVanishDelay", "6"
        )
        waitForSong(app)
        let next = byID(app, "song.add.next")
        XCTAssertTrue(next.waitForExistence(timeout: 10), "Wasted's page is up")
        XCTAssertTrue(next.waitForNonExistence(timeout: 40), "Wasted's page stayed up after its song was deleted")
        waitForLibrary(app)
        XCTAssertTrue(app.searchFields["Title, artist, key or BPM"].firstMatch.isHittable, "the Library still answers")
        if isPad {
            // The inspector beside the Library says nothing is selected, as the sky's does, rather than
            // standing open as an empty column.
            let empty = byID(app, "inspector.library.empty")
            XCTAssertTrue(empty.waitForExistence(timeout: 10), "the inspector should show No song selected")
            attachShot("library-inspector-empty-after-delete")
        }
    }

    /// A set page whose song is deleted keeps its page and loses that song's row, and nothing crashes.
    @MainActor
    func testSetPageDropsASongThatVanishes() throws {
        let app = try launch(
            .nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest chain", "-StarhopVanish", "Ritual", "-StarhopVanishDelay", "8"
        )
        waitFor(setRows(app).firstMatch, "the set page", settle: 2)
        let before = setRows(app).count
        XCTAssertGreaterThanOrEqual(before, 4, "the longest chain's songs")
        let end = Date().addingTimeInterval(45)
        while setRows(app).count == before, Date() < end { pause(1) }
        XCTAssertEqual(setRows(app).count, before - 1, "the deleted song's row should go and no other")
        XCTAssertTrue(byID(app, "set.add.row").exists, "the page is still the set's")
    }

    /// Booth's Now is deleted mid-night: with nothing else played, the night is empty again and Booth asks
    /// what's playing, rather than showing a Now with no song.
    @MainActor
    func testBoothDropsANowThatVanishes() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopBooth", "Ritual", "-StarhopVanish", "Ritual", "-StarhopVanishDelay", "7")
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on Ritual", settle: 0.5)
        waitFor(byID(app, "booth.empty"), "Booth's empty state, once Ritual is deleted", settle: 0.5, timeout: 40)
        XCTAssertFalse(now.exists, "Now went with its song")
        XCTAssertTrue(byID(app, "booth.search").exists, "the search for what's playing is up")
    }

    // MARK: - A song that moves to a new ID (the Apple Music backfill, or a sync from another device)

    /// Songs re-keyed mid-night are the same songs: Now stays Now and the night keeps its three songs. They
    /// used to read as deleted (the old ID is gone), so the night lost them and Now jumped back.
    @MainActor
    func testSongsReKeyedMidNightStayInTheNight() throws {
        let app = try launch(
            .nicks, "-StarhopSection", "sets", "-StarhopDemoSet", "YES", "-StarhopBooth", "Longest chain", "-StarhopBoothMixed", "2",
            "-StarhopRekey", "brand new|Ritual", "-StarhopRekeyDelay", "7"
        )
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on the longest chain", settle: 1)
        XCTAssertTrue(now.label.contains("Ritual"), "two mixes in: Now is Ritual: \(now.label)")
        XCTAssertTrue(byID(app, "booth.constellation").label.contains("3 songs"), "three songs so far")
        pause(16)
        XCTAssertTrue(now.exists && now.label.contains("Ritual"), "Now is still Ritual after the re-key: \(now.label)")
        XCTAssertTrue(byID(app, "booth.constellation").label.contains("3 songs"), "the night still has its three songs")
    }

    /// A Song page whose song is re-keyed stays on that song, as the one a sync from another device moved. It
    /// closed as if the song had been deleted (only this device's own backfill moves were followed).
    @MainActor
    func testSongPageStaysWhenItsSongIsReKeyed() throws {
        let app = try launch(
            .nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted", "-StarhopRekey", "Wasted", "-StarhopRekeyDelay", "6"
        )
        waitForSong(app)
        let next = byID(app, "song.add.next")
        XCTAssertTrue(next.waitForExistence(timeout: 10), "Wasted's page is up")
        pause(14)
        XCTAssertTrue(next.exists, "Wasted's page closed when its song moved to a new ID")
    }
}
