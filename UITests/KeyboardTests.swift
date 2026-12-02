import XCTest

/// iPad with a hardware keyboard (docs/design/m0-screens.md, Keyboard and menus), as far as XCUITest's
/// key events go: ⌘1 and ⌘2 switch sections, ⌘K opens Go to Song, ⌘F the Library's search (Go to Song on
/// the map), ⌘O the file picker, Space plays the selected row, Down and Up move the Library's selection,
/// a space typed in search stays a space, and in Go to Song Up and Down move the highlight and Return
/// picks it.
/// iPhone skips these. The Mac's are left for a person while its screen is locked (UITests/README.md).
final class KeyboardTests: StarhopUITestCase {
    @MainActor
    func testCommandTwoAndOneSwitchSections() throws {
        let app = try launchOnPad("-StarhopFocus", "Wasted")
        waitForMap(app, around: "Wasted")
        connectKeyboard(app)
        app.typeKey("2", modifierFlags: .command)
        waitFor(app.navigationBars["Library"].firstMatch, "the Library after ⌘2", settle: 0.5)
        app.typeKey("1", modifierFlags: .command)
        waitFor(element(app, label: "Map around Wasted"), "the map after ⌘1", settle: 0.5)
    }

    @MainActor
    func testCommandKOpensGoToSong() throws {
        let app = try launchOnPad("-StarhopFocus", "Wasted")
        waitForMap(app, around: "Wasted")
        connectKeyboard(app)
        // Go to Song's field has the Library's prompt, so first make sure no search field is up yet.
        XCTAssertFalse(app.searchFields["Title, artist, key or BPM"].exists, "a search field on the map before ⌘K")
        app.typeKey("k", modifierFlags: .command)
        waitFor(app.searchFields["Title, artist, key or BPM"].firstMatch, "Go to Song after ⌘K", settle: 0.5)
    }

    /// Go to Song: "spring" lists Spring first, above The Offspring's "Pretty Fly", and highlights it (the
    /// row Return takes reads as selected); Down and Up move the highlight; Return goes to the highlighted
    /// song (Mac gate: Return landed on Pretty Fly, with nothing to show it would).
    /// Go to Song with the on-screen keyboard (art-gaps 3): the popover gives way above the keyboard, so the
    /// field stays under the title and at least three whole results stay in view. No hardware keyboard here.
    @MainActor
    func testGoToSongWithTheOnScreenKeyboard() throws {
        let app = try launchOnPad("-StarhopFocus", "Wasted", "-StarhopGoToSong", "YES")
        let field = app.searchFields["Title, artist, key or BPM"].firstMatch
        waitFor(field, "Go to Song", settle: 0.5)
        field.tap()
        field.typeText("s")
        pause(1.5)
        let keyboard = app.keyboards.firstMatch
        try XCTSkipUnless(keyboard.exists, "a hardware keyboard is connected, so no on-screen keyboard")
        attachShot("ipad-go-to-song-keyboard", settle: 0.3)
        XCTAssertTrue(field.isHittable, "the field in view")
        let whole = app.cells.allElementsBoundByIndex.filter {
            $0.frame.minY >= field.frame.maxY && $0.frame.maxY <= keyboard.frame.minY && !$0.frame.isEmpty
        }
        XCTAssertGreaterThanOrEqual(whole.count, 3, "three whole results above the keyboard")
    }

    @MainActor
    func testGoToSongHighlightMovesWithArrowsAndReturnPicksIt() throws {
        let app = try launchOnPad("-StarhopFocus", "Wasted")
        waitForMap(app, around: "Wasted")
        connectKeyboard(app)
        app.typeKey("k", modifierFlags: .command)
        waitFor(app.searchFields["Title, artist, key or BPM"].firstMatch, "Go to Song after ⌘K", settle: 0.5)
        // Typed, so the search field has the keys, as it does for a person.
        for key in "spring" {
            app.typeKey(String(key), modifierFlags: [])
        }
        let spring = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Spring,")).firstMatch
        let prettyFly = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pretty Fly")).firstMatch
        waitFor(spring, "Spring in Go to Song", settle: 1)
        XCTAssertTrue(prettyFly.exists, "Pretty Fly in Go to Song")
        XCTAssertLessThan(spring.frame.minY, prettyFly.frame.minY, "Spring listed above Pretty Fly")
        XCTAssertTrue(spring.isSelected, "the first result highlighted")
        XCTAssertFalse(prettyFly.isSelected, "only one row highlighted")
        app.typeKey(XCUIKeyboardKey.downArrow.rawValue, modifierFlags: [])
        pause(0.5)
        XCTAssertTrue(prettyFly.isSelected, "Down highlights the second result")
        XCTAssertFalse(spring.isSelected, "Down leaves the first")
        app.typeKey(XCUIKeyboardKey.upArrow.rawValue, modifierFlags: [])
        pause(0.5)
        XCTAssertTrue(spring.isSelected, "Up highlights the first again")
        app.typeKey(XCUIKeyboardKey.downArrow.rawValue, modifierFlags: [])
        pause(0.5)
        returnInSearchField(app)
        waitForMap(app, around: "Pretty Fly (For a White Guy)")
    }

