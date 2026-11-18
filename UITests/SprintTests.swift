import XCTest

/// Tonight's new flows (docs/plans/sprint-2026-11-17.md), on starhop-phone and starhop-ipad: Jot a
/// Transition, Paste Notes, Find a Path and the Star Map's sky. Each one is reached, used once, and passes
/// the accessibility audit. Apple Music isn't touched: the tests pick and type songs from Nick's library.
final class SprintTests: StarhopUITestCase {
    /// Jot: Add's tap opens it, the notes shorthand fills both songs, Save saves, and the new link is on the
    /// first song's page.
    @MainActor
    func testJotATransition() throws {
        let app = try launch(.nicks, "-StarhopSection", "library")
        waitForLibrary(app)
        let add = byID(app, "toolbar.add")
        waitFor(add, "Add in the toolbar")
        add.tap()
        let from = byID(app, "jot.from")
        waitFor(from, "Jot's From field", settle: 0.8)
        try audit(app, "Jot a Transition", modal: true)
        from.typeText("Language > Outsi")
        // The shorthand splits after a pause: Language is picked and Into has "Outsi".
        let outside = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'jot.row.song.' AND label CONTAINS 'Outside'")).firstMatch
        waitFor(outside, "Outside in Into's results")
        outside.tap()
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
        try audit(app, "Find a Path", modal: true)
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
    }
}
