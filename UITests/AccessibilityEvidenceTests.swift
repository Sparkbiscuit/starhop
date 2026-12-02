import UIKit
import XCTest

/// Not product checks: the evidence behind the App Store's Accessibility Nutrition Labels (2026-11-29), one
/// test per common task's screen, on iPhone and iPad. Each launches the screen and
///   1. dumps what Voice Control and VoiceOver see (`A11Y-TREE`): every control, its label, and the words it
///      shows; `A11Y-VC` lines flag a control with no label or a label that doesn't contain its visible words;
///   2. runs Apple's accessibility audit (the suite's `audit`, with every known issue allowed so the run says
///      what fired rather than stopping on it) and shoots the screen (`a11y-<name>`, `a11y-<name>-contrast`
///      when Increase Contrast is on);
///   3. relaunches at AX5, shoots it (`a11y-<name>-ax5`) and checks that no two texts overlap.
/// Run it with `Tools/uitests/run.sh phone|ipad -only-testing:StarhopUITests/AccessibilityEvidenceTests`, and
/// again with `CONTRAST=1` for the Increase Contrast shots (those skip the AX5 and tree parts).
final class AccessibilityEvidenceTests: StarhopUITestCase {
    private var contrast: Bool { UIAccessibility.isDarkerSystemColorsEnabled }

    @MainActor func testLibrary() throws {
        try run("library", ["-StarhopSection", "library"]) { self.waitForLibrary($0) }
    }

    @MainActor func testLibrarySearch() throws {
        try run("library-search", ["-StarhopSection", "library", "-StarhopSearch", "tiesto"]) { self.waitForLibrary($0) }
    }

    @MainActor func testSong() throws {
        try run("song", ["-StarhopSection", "library", "-StarhopSong", "Wasted"]) { self.waitForSong($0) }
    }

    @MainActor func testJot() throws {
        try run("jot", ["-StarhopSection", "library", "-StarhopJot", "Wasted|Messy"], modal: true) { _ in self.pause(3) }
    }

    @MainActor func testSetPage() throws {
        try run("set", ["-StarhopDemoSet", "YES", "-StarhopSet", "Longest"]) {
            self.waitFor(self.setRows($0).firstMatch, "the set page's first song", settle: 2)
        }
    }

    @MainActor func testSetEditMode() throws {
        try run("set-edit", ["-StarhopDemoSet", "YES", "-StarhopSet", "Longest"]) { app in
            self.waitFor(self.setRows(app).firstMatch, "the set page's first song", settle: 2)
            // Booth holds the bar at every size, its glyph alone at accessibility sizes (art-gaps 20).
            let booth = app.navigationBars.buttons["set.booth"]
            XCTAssertTrue(booth.waitForExistence(timeout: 5), "Booth in the bar")
            XCTAssertEqual(booth.label, "Booth", "Booth named for VoiceOver and Voice Control")
            let edit = app.navigationBars.buttons["set.edit"]
            if edit.waitForExistence(timeout: 3) {
                edit.tap()
            } else {
                // Above the default size Edit is in the title's menu, beside Rename (art-gaps 20), and reached there.
                let title = app.navigationBars.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Longest chain")).firstMatch
                XCTAssertTrue(title.waitForExistence(timeout: 5), "Edit, or the title's menu holding it")
                title.tap()
                let item = app.buttons.matching(NSPredicate(format: "identifier == 'set.edit.menu' OR label == 'Edit'")).firstMatch
                XCTAssertTrue(item.waitForExistence(timeout: 5), "Edit in the title's menu")
                item.tap()
            }
            self.pause(1.5)
            // Done is never in More (the 2026-11-24 finding, art-gaps 20).
            let done = app.navigationBars.buttons["set.edit"]
            XCTAssertTrue(done.waitForExistence(timeout: 5) && done.label == "Done", "Done in the bar")
        }
    }

    @MainActor func testPath() throws {
        try run("path", ["-StarhopSection", "library", "-StarhopRoute", "Wasted|Saving", "-StarhopRouteBetween", "3"], modal: true) { _ in
            self.pause(3)
        }
    }

    @MainActor func testMapSky() throws {
        try run("map-sky", ["-StarhopMapMode", "links", "-StarhopNetworkSelect", "Saving",
                            "-StarhopNetworkRoute", "Wasted|Ritual|Saving"]) { _ in self.pause(4) }
    }

