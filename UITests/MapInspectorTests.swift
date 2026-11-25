import XCTest

/// The iPad inspector beside the map follows the song the map is on (audit item 1: it stuck on the first song
/// it opened). Wasted is in the middle of One Song and Ritual comes after it; Song opens in the inspector from
/// Wasted's card, and a tap on Ritual's card hops the map to Ritual and takes the inspector with it.
final class MapInspectorTests: StarhopUITestCase {
    @MainActor
    func testTheInspectorFollowsAHop() throws {
        try XCTSkipUnless(isPad, "the inspector beside the map is iPad's")
        let app = try launch(.nicks, "-StarhopFocus", "Wasted")
        waitForMap(app, around: "Wasted")

        card(app, "Wasted").tap()
        waitForSong(app)
        try expectInspector(app, on: "Wasted")

        card(app, "Ritual").tap()
        waitForMap(app, around: "Ritual")
        waitForSong(app)
        try expectInspector(app, on: "Ritual")

        // Back (⌘[; beside the inspector the bar keeps its Back button in More) takes it back too.
        app.typeKey("[", modifierFlags: .command)
        waitForMap(app, around: "Wasted")
        try expectInspector(app, on: "Wasted")
    }

    /// A song's card on the map: its label starts with its title.
    @MainActor
    private func card(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ", ")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "\(title)'s card never showed")
        return card
    }

    /// The inspector's header names `title`: a title in the inspector, above Song's actions (a song it mixes
    /// with is listed below them).
    @MainActor
    private func expectInspector(_ app: XCUIApplication, on title: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let actions = app.buttons["Show in Star Map"].firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: 10), "the inspector's Song never showed", file: file, line: line)
        let left = try XCTUnwrap(try screen(app).inspectorMinX, "no inspector beside the map", file: file, line: line)
        // The header has the song's whole title ("Wasted (feat. Matthew Koma)").
        let header = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", title)).allElementsBoundByIndex.filter {
            $0.frame.minX >= left - 24 && $0.frame.maxY <= actions.frame.minY
        }
        XCTAssertFalse(header.isEmpty, "the inspector should be on \(title)", file: file, line: line)
    }
}
