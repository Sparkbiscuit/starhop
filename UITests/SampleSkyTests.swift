import XCTest

/// The sample sky (docs/design/sample-sky.md): offered last on the empty Star Map's welcome, marked on every root
/// ("Sample sky" under the title, the gold Use My Songs), and gone in one step, Leave the Sample in the map's More,
/// back to the welcome. The library starts empty (`-StarhopReset YES`, as every launch here), and the sample never
/// becomes it.
final class SampleSkyTests: StarhopUITestCase {
    /// Explore a Sample Sky on the empty map, then the subtitle and Use My Songs on the Star Map, the Library and
    /// Sets, then Leave the Sample back to the welcome with nothing of the sample left.
    @MainActor
    func testExploreThenLeave() throws {
        let app = try launch(.empty, "-StarhopMapMode", "keys")
        let explore = byID(app, "empty.sample")
        waitFor(explore, "Explore a Sample Sky on the empty Star Map", settle: 1)
        XCTAssertTrue(explore.label.contains("Explore a Sample Sky"), "its title: \(explore.label)")
        XCTAssertTrue(explore.label.contains("44 made-up songs"), "its line: \(explore.label)")
        attachShot("sample-welcome", settle: 0.3)
        explore.tap()

        // The Star Map, on the sample.
        let subtitle = app.staticTexts["Sample sky"].firstMatch
        waitFor(subtitle, "the Star Map's subtitle, Sample sky", settle: 2.5)
        let useMine = byID(app, "sample.useMine")
        XCTAssertTrue(useMine.exists, "Use My Songs in the Star Map's toolbar")
        XCTAssertEqual(useMine.label, "Use My Songs")
        XCTAssertFalse(byID(app, "empty.sample").exists, "the welcome has gone")
        attachShot("sample-map", settle: 0.5)

        // The Library and Sets say so too.
        if isPad { connectKeyboard(app) }
        for (tab, title) in [("Library", "the Library"), ("Sets", "Sets")] {
            // iPhone: its tab. iPad: ⌘2 and ⌘5 (AppSection.sidebar's order), as KeyboardTests moves between places.
            if isPad { app.typeKey(tab == "Library" ? "2" : "5", modifierFlags: .command) } else { place(app, tab).tap() }
            waitFor(app.staticTexts["Sample sky"].firstMatch, "\(title)'s subtitle, Sample sky", settle: 1)
            XCTAssertTrue(byID(app, "sample.useMine").exists, "Use My Songs in \(title)'s toolbar")
            attachShot("sample-\(tab.lowercased())", settle: 0.3)
        }
        place(app, "Star Map").tap()
        waitFor(byID(app, "map.more"), "the Star Map's More", settle: 1)

        // Leave the Sample: at once, no question, back to the welcome.
        byID(app, "map.more").tap()
        let leave = app.buttons["Leave the Sample"].firstMatch
        waitFor(leave, "More's Leave the Sample", settle: 0.5)
        leave.tap()
        waitFor(byID(app, "empty.sample"), "the empty Star Map's welcome after Leave the Sample", settle: 1.5)
        XCTAssertFalse(app.staticTexts["Sample sky"].exists, "no Sample sky once it's left")
        XCTAssertFalse(byID(app, "sample.useMine").exists, "no Use My Songs once it's left")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Leave asks no question")
        XCTAssertTrue(app.buttons["empty.jot"].firstMatch.exists, "the welcome's ways in are back")
        attachShot("sample-left", settle: 0.3)
    }

    /// A place: its tab on iPhone, its sidebar row on iPad (whose label carries its count, "Library, 44").
    @MainActor
    private func place(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        if !isPad { return app.tabBars.buttons[name].firstMatch }
        let types = [XCUIElement.ElementType.cell, .button].map(\.rawValue)
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@ AND elementType IN %@", name, types))
            .firstMatch
    }
}