    /// Go to Song: Return goes to the first result, and for "spring" that's Spring (Mac gate: it was The
    /// Offspring's "Pretty Fly", an artist match ranked first).
    @MainActor
    func testGoToSongReturnPicksTheFirstResult() throws {
        let app = try launchOnPad("-StarhopFocus", "Wasted")
        waitForMap(app, around: "Wasted")
        connectKeyboard(app)
        app.typeKey("k", modifierFlags: .command)
        waitFor(app.searchFields["Title, artist, key or BPM"].firstMatch, "Go to Song after ⌘K", settle: 0.5)
        for key in "spring" {
            app.typeKey(String(key), modifierFlags: [])
        }
        waitFor(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Spring,")).firstMatch, "Spring in Go to Song", settle: 1)
        returnInSearchField(app)
        waitForMap(app, around: "Spring")
    }

    @MainActor
    func testCommandFOnTheMapOpensGoToSong() throws {
        let app = try launchOnPad("-StarhopFocus", "Wasted")
        waitForMap(app, around: "Wasted")
        connectKeyboard(app)
        XCTAssertFalse(app.searchFields["Title, artist, key or BPM"].exists, "a search field on the map before ⌘F")
        app.typeKey("f", modifierFlags: .command)
        waitFor(app.searchFields["Title, artist, key or BPM"].firstMatch, "Go to Song after ⌘F", settle: 0.5, timeout: 5)
    }

    /// ⌘F puts the cursor in the Library's search field: what's typed next lands there.
    @MainActor
    func testCommandFFocusesTheLibrarySearch() throws {
        let app = try launchOnPad("-StarhopSection", "library")
        waitForLibrary(app)
        connectKeyboard(app)
        app.typeKey("f", modifierFlags: .command)
        pause(1)
        app.typeKey("q", modifierFlags: [])
        pause(1)
        XCTAssertEqual((app.searchFields.firstMatch.value as? String)?.lowercased(), "q", "the search field after ⌘F and q")
    }

    /// While the search field has the cursor, Space types a space rather than playing.
    @MainActor
    func testSpaceTypedInSearchStaysASpace() throws {
        let app = try launchOnPad("-StarhopSection", "library")
        waitForLibrary(app)
        app.searchFields.firstMatch.tap()
        pause(1)
        for key in ["a", " ", "b"] {
            app.typeKey(key, modifierFlags: [])
        }
        pause(1)
        XCTAssertEqual((app.searchFields.firstMatch.value as? String)?.lowercased(), "a b", "the search field after a, Space, b")
        XCTAssertFalse(app.buttons["Pause Preview"].exists, "Space played a preview instead of typing")
    }

    /// Space plays the selected row's preview: the row's art, the inspector and the player all turn to
    /// Pause.
    @MainActor
    func testSpacePlaysTheSelectedRow() throws {
        let app = try launchOnPad("-StarhopSection", "library", "-StarhopSearch", "Wasted")
        waitForLibrary(app)
        app.buttons["Wasted, Tiësto, Matthew Koma"].firstMatch.tap()
        waitForSong(app)
        XCTAssertFalse(app.buttons["Pause Preview"].exists, "nothing plays before Space")
        app.typeKey(" ", modifierFlags: [])
        waitFor(app.buttons["Pause Preview"].firstMatch, "a preview playing after Space", settle: 0.5, timeout: 10)
    }

    /// Down and Up move the Library's selection from the row that was tapped, and the inspector goes with
    /// it. (They did nothing, here and on the Mac: the table never had the keyboard. Mac gate, KEYS.md.)
    @MainActor
    func testArrowKeysMoveTheLibrarySelection() throws {
        let app = try launchOnPad("-StarhopSection", "library", "-StarhopSearch", "tiesto")
        waitForLibrary(app)
        let ritual = app.buttons["Ritual, Tiësto, Jonas Blue & Rita Ora"].firstMatch
        let wasted = app.buttons["Wasted, Tiësto, Matthew Koma"].firstMatch
        let wastedInInspector = app.staticTexts["Wasted (feat. Matthew Koma)"].firstMatch
        connectKeyboard(app)
        ritual.tap()
        waitForSong(app)
        XCTAssertFalse(wastedInInspector.exists, "the inspector should show Ritual, the row tapped")
        app.typeKey(XCUIKeyboardKey.downArrow.rawValue, modifierFlags: [])
        waitFor(wastedInInspector, "Wasted in the inspector after Down", settle: 0.5, timeout: 5)
        XCTAssertTrue(wasted.isSelected, "Wasted's row selected after Down")
        app.typeKey(XCUIKeyboardKey.upArrow.rawValue, modifierFlags: [])
        pause(1)
        XCTAssertTrue(ritual.isSelected, "Ritual's row selected again after Up")
        XCTAssertFalse(wastedInInspector.exists, "the inspector back on Ritual after Up")
    }

    /// One row a press, and the last row holds: the songs in 8B are Danza Kuduro, Tank! and 3am, in that
    /// order, so Down from the first lands on the second, never past it (two rows, as in the test above,
    /// can't tell one step from two).
    @MainActor
    func testArrowKeysMoveOneRowAtATime() throws {
        let app = try launchOnPad("-StarhopSection", "library", "-StarhopSearch", "8B")
        waitForLibrary(app)
        let rows = ["Danza Kuduro, Don Omar, Lucenzo", "Tank!, SEAT BELTS", "3am, Łaszewo"]
            .map { app.buttons[$0].firstMatch }
        connectKeyboard(app)
        rows[0].tap()
        waitForSong(app)
        let steps: [(key: XCUIKeyboardKey, selected: Int, what: String)] = [
            (.downArrow, 1, "Down from the first row"),
            (.downArrow, 2, "Down again"),
            (.downArrow, 2, "Down on the last row"),
            (.upArrow, 1, "Up"),
        ]
        for step in steps {
            app.typeKey(step.key.rawValue, modifierFlags: [])
            pause(1)
            let selected = rows.indices.map { rows[$0].isSelected }
            XCTAssertEqual(selected, rows.indices.map { $0 == step.selected }, "\(step.what): only row \(step.selected + 1) of 3 selected")
        }
    }

    @MainActor
    func testCommandOOpensTheFilePicker() throws {
        let app = try launchOnPad("-StarhopSection", "library")
        waitForLibrary(app)
        connectKeyboard(app)
        app.typeKey("o", modifierFlags: .command)
        XCTAssertTrue(app.otherElements["Browse View (Picker)"].firstMatch.waitForExistence(timeout: 8), "the file picker after ⌘O")
    }

    /// With the cursor in search, ⌘O still opens the picker and types nothing. (While UIKit's own Open... held
    /// ⌘O on iPad, it typed an "o" here; StarhopAppDelegate swaps that group for Open Backup….)
    @MainActor
    func testCommandOFromSearchOpensTheFilePicker() throws {
        let app = try launchOnPad("-StarhopSection", "library")
        waitForLibrary(app)
        let search = app.searchFields.firstMatch
        search.tap()
        pause(1)
        app.typeKey("a", modifierFlags: [])
        pause(0.5)
        app.typeKey("o", modifierFlags: .command)
        XCTAssertEqual((search.value as? String)?.lowercased(), "a", "⌘O typed into the search field")
        XCTAssertTrue(app.otherElements["Browse View (Picker)"].firstMatch.waitForExistence(timeout: 8), "the file picker after ⌘O in search")
    }
}

@MainActor
private extension KeyboardTests {
    func launchOnPad(_ arguments: String...) throws -> XCUIApplication {
        try XCTSkipUnless(isPad, "the keyboard checks are for iPad")
        return try launch(.nicks, arguments: arguments)
    }

    /// Return in Go to Song's search field, typed as text: on the iOS 26.5 simulator XCUITest's Return key
    /// event never reaches a search field's submit (it didn't before Go to Song's highlight either), while
    /// the arrow keys do arrive. A hardware Return on a real iPad is left for a person.
    func returnInSearchField(_ app: XCUIApplication) {
        app.searchFields["Title, artist, key or BPM"].firstMatch.typeText("\n")
    }
}
