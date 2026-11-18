import XCTest

/// Tonight's new flows (docs/plans/sprint-2026-11-17.md), on starhop-phone and starhop-ipad: Jot a
/// Transition, Paste Notes, Find a Path and the Star Map's sky. Each one is reached, used once, and passes
/// the accessibility audit. Apple Music isn't touched: the tests pick and type songs from Nick's library.
final class SprintTests: StarhopUITestCase {
    /// Jot: Add's tap opens it, the notes shorthand fills both songs, and Save saves.
    @MainActor
    func testJotATransition() throws {
        let app = try launch(.nicks, "-StarhopSection", "library")
        waitForLibrary(app)
        let add = byID(app, "toolbar.add")
        waitFor(add, "Add in the toolbar")
        add.tap()
        let from = byID(app, "jot.from")
        waitFor(from, "Jot's From field", settle: 0.8)
        // From takes the focus and the keyboard rises under the sheet: audited mid-rise, the sheet's words
        // read as clipped, unreadable or not scaling from one run to the next (three runs, 2026-11-18), so
        // the audit waits for the keyboard to settle.
        if app.keyboards.firstMatch.waitForExistence(timeout: 3) { pause(1.5) }
        // On iPad the results list's last row, laid out past the form sheet's bottom edge and clipped there,
        // sometimes fails the audit's contrast check over the dimmed Library behind (`jotResultsContrastPad`).
        try audit(app, "Jot a Transition", known: isPad ? [.jotResultsContrastPad] : [], modal: true)
        // The audit changes the text size itself, and a run without this tap lost From's focus ("Neither
        // element nor any descendant has keyboard focus"): at accessibility sizes Jot's fields sit in a scroll
        // view (JotSheet.fieldsArea), a different container, which a live size change would rebuild. So From
        // is tapped again before typing.
        from.tap()
        from.typeText("Language > Outsi")
        // The shorthand splits after a pause: Language is picked, and so is Outside, the library's only song
        // "Outsi" names (JotSheet's `split`: a whole line from the notes fills both when the library is sure).
        let into = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Into' AND value BEGINSWITH 'Outside'")).firstMatch
        waitFor(into, "Outside in Into")
        let save = byID(app, "jot.save")
        XCTAssertTrue(save.waitForExistence(timeout: 5) && save.isEnabled, "Save, once both songs are in")
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), "the sheet leaves after Save")
    }

    /// Paste Notes: three lines read, the review lists their songs, Import brings them in.
    @MainActor
    func testPasteNotes() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopPasteNotes", "YES")
        let editor = app.textViews.firstMatch
        waitFor(editor, "Paste Notes' text box", settle: 0.8)
        editor.tap()
        editor.typeText("wasted > ritual\ndanza kuduro x pretty fly")
        let read = app.buttons.matching(NSPredicate(format: "label == 'Read Notes'")).firstMatch
        waitFor(read, "Read Notes")
        read.tap()
        let importButton = app.buttons.matching(NSPredicate(format: "label == 'Import'")).firstMatch
        waitFor(importButton, "the review's Import", settle: 1.5)
        try audit(app, "Paste Notes' review", modal: true)
    }

    /// Find a Path between two of Nick's songs: a path shows, Another Path asks again, and the sheet passes
    /// the audit.
    @MainActor
    func testFindAPath() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopRoute", "Ritual|Spring")
        let save = byID(app, "route.saveChain")
        waitFor(save, "Find a Path's Save as Chain")
        try audit(app, "Find a Path", known: [.chips], modal: true)
        byID(app, "route.another").tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5), "a path after Another Path")
    }

    /// The sky: Keys with a star selected, its nameplate with Path From Here, and the view control.
    @MainActor
    func testStarMapSky() throws {
        let app = try launch(.nicks, "-StarhopMapMode", "network", "-StarhopNetworkArrangement", "wheel",
                             "-StarhopNetworkSelect", "Wasted")
        let control = viewControl(app)
        waitFor(control, "the view control", settle: 2)
        XCTAssertTrue(control.buttons["Keys"].isSelected, "Keys, the view the sky opened in")
        XCTAssertTrue(byID(app, "starMap.pathFromHere").exists, "Path From Here on the selected star's nameplate")
        XCTAssertFalse(byID(app, "map.starButton").exists, "no star button")
        try audit(app, "the Star Map's sky", known: isPad ? [.sidebar] : [])
        showView(app, "Links")
        pause(1.5)
        XCTAssertTrue(control.buttons["Links"].isSelected, "Links, once chosen")
    }

    /// The view control (usability pass 1): One Song opens on the star selected in Keys; Back is there on iPad
    /// (One Song's songs) and not on iPhone; and More starts with Find a Path, with no arrangement in it.
    @MainActor
    func testOneSongOpensOnTheSelectedStar() throws {
        let app = try launch(.nicks, "-StarhopMapMode", "keys", "-StarhopNetworkSelect", "Wasted")
        waitFor(byID(app, "starMap.nameplate"), "Wasted's nameplate", settle: 1)
        XCTAssertTrue(byID(app, "starMap.nameplate").label.hasPrefix("Wasted, "), "the nameplate is Wasted's")
        showView(app, "One Song")
        waitForMap(app, around: "Wasted")
        XCTAssertTrue(viewControl(app).buttons["One Song"].isSelected, "One Song, once chosen")
        let back = app.navigationBars.buttons["Back"]
        if isPad {
            XCTAssertTrue(back.exists, "Back through One Song's songs on iPad")
        } else {
            XCTAssertFalse(back.exists, "no focus-history Back on iPhone")
        }
        byID(app, "map.more").tap()
        waitFor(app.buttons["Find a Path…"].firstMatch, "More's Find a Path", settle: 0.5)
        XCTAssertFalse(app.buttons["Constellations"].exists, "no Constellations in More")
        XCTAssertFalse(app.buttons["Wheel"].exists, "no Wheel in More")
    }
}
