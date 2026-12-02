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

    // MARK: - The Wheel's codes (docs/design/map-larger-text.md, fix 3; the Nick pass, 2026-12-02)

    /// "9BGlasshouse": in the sample's Keys view, Glasshouse (9A, at 9 o'clock) selected, its name ran outward into 9B.
    /// The ring's codes are obstacles a selected name keeps clear of at every size, as the readout is: it takes its star's
    /// next spot. The stars near the rim are WheelCodesGateTests'.
    @MainActor
    func testSelectedNameKeepsClearOfTheWheelsCodes() throws {
        for size in [TextSize.standard, .ax3] {
            let app = try launch(
                .empty, "-StarhopSample", "YES", "-StarhopMapMode", "keys", "-StarhopNetworkSelect", "Glasshouse",
                textSize: size
            )
            let star = selectedStar(app, "Glasshouse")
            waitFor(star, "Glasshouse, selected, at \(size.shotName)", settle: 2)
            attachShot("keys-glasshouse-\(size.shotName)", settle: 0.4)
            assertNameKeepsOffTheCodes(app, star, "Glasshouse", at: size)
            app.terminate()
        }
    }

    // MARK: - Long names (docs/design/map-larger-text.md, The nameplate; the lead's review, 2026-12-02)

    /// UITests/Fixtures/long-names-map-library.json: "Riverbank Strobe (Tide Index Extended Remix)" (44 characters) by a
    /// four-name credit, and a 70-character title by a shorter one.
    private func longNamesLibrary() throws -> String {
        guard let path = Bundle(for: LargerTextMapTests.self).path(forResource: "long-names-map-library", ofType: "json") else {
            throw XCTSkip("long-names-map-library.json isn't in the test bundle")
        }
        return path
    }

    private static let riverbank = "Riverbank Strobe (Tide Index Extended Remix)"

    /// The gate: the 44-character title docked at AX3 and AX5, whole, with no line cap; the long credit takes two lines
    /// or is left out whole, and VoiceOver reads it either way. The card keeps under 60% of the sky.
    @MainActor
    func testDockedNameplateShowsALongTitleWholeAtAX3AndAX5() throws {
        try XCTSkipIf(isPad, "the nameplate docks across the sky on iPhone only; on iPad it floats as at every size")
        for (category, size) in [
            ("UICTContentSizeCategoryAccessibilityXL", "ax3"), ("UICTContentSizeCategoryAccessibilityXXXL", "ax5"),
        ] {
            let app = try launch(
                .empty, "-StarhopImport", try longNamesLibrary(), "-StarhopMapMode", "links",
                "-StarhopNetworkSelect", "Riverbank", "-UIPreferredContentSizeCategoryName", category
            )
            let nameplate = byID(app, "starMap.nameplate")
            waitFor(nameplate, "Riverbank Strobe's nameplate at \(size)", settle: 2)
            XCTAssertTrue(
                nameplate.label.hasPrefix(Self.riverbank + ", Juno Ardell, Mara Lindqvoss"),
                "VoiceOver reads the whole title and the credit at \(size): \(nameplate.label)"
            )
            let path = byID(app, "starMap.pathFromHere")
            XCTAssertTrue(path.exists, "Path From Here on the docked nameplate at \(size)")
            let window = app.windows.firstMatch.frame
            // The card: the song's button and Path From Here, and its 10 pt padding and hairline.
            let card = nameplate.frame.union(path.frame)
            XCTAssertLessThanOrEqual(card.height + 10, 0.6 * window.height, "the card stays under 60% of the sky at \(size)")
            attachShot("nameplate-long-title-\(size)")
            app.terminate()
        }
    }

    /// Past 60% of the sky the docked card's words scroll inside it, the artwork and chevron's row staying put: the
    /// 70-character title at AX5. A drag on the words scrolls them and doesn't open the song; a tap does.
    @MainActor
    func testDockedNameplateScrollsItsWordsPast60Percent() throws {
        try XCTSkipIf(isPad, "the nameplate docks across the sky on iPhone only; on iPad it floats as at every size")
        let app = try launch(
            .empty, "-StarhopImport", try longNamesLibrary(), "-StarhopMapMode", "links",
            "-StarhopNetworkSelect", "Long Way Round", largestText: true
        )
        let nameplate = byID(app, "starMap.nameplate")
        waitFor(nameplate, "The Long Way Round's nameplate", settle: 2)
        XCTAssertTrue(nameplate.label.hasPrefix("The Long Way Round to Morning (Kiln Session Extended Version) Live Cut, "))
        let path = byID(app, "starMap.pathFromHere")
        let window = app.windows.firstMatch.frame
        let card = nameplate.frame.union(path.frame)
        // The sky is the window less the status bar, the bars and the view control: about 77% of it on the 17 Pro.
        XCTAssertLessThanOrEqual(card.height + 10, 0.6 * window.height + 1, "the card stops at 60% of the sky")
        XCTAssertGreaterThan(card.height + 10, 0.42 * window.height, "a title this long takes the card to its limit")
        attachShot("nameplate-scrolls-ax5", settle: 0.2)
        let before = nameplate.frame
        // Drag the words up from near the card's foot.
        let start = nameplate.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        start.press(forDuration: 0.05, thenDragTo: nameplate.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
        pause(0.8)
        XCTAssertTrue(nameplate.exists && path.exists, "a drag on the words leaves the card up, not the song's page")
        XCTAssertEqual(nameplate.frame, before, "the card holds still while its words scroll")
        attachShot("nameplate-scrolled-ax5", settle: 0.2)
        // A tap on the words still opens the song.
        nameplate.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        waitForSong(app)
    }

    /// The gate's iPad: the floating nameplate at AX5 with the 44-character title, whole.
    @MainActor
    func testFloatingNameplateShowsALongTitleWholeAtAX5() throws {
        try XCTSkipIf(!isPad, "the nameplate floats by its star on iPad")
        let app = try launch(
            .empty, "-StarhopImport", try longNamesLibrary(), "-StarhopMapMode", "links",
            "-StarhopNetworkSelect", "Riverbank", largestText: true
        )
        let nameplate = byID(app, "starMap.nameplate")
        waitFor(nameplate, "Riverbank Strobe's nameplate", settle: 2)
        XCTAssertTrue(nameplate.label.hasPrefix(Self.riverbank + ", Juno Ardell, Mara Lindqvoss"), nameplate.label)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(nameplate.frame), "the floating card is on screen")
        attachShot("nameplate-long-title-ax5")
    }
}
