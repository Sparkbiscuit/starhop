import XCTest

/// The iPad's sidebar (docs/design/usability-2.md, 1) and the set page's bar (6).
///
/// iPad: every place's root (Star Map, Library, Sets, Ideas, Add Songs) has the sidebar button at the bar's
/// leading edge while the sidebar is away, upright and in landscape, and a tap brings the sidebar with the
/// places in it. The first launch upright opens with the sidebar showing, and after that the app remembers
/// what it was left as. Upright the sidebar lies over the map (usability-2 gate, 1): picking a place or
/// opening the inspector puts it away, and neither counts as the person hiding it.
///
/// iPhone and iPad: the set page's bar has Booth with its word and no Add Songs; the gold row under the
/// last song is the page's one Add.
final class SidebarTests: StarhopUITestCase {
    /// The places' roots: the section flag, the Star Map's view, the bar's title (its identifier), and a name.
    /// The Star Map twice: in One Song, Back and Forward sit at the leading edge too, after the sidebar's.
    private let roots: [(flag: String, mode: String, bar: String, name: String)] = [
        ("map", "keys", "Star Map", "Star Map"), ("map", "onesong", "", "One Song"), ("library", "keys", "Library", "Library"),
        ("sets", "keys", "Sets", "Sets"), ("ideas", "keys", "Ideas", "Ideas"), ("import", "keys", "Add Songs", "Add Songs"),
    ]

    /// Upright, with the sidebar left hidden: each root has Show Sidebar at the bar's leading edge, and a
    /// tap shows the sidebar's places.
    @MainActor
    func testEveryRootHasTheSidebarButtonUpright() throws {
        try XCTSkipUnless(isPad, "the sidebar is the iPad's")
        try everyRootHasTheSidebarButton(portrait: true)
    }

    /// The same in landscape, with the sidebar hidden there.
    @MainActor
    func testEveryRootHasTheSidebarButtonInLandscape() throws {
        try XCTSkipUnless(isPad, "the sidebar is the iPad's")
        try everyRootHasTheSidebarButton(portrait: false)
    }

    /// The first launch upright opens with the sidebar and its places showing. Hidden, it stays hidden at
    /// the next launch; shown again, it's showing at the one after.
    @MainActor
    func testFirstLaunchUprightShowsTheSidebarAndItRemembers() throws {
        try XCTSkipUnless(isPad, "the sidebar is the iPad's")
        continueAfterFailure = true
        var app = try launch(.nicks, "-StarhopSection", "library", portrait: true)
        waitForLibraryBar(app)
        XCTAssertTrue(placesShowing(app), "the first launch upright opens with the sidebar's places showing")
        attachShot("sidebar-first-launch-portrait")

        hideSidebar(app)
        XCTAssertFalse(placesShowing(app), "Hide Sidebar put the sidebar away")
        app.terminate()

        app = relaunch(section: "library")
        waitForLibraryBar(app)
        attachShot("sidebar-relaunch-hidden")
        XCTAssertFalse(placesShowing(app), "the sidebar was hidden when the app quit, so it opens hidden")
        let show = showSidebarButton(app)
        XCTAssertTrue(show.waitForExistence(timeout: 5), "Show Sidebar on the Library, after a relaunch")
        show.tap()
        pause(1.2)
        XCTAssertTrue(placesShowing(app), "Show Sidebar brought the places back")
        app.terminate()

        app = relaunch(section: "library")
        waitForLibraryBar(app)
        XCTAssertTrue(placesShowing(app), "the sidebar was showing when the app quit, so it opens showing")
    }

