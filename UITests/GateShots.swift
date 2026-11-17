import UIKit
import XCTest

/// The shots the art director gates the new screens from (docs/design/m1-screens.md, "What the gate checks"):
/// each test walks a screen and its states on the device it runs on and attaches a full-screen screenshot of
/// each, named "<phone|ipad>-<screen>" (XCTAttachment, kept always). Tools/uitests/extract-shots.sh pulls them
/// out of the result bundle as PNGs.
///
/// They're tests too: each step waits for what it shows and fails when it never does, so a missing screen is
/// a failure rather than a missing shot. They check nothing about how a screen looks. Dark, Nick's library;
/// `-StarhopDemoSet` is the longest chain as a set ("Longest chain": brand new chanel$, Wasted, Ritual, Saving
/// Up, every pair saved) and `-StarhopDemoChain` a chain "Into Ritual".
final class GateShots: StarhopUITestCase {
    // MARK: - Sets

    /// The Sets list with a set and a chain, and, with nothing in it, the empty list.
    @MainActor
    func testSetsList() throws {
        var app = try launch(.nicks, "-StarhopSection", "sets", "-StarhopDemoSet", "YES", "-StarhopDemoChain", "YES")
        waitFor(byIDPrefix(app, "sets.row."), "the Sets list's rows", settle: 1.5)
        XCTAssertEqual(elements(app, withIDPrefix: "sets.row.").count, 2, "a set and a chain")
        attachShot("sets-list")
        app.terminate()

        app = try launch(.nicks, "-StarhopSection", "sets")
        waitFor(byID(app, "sets.new.empty"), "New Set on the empty Sets list", settle: 1.5)
        attachShot("sets-empty")
    }

    /// The set page: the demo set with every pair saved, the Add Songs picker with the set's songs checked,
    /// then a song added that no transition leads to, so the last pair is unsaved ("Save Transition").
    @MainActor
    func testSetPage() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest")
        waitFor(byID(app, "set.add.row"), "the set page", settle: 2)
        XCTAssertGreaterThanOrEqual(elements(app, withIDPrefix: "set.row.").count, 4, "the songs of the longest chain")
        attachShot("set-page")