    @MainActor func testMapOneSong() throws {
        try run("map-onesong", ["-StarhopFocus", "Wasted"]) { self.waitForMap($0, around: "Wasted") }
    }

    @MainActor func testBooth() throws {
        try run("booth", ["-StarhopDemoSet", "YES", "-StarhopBooth", "Longest", "-StarhopBoothDemo", "YES",
                          "-StarhopBoothUpNext", "proven"]) { _ in self.pause(4) }
    }

    @MainActor func testBoothEnd() throws {
        try run("booth-end", ["-StarhopDemoSet", "YES", "-StarhopBooth", "Longest", "-StarhopBoothMixed", "2",
                              "-StarhopBoothSheet", "end"], modal: true) { _ in self.pause(4) }
    }

    @MainActor func testBoothEmpty() throws {
        try run("booth-empty", ["-StarhopBooth", "empty"]) { _ in self.pause(3) }
    }

    @MainActor func testImportHome() throws {
        try run("import", ["-StarhopSection", "import"]) { self.waitFor(self.byID($0, "importHome.ways"), "Add Songs' ways in", settle: 1) }
    }

    @MainActor func testPasteNotes() throws {
        try run("paste-review", ["-StarhopSection", "library", "-StarhopPasteNotes", "YES",
                                 "-StarhopPasteNotesText", "Wasted>Ritual🔥🔥🔥|Ritual>Saving🔥🔥|Messy>Language",
                                 "-StarhopPasteNotesRead", "YES"], modal: true) { _ in self.pause(3) }
    }

    @MainActor func testPlans() throws {
        try run("plans", ["-StarhopPro", "free", "-StarhopPlans", "upgrade"], modal: true) {
            self.waitFor(self.byID($0, "plans.title"), "the plans screen", settle: 1)
            self.waitForPrices($0)
        }
    }

    /// The plans screen's own controls stop growing at accessibility1 (PlansSheet.storeModifiers), short of 200%:
    /// what shows and what can be reached at AX3 and AX5, the top of the screen and its end.
    @MainActor func testPlansReachAtLargeText() throws {
        for (name, category) in [("ax3", "UICTContentSizeCategoryAccessibilityL"), ("ax5", "UICTContentSizeCategoryAccessibilityXXXL")] {
            let app = try launch(.nicks, arguments: ["-StarhopPro", "free", "-StarhopPlans", "upgrade",
                                                     "-UIPreferredContentSizeCategoryName", category])
            waitFor(byID(app, "plans.title"), "the plans screen", settle: 1)
            waitForPrices(app)
            pause(1.5)
            attachShot("a11y-plans-reach-\(name)-top", settle: 0.3)
            for words in ["Restore", "Subscribe", "Try It Free", "Redeem", "Monthly", "Yearly"] {
                let control = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
                print("A11Y-PLANS [\(name)] \(words): exists=\(control.exists) hittable=\(control.exists && control.isHittable) frame=\(control.exists ? NSCoder.string(for: control.frame) : "-")")
            }
            for _ in 0..<3 { app.swipeUp(); pause(0.6) }
            attachShot("a11y-plans-reach-\(name)-end", settle: 0.3)
            app.terminate()
        }
    }

    @MainActor func testTransitionEditor() throws {
        try run("transition", ["-StarhopSection", "library", "-StarhopTransition", "Wasted|Ritual"], modal: true) {
            self.waitForTransitionEditor($0)
        }
    }

    // MARK: -

    @MainActor
    private func run(_ name: String, _ arguments: [String], modal: Bool = false,
                     ready: @escaping (XCUIApplication) throws -> Void) throws {
        let suffix = contrast ? "-contrast" : ""
        var app = try launch(.nicks, arguments: arguments)
        try ready(app)
        pause(0.5)
        attachShot("a11y-\(name)\(suffix)", settle: 0.3)
        if !contrast {
            try dumpTree(app, name)
            // `audit` records each known issue as an expected failure; every one is allowed here so what fires is
            // printed as KNOWN ISSUE lines and anything else fails.
            try audit(app, "a11y \(name)", known: KnownIssue.everything, modal: modal, checkedAtAX5: true)
        }
        app.terminate()
        if contrast { return }

        app = try launch(.nicks, arguments: arguments, largestText: true)
        try ready(app)
        pause(1)
        attachShot("a11y-\(name)-ax5", settle: 0.3)
        try reportOverlaps(app, name)
        app.terminate()
    }

