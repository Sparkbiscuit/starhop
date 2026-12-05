import UIKit
import XCTest

/// The art director's last shots before the cut, named with `-final` (the gate's fixes: the set page's plain
/// Edit and Done, chips that stack at accessibility sizes, the iPhone focus capsule that hugs its title).
/// Tools/uitests/extract-shots.sh pulls them out of the result bundle like the others.
///
/// - The transition editor in light, opened from the set page's between line (a sheet on iPhone, the inspector
///   beside the page on iPad), at AX5 scrolled to its top, and the set page in Edit mode on both devices.
/// - iPhone: the set page at AX5 with a Save Transition row, and the Map's toolbar with Wasted, with I Follow
///   Rivers, with Wasted at ExtraExtraExtraLarge and at AccessibilityXXXL.
final class GateShotsFinal: StarhopUITestCase {
    /// Wasted to Ritual, opened from the set page ("Longest chain"): rated 3, starred, Blend, in light.
    @MainActor
    func testTransitionEditorFromTheSetPageInLight() throws {
        if isPad {
            // Tapping the between line on iPad selects it and opens nothing (EditingTests/
            // testTappingABetweenLineOpensItsTransition), so the inspector is opened by flag, with the set
            // page behind it.
            let app = try launch(
                .nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest", "-StarhopTransition", "Wasted|Ritual", appearance: "light"
            )
            waitFor(setRows(app).firstMatch, "the set page", settle: 2)
            waitForTransitionEditor(app)
            rateStarAndBlend(app)
            attachShot("transition-editor-light-final")
            return
        }
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest", appearance: "light")
        waitFor(setRows(app).firstMatch, "the set page", settle: 2)
        // The second between line is Wasted to Ritual.
        let betweens = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "set.between."))
        let line = betweens.element(boundBy: 1)
        waitFor(line, "the between line from Wasted to Ritual", settle: 0.5)
        line.tap()
        waitForTransitionEditor(app)
        rateStarAndBlend(app)
        attachShot("transition-editor-light-final")
    }

    /// The set page in Edit mode: Edit tapped, the numbers gone, Done showing.
    @MainActor
    func testSetPageInEditMode() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest")
        waitFor(setRows(app).firstMatch, "the set page", settle: 2)
        tapSetEdit(app, title: "Longest chain")
        pause(1)
        let done = app.navigationBars.buttons["set.edit"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Done in the bar in Edit mode")
        XCTAssertEqual(done.label, "Done", "the button should read Done in Edit mode")
        attachShot("set-page-edit-final")
    }

    /// The set page's bar above the default text size (art-gaps 20), iPhone: Edit is in the title's menu and
    /// Booth holds the bar with its word at every size;
    /// Done holds the bar while editing.
    @MainActor
    func testSetPageBarAtLargeSizes() throws {
        try XCTSkipIf(isPad, "the iPad's bar has room for both")
        for (name, size) in [("xl", "UICTContentSizeCategoryXL"), ("xxl", "UICTContentSizeCategoryXXL"),
                             ("xxxl", "UICTContentSizeCategoryXXXL"), ("ax1", "UICTContentSizeCategoryAccessibilityM"),
                             ("ax5", "UICTContentSizeCategoryAccessibilityXXXL")] {
            let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest",
                                 "-UIPreferredContentSizeCategoryName", size)
            waitFor(setRows(app).firstMatch, "the set page at \(name)", settle: 2)
            let booth = app.navigationBars.buttons["set.booth"]
            XCTAssertTrue(booth.waitForExistence(timeout: 5), "Booth in the bar at \(name)")
            XCTAssertEqual(booth.label, "Booth", "Booth's name at \(name)")
            attachShot("set-bar-\(name)")
            // A long press shows "Booth" in the Large Content Viewer (`accessibilityShowsLargeContentViewer`); lifting
            // the finger on it opens Booth, as the system's viewer does, so it isn't pressed here.
            // Edit in the bar at the default size, else in the title's menu.
            let inBar = app.navigationBars.buttons["set.edit"]
            if inBar.exists {
                inBar.tap()
            } else {
                // Above the default size Edit is in the title's menu, beside Rename (art-gaps 20).
                let title = app.navigationBars.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Longest chain")).firstMatch
                XCTAssertTrue(title.waitForExistence(timeout: 5), "Edit, or the title's menu holding it, at \(name)")
                title.tap()
                pause(0.8)
                attachShot("set-bar-\(name)-menu", settle: 0.2)
                let item = app.buttons.matching(NSPredicate(format: "identifier == 'set.edit.menu' OR label == 'Edit'")).firstMatch
                XCTAssertTrue(item.waitForExistence(timeout: 5), "Edit in the title's menu at \(name)")
                item.tap()
            }
            pause(1.2)
            let done = app.navigationBars.buttons["set.edit"]
            XCTAssertTrue(done.waitForExistence(timeout: 5) && done.label == "Done", "Done in the bar at \(name)")
            attachShot("set-bar-\(name)-done")
        }
    }

    /// iPhone at AX5: Wasted to Ritual, rated 3, starred, Blend, with the form scrolled back to its top.
    @MainActor
    func testTransitionEditorAtLargestTextFromTheTop() throws {
        try XCTSkipIf(isPad, "the largest text size shots are iPhone's")
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopTransition", "Wasted|Ritual", largestText: true)
        waitForTransitionEditor(app)
        rateStarAndBlend(app)
        scrollEditorToTop(app)
        attachShot("transition-editor-ax5-final")
    }

    /// iPhone at AX5: the set page with Cops & Robbers added, so its last pair says Save Transition, scrolled
    /// to that row.
    @MainActor
    func testSetPageAtLargestTextWithSaveTransition() throws {
        try XCTSkipIf(isPad, "the largest text size shots are iPhone's")
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest", largestText: true)
        waitFor(setRows(app).firstMatch, "the set page", settle: 2.5)
        addCopsAndRobbersToTheSet(app)
        attachShot("set-page-ax5-top-final")
        // The unsaved pair's line reads "... Not saved." and is the last between line; drag the page up to it.
        let unsaved = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "Not saved.")).firstMatch
        let window = app.windows.firstMatch
        // Its top in the upper half, under the bar: at AX5 the line (chips, reason, Save Transition) is taller
        // than the screen less its bars, so waiting for all of it to fit dragged on past it (2026-11-18).
        func isOnScreen() -> Bool {
            guard unsaved.exists, unsaved.isHittable else { return false }
            let top = unsaved.frame.minY
            return top >= window.frame.minY + 110 && top <= window.frame.midY
        }
        for _ in 0..<20 where !isOnScreen() {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.7))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.45)))
            pause(0.5)
        }
        XCTAssertTrue(unsaved.exists, "the Save Transition line never came on screen")
        attachShot("set-page-ax5-final")
    }

    /// iPhone: the Map's toolbar and One Song (the focus capsule went in usability pass 1; the bar now has the plain
    /// title): Wasted, I Follow Rivers, Wasted at ExtraExtraExtraLarge
    /// and Wasted at AccessibilityXXXL (AX5).
    @MainActor
    func testMapToolbarCapsule() throws {
        try XCTSkipIf(isPad, "the iPhone's Map toolbar")
        let wasted = "Wasted"
        let rivers = "I Follow Rivers (The Magician Remix)"
        let shots: [(focus: String, title: String, extra: [String], name: String)] = [
            ("Wasted", wasted, [], "map-toolbar-wasted-final"),
            ("I Follow Rivers", rivers, [], "map-toolbar-rivers-final"),
            ("Wasted", wasted, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryExtraExtraExtraLarge"], "map-toolbar-wasted-xxxl-final"),
            ("Wasted", wasted, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], "map-toolbar-wasted-ax5-final"),
        ]
        for (index, shot) in shots.enumerated() {
            let app = try launch(.nicks, arguments: ["-StarhopFocus", shot.focus] + shot.extra)
            waitForMap(app, around: shot.title)
            attachShot(shot.name)
            if index < shots.count - 1 { app.terminate() }
        }
    }
}
