import UIKit
import XCTest

/// More shots for the gate (docs/design/m1-screens.md, "What the gate checks"), the same screens as
/// `GateShots` in other conditions, named with a suffix: `-light` (`-StarhopAppearance light`) and `-ax5` (the
/// largest accessibility text size, as DynamicTypeTests sets it). Tools/uitests/extract-shots.sh pulls them out
/// of the result bundle like the others.
///
/// - Light: iPhone, the Sets list, the set page with an unsaved pair, and the transition editor rated 3;
///   iPad, the set page, Ideas and Import.
/// - Largest text, iPhone only: the set page and the transition editor.
final class GateShotVariants: StarhopUITestCase {
    // MARK: - Light

    /// iPhone: Sets with a set and a chain.
    @MainActor
    func testLightSetsList() throws {
        try XCTSkipIf(isPad, "the light Sets list is an iPhone shot")
        let app = try launch(.nicks, "-StarhopSection", "sets", "-StarhopDemoSet", "YES", "-StarhopDemoChain", "YES", appearance: "light")
        waitFor(byIDPrefix(app, "sets.row."), "the Sets list's rows", settle: 1.5)
        XCTAssertEqual(elements(app, withIDPrefix: "sets.row.").count, 2, "a set and a chain")
        attachShot("sets-list-light")
    }

    /// iPhone: the set page with Cops & Robbers added, so the last pair says Save Transition. iPad: the set
    /// page as the demo set has it.
    @MainActor
    func testLightSetPage() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest", appearance: "light")
        waitFor(byID(app, "set.add.row"), "the set page", settle: 2)
        if isPad {
            attachShot("set-page-light")
        } else {
            addCopsAndRobbersToTheSet(app)
            attachShot("set-page-unsaved-light")
        }
    }

    /// iPhone: Wasted to Ritual rated 3, starred, Blend.
    @MainActor
    func testLightTransitionEditor() throws {
        try XCTSkipIf(isPad, "the light transition editor is an iPhone shot")
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopTransition", "Wasted|Ritual", appearance: "light")
        waitForTransitionEditor(app)
        rateStarAndBlend(app)
        attachShot("transition-editor-light")
    }

    /// iPad: Ideas and, on a second launch, Import.
    @MainActor
    func testLightIdeasAndImport() throws {
        try XCTSkipUnless(isPad, "the light Ideas and Import are iPad shots")
        var app = try launch(.nicks, "-StarhopSection", "ideas", appearance: "light")
        waitFor(byID(app, "ideas.list"), "Ideas", settle: 1.5)
        attachShot("ideas-light")
        app.terminate()

        app = try launch(.nicks, "-StarhopSection", "import", appearance: "light")
        waitFor(byID(app, "importHome.dropZone"), "the Import page", settle: 1.5)
        attachShot("import-light")
    }

    // MARK: - Largest text

    /// iPhone at AX5: the set page. (The app crashes opening it with rated pairs on it: `Flames.body` runs on
    /// SwiftUI's AsyncRenderer queue and its main-actor check traps. The test fails there and no shot comes.)
    @MainActor
    func testLargestTextSetPage() throws {
        try XCTSkipIf(isPad, "the largest text size shots are iPhone's")
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest", largestText: true)
        waitFor(setRows(app).firstMatch, "the set page, its first song", settle: 2.5)
        attachShot("set-page-ax5")
    }

    /// iPhone at accessibility size L (the category the lead called AX3): the Sets list, then its first set's
    /// page pushed from it. A look for the crash AX5 found, and the shots for the record.
    @MainActor
    func testSetsListAndSetPageAtAccessibilityL() throws {
        try setsListAndSetPage(category: "UICTContentSizeCategoryAccessibilityL", suffix: "accL")
    }

    /// The same at accessibility size XL, the third accessibility size (AX3 in Settings).
    @MainActor
    func testSetsListAndSetPageAtAccessibilityXL() throws {
        try setsListAndSetPage(category: "UICTContentSizeCategoryAccessibilityXL", suffix: "accXL")
    }

    /// iPhone at AX5: Wasted to Ritual in the editor, rated 3, starred, Blend.
    @MainActor
    func testLargestTextTransitionEditor() throws {
        try XCTSkipIf(isPad, "the largest text size shots are iPhone's")
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopTransition", "Wasted|Ritual", largestText: true)
        waitForTransitionEditor(app)
        rateStarAndBlend(app)
        // The form is taller than the sheet here: where the rating, status and technique are, then the top.
        attachShot("transition-editor-ax5-rating")
        scrollEditorToTop(app)
        attachShot("transition-editor-ax5")
    }
}

@MainActor
private extension GateShotVariants {
    /// The Sets list (a set and a chain) and the first set's page, at one text size.
    func setsListAndSetPage(category: String, suffix: String) throws {
        try XCTSkipIf(isPad, "the text size shots are iPhone's")
        let app = try launch(
            .nicks, arguments: ["-StarhopSection", "sets", "-StarhopDemoSet", "YES", "-StarhopDemoChain", "YES",
                                "-UIPreferredContentSizeCategoryName", category]
        )
        let row = byIDPrefix(app, "sets.row.")
        waitFor(row, "the Sets list's rows", settle: 2)
        attachShot("sets-list-\(suffix)")
        row.tap()
        waitFor(setRows(app).firstMatch, "the set page, its first song", settle: 2.5)
        attachShot("set-page-\(suffix)")
    }

    /// From the set page: Add Songs…, Cops & Robbers (no transition leads to it from Saving Up), Done.
    func addCopsAndRobbersToTheSet(_ app: XCUIApplication) {
        byID(app, "set.add").tap()
        waitFor(byID(app, "picker.search"), "the Add Songs picker", settle: 1.5)
        let cops = pickerRow(app, titled: "Cops & Robbers")
        waitFor(cops, "Cops & Robbers in the picker", settle: 0.4)
        cops.tap()
        pause(0.8)
        app.buttons["Done"].firstMatch.tap()
        waitFor(byID(app, "set.add.row"), "the set page after Done", settle: 1.5)
        XCTAssertGreaterThanOrEqual(setRows(app).count, 5, "the added song")
    }

    /// Three flames, the star, and Blend from the technique menu: the state GateShots' "transition-editor" has.
    func rateStarAndBlend(_ app: XCUIApplication) {
        byID(app, "transition.star").tap()
        pause(0.6)
        XCTAssertTrue(isStarOn(app), "the star")
        tapFlame(3, in: app)
        XCTAssertEqual(ratingValue(app), "Rated 3 of 5")
        scrollEditor(app, to: "transition.technique").tap()
        let blend = app.buttons["Blend"].firstMatch
        if blend.waitForExistence(timeout: 5) {
            blend.tap()
            pause(0.8)
        } else {
            // Keep the shots coming, and say what the tap did.
            attachShot("technique-menu-missing")
            continueAfterFailure = true
            XCTFail("Blend never showed in the technique menu")
            continueAfterFailure = false
        }
    }
}
