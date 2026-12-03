import UIKit
import XCTest

/// Editing, end to end (docs/plans/m1-step1.md, packet G): the flows a person walks through the picker, the
/// transition editor and the set page, with the data checked on screen after each step.
///
/// - A transition: added through the Song Picker from a Song page, rated, starred and deleted; on iPad, then
///   put back by undo (⌘Z).
/// - A set: made, two songs added through the picker and one removed; on iPad, then put back by undo.
/// - A new set's name is selected under the keyboard, and its title menu renames.
/// - iPad: a transition rated in the inspector beside the map while a preview plays: the app keeps
///   answering and the map is whole after.
/// - iPhone: a transition edited from a Song page pushed over the map, closed, and back to the map: whole.
/// - The notes field: Space, N and the digits type, so the plain-key shortcuts stand aside.
///
/// Undo is ⌘Z from a hardware keyboard, which XCUITest sends to the simulator as one. The iPhone has no
/// visible ⌘Z (shake and the three-finger gestures are what it has, and XCUITest can send neither), so the
/// undo tests skip there, as KeyboardTests does; the flows before the undo run on both.
final class EditingTests: StarhopUITestCase {
    // MARK: - A transition

    /// Saving Up has Ritual leading into it and nothing after it. Add Next… from its page opens the picker,
    /// Cops & Robbers (no transitions yet) is picked, and the editor opens on the new pair (pushed in the
    /// picker's sheet on iPhone, in the inspector on iPad). After rating it 3 and starring it, the pair is Tested,
    /// rated and starred; Delete Transition (asked once) removes it from Saving Up's page.
    @MainActor
    func testAddRateStarAndDeleteATransition() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Saving Up")
        waitForSong(app)
        addRateStarAndDeleteCops(app)
    }

    /// Long names in the transition's header (docs/design/whole-names.md, N8), at the default size, AX1 and (on the
    /// phone) AX3: Tidewater (Extended Night Version) into Glasshouse Summer Anthem (Club Edit), each with a long
    /// credit, read whole to VoiceOver inside the window. Below accessibility sizes the header is the page's focus
    /// title and always side by side, whatever the pair: each title takes two lines at most, then "…", and its
    /// artists one line, and the two key-and-BPM lines share one line under the taller side's names. So with Low
    /// Orbit, one line each, into Glasshouse, both ends run from one top to one bottom, no taller than Tidewater into
    /// Glasshouse's. At accessibility sizes it stacks, From over Into, each side whole, as at 5f300d1a. Shots:
    /// `<device>-n8-names-transition-<size>`, and at the default size `-transition-short-<size>`.
    @MainActor
    func testTransitionHeaderLongNames() throws {
        var longHeight: CGFloat = 0
        for size in longNamesSizes {
            let name = size.shotName
            let app = try launch(.longNames, "-StarhopSection", "library", "-StarhopTransition", "Tidewater|Glasshouse",
                                 textSize: size)
            waitForTransitionEditor(app)
            let names = [LongNames.tidewater, LongNames.tidewaterArtists, LongNames.glasshouse, LongNames.glasshouseArtists]
            try assertNamesRead(app, names, on: "the transition's header (\(name))")
            // The header's own ends: on iPad the Library's table rows behind the inspector read the same names.
            let from = byID(app, "transition.from")
            let into = byID(app, "transition.into")
            XCTAssertTrue(from.exists && into.exists, "both ends of the header")
            XCTAssertTrue(from.label.hasPrefix(LongNames.tidewater + ", ") && into.label.hasPrefix(LongNames.glasshouse + ", "),
                          "Tidewater into Glasshouse: \(from.label) | \(into.label)")
            let window = app.windows.firstMatch.frame
            XCTAssertTrue(window.contains(from.frame), "From's end whole on screen: \(from.frame)")
            if size == .standard {
                // Side by side, however long the names: one shape for every pair.
                XCTAssertEqual(into.frame.minY, from.frame.minY, accuracy: 1, "side by side: From \(from.frame), Into \(into.frame)")
                XCTAssertGreaterThan(into.frame.minX, from.frame.maxX, "Into beside From: \(from.frame), \(into.frame)")
                XCTAssertEqual(into.frame.maxY, from.frame.maxY, accuracy: 1, "one key-and-BPM line: \(from.frame), \(into.frame)")
                longHeight = max(from.frame.height, into.frame.height)
            } else {
                XCTAssertGreaterThan(into.frame.minY, from.frame.maxY, "stacked, From over Into: \(from.frame), \(into.frame)")
            }
            attachShot("n8-names-transition-\(name)")
            // Stacked at the larger sizes, Into's end can sit below the fold until the editor scrolls.
            if !window.contains(into.frame) {
                scrollIntoView(app, into, "Into's end of the header (\(name))")
                attachShot("n8-names-transition-\(name)-into")
            }
            XCTAssertTrue(window.contains(into.frame), "Into's end whole on screen: \(into.frame)")
            try assertNamesRead(app, [LongNames.glasshouse, LongNames.glasshouseArtists], on: "the header's Into (\(name))")
            app.terminate()

            guard size == .standard else { continue }
            let short = try launch(.longNames, "-StarhopSection", "library", "-StarhopTransition", "Low Orbit|Glasshouse",
                                   textSize: size)
            waitForTransitionEditor(short)
            let lowOrbit = byID(short, "transition.from")
            let glasshouse = byID(short, "transition.into")
            XCTAssertTrue(lowOrbit.exists && glasshouse.exists, "both ends of Low Orbit into Glasshouse's header")
            XCTAssertTrue(lowOrbit.label.hasPrefix("Low Orbit, ") && glasshouse.label.hasPrefix(LongNames.glasshouse + ", "),
                          "Low Orbit into Glasshouse: \(lowOrbit.label) | \(glasshouse.label)")
            XCTAssertEqual(glasshouse.frame.minY, lowOrbit.frame.minY, accuracy: 1,
                           "side by side: From \(lowOrbit.frame), Into \(glasshouse.frame)")
            // Both ends from one top to one bottom: the key-and-BPM lines, at their foot, share one line, under the
            // taller side's names (the N8 gate's fix).
            XCTAssertEqual(glasshouse.frame.maxY, lowOrbit.frame.maxY, accuracy: 1,
                           "one key-and-BPM line: Low Orbit's end \(lowOrbit.frame) beside Glasshouse's \(glasshouse.frame)")
            // Never taller than the two long names' header: Glasshouse's title two lines at most, its artists one.
            XCTAssertLessThanOrEqual(glasshouse.frame.height, longHeight + 1,
                                     "Glasshouse's end \(glasshouse.frame) no taller than with Tidewater beside it (\(longHeight) pt)")
            attachShot("n8-names-transition-short-\(name)")
            short.terminate()
        }
    }

    /// The same, then ⌘Z: the transition is back on Saving Up's page with its rating of 3 and its star.
    @MainActor
    func testUndoPutsADeletedTransitionBack() throws {
        try XCTSkipUnless(isPad, "⌘Z is a hardware keyboard shortcut; the iPhone's undo is a shake or a three-finger swipe")
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Saving Up")
        waitForSong(app)
        addRateStarAndDeleteCops(app)

        connectHardwareKeyboard(app)
        undoWithKeyboard(app)
        let back = copsRow(app)
        XCTAssertTrue(back.waitForExistence(timeout: 5), "⌘Z didn't bring the transition back")
        XCTAssertTrue(back.label.contains("Rated 3 of 5"), "the restored transition lost its rating: \(back.label)")
        XCTAssertTrue(back.label.contains("Favorite"), "the restored transition lost its favourite: \(back.label)")
    }

    // MARK: - A set

    /// The Sets list is empty. New Set makes "Untitled Set" and opens its page ready to rename. Add Songs…
    /// opens the picker, two songs are tapped (each checked as it goes in) and Done closes it. One is removed
    /// from the row's context menu, which never asks.
    @MainActor
    func testMakeASetAddTwoSongsAndRemoveOne() throws {
        let app = try launch(.nicks, "-StarhopSection", "sets")
        makeASetWithTwoSongsAndRemoveOne(app)
    }

    /// The same, then ⌘Z: the song is back in the set. `-StarhopNoBackground` keeps the analyzer, the Apple
    /// Music backfill and the rest from writing songs, so nothing but the set changes between the swipe and
    /// ⌘Z. The page used to keep a swiped slot hidden until the library's `revision` moved, which only a song
    /// or transition write does, so this passed only when some background write happened to land in between.
    @MainActor
    func testUndoPutsARemovedSongBackInTheSet() throws {
        try XCTSkipUnless(isPad, "⌘Z is a hardware keyboard shortcut; the iPhone's undo is a shake or a three-finger swipe")
        let app = try launch(.nicks, "-StarhopSection", "sets", "-StarhopNoBackground", "YES")
        makeASetWithTwoSongsAndRemoveOne(app)

        connectHardwareKeyboard(app)
        undoWithKeyboard(app)
        for _ in 0..<10 where setRows(app).count != 2 { pause(0.5) }
        XCTAssertEqual(setRows(app).count, 2, "⌘Z didn't put the song back")
    }

    /// New Set opens the page with the name field up and "Untitled Set" selected, so what's typed replaces it
    /// (docs/design/m1-screens.md, Sets: "ready to rename").
    @MainActor
    func testTypingNamesANewSetOverItsPlaceholder() throws {
        let app = try launch(.nicks, "-StarhopSection", "sets")
        let new = byID(app, "sets.new.empty")
        waitFor(new, "New Set on the empty Sets list", settle: 0.5)
        new.tap()
        waitFor(byID(app, "set.rename"), "the rename field", settle: 1.5)
        XCTAssertEqual(byID(app, "set.rename").value as? String, "Untitled Set", "the field starts with the new set's name")
        app.typeText("Friday Late\n")
        pause(1)
        XCTAssertEqual(app.navigationBars.firstMatch.identifier, "Friday Late", "the set's title after typing its name over \"Untitled Set\"")
    }

    /// The set page's title is a menu: Rename, Duplicate and Delete Set (docs/design/m1-screens.md, The set
    /// page). Rename puts the name field at the top of the page with the keyboard in it.
    @MainActor
    func testRenameFromTheSetPageTitleMenu() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest")
        waitFor(byID(app, "set.add.row"), "the set page", settle: 1.5)
        let title = app.navigationBars.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Longest chain")).firstMatch
        waitFor(title, "the set's title menu", settle: 0.4)
        title.tap()
        let duplicate = app.buttons["Duplicate"].firstMatch
        waitFor(duplicate, "Duplicate in the title menu", settle: 0.4, timeout: 5)
        let rename = app.buttons["Rename"].firstMatch
        let held = ["Rename", "Duplicate", "Delete Set"].filter { app.buttons[$0].firstMatch.exists }
        XCTAssertTrue(rename.exists, "the set page's title menu has no Rename; it holds \(held)")
        guard rename.exists else { return }
        rename.tap()
        waitFor(byID(app, "set.rename"), "the rename field", settle: 1)
        app.typeText("Late Night\n")
        pause(1)
        XCTAssertEqual(app.navigationBars.firstMatch.identifier, "Late Night", "the set's title after Rename and typing")
    }

    /// Above the default size an iPhone's set page has Edit only in the title's menu (`editInTitleMenu`, art-gaps
    /// 20), so the title must stay a menu however long the set's name is (the 1.1 code review). At xLarge and AX5,
    /// renamed to 41 and then 69 characters, the bar still has the title's button (cut short is fine: it's the
    /// system's), its menu holds Edit, and Edit starts editing with Done in the bar. Shots:
    /// `phone-set-title-menu-<size>-<length>`.
    @MainActor
    func testSetPageTitleMenuKeepsEditUnderALongName() throws {
        try XCTSkipIf(isPad, "the iPad's bar keeps Edit; only the iPhone's moves it into the title's menu")
        let names = ["Friday at Kiln, the warm-up into the late", "Friday at Kiln, the long warm-up into the late room, and every encore"]
        for size in [TextSize.xLarge, .ax5] {
            let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest", textSize: size)
            waitFor(setRows(app).firstMatch, "the set page (\(size.shotName))", settle: 1.5)
            var current = "Longest chain"
            for (index, name) in names.enumerated() {
                let title = app.navigationBars.firstMatch.buttons
                    .matching(NSPredicate(format: "label BEGINSWITH %@", String(current.prefix(12)))).firstMatch
                waitFor(title, "the title's menu under “\(current)” (\(size.shotName))", settle: 0.4)
                title.tap()
                let rename = app.buttons["Rename"].firstMatch
                waitFor(rename, "Rename in the title's menu (\(size.shotName))", settle: 0.4, timeout: 5)
                if index > 0 {
                    // The menu under the long name: Edit beside Rename.
                    attachShot("set-title-menu-\(size.shotName)-\(current.count)", settle: 0.3)
                    XCTAssertTrue(editMenuItem(app).exists, "Edit in the title's menu under “\(current)” (\(size.shotName))")
                }
                rename.tap()
                waitFor(byID(app, "set.rename"), "the rename field (\(size.shotName))", settle: 1)
                app.typeText(name + "\n")
                pause(1)
                XCTAssertEqual(app.navigationBars.firstMatch.identifier, name, "the set's title after renaming (\(size.shotName))")
                current = name
            }
            // The last name's menu: Edit is there, and starts editing.
            let title = app.navigationBars.firstMatch.buttons
                .matching(NSPredicate(format: "label BEGINSWITH %@", String(current.prefix(12)))).firstMatch
            waitFor(title, "the title's menu under the \(current.count)-character name (\(size.shotName))", settle: 0.4)
            attachShot("set-title-bar-\(size.shotName)-\(current.count)", settle: 0.3)
            title.tap()
            waitFor(app.buttons["Rename"].firstMatch, "the title's menu (\(size.shotName))", settle: 0.4, timeout: 5)
            attachShot("set-title-menu-\(size.shotName)-\(current.count)", settle: 0.3)
            let edit = editMenuItem(app)
            waitFor(edit, "Edit in the title's menu under the \(current.count)-character name (\(size.shotName))", timeout: 5)
            edit.tap()
            pause(1.5)
            let done = app.navigationBars.buttons["set.edit"]
            XCTAssertTrue(done.waitForExistence(timeout: 5) && done.label == "Done", "Done in the bar after Edit (\(size.shotName))")
            app.terminate()
        }
    }

    /// Edit in the set page's title menu, as AccessibilityEvidenceTests finds it.
    @MainActor
    private func editMenuItem(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == 'set.edit.menu' OR label == 'Edit'")).firstMatch
    }

    /// A tap on the line between two songs on the set page opens its transition: the sheet on iPhone, the
    /// inspector beside the page on iPad (docs/design/m1-screens.md, The set page).
    @MainActor
    func testTappingABetweenLineOpensItsTransition() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest")
        waitFor(setRows(app).firstMatch, "the set page", settle: 2)
        // The second between line is Wasted to Ritual.
        let line = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "set.between.")).element(boundBy: 1)
        waitFor(line, "the between line from Wasted to Ritual", settle: 0.5)
        line.tap()
        XCTAssertTrue(
            byID(app, "transition.editor").waitForExistence(timeout: 10),
            "tapping the between line opened no transition editor (the line is \(line.isSelected ? "selected" : "not selected"))"
        )
    }

    // MARK: - iPad: the inspector beside the map

    /// Wasted to Ritual in the inspector beside the map, with Wasted's preview playing (muted): rating it
    /// sends the map through a library change while the player's capsule is up. The app keeps answering and
    /// the map is whole after: its cards drawn, the focus card on screen, the preview still playing.
    @MainActor
    func testRateInTheInspectorWhileAPreviewPlays() throws {
        try XCTSkipUnless(isPad, "the inspector beside the map is iPad's")
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopTransition", "Wasted|Ritual", "-StarhopPlay", "Wasted")
        waitForMap(app, around: "Wasted")
        waitForTransitionEditor(app)
        waitFor(app.buttons["Pause Preview"].firstMatch, "Wasted's preview playing", settle: 0.5, timeout: 15)
        XCTAssertEqual(ratingValue(app), "Not rated", "Wasted to Ritual starts unrated")

        tapRatingPoint(4, in: app)
        XCTAssertEqual(ratingValue(app), "Rated 4 of 5", "after tapping the fourth point")
        tapRatingPoint(4, in: app)
        XCTAssertEqual(ratingValue(app), "Not rated", "after tapping the current point again")
        tapRatingPoint(2, in: app)
        XCTAssertEqual(ratingValue(app), "Rated 2 of 5", "after tapping the second")
        // Right after the rating, not after the map's checks: the preview is 30 seconds from launch, and the
        // checks below took the run to 34 s of it, so a second's slack decided the test (2026-12-02).
        XCTAssertTrue(app.buttons["Pause Preview"].firstMatch.exists, "the preview should still be playing")

        XCTAssertNil(appAnswers(app), "the app after rating beside a playing preview")
        let problems = try mapShortfalls(app, around: "Wasted", focusCard: "Wasted, Tiësto, Matthew Koma. ", minimumCards: 4)
        XCTAssertTrue(problems.isEmpty, "the map after rating in the inspector: " + problems.joined(separator: "; "))
    }

    // MARK: - iPhone: a Song page over the map

    /// The Song page for Wasted is pushed over the map (the Map tab); Wasted to Ritual is opened from its
    /// Mixes Into, rated in the sheet, and closed; back from the page, the map is whole: its cards drawn and
    /// on screen, around the song it had.
    @MainActor
    func testEditFromASongPageOverTheMapThenGoBack() throws {
        try XCTSkipIf(isPad, "a Song page pushed over the map is iPhone's")
        let app = try launch(.nicks, "-StarhopSong", "Wasted", "-StarhopSongDelay", "3")
        waitFor(element(app, label: "Map around brand new chanel$"), "the map around brand new chanel$", settle: 0)
        waitForSong(app)
        let row = transitionRow(app, titled: "Ritual", artists: "Tiësto, Jonas Blue & Rita Ora")
        waitFor(row, "Wasted's Mixes Into row for Ritual", settle: 0.5)
        row.tap()
        waitForTransitionEditor(app)
        tapRatingPoint(2, in: app)
        XCTAssertEqual(ratingValue(app), "Rated 2 of 5", "after tapping the second point")
        app.buttons["Done"].firstMatch.tap()
        waitForSong(app)
        XCTAssertFalse(byID(app, "transition.editor").exists, "the sheet should have closed on Done")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let problems = try mapShortfalls(app, around: "brand new chanel$", focusCard: "brand new chanel$, Slayyyter. ", minimumCards: 4)
        XCTAssertTrue(problems.isEmpty, "the map after coming back from the Song page: " + problems.joined(separator: "; "))
        XCTAssertNil(appAnswers(app), "the app after coming back to the map")
    }

    // MARK: - The notes field

    /// In the notes field Space, N and the digits are letters: none plays a preview, opens the picker or
    /// rates the transition. (The plain-key shortcuts stand aside while a text field has focus.)
    @MainActor
    func testTypingInNotesTypesSpacesAndDigits() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopTransition", "Wasted|Ritual")
        waitForTransitionEditor(app)
        let notes = scrollEditor(app, to: "transition.notes")
        notes.tap()
        pause(1)
        connectHardwareKeyboard(app)
        for key in ["n", " ", "1", "2", "5", " ", "0", " ", "N"] {
            app.typeKey(key, modifierFlags: [])
        }
        pause(1)
        // The field capitalises the first letter of a sentence, so the first n arrives as N.
        XCTAssertEqual((notes.value as? String)?.lowercased(), "n 125 0 n", "what the notes field holds after typing n, Space, 1 2 5, Space, 0, Space, N")
        XCTAssertFalse(isPickerUp(app), "N opened the Song Picker instead of typing")
        // The rating star is out of the tree while the form is scrolled to the notes: drag it back to them, and
        // stop once they're there. (Five drags in a row went past the top and pulled the sheet down, closing
        // the editor before the rating could be read.)
        let ratingStar = byID(app, "transition.ratingStar")
        let window = app.windows.firstMatch
        for _ in 0..<5 where !(ratingStar.exists && ratingStar.isHittable) {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.35))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.7)))
            pause(0.6)
        }
        XCTAssertEqual(ratingValue(app), "Not rated", "a digit rated the transition instead of typing")
        XCTAssertFalse(app.buttons["Pause Preview"].exists, "Space played a preview instead of typing")
    }
}

