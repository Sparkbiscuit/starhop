import XCTest

/// The Library and Song at the largest accessibility text size (AX5): the audit finds no clipped text,
/// and no two pieces of text cover each other. Song opens from the map here, so on iPad the inspector
/// sits beside the map rather than the Library's table (the audit times out on both at AX5).
final class DynamicTypeTests: StarhopUITestCase {
    @MainActor
    func testLibraryAtLargestText() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", largestText: true)
        waitForLibrary(app)
        try assertReadable(app, "the library at AX5", known: isPad ? [.libraryTable, .sidebar] : [])
    }

    /// The Library's Fits filter (Mix check): each row's band under its artist, nothing clipped.
    @MainActor
    func testLibraryFitsAtLargestText() throws {
        let app = try launch(.nicks, "-StarhopFits", "Wasted", largestText: true)
        waitFor(byID(app, "library.fits"), "the Fits token", settle: 1)
        try assertReadable(app, "the Library filtered to fit Wasted at AX5", known: isPad ? [.libraryTable, .sidebar] : [])
    }

    @MainActor
    func testSongAtLargestText() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopSong", "Wasted", largestText: true)
        waitForSong(app)
        try assertReadable(app, "Song at AX5", known: isPad ? [.sidebar] : [])
    }

    /// A missing file's line under the numbers (docs/design/analyzer-states.md, 10): it wraps, and Locate
    /// File… goes under the words rather than being cut.
    @MainActor
    func testFileLineAtLargestText() throws {
        let app = try launch(.empty, "-StarhopDemoFiles", "states", "-StarhopFocus", "Lost Harbour", "-StarhopSong", "Lost Harbour", largestText: true)
        waitForSong(app)
        let line = byID(app, "stat.file")
        waitFor(line, "the missing file's line")
        let locate = byID(app, "stat.file.locate")
        XCTAssertTrue(locate.exists, "Locate File…")
        XCTAssertGreaterThanOrEqual(locate.frame.minY, line.frame.maxY - 1, "the link sits under the words at AX5")
        try assertReadable(app, "a missing file's line at AX5", known: isPad ? [.sidebar, .inspectorTitle, .tryNextMixLine] : [])
    }

    /// The Couldn't Read list (16): each row's reason under its artist, and Show All, nothing clipped.
    @MainActor
    func testCouldntReadAtLargestText() throws {
        let app = try launch(.empty, "-StarhopDemoFiles", "failed", "-StarhopUnreadFiles", "YES", "-StarhopSection", "library", largestText: true)
        waitFor(byID(app, "library.unread.clear"), "the Couldn't Read list's Show All", settle: 1)
        try assertReadable(app, "the Couldn't Read list at AX5", known: isPad ? [.libraryTable, .sidebar, .demoBPMCells] : [])
    }

    /// The notice row over the Library, whole.
    @MainActor
    func testFilesNoticeAtLargestText() throws {
        let app = try launch(.empty, "-StarhopDemoFiles", "failed", "-StarhopSection", "library", largestText: true)
        waitFor(byID(app, "library.filesNotice"), "the notice", settle: 1, timeout: 30)
        try assertReadable(app, "the Library's notice at AX5", known: isPad ? [.libraryTable, .sidebar, .demoBPMCells] : [])
    }

    /// The set page (docs/design/rows.md, 2): at AX5 the line between two songs stacks, the played key over
    /// the words, and wraps whole, so the one-line truncations the smoke test's audit predicts at the sizes
    /// under it (`SmokeTests.testOpenSet`, `checkedAtAX5`) are checked here. The iPhone's page has no known
    /// issue at AX5; the iPad's has one unnamed text the audit can't place, and the sidebar's.
    @MainActor
    func testSetPageAtLargestText() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest", largestText: true)
        waitFor(setRows(app).firstMatch, "the set page's first song", settle: 1)
        try assertReadable(app, "the set page at AX5", known: isPad ? [.setPageUnnamed, .sidebar] : [])
    }

    // MARK: - The saved line (docs/design/rows.md, The saved line at large sizes)

    /// UITests/Fixtures/saved-lines-library.json: the set "Saved lines". Its first pair has a technique and a long note,
    /// its second the Nick pass's note "In G♭" alone, its third a technique alone.
    private func savedLinesLibrary() throws -> String {
        guard let path = Bundle(for: DynamicTypeTests.self).path(forResource: "saved-lines-library", ofType: "json") else {
            throw XCTSkip("saved-lines-library.json isn't in the test bundle")
        }
        return path
    }

    /// The gate: the set page at the default size, xxxLarge, AX1, AX3 and AX5, with a technique and a note on one pair.
    /// A saved line's parts give way whole from the end: the note to a whole word and "…" while two words are left,
    /// then out; then the technique. The rating star follows the relation's last clause: beside it at AX1, with it on
    /// a line of their own at AX3, and under it only at AX5, where the two won't share the narrow column. What the line
    /// draws is hidden from VoiceOver (its button says it all), so the shots are the check here and
    /// SavedLinePartsTests (StarhopCore) has the rule; VoiceOver still hears the technique.
    @MainActor
    func testSavedLineGivesWayWhole() throws {
        try XCTSkipIf(isPad, "the gate is the iPhone's set page")
        for (category, size) in [
            ("UICTContentSizeCategoryL", "default"), ("UICTContentSizeCategoryXXXL", "xxxl"),
            ("UICTContentSizeCategoryAccessibilityM", "ax1"), ("UICTContentSizeCategoryAccessibilityXL", "ax3"),
            ("UICTContentSizeCategoryAccessibilityXXXL", "ax5"),
        ] {
            let app = try launch(
                .empty, "-StarhopImport", try savedLinesLibrary(), "-StarhopSet", "Saved lines",
                "-UIPreferredContentSizeCategoryName", category
            )
            waitFor(setRows(app).firstMatch, "the Saved lines page at \(size)", settle: 1.5)
            let lines = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "set.between."))
            let first = lines.firstMatch
            XCTAssertTrue(first.exists, "the line under Night Drive at \(size)")
            XCTAssertTrue(first.label.contains("Echo Out"), "VoiceOver hears the technique at \(size): \(first.label)")
            attachShot("saved-line-\(size)")
            app.terminate()
        }
    }

    /// The Nick pass's own line, at xxxLarge: brand new chanel$ into Wasted, "Same key, ≈−11%", its star, then "In G♭"
    /// whole or nothing (it read "I").
    @MainActor
    func testSavedLineOnTheLongestChainAtXXXLarge() throws {
        try XCTSkipIf(isPad, "the gate is the iPhone's set page")
        let app = try launch(
            .nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"
        )
        waitFor(setRows(app).firstMatch, "the Longest chain page at xxxLarge", settle: 1.5)
        attachShot("saved-line-longest-xxxl")
    }

    /// Scrolled down to the transitions.
    @MainActor
    func testSongSectionsAtLargestText() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopSong", "Wasted", "-StarhopSongScroll", "sections", largestText: true)
        waitForSong(app)
        try assertReadable(app, "Song's sections at AX5", known: isPad ? [.sidebar] : [])
    }
}

