import XCTest

/// One Song's focus when its song is deleted (as another device would, with `-StarhopVanish`): the map goes
/// back to the song before it in Back and keeps the rest of the history, or with no Back, to a song it led to.
/// It used to jump to the start of the longest chain, brand new chanel$, and clear Back. In Nick's library
/// Wasted leads to Ritual, and Ritual to Saving Up.
final class MapFocusTests: StarhopUITestCase {
    @MainActor
    func testDeletingTheFocusGoesBack() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopVanish", "Saving Up", "-StarhopVanishDelay", "25")
        waitForMap(app, around: "Wasted")
        hop(app, to: "Ritual")
        hop(app, to: "Saving Up")

        waitFor(element(app, label: "Map around Ritual"), "the map back on Ritual once Saving Up is deleted", settle: 2.5, timeout: 45)
        XCTAssertFalse(element(app, label: "Map around brand new chanel$").exists, "the map jumped to the chain start")

        // Back still holds Wasted (⌘[ on iPad; the iPhone has no Back in One Song).
        guard isPad else { return }
        app.typeKey("[", modifierFlags: .command)
        waitForMap(app, around: "Wasted")
    }

    @MainActor
    func testDeletingTheFocusWithNoBackGoesToASongItLedTo() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Ritual", "-StarhopVanish", "Ritual", "-StarhopVanishDelay", "10")
        waitForMap(app, around: "Ritual")
        waitFor(element(app, label: "Map around Saving Up"), "the map on Saving Up once Ritual is deleted", settle: 2.5, timeout: 45)
    }

    /// Taps a neighbour's card, and waits for the map around it.
    @MainActor
    private func hop(_ app: XCUIApplication, to title: String) {
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ", ")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "\(title)'s card never showed")
        card.tap()
        waitForMap(app, around: title)
    }
}