@MainActor
private extension EditingTests {
    /// Cops & Robbers' row on Saving Up's page (Mixes Into).
    func copsRow(_ app: XCUIApplication) -> XCUIElement {
        transitionRow(app, titled: "Cops & Robbers", artists: "Sammy Virji & Skepta")
    }

    /// From Saving Up's page: Add Next…, Cops & Robbers from the picker, a rating of 3 and a star on the new
    /// transition, then Delete Transition, which asks once. Checks each step on screen and ends on Saving
    /// Up's page with the row gone.
    func addRateStarAndDeleteCops(_ app: XCUIApplication) {
        XCTAssertFalse(copsRow(app).exists, "Cops & Robbers shouldn't be on Saving Up's page yet")

        let add = byID(app, "song.add.next")
        waitFor(add, "Add Next… on Saving Up's page", settle: 0.5)
        add.tap()
        waitFor(byID(app, "picker.search"), "the Song Picker", settle: 1)
        let row = pickerRow(app, titled: "Cops & Robbers")
        waitFor(row, "Cops & Robbers in the picker", settle: 0.5)
        row.tap()
        waitForTransitionEditor(app)
        XCTAssertEqual(ratingValue(app), "Not rated", "a new transition is unrated")
        XCTAssertEqual(statusSelected(app), "Idea", "a new transition is an Idea")

        tapRatingPoint(3, in: app)
        XCTAssertEqual(ratingValue(app), "Rated 3 of 5", "after tapping the third point")
        XCTAssertEqual(statusSelected(app), "Tested", "rating an idea makes it Tested")
        XCTAssertFalse(isStarOn(app), "the star before it's tapped")
        byID(app, "transition.star").tap()
        pause(0.8)
        XCTAssertTrue(isStarOn(app), "the star after it's tapped")

        // Delete Transition is below the fold, and asks once.
        scrollEditor(app, to: "transition.delete").tap()
        confirmDelete(app)
        waitFor(byID(app, "song.add.next"), "Saving Up's page after the delete", settle: 1)
        XCTAssertFalse(copsRow(app).exists, "the transition is still on Saving Up's page after Delete Transition")
    }

