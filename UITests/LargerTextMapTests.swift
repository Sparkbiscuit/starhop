import XCTest

/// The Star Map at accessibility text sizes (docs/design/map-larger-text.md; the art director's 1.1 gate,
/// 2026-12-02). On iPhone the selected star's nameplate docks across the sky: stacked, the words across the card's
/// width, Path From Here on one line; and, where it can, never within 12 pt of the star it names or that star's name.
final class LargerTextMapTests: StarhopUITestCase {
    /// AX5: the card stacks, so the words span it, and Path From Here keeps one line.
    @MainActor
    func testDockedNameplateStacksAtLargestText() throws {
        try XCTSkipIf(isPad, "the nameplate docks across the sky on iPhone only; on iPad it floats as at every size")
        let app = try launch(.nicks, "-StarhopMapMode", "links", "-StarhopNetworkSelect", "Wasted", largestText: true)
        let nameplate = byID(app, "starMap.nameplate")
        waitFor(nameplate, "Wasted's nameplate", settle: 2)
        XCTAssertTrue(nameplate.label.hasPrefix("Wasted, "), "the nameplate is Wasted's")
        let path = byID(app, "starMap.pathFromHere")
        XCTAssertTrue(path.exists, "Path From Here on the docked nameplate")
        let window = app.windows.firstMatch.frame
        // The words go across the card: the window less 16 pt each side and the card's 10 pt padding.
        XCTAssertGreaterThan(nameplate.frame.width, window.width - 32 - 20 - 2, "the words span the docked card")
        // One line of Path From Here is under 70 pt tall even at AX5; two are over 100.
        XCTAssertLessThan(path.frame.height, 70, "Path From Here on one line")
        attachShot("docked-nameplate-ax5")
    }

    /// AX3, the size the gate caught "Glasshouse" half under the card: in Links and in Keys the selected star and
    /// its name (its VoiceOver element grows to hold the name as it sits) stay clear of the docked card.
    @MainActor
    func testDockedNameplateKeepsItsStarAndNameInSight() throws {
        try XCTSkipIf(isPad, "the nameplate docks across the sky on iPhone only; on iPad it floats as at every size")
        for view in ["links", "keys"] {
            let app = try launch(
                .nicks, "-StarhopMapMode", view, "-StarhopNetworkSelect", "Wasted",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"
            )
            let nameplate = byID(app, "starMap.nameplate")
            waitFor(nameplate, "Wasted's nameplate in \(view)", settle: 2)
            let path = byID(app, "starMap.pathFromHere")
            let star = app.buttons.matching(NSPredicate(
                format: "label BEGINSWITH %@ AND identifier == '' AND selected == true", "Wasted, "
            )).firstMatch
            XCTAssertTrue(star.exists, "Wasted's star, selected, in \(view)")
            attachShot("docked-nameplate-ax3-\(view)")
            if star.exists {
                // The card: the song's button (the artwork's row, the words) and Path From Here, and the card's 10 pt
                // round them. The star's element reaches 22 pt round it, past its ring.
                let card = nameplate.frame.union(path.frame).insetBy(dx: -10, dy: -10)
                XCTAssertFalse(
                    card.intersects(star.frame),
                    "Wasted's star and name (\(star.frame)) clear of its card (\(card)) in \(view)"
                )
            }
            app.terminate()
        }
    }
}