    /// Upright, with the sidebar showing over the map: a song in the inspector puts the sidebar away, and
    /// closing the inspector leaves it away, rather than laying it over the map again (usability-2 gate, 1).
    /// That isn't remembered as hidden: the next launch has the sidebar showing.
    @MainActor
    func testTheInspectorUprightPutsTheSidebarAway() throws {
        try XCTSkipUnless(isPad, "the inspector and the sidebar are the iPad's")
        continueAfterFailure = true
        var app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSearch", "Wasted", portrait: true)
        waitForLibraryBar(app)
        XCTAssertTrue(placesShowing(app), "the first launch upright opens with the sidebar's places showing")
        // iPadOS 27.2 folds the row's Play Preview into its label ("Play Preview, Wasted, ..."); 26.5 doesn't.
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Wasted, Tiësto, Matthew Koma")).firstMatch
        waitFor(row, "Wasted's row in the Library", settle: 0.5)
        row.tap()
        waitForSong(app)
        pause(1)
        attachShot("sidebar-inspector-portrait")
        XCTAssertFalse(placesShowing(app), "the inspector upright put the sidebar away")

        let hide = app.buttons["Hide Inspector"].firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 5), "Hide Inspector in the bar")
        hide.tap()
        pause(1.5)
        XCTAssertFalse(placesShowing(app), "closing the inspector upright doesn't lay the sidebar over the map again")
        XCTAssertTrue(showSidebarButton(app).waitForExistence(timeout: 5), "Show Sidebar is there to bring it back")
        app.terminate()

        app = relaunch(section: "library")
        waitForLibraryBar(app)
        XCTAssertTrue(placesShowing(app), "the inspector's own hiding isn't remembered")
    }

    /// Upright, the sidebar lies over the map, so picking a place puts it away and the place is what you
    /// see; the Star Map's title is whole, not "S" (usability-2 gate, 1). Not remembered as hidden.
    @MainActor
    func testPickingAPlaceUprightPutsTheSidebarAway() throws {
        try XCTSkipUnless(isPad, "the sidebar is the iPad's")
        continueAfterFailure = true
        var app = try launch(.nicks, "-StarhopSection", "library", "-StarhopMapMode", "keys", portrait: true)
        waitForLibraryBar(app)
        XCTAssertTrue(placesShowing(app), "the first launch upright opens with the sidebar's places showing")
        let sidebar = app.collectionViews["Sidebar"].firstMatch
        let map = sidebar.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Star Map")).firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 5), "Star Map in the sidebar")
        map.tap()
        pause(1.5)
        attachShot("sidebar-picked-map-portrait")
        XCTAssertFalse(placesShowing(app), "picking a place upright put the sidebar away")
        // The bar's title, whole: the map has the screen's width now.
        let title = app.navigationBars.staticTexts["Star Map"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the Star Map's title in the bar, whole")
        app.terminate()

        app = relaunch(section: "library")
        waitForLibraryBar(app)
        XCTAssertTrue(placesShowing(app), "putting the sidebar away after a pick isn't remembered as hidden")
    }

    /// The set page's bar: Booth with its word ("Booth", the headphones beside it), Edit, and no Add Songs
    /// in the bar. The gold Add Songs… row under the songs opens the picker.
    @MainActor
    func testSetPageBarHasBoothWithItsWordAndNoAdd() throws {
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest")
        waitFor(byID(app, "set.add.row"), "the set page", settle: 2)
        let bar = app.navigationBars["Longest chain"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "the set page's bar")

        let booth = byID(app, "set.booth")
        XCTAssertTrue(booth.exists && booth.isHittable, "Booth in the set page's bar")
        XCTAssertEqual(booth.label, "Booth", "Booth's label")
        // Its word is drawn beside the glyph: a bare glyph's button is 41 to 44pt wide (build 395's was 41).
        XCTAssertGreaterThanOrEqual(booth.frame.width, 70, "Booth is a word and a glyph, not a bare glyph (\(booth.frame))")
        XCTAssertTrue(bar.frame.contains(CGPoint(x: booth.frame.midX, y: booth.frame.midY)), "Booth sits in the bar")
        if setEditIsInTheBar {
            XCTAssertTrue(byID(app, "set.edit").exists, "Edit in the bar")
        } else {
            // An iPhone, iOS 26 and 27 alike: Edit is in the title's menu, so Booth keeps the bar (the AD's call, 2026-12-05;
            // FunnelTests' testLongNamedSetKeepsBoothInTheBar opens the menu).
            XCTAssertFalse(bar.buttons["set.edit"].exists, "Edit isn't in an iPhone's bar")
        }

        XCTAssertFalse(byID(app, "set.add").exists, "no Add Songs in the bar")
        XCTAssertEqual(bar.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Add Songs")).count, 0,
                       "no Add Songs in the bar, by its label")
        XCTAssertFalse(bar.buttons["Add"].exists, "no bare + in the bar")
        XCTAssertTrue(byID(app, "set.add.row").exists, "the Add Songs… row under the songs")
        attachShot("set-page-bar")

        tapAddSongsRow(app)
        waitFor(byID(app, "picker.search"), "the Add Songs picker, from the row", settle: 1)
    }

    /// iPadOS 26 in a window (Settings, Multitasking & Gestures, Windowed Apps), where the system moves the
    /// sidebar's button beside the window's controls: each root still has it, and it brings the places.
    /// Launched this way the app's window fills the screen (834 by 1210 upright, 2026-11-18), so a smaller
    /// window, with its controls beside the button, still needs a look by hand.
    /// Opt-in, since it changes the simulator's own setting for the length of the test and puts it back
    /// after: `TEST_RUNNER_STARHOP_WINDOWED=1 Tools/uitests/run.sh ipad -only-testing:StarhopUITests/SidebarTests/testInAWindow`.
    @MainActor
    func testInAWindow() throws {
        try XCTSkipUnless(isPad, "windows are the iPad's")
        try XCTSkipUnless(ProcessInfo.processInfo.environment["STARHOP_WINDOWED"] == "1",
                          "changes the simulator's multitasking setting; opt in with STARHOP_WINDOWED=1")
        // Every check runs, and the setting goes back whatever they find.
        continueAfterFailure = true
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        let previous = try setMultitasking(settings, to: "Windowed Apps")
        defer {
            _ = try? setMultitasking(settings, to: previous ?? "Full Screen Apps")
            settings.terminate()
        }
        settings.terminate()
        for root in roots where root.mode == "keys" {
            let app = try launch(.nicks, arguments: ["-StarhopSection", root.flag, "-StarhopMapMode", "keys",
                                                      "-sidebarVisibility", "hidden"], portrait: true)
            pause(4)
            attachShot("sidebar-window-\(root.flag)")
            let show = showSidebarButton(app)
            XCTAssertTrue(show.waitForExistence(timeout: 5), "\(root.name), in a window: Show Sidebar")
            if show.exists, show.isHittable {
                print("WINDOW \(root.name): Show Sidebar at \(show.frame), window \(app.windows.firstMatch.frame)")
                show.tap()
                pause(1.2)
                XCTAssertTrue(placesShowing(app), "\(root.name), in a window: Show Sidebar brought the places")
                attachShot("sidebar-window-\(root.flag)-shown")
            }
            app.terminate()
        }
    }

    /// After `testInAWindow` (the name sorts it after): Full Screen Apps again, in case the window test's own
    /// put-back didn't take. Opt-in with the same flag.
    @MainActor
    func testInAWindowThenFullScreenAgain() throws {
        try XCTSkipUnless(isPad, "windows are the iPad's")
        try XCTSkipUnless(ProcessInfo.processInfo.environment["STARHOP_WINDOWED"] == "1", "pairs with testInAWindow")
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        _ = try setMultitasking(settings, to: "Full Screen Apps")
        settings.terminate()
    }

    /// Picks a multitasking mode in Settings and returns the one that was on before (nil if it couldn't tell).
    @MainActor
    private func setMultitasking(_ settings: XCUIApplication, to mode: String) throws -> String? {
        settings.launch()
        let row = settings.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Multitasking")).firstMatch
        for _ in 0..<6 where !(row.exists && row.isHittable) {
            settings.swipeUp()
        }
        guard row.waitForExistence(timeout: 5) else {
            attachShot("settings-no-multitasking")
            throw XCTSkip("Settings has no Multitasking row on this simulator")
        }
        row.tap()
        pause(1)
        attachShot("settings-multitasking")
        func option(_ name: String) -> XCUIElement {
            settings.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
        }
        let previous = ["Full Screen Apps", "Windowed Apps", "Stage Manager"].first { option($0).exists && option($0).isSelected }
        print("WINDOW multitasking was \(previous ?? "unknown"); choosing \(mode)")
        let target = option(mode)
        guard target.waitForExistence(timeout: 5) else {
            attachShot("settings-no-\(mode)")
            throw XCTSkip("Settings has no \(mode) option")
        }
        target.tap()
        pause(1.5)
        attachShot("settings-\(mode)")
        return previous
    }

    // MARK: - Helpers

    @MainActor
    private func everyRootHasTheSidebarButton(portrait: Bool) throws {
        // Every root checked, whatever one finds.
        continueAfterFailure = true
        let orientation = portrait ? "portrait" : "landscape"
        for root in roots {
            // `-sidebarVisibility hidden`: the sidebar as it was left last time, put away.
            let app = try launch(.nicks, arguments: ["-StarhopSection", root.flag, "-StarhopMapMode", root.mode,
                                                      "-sidebarVisibility", "hidden"], portrait: portrait)
            let named = root.bar.isEmpty ? app.navigationBars.firstMatch : app.navigationBars[root.bar].firstMatch
            waitFor(named, "the \(root.name) root's bar (\(orientation))", settle: 2.5)
            XCTAssertFalse(placesShowing(app), "\(root.name), \(orientation): the sidebar starts hidden")

            let show = showSidebarButton(app)
            XCTAssertTrue(show.waitForExistence(timeout: 5), "\(root.name), \(orientation): Show Sidebar in the bar")
            guard show.exists else {
                attachShot("sidebar-missing-\(root.flag)-\(root.mode)-\(orientation)")
                app.terminate()
                continue
            }
            XCTAssertTrue(show.isHittable, "\(root.name), \(orientation): Show Sidebar can be tapped")
            // At the leading edge: the first button in the detail's bar, within its first 80pt.
            let bar = detailBar(app).frame
            let buttons = try screen(app).elements
                .filter { $0.type == .button && $0.frame.width > 0 && bar.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
                .sorted { $0.frame.minX < $1.frame.minX }
            XCTAssertLessThanOrEqual(show.frame.minX, bar.minX + 80,
                                     "\(root.name), \(orientation): Show Sidebar at the bar's leading edge (\(show.frame), bar \(bar))")
            XCTAssertEqual(buttons.first?.label, "Show Sidebar",
                           "\(root.name), \(orientation): Show Sidebar first in the bar, before \(buttons.map(\.label))")
            // One, never two: iPadOS 27.2 draws its own on the roots, and ours doubled it (the App Preview's iPad takes).
            XCTAssertEqual(buttons.filter { $0.label == "Show Sidebar" }.count, 1,
                           "\(root.name), \(orientation): one Show Sidebar in the bar, among \(buttons.map(\.label))")
            if root.flag == "library" { attachShot("sidebar-root-library-\(orientation)") }
            if root.mode == "onesong" { attachShot("sidebar-root-onesong-\(orientation)") }

            show.tap()
            pause(1.2)
            XCTAssertTrue(placesShowing(app), "\(root.name), \(orientation): Show Sidebar brought the places")
            if root.flag == "library" { attachShot("sidebar-root-library-\(orientation)-shown") }
            app.terminate()
        }
    }

    /// The Library, by its bar: upright its search field isn't in the bar.
    @MainActor
    private func waitForLibraryBar(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(app.navigationBars["Library"].firstMatch, "the Library's bar", settle: 2, file: file, line: line)
    }

    /// The detail column's bar: the widest navigation bar (the sidebar's is the column's width).
    private func detailBar(_ app: XCUIApplication) -> XCUIElement {
        let bars = app.navigationBars.allElementsBoundByIndex
        return bars.max { $0.frame.width < $1.frame.width } ?? app.navigationBars.firstMatch
    }

    /// The system's sidebar button while the sidebar is away.
    private func showSidebarButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["Show Sidebar"].firstMatch
    }

    /// Hides the sidebar with its own button.
    @MainActor
    private func hideSidebar(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let hide = app.buttons["Hide Sidebar"].firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 5), "Hide Sidebar, with the sidebar showing", file: file, line: line)
        hide.tap()
        pause(1.2)
    }

    /// The sidebar's places on screen: Library, Ideas and All Sets in the sidebar, where a tap reaches them.
    private func placesShowing(_ app: XCUIApplication) -> Bool {
        let sidebar = app.collectionViews["Sidebar"].firstMatch
        guard sidebar.exists, sidebar.frame.maxX > 40 else { return false }
        let library = sidebar.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Library")).firstMatch
        let ideas = sidebar.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Ideas")).firstMatch
        return library.exists && library.isHittable && ideas.exists && ideas.isHittable
    }

    /// The app again, without resetting it: the library and what was remembered are as the last launch
    /// left them.
    @MainActor
    private func relaunch(section: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-StarhopAppearance", "dark", "-StarhopMute", "YES", "-StarhopNoTips", "YES", "-StarhopPro", "pro",
                               "-StarhopMapMode", "keys", "-StarhopSection", section]
        app.launch()
        return app
    }
}
