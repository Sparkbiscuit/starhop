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

    /// A Song page in the sample: `-StarhopSong` finds Glasshouse in the sample once its songs are in (it had looked
    /// in the person's empty library behind it and opened nothing), pushed on iPhone and in the inspector on iPad.
    /// The sample's songs have no previews and nothing shares from a sample, so there's no play button and no share
    /// item on it: on the page, further down it, or in its More menu (iPhone).
    @MainActor
    func testSongPageHasNoPlayOrShare() throws {
        let app = try launch(.empty, "-StarhopSample", "YES", "-StarhopSong", "Glasshouse")
        let showOnMap = app.buttons["Show in Star Map"].firstMatch
        waitFor(showOnMap, "Glasshouse's Song, with Show in Star Map", settle: 2)
        let title = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Glasshouse")).firstMatch
        XCTAssertTrue(title.exists, "Song is on Glasshouse")
        let window = app.windows.firstMatch.frame
        if isPad {
            XCTAssertGreaterThan(showOnMap.frame.minX, window.midX, "Song in the inspector, at the window's trailing edge")
        } else {
            XCTAssertTrue(byID(app, "song.more").exists, "Song pushed as a page, with its More menu")
        }
        attachShot("sample-song", settle: 0.3)
        expectNoPlayOrShare(app, "on Glasshouse's Song")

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