    /// From the empty Sets list: New Set, a name typed, two songs through the picker, the second removed
    /// from its context menu. Checks each step on screen and ends with one song in the set.
    func makeASetWithTwoSongsAndRemoveOne(_ app: XCUIApplication) {
        let new = byID(app, "sets.new.empty")
        waitFor(new, "New Set on the empty Sets list", settle: 0.5)
        mark("set: New Set")
        new.tap()
        waitFor(byID(app, "set.rename"), "the rename field", settle: 1.5)
        mark("set: typing the name")
        app.typeText("Friday Late\n")
        pause(1)

        let addSongs = byID(app, "set.add.empty")
        waitFor(addSongs, "Add Songs… on the empty set", settle: 0.5)
        mark("set: Add Songs")
        addSongs.tap()
        waitFor(byID(app, "picker.search"), "the Song Picker", settle: 1)
        // An empty set has no song to rank the library against, so the picker lists it in the Library's
        // order; the first two songs listed go in.
        waitFor(pickerRows(app).firstMatch, "songs in the picker", settle: 0.6)
        mark("set: picking")
        for index in 0..<2 {
            let row = pickerRows(app).element(boundBy: index)
            XCTAssertTrue(row.waitForExistence(timeout: 5), "song \(index + 1) in the picker")
            row.tap()
            pause(0.8)
        }
        mark("set: Done")
        app.buttons["Done"].firstMatch.tap()
        let rows = setRows(app)
        waitFor(rows.firstMatch, "the set's songs", settle: 1)
        XCTAssertEqual(rows.count, 2, "two songs should be in the set")
        XCTAssertFalse(isPickerUp(app), "the picker should have closed on Done")

        // Remove the second with the row's trailing swipe, which never asks. (The context menu's Remove from
        // Set holds the iPad's set page up: the app reports no end to its animations while the menu is up and
        // XCUITest waits out 60 seconds, twice. The swipe doesn't.)
        mark("set: the two rows are there; swiping the second")
        rows.element(boundBy: 1).swipeLeft()
        let remove = app.buttons["Delete"].firstMatch
        waitFor(remove, "the row's Delete swipe action", settle: 0.4, timeout: 5)
        mark("set: Delete")
        remove.tap()
        pause(1.2)
        XCTAssertEqual(setRows(app).count, 1, "one song should be left after removing one")
    }

    /// The delete dialog's own button (the row that asked is called the same, and has an identifier).
    func confirmDelete(_ app: XCUIApplication) {
        let button = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Delete Transition", "transition.delete")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the delete dialog never showed")
        button.tap()
        pause(1)
    }
}
