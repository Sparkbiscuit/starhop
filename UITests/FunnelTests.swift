import XCTest

/// 1.1.1's funnel, through the real sheets. An import that made a set ends on Open Set (gold) with Done beside it,
/// and Open Set opens the set's page: Add from Apple Music (`-StarhopPlaylistImportDone`, so Apple Music isn't
/// asked), a file's import (a CSV), a backup (ImportSheet), Paste Notes and Read Screenshots. With several sets it
/// opens the first one's page, and Back from it lands on the Sets list holding them all. Paste Notes' and Read
/// Screenshots' review has "Make a set from these songs": on by default only when no "A > B" lines were read and
/// the library has no set yet; turned on with the free plan's one set taken, the plans sheet comes up as it does
/// for New Set, and the switch stays off. Onboarding's half (Not Now waits for the first songs, and the plans
/// follow the set page) is in OnboardingTests.
///
/// On the demo library (Tools/storeshots/demo, made by make_demo.py and make_covers.swift), as the gate frames
/// are, except Read Screenshots: the demo store never asks the catalog, and a screenshot's songs only become songs
/// once the catalog finds them, so it reads a real playlist (one of the reader's fixtures) on an empty library.
/// Shots for the art director: `<device>-funnel-*`, at Large and, from `testDonePagesAtAX3`, AX3.
final class FunnelTests: StarhopUITestCase {
    // MARK: - Add from Apple Music

    /// One playlist in as a set: the done page leads with Open Set, Done beside it, and Open Set opens the set.
    @MainActor
    func testAppleMusicDoneOpensTheSet() throws {
        let app = try launch(.empty, arguments: try demo() + ["-StarhopSection", "library", "-StarhopPlaylistImportDone", "Late Night Drive"])
        let open = byID(app, "appleMusicImport.openSet")
        waitFor(open, "the done page's Open Set", timeout: 40)
        XCTAssertTrue(byID(app, "appleMusicImport.done").exists, "Done, beside Open Set")
        XCTAssertEqual(open.label, "Open Set")
        XCTAssertTrue(element(app, label: "Made a set: Late Night Drive").exists, "the done page names the set")
        attachShot("funnel-applemusic-done", settle: 0.5)
        try audit(app, "Add from Apple Music, done with a set", modal: true)
        open.tap()
        waitForSetPage(app, named: "Late Night Drive", songs: 8)
        attachShot("funnel-applemusic-set")
    }