        byID(app, "set.add").tap()
        waitFor(byID(app, "picker.search"), "the Add Songs picker", settle: 1.5)
        attachShot("picker-add-songs")
        let cops = pickerRow(app, titled: "Cops & Robbers")
        waitFor(cops, "Cops & Robbers in the picker", settle: 0.4)
        cops.tap()
        pause(0.8)
        app.buttons["Done"].firstMatch.tap()
        waitFor(byID(app, "set.add.row"), "the set page after Done", settle: 1.5)
        XCTAssertGreaterThanOrEqual(elements(app, withIDPrefix: "set.row.").count, 5, "the added song")
        attachShot("set-page-unsaved")
    }

    /// The set page in Edit mode (the between lines fold away), and the rename field, from the Sets list's
    /// context menu on the set (the page opens with its name selected under the keyboard).
    @MainActor
    func testSetEditAndRename() throws {
        var app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest")
        waitFor(byID(app, "set.add.row"), "the set page", settle: 2)
        let edit = app.buttons["Edit"].firstMatch
        waitFor(edit, "Edit on the set page", settle: 0.4)
        edit.tap()
        pause(1)
        attachShot("set-page-edit")
        app.terminate()

        app = try launch(.nicks, "-StarhopSection", "sets", "-StarhopDemoSet", "YES")
        let row = byIDPrefix(app, "sets.row.")
        waitFor(row, "the set in the Sets list", settle: 1)
        row.press(forDuration: 1.2)
        let rename = app.buttons["Rename"].firstMatch
        waitFor(rename, "Rename in the set's context menu", settle: 0.4, timeout: 5)
        rename.tap()
        waitFor(byID(app, "set.rename"), "the rename field", settle: 1.5)
        attachShot("set-rename")
    }

    // MARK: - Transition

    /// The transition editor: Wasted to Ritual as it starts (an unrated Idea), then rated three, Blend, starred
    /// and with a note. A sheet on iPhone; on iPad the inspector beside the map around Wasted.
    @MainActor
    func testTransitionEditor() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopTransition", "Wasted|Ritual")
        waitForTransitionEditor(app)
        attachShot("transition-unrated")

        tapFlame(3, in: app)
        XCTAssertEqual(ratingValue(app), "Rated 3 of 5")
        byID(app, "transition.star").tap()
        pause(0.6)
        XCTAssertTrue(isStarOn(app), "the star")
        // Blend, from the technique menu.
        byID(app, "transition.technique").tap()
        let blend = app.buttons["Blend"].firstMatch
        waitFor(blend, "Blend in the technique menu", settle: 0.4, timeout: 5)
        blend.tap()
        pause(0.8)
        attachShot("transition-editor")

        // The note sits below the fold.
        let notes = scrollEditor(app, to: "transition.notes")
        notes.tap()
        pause(0.8)
        app.typeText("Blend in on the vocal, cut at the drop.")
        pause(0.8)
        // Dragging the form puts the keyboard away and commits the note.
        scrollEditor(app, to: "transition.delete")
        attachShot("transition-editor-note")
    }

    // MARK: - Picker and Song

    /// The Song page's Mixes Into with its add row, then Add Next… from it: the picker with the best matches
    /// (Ritual marked Saved) and then a search for "spring".
    @MainActor
    func testSongAndPicker() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted", "-StarhopSongScroll", "sections")
        waitForSong(app)
        waitFor(byID(app, "song.add.next"), "Add Next… on Wasted's page", settle: 1.5)
        attachShot("song-mixes-into")

        byID(app, "song.add.next").tap()
        waitFor(byID(app, "picker.search"), "the Song Picker", settle: 1.5)
        attachShot("picker-add-next")

        // "picker.search" is the list's identifier, not the search field's: the field is the system's search field.
        let search = app.searchFields.firstMatch
        search.tap()
        pause(0.6)
        app.typeText("spring")
        waitFor(pickerRow(app, titled: "Spring"), "Spring in the picker", settle: 1)
        attachShot("picker-search")
    }

    // MARK: - Ideas and Import

    /// Ideas, with New Idea's field open; on iPad also the Import page.
    @MainActor
    func testIdeasAndImport() throws {
        var app = try launch(.nicks, "-StarhopSection", "ideas")
        waitFor(byID(app, "ideas.list"), "Ideas", settle: 1.5)
        attachShot("ideas")
        byID(app, "ideas.new").tap()
        waitFor(byID(app, "ideas.field"), "New Idea's field", settle: 1)
        attachShot("ideas-new")
        guard isPad else { return }
        app.terminate()

        app = try launch(.nicks, "-StarhopSection", "import")
        waitFor(byID(app, "importHome.dropZone"), "the Import page", settle: 1.5)
        attachShot("import")
    }

    // MARK: - Map and Network

    /// The map as it first opens after the library is imported, around the start of the longest chain.
    @MainActor
    func testMapAfterImport() throws {
        let app = try launch(.nicks)
        waitForMap(app, around: "brand new chanel$")
        attachShot("map-after-import")
    }

    /// The map's empty-side slot: Saving Up has Ritual leading in and nothing after it ("Add Next…"), and I
    /// Follow Rivers has no transitions at all (both slots).
    @MainActor
    func testMapEmptySlots() throws {
        var app = try launch(.nicks, "-StarhopFocus", "Saving Up")
        waitForMap(app, around: "Saving Up")
        XCTAssertTrue(app.buttons["Add Next…"].firstMatch.exists, "Saving Up's Add Next… slot")
        attachShot("map-empty-slot")
        app.terminate()

        app = try launch(.nicks, "-StarhopFocus", "I Follow Rivers")
        waitForMap(app, around: "I Follow Rivers (The Magician Remix)")
        attachShot("map-empty-slots-both")
    }

    /// The Network at Fit, as the Map opens it.
    @MainActor
    func testNetworkAtFit() throws {
        let app = try launch(.nicks, "-StarhopMapMode", "network")
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Network, ")).firstMatch
        waitFor(chart, "the Network chart", settle: 3)
        attachShot("network-fit")
    }
}
