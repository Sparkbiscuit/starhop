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
        // iPad: ⌘1. On iPadOS 27.2 the sidebar's rows carry no label of their own (their words are a text inside).
        if isPad { app.typeKey("1", modifierFlags: .command) } else { place(app, "Star Map").tap() }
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

    /// A Song page in the sample: `-StarhopSong` finds Glasshouse in the sample once its songs are in (it had looked
    /// in the person's empty library behind it and opened nothing), pushed on iPhone and in the inspector on iPad.
    /// The sample's songs have no previews and nothing shares from a sample, so there's no play button and no share
    /// item on it: on the page, further down it, or in its More menu (iPhone).
    @MainActor
    func testSongPageHasNoPlayOrShare() throws {
        // From the Library, as the other Song launches are: over the Star Map on iPad the inspector follows the
        // map's own song, and the map's view coming in a moment later took it back from Glasshouse.
        let app = try launch(.empty, "-StarhopSample", "YES", "-StarhopSection", "library", "-StarhopSong", "Glasshouse")
        let showOnMap = app.buttons["Show in Star Map"].firstMatch
        waitFor(showOnMap, "Glasshouse's Song, with Show in Star Map", settle: 2)
        let window = app.windows.firstMatch.frame
        let titles = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Glasshouse"))
            .allElementsBoundByIndex
        XCTAssertTrue(titles.contains { !isPad || $0.frame.minX > window.midX }, "Song is on Glasshouse")
        if isPad {
            XCTAssertGreaterThan(showOnMap.frame.minX, window.midX, "Song in the inspector, at the window's trailing edge")
        } else {
            XCTAssertTrue(byID(app, "song.more").exists, "Song pushed as a page, with its More menu")
        }
        attachShot("sample-song", settle: 0.3)
        expectNoPlayOrShare(app, "on Glasshouse's Song")
        // The values' sources aren't said for a made-up song (the art director's gate, 2026-12-02): no "From your
        // backup" on the length, no "All estimates from the preview" under the strip.
        for words in ["From your backup", "From your files", "All estimates from the preview"] {
            let source = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
            XCTAssertFalse(source.exists, "no \"\(words)\" on a sample song")
        }
        XCTAssertFalse(byID(app, "stat.allEstimates").exists, "no estimates line under the strip in the sample")

        // Down the page (Mixes Into, Comes From, Try Next), in Song's own column.
        let column = showOnMap.frame.midX
        for _ in 0..<2 {
            let top = app.coordinate(withNormalizedOffset: .zero)
            top.withOffset(CGVector(dx: column, dy: window.height * 0.75))
                .press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: column, dy: window.height * 0.3)))
            pause(1)
            expectNoPlayOrShare(app, "further down Glasshouse's Song")
        }
        attachShot("sample-song-down", settle: 0.3)

        // The page's More menu: Add to Set and Start Booth Here, nothing that shares.
        if !isPad {
            byID(app, "song.more").tap()
            waitFor(byID(app, "booth.startHere"), "the Song page's More menu", settle: 0.5)
            expectNoPlayOrShare(app, "in the Song page's More menu")
        }
    }

    /// Find a Path in the sample, on the free plan (Booth and Find a Path are everyone's in the sample).
    /// `-StarhopRoute` finds both ends in the sample once its songs are in (it had looked in the person's empty
    /// library behind it, so Find a Path opened Go to Song for From: the art director's gate, 2026-12-01): the path
    /// shows, From to To, with no plans sheet and no Share. Then the way a person gets there, the Star Map's More,
    /// opens Find a Path on Free too, from the map's song to one picked in Go to Song.
    @MainActor
    func testFindAPathOnFree() throws {
        let app = try launch(.empty, "-StarhopSample", "YES", "-StarhopPro", "free", "-StarhopRoute", "Velvet Static|Tidewater")
        let save = byID(app, "route.saveChain")
        waitFor(save, "the path in Find a Path", settle: 1)
        let goToSong = app.searchFields["Title, artist, key or BPM"].firstMatch
        XCTAssertFalse(goToSong.exists, "no Go to Song over the path")
        XCTAssertFalse(byID(app, "plans.close").exists, "no plans sheet on Free in the sample")
        let from = byID(app, "route.from")
        let to = byID(app, "route.to")
        XCTAssertTrue(from.label.contains("Velvet Static"), "From is Velvet Static: \(from.label)")
        XCTAssertTrue(to.label.contains("Tidewater"), "To is Tidewater: \(to.label)")
        XCTAssertLessThan(from.frame.minY, to.frame.minY, "From above To")
        XCTAssertFalse(byID(app, "route.share").exists, "no Share in the sample")
        attachShot("sample-path", settle: 0.3)

        // The way in: the Star Map's More, Find a Path…, from the song One Song is on.
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), "Find a Path closes")
        let map = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Map around ")).firstMatch
        waitFor(map, "the Star Map's One Song, in the sample", settle: 0.5)
        let target = map.label.contains("Tidewater") ? "Glasshouse" : "Tidewater"
        byID(app, "map.more").tap()
        let findPath = app.buttons["Find a Path…"].firstMatch
        waitFor(findPath, "More's Find a Path", settle: 0.5)
        findPath.tap()
        waitFor(goToSong, "Go to Song, for where the path goes", settle: 1)
        XCTAssertFalse(byID(app, "plans.close").exists, "no plans sheet on Free in the sample")
        goToSong.tap()
        goToSong.typeText(target)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", target + ",")).firstMatch
        waitFor(row, "\(target) in Go to Song", settle: 0.5)
        row.tap()
        waitFor(save, "a path from the map's song to \(target)", settle: 1)
        XCTAssertTrue(to.label.contains(target), "To is \(target): \(to.label)")
        XCTAssertFalse(byID(app, "plans.close").exists, "no plans sheet once the path shows")
    }

    /// iPad: a transition of the sample in the inspector. `-StarhopTransition` finds it in the sample once its songs
    /// are in (it had looked in the person's empty library and opened nothing). Opened from the Star Map, there's
    /// no song to go back to and nothing shares from a sample, so the inspector's top row isn't drawn at all, not
    /// left as an empty band: the editor starts right under the bar.
    @MainActor
    func testTransitionInTheInspector() throws {
        try XCTSkipUnless(isPad, "the inspector is iPad's; iPhone opens a transition as a sheet")
        let app = try launch(.empty, "-StarhopSample", "YES", "-StarhopTransition", "Glasshouse|Low Orbit")
        let editor = byID(app, "transition.editor")
        waitFor(editor, "Glasshouse into Low Orbit in the inspector", settle: 1.5)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(editor.frame.minX, window.midX, "the editor in the inspector, at the window's trailing edge")
        let from = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Glasshouse")).allElementsBoundByIndex
            .first { $0.frame.minX >= editor.frame.minX - 1 }
        let fromFrame = try XCTUnwrap(from?.frame, "Glasshouse at the top of the inspector's editor")
        XCTAssertFalse(byID(app, "inspector.backToSong").exists, "no way back: it was opened from the Star Map")
        XCTAssertFalse(byID(app, "transition.share").exists, "no Share in the sample")
        // The bar over the inspector: the lowest navigation bar across its column.
        let barBottom = app.navigationBars.allElementsBoundByIndex
            .filter { $0.frame.maxX > editor.frame.minX && $0.frame.minX < editor.frame.maxX }
            .map(\.frame.maxY).max() ?? window.minY
        print("SAMPLE INSPECTOR: bar bottom \(barBottom), editor \(editor.frame), Glasshouse \(fromFrame)")
        // Glasshouse's name sits under its cover, 111 pt under the bar with no row over the editor (starhop-ipad13,
        // 2026-12-02); an empty 44 pt row would push it to about 155.
        XCTAssertLessThan(fromFrame.minY - barBottom, 135, "no empty row over the editor (Glasshouse at \(fromFrame.minY), the bar ends at \(barBottom))")
        // The bar over the One Song map, beside the sidebar and the inspector, still says it's the sample.
        expectSampleInTheBar(app, "beside the sidebar and the inspector")
        attachShot("sample-transition", settle: 0.3)
    }

    /// iPad upright with the sidebar open, where the Star Map's bar had left its title out for room (the art
    /// director's gate, 2026-12-02, starhop-ipad13): every root's bar still says "Sample sky", the Star Map's from
    /// its own title items, with Go to Song and then the view control giving way to the bar's overflow menu first.
    @MainActor
    func testEveryRootIsMarkedUprightBesideTheSidebar() throws {
        try XCTSkipUnless(isPad, "the sidebar beside the roots is iPad's")
        let app = try launch(.empty, "-StarhopSample", "YES", "-StarhopMapMode", "keys", portrait: true)
        // Asked of the buttons: a query over every element of the sky timed out once on the 13-inch iPad upright.
        waitFor(app.buttons["sample.useMine"].firstMatch, "Use My Songs on the Star Map", settle: 2.5, timeout: 40)
        // A first launch upright opens with the sidebar showing (SidebarTests); bring it in if it didn't.
        if sidebarEnd(app) < 40 {
            app.buttons["Show Sidebar"].firstMatch.tap()
            pause(1.5)
        }
        XCTAssertGreaterThan(sidebarEnd(app), 200, "the sidebar is open beside the roots")
        expectSampleInTheBar(app, "on the Star Map")
        attachShot("sample-upright-map", settle: 0.3)
        goToSongStillOpens(app)
        connectKeyboard(app)
        for (key, name) in [("2", "library"), ("5", "sets")] {
            app.typeKey(key, modifierFlags: .command)
            pause(1.5)
            expectSampleInTheBar(app, "on \(name)")
            attachShot("sample-upright-\(name)", settle: 0.3)
        }
    }

    /// Go to Song, from the bar where it has room, else from More, where it goes first when the bar is short of
    /// room for the title (iOS 26 drops the title before any item): either way its search opens over the map, and
    /// a tap outside puts it away.
    @MainActor
    private func goToSongStillOpens(_ app: XCUIApplication) {
        let start = sidebarEnd(app)
        let inBar = app.buttons.matching(identifier: "map.goToSong").allElementsBoundByIndex
            .first { $0.frame.minX >= start && $0.frame.maxY < 120 && $0.isHittable }
        print("SAMPLE GO TO SONG: \(inBar == nil ? "in More" : "in the bar")")
        if let inBar {
            inBar.tap()
        } else {
            byID(app, "map.more").tap()
            let item = app.buttons["map.goToSong"].firstMatch
            waitFor(item, "Go to Song in More, the bar short of room", settle: 0.5)
            attachShot("sample-upright-more", settle: 0.2)
            item.tap()
        }
        let field = app.searchFields["Title, artist, key or BPM"].firstMatch
        waitFor(field, "Go to Song's search over the map", settle: 0.5)
        attachShot("sample-upright-gotosong", settle: 0.2)
        // A tap outside puts it away: on the popover's dismiss region where XCUITest offers one, else on the empty
        // sky just under the bar, left of the popover and clear of the keyboard. On iPadOS 27.2, with the
        // on-screen keyboard up, the first tap can take only the keyboard away, so a second if it's still there.
        let window = app.windows.firstMatch.frame
        for _ in 0..<2 where field.exists {
            let region = app.otherElements["PopoverDismissRegion"].firstMatch
            if region.exists {
                region.tap()
            } else {
                app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: start + 40, dy: window.minY + 150)).tap()
            }
            _ = field.waitForNonExistence(timeout: 3)
        }
        XCTAssertFalse(field.exists, "Go to Song put away")
        XCTAssertGreaterThan(sidebarEnd(app), 200, "the sidebar still open beside the roots")
    }

    /// "Sample sky" in the detail's bar (not the sidebar's), on screen.
    @MainActor
    private func expectSampleInTheBar(_ app: XCUIApplication, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let start = sidebarEnd(app)
        let marks = app.staticTexts.matching(NSPredicate(format: "label == %@", "Sample sky")).allElementsBoundByIndex
        let inBar = marks.filter { $0.frame.minX >= start && $0.frame.maxY < 120 && $0.isHittable }
        XCTAssertFalse(inBar.isEmpty, "Sample sky in the bar \(place): \(marks.map(\.frame))", file: file, line: line)
    }

    /// Where the sidebar ends, or 0 with it away.
    @MainActor
    private func sidebarEnd(_ app: XCUIApplication) -> CGFloat {
        let sidebar = app.collectionViews["Sidebar"].firstMatch
        return sidebar.exists ? max(0, sidebar.frame.maxX) : 0
    }

    /// Nothing that plays and nothing that shares, anywhere on screen: a play button ("Play Preview", "Preview",
    /// "Play", a row's "Play Preview, <title>"), or a share item ("Share…", or an identifier with "share" in it).
    @MainActor
    private func expectNoPlayOrShare(_ app: XCUIApplication, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let playWords = ["Play", "Play Preview", "Pause", "Pause Preview", "Preview", "No Preview"]
        let plays = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label IN %@ OR label BEGINSWITH %@", playWords, "Play Preview,"))
        XCTAssertEqual(plays.count, 0, "a play button \(place): \(plays.allElementsBoundByIndex.map(\.label))", file: file, line: line)
        // `stat.shared` is the stat strip's source caption ("Shared by …"), not a share.
        let shares = app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@ OR (identifier CONTAINS[c] %@ AND identifier != %@)", "Share", "share", "stat.shared"
        ))
        XCTAssertEqual(
            shares.count, 0, "a share item \(place): \(shares.allElementsBoundByIndex.map { "\($0.identifier) \($0.label)" })",
            file: file, line: line
        )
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