    /// Several playlists in as sets: "Made 3 sets", and Open Set opens the first one's page; Back lands on the Sets
    /// list, where all three are.
    @MainActor
    func testSeveralSetsOpenTheFirst() throws {
        let names = ["Warm Up", "Peak Time", "Close Out"]
        let app = try launch(.empty, arguments: try demo() + ["-StarhopSection", "library", "-StarhopPlaylistImportDone", names.joined(separator: "|")])
        let open = byID(app, "appleMusicImport.openSet")
        waitFor(open, "the done page's Open Set", timeout: 40)
        XCTAssertTrue(element(app, label: "Made 3 sets").exists, "the done page counts the sets")
        attachShot("funnel-several-done", settle: 0.5)
        open.tap()
        waitForSetPage(app, named: "Warm Up", songs: 8)
        attachShot("funnel-several-first-set")
        goBack(app, from: "Warm Up")
        // The import's sets lead the list in the import's own order, Warm Up on top (the AD's condition, 2026-12-05),
        // and the set that was there before comes after them.
        var tops: [CGFloat] = []
        for name in names + ["Friday at Kiln"] {
            let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "sets.row.", name)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "\(name) on the Sets list after Back")
            tops.append(row.frame.minY)
        }
        XCTAssertEqual(tops, tops.sorted(), "the Sets list's order: Warm Up, Peak Time, Close Out, then Friday at Kiln: \(tops)")
        attachShot("funnel-several-sets-list")
    }

    /// The phone's set page keeps Booth in the bar whatever the set's name (the AD's call, 2026-12-05): on iOS 26 Edit
    /// lives in the title's menu at every size, since a long name ("Screenshots, Dec 5") had folded Booth and Edit into
    /// the bar's More. Each name here is one the funnel makes, down to the longest Read Screenshots can ("Screenshots,
    /// Dec 25 2"). On iOS 27 (`run.sh phone27`) the page is unchanged (`holdsTheBar` was to pin Booth there), so it's
    /// shot, not checked: on 27.2 a long name still folds Booth into More (2026-12-05, reported to the AD).
    /// Shots: `<device>-bar-*`.
    @MainActor
    func testLongNamedSetKeepsBoothInTheBar() throws {
        try XCTSkipIf(isPad, "the iPad's bar has room for Booth and Edit")
        let names = ["Screenshots, Dec 5", "Notes, Dec 5", "Late Night Drive", "Screenshots, Dec 25 2"]
        for (index, name) in names.enumerated() {
            let app = try launch(.empty, arguments: try demo() + ["-StarhopSection", "library", "-StarhopPlaylistImportDone", name])
            let open = byID(app, "appleMusicImport.openSet")
            waitFor(open, "the done page's Open Set (\(name))", timeout: 40)
            open.tap()
            waitForSetPage(app, named: name, songs: 8)
            let bar = app.navigationBars[name]
            let booth = bar.buttons["set.booth"]
            let buttons = bar.buttons.allElementsBoundByIndex.map { "\($0.identifier) '\($0.label)'" }
            print("BAR \"\(name)\": \(buttons)")
            if !setEditIsInTheBar {
                XCTAssertTrue(booth.exists && booth.isHittable, "Booth in the bar under \"\(name)\": \(buttons)")
                XCTAssertEqual(booth.label, "Booth", "Booth keeps its word under \"\(name)\"")
                XCTAssertFalse(bar.buttons["set.edit"].exists, "Edit isn't in the bar on iOS 26 (\(name))")
            }
            let slug = name.lowercased().replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "-")
            attachShot("bar-\(slug)", settle: 0.5)
            if index == 0 {
                // The title's menu, with Edit in it beside Rename, reached as VoiceOver and Voice Control reach it.
                let title = bar.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
                XCTAssertTrue(title.exists, "the title's menu under \"\(name)\"")
                title.tap()
                let edit = app.buttons.matching(NSPredicate(format: "identifier == 'set.edit.menu' OR label == 'Edit'")).firstMatch
                if !setEditIsInTheBar {
                    XCTAssertTrue(edit.waitForExistence(timeout: 5), "Edit in the title's menu (\(name))")
                    XCTAssertEqual(edit.label, "Edit", "Edit keeps its name in the menu, for Voice Control")
                }
                attachShot("bar-\(slug)-title-menu", settle: 0.6)
                if !setEditIsInTheBar {
                    edit.tap()
                    let done = app.navigationBars.buttons["set.edit"]
                    XCTAssertTrue(done.waitForExistence(timeout: 5) && done.label == "Done", "Done in the bar after Edit (\(name))")
                }
            }
            app.terminate()
        }
    }

    // MARK: - A file, a backup

    /// A CSV playlist of the demo's songs: its review makes a set of it, and the summary's gold button is Open Set,
    /// in Show in Star Map's place.
    @MainActor
    func testFileImportOpensTheSet() throws {
        let csv = try playlistCSV(named: "Sunday Session")
        let app = try launch(.empty, arguments: try demo() + ["-StarhopSection", "library", "-StarhopImportMusic", csv])
        let importButton = byID(app, "fileImport.import")
        waitFor(importButton, "the CSV's review", timeout: 60)
        importButton.tap()
        let open = byID(app, "fileImport.openSet")
        waitFor(open, "the summary's Open Set", timeout: 20)
        XCTAssertTrue(byID(app, "fileImport.done").exists, "Done, beside Open Set")
        XCTAssertFalse(byID(app, "fileImport.showMap").exists, "Open Set takes Show in Star Map's place")
        attachShot("funnel-file-done", settle: 0.5)
        try audit(app, "a file's import, done with a set", modal: true)
        open.tap()
        waitForSetPage(app, named: "Sunday Session", songs: 5)
        attachShot("funnel-file-set")
    }

    /// A backup that brings a set (the demo library as a backup, with "Friday at Kiln"): the done sheet's gold button
    /// is Open Set.
    @MainActor
    func testBackupImportOpensTheSet() throws {
        let backup = try demoFolder() + "/Starhop Demo.segue.json"
        let app = try launch(.empty, "-StarhopImport", backup, "-StarhopShowImportSheet", "YES")
        let open = byID(app, "import.openSet")
        waitFor(open, "the import sheet's Open Set", timeout: 40)
        XCTAssertTrue(byID(app, "import.done").exists, "Done, beside Open Set")
        XCTAssertFalse(app.buttons["Show in Star Map"].exists, "Open Set takes Show in Star Map's place")
        attachShot("funnel-backup-done", settle: 0.5)
        open.tap()
        waitForSetPage(app, named: "Friday at Kiln", songs: 12)
        attachShot("funnel-backup-set")
    }

    // MARK: - Paste Notes

    /// The demo library has a set, so the switch starts off; turned on, Import makes a set of the songs read, in the
    /// order read, named for the notes and today, and the summary's Open Set opens it.
    @MainActor
    func testPasteNotesMakesASetOfTheSongsRead() throws {
        let app = try launch(.empty, arguments: try demo() + pasteNotes(Self.demoLines))
        let toggle = byID(app, "pasteNotes.makeSet")
        waitFor(toggle, "the review's Make a set from these songs", timeout: 40)
        XCTAssertEqual(toggle.label, "Make a set from these songs")
        XCTAssertEqual(toggle.value as? String, "0", "off: the library has a set already")
        waitForMatching(app)
        attachShot("funnel-review-off", settle: 0.3)
        turnOn(toggle)
        XCTAssertEqual(toggle.value as? String, "1", "on once tapped")
        attachShot("funnel-review-on", settle: 0.3)
        try audit(app, "Paste Notes' review with Make a set on", modal: true)
        byID(app, "pasteNotes.import").tap()
        let open = byID(app, "pasteNotes.openSet")
        waitFor(open, "the summary's Open Set", timeout: 20)
        XCTAssertTrue(byID(app, "pasteNotes.done").exists, "Done, beside Open Set")
        XCTAssertFalse(byID(app, "pasteNotes.showMap").exists, "Open Set takes Show in Star Map's place")
        let made = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Made a set: Notes, ")).firstMatch
        XCTAssertTrue(made.exists, "the summary names the set: Notes and today's date")
        let name = String(made.label.dropFirst("Made a set: ".count))
        attachShot("funnel-paste-done", settle: 0.5)
        try audit(app, "Paste Notes' summary with Open Set", modal: true)
        open.tap()
        waitForSetPage(app, named: name, songs: Self.demoLines.count)
        let first = setRows(app).element(boundBy: 0)
        XCTAssertTrue(first.label.contains("Tidewater"), "the set runs in the order read: \(first.label)")
        attachShot("funnel-paste-set")
    }

    /// On by default for a first list of songs (no "A > B" lines, and no set in the library); off once the notes
    /// read transitions.
    @MainActor
    func testMakeASetStartsOnOnlyForAFirstListOfSongs() throws {
        var app = try launch(.madeUp, arguments: pasteNotes(["Night Drive - Glass Harbor", "Low Tide - Glass Harbor"]))
        var toggle = byID(app, "pasteNotes.makeSet")
        waitFor(toggle, "Make a set, on a list of songs", timeout: 40)
        XCTAssertEqual(toggle.value as? String, "1", "on: a list of songs, and no set in the library")
        app.terminate()

        app = try launch(.madeUp, arguments: pasteNotes(["Night Drive > Low Tide", "Low Tide > Warehouse Edit"]))
        toggle = byID(app, "pasteNotes.makeSet")
        waitFor(toggle, "Make a set, on notes with transitions", timeout: 40)
        XCTAssertEqual(toggle.value as? String, "0", "off: the notes read transitions")
    }

    /// `-StarhopMakeSet YES` (the store frames): the review opens with the switch on, though the demo library's set
    /// would leave it off.
    @MainActor
    func testMakeSetFlagTurnsTheSwitchOn() throws {
        let app = try launch(.empty, arguments: try demo() + pasteNotes(Self.demoLines) + ["-StarhopMakeSet", "YES"])
        let toggle = byID(app, "pasteNotes.makeSet")
        waitFor(toggle, "the review's Make a set from these songs", timeout: 40)
        XCTAssertEqual(toggle.value as? String, "1", "on, by the flag")
    }

    /// The free plan's one set is taken (the demo's "Friday at Kiln"): turning the switch on brings up the plans
    /// sheet with the set limit's headline, as New Set does, and the switch stays off.
    @MainActor
    func testMakeASetAsksTheFreePlan() throws {
        let app = try launch(.empty, arguments: try demo() + pasteNotes(Self.demoLines) + ["-StarhopPro", "free"])
        let toggle = byID(app, "pasteNotes.makeSet")
        waitFor(toggle, "the review's Make a set from these songs", timeout: 40)
        XCTAssertEqual(toggle.value as? String, "0")
        turnOn(toggle, expecting: false)
        waitFor(byID(app, "plans"), "the plans sheet, for a second set", settle: 1)
        let headline = byID(app, "plans.title").label
        XCTAssertNotEqual(headline, "Starhop Pro", "the set limit's own headline, not the generic one: \(headline)")
        attachShot("funnel-review-free-plan", settle: 0.3)
        XCTAssertEqual(toggle.value as? String, "0", "the switch stays off behind the plans sheet")
    }

    // MARK: - Read Screenshots

    /// A screenshot of a playlist on an empty library: no transitions and no set, so the switch starts on, and the
    /// summary's Open Set opens the set, named for the screenshots and today.
    @MainActor
    func testReadScreenshotsMakesASet() throws {
        let app = try launch(.empty, arguments: ["-StarhopReadScreenshots", try screenshotFixture()])
        let toggle = byID(app, "pasteNotes.makeSet")
        waitFor(toggle, "Read Screenshots' review", timeout: 60)
        XCTAssertEqual(toggle.value as? String, "1", "on: a list of songs, and no set in the library")
        waitForMatching(app, timeout: 120)
        // All but the last kept as typed: that one stays an idea, out of the set, and the summary says so.
        keepAsTyped(app, leaving: 1)
        attachShot("funnel-screenshots-review", settle: 0.3)
        byID(app, "pasteNotes.import").tap()
        let open = byID(app, "pasteNotes.openSet")
        waitFor(open, "the summary's Open Set", timeout: 20)
        let made = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Made a set: Screenshots, ")).firstMatch
        XCTAssertTrue(made.exists, "the summary names the set: Screenshots and today's date")
        XCTAssertTrue(app.staticTexts["1 idea"].exists, "the row that stayed an idea is counted on a line of its own")
        let name = String(made.label.dropFirst("Made a set: ".count))
        attachShot("funnel-screenshots-done", settle: 0.5)
        open.tap()
        waitForSetPage(app, named: name, songs: 3)
        XCTAssertEqual(setRows(app).count, 3, "the set holds the three songs, not the idea")
        attachShot("funnel-screenshots-set")
    }

    // MARK: - AX3

    /// The done pages and the review at AX3, for the gate: Apple Music, a file, a backup, Paste Notes and Read
    /// Screenshots, each with Open Set whole and tappable.
    @MainActor
    func testDonePagesAtAX3() throws {
        var app = try launch(.empty, arguments: try demo() + ["-StarhopSection", "library", "-StarhopPlaylistImportDone", "Late Night Drive"], textSize: .ax3)
        var open = byID(app, "appleMusicImport.openSet")
        waitFor(open, "Apple Music's Open Set at AX3", timeout: 40)
        XCTAssertTrue(open.isHittable && byID(app, "appleMusicImport.done").isHittable, "Open Set and Done at AX3")
        attachShot("funnel-applemusic-done-ax3", settle: 0.5)
        app.terminate()

        app = try launch(.empty, arguments: try demo() + ["-StarhopSection", "library", "-StarhopImportMusic", try playlistCSV(named: "Sunday Session")], textSize: .ax3)
        let importButton = byID(app, "fileImport.import")
        waitFor(importButton, "the CSV's review at AX3", timeout: 60)
        importButton.tap()
        open = byID(app, "fileImport.openSet")
        waitFor(open, "the file summary's Open Set at AX3", timeout: 20)
        XCTAssertTrue(open.isHittable, "Open Set at AX3")
        attachShot("funnel-file-done-ax3", settle: 0.5)
        app.terminate()

        app = try launch(.empty, arguments: ["-StarhopImport", try demoFolder() + "/Starhop Demo.segue.json", "-StarhopShowImportSheet", "YES"], textSize: .ax3)
        open = byID(app, "import.openSet")
        waitFor(open, "the import sheet's Open Set at AX3", timeout: 40)
        attachShot("funnel-backup-done-ax3", settle: 0.5)
        app.terminate()

        app = try launch(.empty, arguments: try demo() + pasteNotes(Self.demoLines), textSize: .ax3)
        let toggle = byID(app, "pasteNotes.makeSet")
        waitFor(toggle, "Make a set at AX3", timeout: 40)
        waitForMatching(app)
        attachShot("funnel-review-off-ax3", settle: 0.3)
        turnOn(toggle)
        attachShot("funnel-review-on-ax3", settle: 0.3)
        byID(app, "pasteNotes.import").tap()
        open = byID(app, "pasteNotes.openSet")
        waitFor(open, "Paste Notes' Open Set at AX3", timeout: 20)
        XCTAssertTrue(open.isHittable, "Open Set at AX3")
        attachShot("funnel-paste-done-ax3", settle: 0.5)
        app.terminate()

        app = try launch(.empty, arguments: ["-StarhopReadScreenshots", try screenshotFixture(), "-StarhopLinkInOrder", "YES"], textSize: .ax3)
        waitFor(byID(app, "pasteNotes.makeSet"), "Read Screenshots' review at AX3", timeout: 60)
        waitForMatching(app, timeout: 120)
        // Linked in order as the review opens (the debug switch), so the songs the catalog lacks are kept as typed:
        // the menus that would do it one by one run off the screen at AX3.
        byID(app, "pasteNotes.import").tap()
        open = byID(app, "pasteNotes.openSet")
        waitFor(open, "Read Screenshots' Open Set at AX3", timeout: 20)
        attachShot("funnel-screenshots-done-ax3", settle: 0.5)
    }

    /// iPad upright: the Apple Music done page and the set page Open Set lands on (the form sheet and the set page
    /// take the narrower window).
    @MainActor
    func testIPadUpright() throws {
        guard isPad else { throw XCTSkip("the iPad's upright layout") }
        let app = try launch(.empty, arguments: try demo() + ["-StarhopSection", "library", "-StarhopPlaylistImportDone", "Late Night Drive"], portrait: true)
        let open = byID(app, "appleMusicImport.openSet")
        waitFor(open, "the done page's Open Set, upright", timeout: 40)
        attachShot("funnel-applemusic-done-portrait", settle: 0.5)
        open.tap()
        waitForSetPage(app, named: "Late Night Drive", songs: 8)
        attachShot("funnel-applemusic-set-portrait")
    }

    // MARK: - Helpers

    /// Five of the demo's songs as notes, a list with no transitions, "Title - Artist" so the first isn't a title.
    static let demoLines = [
        "Tidewater - Juno Ardell", "Glasshouse - Mara Lindqvoss", "Low Orbit - Halcyon Tramway",
        "Last Tram Home - Neon Vestry", "Velvet Static - Ines Ofori-Lahn",
    ]

    /// Paste Notes opened with `lines` typed and read, so the review is up.
    private func pasteNotes(_ lines: [String]) -> [String] {
        ["-StarhopSection", "library", "-StarhopPasteNotes", "YES", "-StarhopPasteNotesText", lines.joined(separator: "|"),
         "-StarhopPasteNotesRead", "YES"]
    }

    /// The demo store, from this checkout's Tools/storeshots/demo (or the nearest one up the tree).
    private func demo() throws -> [String] {
        ["-StarhopDemoStore", "YES", "-StarhopDemoStoreDir", try demoFolder()]
    }

    private func demoFolder() throws -> String {
        var folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<5 {
            folder = folder.deletingLastPathComponent()
            let candidate = folder.appending(path: "Tools/storeshots/demo")
            if FileManager.default.fileExists(atPath: candidate.appending(path: "Starhop Demo.segue.json").path) {
                return candidate.path
            }
        }
        throw XCTSkip("the demo library (Tools/storeshots/demo) isn't on this Mac")
    }

    /// A five-song CSV of the demo's songs, named `name`.csv, so its playlist (and the set) is `name`.
    private func playlistCSV(named name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let folder = root.appending(path: "build/uitest-crates/funnel-\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw XCTSkip("can't write \(folder.path): \(error)")
        }
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let rows = Self.demoLines.map { line -> String in
            let parts = line.components(separatedBy: " - ")
            return "\(parts[0]),\(parts[1])"
        }
        let url = folder.appending(path: name + ".csv")
        try ("Title,Artist\n" + rows.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    /// Five songs of a Spotify playlist, one of the screenshot reader's fixtures.
    private func screenshotFixture() throws -> String {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Packages/StarhopSources/Tests/StarhopSourcesTests/Screenshots/Fixtures/spotify-iphone-dark-top.png")
        guard FileManager.default.fileExists(atPath: fixture.path) else { throw XCTSkip("no fixture at \(fixture.path)") }
        return fixture.path
    }

    /// Every line matched: no "Matching 3 of 4" left on the review (its title, or the count under the screenshots).
    @MainActor private func waitForMatching(_ app: XCUIApplication, timeout: TimeInterval = 40, file: StaticString = #filePath, line: UInt = #line) {
        let matching = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Matching")).firstMatch
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: matching)
        XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: timeout), .completed, "matching never finished", file: file, line: line)
        pause(0.5)
    }

    /// The fixture's songs are made up, so the catalog finds none of them and the review keeps each as an idea: each
    /// is kept as typed instead, through its row's menu, as a person would for a song Apple Music doesn't have.
    @MainActor private func keepAsTyped(_ app: XCUIApplication, leaving left: Int = 0) {
        let rows = elements(app, withIDPrefix: "pasteNotes.row.")
        for index in 0..<max(rows.count - left, 0) {
            let row = rows.element(boundBy: index)
            guard row.exists else { continue }
            for _ in 0..<6 where !row.isHittable { app.swipeUp(velocity: .slow) }
            row.tap()
            let typed = app.buttons["Keep as Typed"].firstMatch
            if typed.waitForExistence(timeout: 5) {
                typed.tap()
            } else {
                print("FUNNEL: no Keep as Typed in row \(index)'s menu")
            }
            pause(0.4)
        }
    }

    /// Turns a switch on (or tries to): its own control, then its trailing edge if that didn't take.
    @MainActor private func turnOn(_ toggle: XCUIElement, expecting on: Bool = true) {
        let inner = toggle.switches.firstMatch
        (inner.exists ? inner : toggle).tap()
        pause(0.6)
        if on, toggle.value as? String != "1" {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            pause(0.6)
        }
    }

    /// The set's page: its name in the bar, and its song lines (the list draws only the lines on screen, so at most
    /// the first four are counted; the page's Add Songs… row, under the last song, may not be drawn yet).
    @MainActor private func waitForSetPage(_ app: XCUIApplication, named name: String, songs: Int, file: StaticString = #filePath, line: UInt = #line) {
        let bar = app.navigationBars[name]
        if !bar.waitForExistence(timeout: 20) {
            XCTFail("\(name)'s page never showed; the bars: \(app.navigationBars.allElementsBoundByIndex.map(\.identifier))", file: file, line: line)
            return
        }
        pause(2.5)
        XCTAssertGreaterThanOrEqual(setRows(app).count, min(songs, 4), "\(name) holds its songs", file: file, line: line)
        assertSetPageBar(app, named: name, file: file, line: line)
    }

    /// Back from a set's page to the Sets list.
    @MainActor private func goBack(_ app: XCUIApplication, from name: String) {
        let bar = app.navigationBars[name]
        let back = bar.buttons.matching(NSPredicate(format: "label == %@ OR label == %@ OR identifier == %@", "Back", "Sets", "BackButton")).firstMatch
        if back.exists {
            back.tap()
        } else {
            print("FUNNEL: no Back by name in \(name)'s bar: \(bar.buttons.allElementsBoundByIndex.map { "\($0.identifier) '\($0.label)'" })")
            bar.buttons.element(boundBy: 0).tap()
        }
        pause(1)
    }
}

extension StarhopUITestCase {
    /// A set's page came up whole: its title is the menu (Rename, Duplicate, Share, Delete), and Booth is in the bar.
    /// Pushed while an import's sheet was still leaving, the iPad's page had neither (the gate of 2026-12-05). On an
    /// iPhone on iOS 26 Edit is in the title's menu, so Booth keeps the bar whatever the name (the AD's call that day).
    @MainActor
    func assertSetPageBar(_ app: XCUIApplication, named name: String, file: StaticString = #filePath, line: UInt = #line) {
        let bar = app.navigationBars[name]
        let titleMenu = bar.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        let buttons = bar.buttons.allElementsBoundByIndex.map { "\($0.identifier) '\($0.label)'" }
        XCTAssertTrue(titleMenu.exists, "\(name)'s title is its menu: \(buttons)", file: file, line: line)
        // Not asked of an iPhone on iOS 27, where the page is unchanged and a long name can still fold Booth into More.
        if isPad || !setEditIsInTheBar {
            XCTAssertTrue(bar.buttons["set.booth"].exists, "\(name)'s bar has Booth: \(buttons)", file: file, line: line)
        }
    }
}