    // MARK: Voice Control and VoiceOver: what the tree says

    private static let controls: Set<XCUIElement.ElementType> = [.button, .link, .switch, .toggle, .menuItem, .textField, .secureTextField,
                                                                 .searchField, .slider, .stepper, .segmentedControl, .tab, .radioButton,
                                                                 .checkBox, .popUpButton, .menuButton, .pickerWheel, .textView]

    @MainActor
    private func dumpTree(_ app: XCUIApplication, _ name: String) throws {
        let root = try app.snapshot()
        var lines: [String] = []
        var unlabeled: [String] = []
        var mismatched: [String] = []
        var count = 0
        func texts(_ node: any XCUIElementSnapshot) -> [String] {
            var found: [String] = []
            for child in node.children {
                if child.elementType == .staticText, !child.label.isEmpty { found.append(child.label) }
                found += texts(child)
            }
            return found
        }
        func visit(_ node: any XCUIElementSnapshot, depth: Int) {
            if Self.controls.contains(node.elementType) {
                count += 1
                let visible = texts(node)
                let value = (node.value as? String) ?? ""
                let description = "\(node.elementType.rawValue) label='\(node.label)' id='\(node.identifier)' value='\(value)' shows=\(visible)"
                lines.append(description)
                if node.label.isEmpty && node.title.isEmpty && value.isEmpty {
                    unlabeled.append(description)
                } else if !visible.isEmpty {
                    let label = node.label.lowercased()
                    let anyShown = visible.contains { label.contains($0.lowercased()) }
                    if !anyShown { mismatched.append(description) }
                }
            }
            for child in node.children { visit(child, depth: depth + 1) }
        }
        visit(root, depth: 0)
        print("A11Y-TREE [\(name)] \(count) controls")
        for line in lines { print("A11Y-TREE [\(name)]   \(line)") }
        for line in unlabeled { print("A11Y-VC [\(name)] NO LABEL: \(line)") }
        for line in mismatched { print("A11Y-VC [\(name)] LABEL DOES NOT CONTAIN ITS VISIBLE WORDS: \(line)") }
        print("A11Y-VC [\(name)] summary: \(count) controls, \(unlabeled.count) unlabeled, \(mismatched.count) whose label lacks every visible word")
    }

    // MARK: Larger Text: overlap

    @MainActor
    private func reportOverlaps(_ app: XCUIApplication, _ name: String) throws {
        let screen = try screen(app)
        let map = screen.map
        let texts = screen.elements.filter { element in
            element.type == .staticText && !element.label.isEmpty && !element.isSystemChrome
                && screen.window.contains(element.frame) && !screen.bars.contains { $0.intersects(element.frame) }
                && !(map.map { element.isInside($0) } ?? false)
        }
        var overlaps: [String] = []
        for (i, a) in texts.enumerated() {
            for b in texts[(i + 1)...] where !b.isInside(a) && !a.isInside(b) {
                let shared = a.frame.intersection(b.frame)
                guard !shared.isNull, shared.width > 1, shared.height > 1 else { continue }
                overlaps.append("'\(a.label)' and '\(b.label)'")
            }
        }
        print("A11Y-AX5 [\(name)] \(texts.count) texts checked, \(overlaps.count) overlaps" + (overlaps.isEmpty ? "" : ": " + overlaps.prefix(6).joined(separator: "; ")))
    }
}

extension KnownIssue {
    /// Every known issue of the audit suite, for a run that reports rather than polices. Booth's three are
    /// BoothTests' (its type in points scaled by one `@ScaledMetric`, which the audit reads as partial Dynamic
    /// Type; Up Next shortened by design; the two-colour lines): they came after this list, so testBooth,
    /// testBoothEnd and testBoothEmpty failed on them (2026-12-02).
    static var everything: [KnownIssue] {
        [.libraryTable, .sidebar, .inspectorTitle, .titleMenu, .importSheet, .chips, .ideasLine, .setPageUnnamed, .setPageText,
         .fileReviewHeader, .fileReviewUnnamed, .storeKitControls, .onboardingSky, .firstLaunchButtons,
         .boothType, .boothTruncation, .boothBandLine]
    }
}