@MainActor
private extension DynamicTypeTests {
    func assertReadable(_ app: XCUIApplication, _ name: String, known: [KnownIssue], file: StaticString = #filePath, line: UInt = #line) throws {
        try audit(app, name, known: known, file: file, line: line)
        try assertNoOverlappingText(app, name, file: file, line: line)
    }

    /// No two pieces of text on screen cover each other, outside the system's bars and the map's cards
    /// (fixed type, scaled by zoom). Overlaps in the iPad table or sidebar are their known issues. A text that
    /// sits inside another is that one's own words, not a second piece over it: the relation's one element
    /// ("Wasted played in 2B, Same key, down 11 percent") still lists its "2B" and "Same key, ≈−11%" under it
    /// where the set page hides the line from VoiceOver (2026-11-28). Its parts are still checked against each
    /// other and against everything else.
    func assertNoOverlappingText(_ app: XCUIApplication, _ name: String, file: StaticString, line: UInt) throws {
        let screen = try screen(app)
        let map = screen.map
        let texts = screen.elements.filter { element in
            element.type == .staticText && !element.label.isEmpty && !element.isSystemChrome
                && screen.window.contains(element.frame) && !screen.bars.contains { $0.intersects(element.frame) }
                && !(map.map { element.isInside($0) } ?? false)
        }
        var overlaps: [String: [String]] = [:]
        for (i, a) in texts.enumerated() {
            for b in texts[(i + 1)...] where !b.isInside(a) && !a.isInside(b) {
                let shared = a.frame.intersection(b.frame)
                guard !shared.isNull, shared.width > 1, shared.height > 1 else { continue }
                let place = [a, b].contains { screen.inside(screen.table, $0.frame) } ? "table"
                    : [a, b].contains { screen.inside(screen.sidebar, $0.frame) } ? "sidebar" : "screen"
                overlaps[place, default: []].append("'\(a.label)' and '\(b.label)'")
            }
        }
        print("TEXTS [\(name)] \(texts.count) checked; overlaps: \(overlaps.mapValues(\.count))")
        for (place, pairs) in overlaps {
            let message = "\(name): text overlaps in the \(place): " + pairs.prefix(6).joined(separator: "; ")
            switch place {
            case "table":
                XCTExpectFailure("Known issue, left for its owner: \(KnownIssue.libraryTable.name)") {
                    XCTFail(message, file: file, line: line)
                }
            case "sidebar":
                XCTExpectFailure("Known issue, left for its owner: \(KnownIssue.sidebar.name)") {
                    XCTFail(message, file: file, line: line)
                }
            default:
                XCTFail(message, file: file, line: line)
            }
        }
    }
}
