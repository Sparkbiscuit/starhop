import XCTest

/// Jot from anywhere (docs/plans/sprint-2026-11-17.md, item D): the ways into Starhop from outside a window.
/// The Lock Screen and Home Screen widgets open `starhop://jot`, and the medium Home Screen widget
/// `starhop://booth` and `starhop://map` too, which the system hands to the app here as it does for a
/// widget; a Spotlight result hands the app an activity naming a song or a transition, which
/// `-StarhopSpotlight` builds as the system does and sends down the same path. The Control Center control
/// runs JotTransitionIntent, as Siri and Shortcuts do, so it isn't here: a test can't tap Control Center.
final class JotAnywhereTests: StarhopUITestCase {
    /// `starhop://jot` while Starhop is open on the Library: Jot comes up, From ready to type.
    @MainActor
    func testJotLinkOpensJot() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        app.open(try XCTUnwrap(URL(string: "starhop://jot")))
        waitFor(byID(app, "jot.from"), "Jot's From field, after starhop://jot")
    }

    /// `starhop://jot` with Starhop not running, as the widget's first tap of the day: it opens on Jot.
    @MainActor
    func testJotLinkLaunchesIntoJot() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "Starhop quit")
        app.open(try XCTUnwrap(URL(string: "starhop://jot")))
        waitFor(byID(app, "jot.from"), "Jot's From field, after starhop://jot launched Starhop")
    }

    /// `starhop://booth` (the medium Home Screen widget's Booth row, Booth's Live Activity) with no night
    /// open: Booth's empty state, its search ready for what's playing.
    @MainActor
    func testBoothLinkOpensBoothEmpty() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library")
        waitForLibrary(app)
        app.open(try XCTUnwrap(URL(string: "starhop://booth")))
        waitFor(byID(app, "booth.empty"), "Booth's empty state, after starhop://booth")
        XCTAssertTrue(byID(app, "booth.search").exists, "the empty state's search")
    }

    /// `starhop://booth` with a night open, after Starhop quit: Booth picks the night up on its song. The
    /// night starts on Low Tide (`-StarhopBooth`); the second launch keeps the library and the night (no
    /// `-StarhopReset`) and opens on the Library, with Booth closed.
    @MainActor
    func testBoothLinkResumesTheNight() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopBooth", "Low Tide")
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now, on Low Tide")
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "Starhop quit")

        app.launchArguments = ["-StarhopAppearance", "dark", "-StarhopMute", "YES", "-StarhopNoTips", "YES", "-StarhopPro", "pro",
                               "-StarhopSection", "library"]
        app.launch()
        waitForLibrary(app)
        XCTAssertFalse(now.exists, "Booth stays closed until it's asked for")
        app.open(try XCTUnwrap(URL(string: "starhop://booth")))
        waitFor(now, "Booth's Now, after starhop://booth")
        XCTAssertTrue(now.label.contains("Low Tide"), "Now is the night's song, not the empty state: \(now.label)")
    }

    /// `starhop://map` (the medium Home Screen widget's Star Map row) from the Library: the Star Map, its
    /// canvas read as "Map around" the focus (One Song, as these tests open it).
    ///
    /// The two map tests follow the link with `-StarhopLink`, through `AppModel.open`, where `RootView` sends
    /// a link's URL. A URL won't do here: `XCUIApplication.open` relaunched Starhop with its launch
    /// arguments, the map came up, and the relaunch's `-StarhopSection library` took the window back to the
    /// Library (the test's own screen recording, 2026-11-18). The URL's way in is the one starhop://jot and
    /// starhop://booth take above; the widget's Star Map row was tapped by hand from the Library on
    /// starhop-phone and landed on the map.
    @MainActor
    func testMapLinkOpensStarMap() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopLink", "starhop://map")
        waitFor(starMap(app), "the Star Map, after starhop://map")
        XCTAssertFalse(app.searchFields["Title, artist, key or BPM"].firstMatch.exists, "the Library has gone")
    }

    /// iPhone: `starhop://map` with a Song page pushed on the Map tab lands on the map itself, the tab at
    /// its root. `-StarhopLink` follows the link after `-StarhopSong` has pushed the page.
    @MainActor
    func testMapLinkOpensTheMapTabAtItsRoot() throws {
        guard !isPad else { throw XCTSkip("the iPhone's Map tab; iPad has no stack on the map") }
        let app = try launch(.madeUp, "-StarhopSection", "map", "-StarhopSong", "Low Tide",
                             "-StarhopLink", "starhop://map")
        waitFor(starMap(app), "the Star Map, after starhop://map", settle: 2)
        XCTAssertFalse(app.buttons["Show in Star Map"].firstMatch.exists, "the Song page is off the Map tab's stack")
    }

    /// The Star Map's canvas, around whichever song is the focus.
    private func starMap(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Map around '")).firstMatch
    }

    /// The Try Next widget's tap: the app writes its pairs into the App Group from Nick's library, and
    /// `-StarhopTryNextOpen` reads them back as the widget does and follows today's pair's link
    /// (`starhop://jot?from=&into=`). Jot opens with both songs in, the mix check under them and Save ready.
    @MainActor
    func testTryNextPairOpensJotFilled() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopTryNextOpen", "YES")
        let save = byID(app, "jot.save")
        waitFor(save, "Jot's Save, after Try Next's pair", settle: 1, timeout: 30)
        XCTAssertTrue(save.isEnabled, "Save, with both songs in")
        XCTAssertTrue(byID(app, "jot.mixCheck").exists, "the mix check's line under the hop")
    }

    /// A Spotlight result for a song: its page opens (pushed on the Map tab on iPhone, in the inspector on
    /// iPad). The map behind is the tree, whose cards each read as one element, so the only text that reads
    /// just "Low Tide" is the page's title.
    @MainActor
    func testSpotlightResultOpensSong() throws {
        let app = try launch(.madeUp, "-StarhopSection", "map", "-StarhopSpotlight", "Low Tide")
        waitForSong(app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "Low Tide")).firstMatch.exists,
                      "Low Tide's page, after its Spotlight result")
    }

    /// A Spotlight result for a transition: its editor opens.
    @MainActor
    func testSpotlightResultOpensTransition() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopSpotlight", "Night Drive|Low Tide")
        waitForTransitionEditor(app)
    }

    /// A song link while the window is on Ideas, which has no inspector: on iPad and the Mac it set the
    /// inspector and showed nothing (code audit, 2026-11-18). The page now opens in the Library. On iPhone,
    /// where Ideas is pushed on the Library, it always opened.
    @MainActor
    func testSongLinkFromIdeasOpensSong() throws {
        let app = try launch(.madeUp, "-StarhopSection", "ideas", "-StarhopSpotlight", "Low Tide")
        waitForSong(app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "Low Tide")).firstMatch.exists,
                      "Low Tide's page, after its link from Ideas")
    }

    /// A transition link while the window is on Add Songs, the other section with no inspector: the editor
    /// opens, on the Map beside it.
    @MainActor
    func testTransitionLinkFromAddSongsOpensEditor() throws {
        let app = try launch(.madeUp, "-StarhopSection", "import", "-StarhopSpotlight", "Night Drive|Low Tide")
        waitForTransitionEditor(app)
    }

    /// The real index: once the library is in, Core Spotlight holds its songs. `-StarhopSpotlightFind` asks
    /// Spotlight for the app's item titled Warehouse Edit, as Home Screen search does, and opens the link
    /// the item carries: the song's page.
    @MainActor
    func testSpotlightIndexHoldsTheLibrary() throws {
        let app = try launch(.madeUp, "-StarhopSection", "map", "-StarhopSpotlightFind", "Warehouse Edit")
        waitFor(app.buttons["Show in Star Map"].firstMatch, "Song's actions, after Spotlight found the song", timeout: 60)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "Warehouse Edit")).firstMatch.exists,
                      "Warehouse Edit's page, from its item in the index")
    }

    /// Long names in Jot (docs/design/whole-names.md, N8), on the long-names library, at the default size, AX1 and (on
    /// the phone) AX3. VoiceOver reads every name whole at every size: the picked From and Into chips' titles and
    /// artists; typed into From, the results' and the "Add …" row's, its credit read even where it gives way; and
    /// from Low Orbit, Into's list, which says how each song mixes after it on a line of its own, in whole clauses.
    /// At the default size each name is one line ending in "…" (N8): Glasshouse's chip is as tall as Night Ferry's,
    /// the results are as tall as each other, and in Into's list Glasshouse, Tidewater and Velvet Static (its seven
    /// artists) are as tall as Night Ferry. At accessibility sizes the chips and rows are as at 5f300d1a, the names
    /// whole and Velvet Static's credit left out of sight. Shots: `<device>-n8-names-jot-chips-<size>`,
    /// `-jot-results-<size>`, `-jot-into-<size>`.
    @MainActor
    func testJotLongNames() throws {
        let typedTitle = "Tidewater (Extended Night Version) Live at Kiln"
        let typedArtist = "Juno Ardell & Sable Coast"
        for size in longNamesSizes {
            let name = size.shotName
            let chips = try launch(.longNames, "-StarhopSection", "library", "-StarhopJot", "Glasshouse|Tidewater", textSize: size)
            waitFor(byID(chips, "jot.save"), "Jot's Save, with both songs in (\(name))", settle: 2)
            try assertNamesRead(chips, [LongNames.glasshouse, LongNames.glasshouseArtists, LongNames.tidewater, LongNames.tidewaterArtists],
                                on: "Jot's chips (\(name))")
            // Mashup's word never breaks ("Mashu / p" at AX1): one line, as tall as Into's key beside it.
            let mashup = byID(chips, "jot.mashup")
            let key = byID(chips, "jot.key")
            if mashup.exists, key.exists {
                XCTAssertLessThanOrEqual(mashup.frame.height, key.frame.height + 1,
                                         "Mashup on one line (\(name)): \(mashup.frame) beside the key's \(key.frame)")
            }
            attachShot("n8-names-jot-chips-\(name)")
            // At the larger sizes the rating, the key and Mashup sit below the fold until the fields scroll.
            if mashup.exists, !chips.windows.firstMatch.frame.contains(mashup.frame) {
                scrollIntoView(chips, mashup, "Mashup (\(name))")
                attachShot("n8-names-jot-chips-\(name)-details")
            }
            chips.terminate()

            if size == .standard {
                // A long chip beside a short one: Night Ferry from, Glasshouse into.
                let pair = try launch(.longNames, "-StarhopSection", "library", "-StarhopJot", "Night Ferry|Glasshouse", textSize: size)
                waitFor(byID(pair, "jot.save"), "Jot's Save, Night Ferry into Glasshouse (\(name))", settle: 2)
                let chip = { (title: String) in
                    pair.descendants(matching: .any).matching(NSPredicate(
                        format: "(label == %@ OR label == %@) AND value BEGINSWITH %@", "From", "Into", title + ", "
                    )).firstMatch
                }
                assertRowsDontGrow([("Night Ferry", chip("Night Ferry")), ("Glasshouse", chip(LongNames.glasshouse))],
                                   on: "Jot's chips (\(name))")
                pair.terminate()
            }

            let results = try launch(.longNames, "-StarhopSection", "library", "-StarhopJot", "\(typedTitle) - \(typedArtist)",
                                     textSize: size)
            let typed = results.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "jot.row.typed.")).firstMatch
            waitFor(typed, "Jot's Add row (\(name))", settle: 2)
            try assertNamesRead(results, ["“\(typedTitle)”", typedArtist], on: "Jot's results (\(name))")
            XCTAssertTrue(typed.label.contains(typedArtist), "the Add row reads its credit: \(typed.label)")
            if size == .standard {
                // Every result a title line and a second line, the Add row's 47 characters too.
                let shown = results.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "jot.row."))
                    .allElementsBoundByIndex
                if let shortest = shown.min(by: { $0.frame.height < $1.frame.height }) {
                    assertRowsDontGrow([("the shortest result", shortest)] + shown.map { ($0.identifier, $0) },
                                       on: "Jot's results (\(name))")
                }
            }
            attachShot("n8-names-jot-results-\(name)")
            // Up the list, so the Add row shows above the keyboard too.
            let first = results.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "jot.row.song.")).firstMatch
            if first.exists, !typed.isHittable {
                let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -min(first.frame.minY - 80, 320))))
                attachShot("n8-names-jot-results-\(name)-add")
            }
            results.terminate()

            let into = try launch(.longNames, "-StarhopFocus", "Low Orbit", "-StarhopJot", "open", textSize: size)
            let rows = into.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "jot.row.song."))
            waitFor(rows.firstMatch, "Into's list after Low Orbit (\(name))", settle: 2)
            attachShot("n8-names-jot-into-\(name)")
            // Each long name's row, in the list's order, up the list until it's whole in the window.
            let window = into.windows.firstMatch.frame
            for text in [LongNames.glasshouse, LongNames.tidewater, LongNames.crowd] {
                let row = rows.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
                for _ in 0..<14 where !(row.exists && window.contains(row.frame)) {
                    // From inside the list: under the Into field, and above the keyboard where it's up (its bar sits
                    // above its frame).
                    let keyboard = into.keyboards.firstMatch
                    let keyboardUp = keyboard.exists && keyboard.frame.minY < window.maxY - 10
                    let bottom = keyboardUp ? keyboard.frame.minY - 50 : window.maxY - 60
                    let field = byID(into, "jot.into")
                    let y = field.exists ? min(bottom, field.frame.maxY + 110) : bottom
                    let origin = into.coordinate(withNormalizedOffset: .zero)
                    let start = origin.withOffset(CGVector(dx: into.frame.width / 2, dy: y))
                    start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -100)))
                    pause(0.6)
                }
                XCTAssertTrue(row.exists, "a row reading “\(text)” in Into's list (\(name))")
                try assertNamesRead(into, [text], on: "Jot's Into list (\(name))")
            }
            let velvet = rows.matching(identifier: "jot.row.song.local:velvet-static").firstMatch
            XCTAssertTrue(velvet.label.contains(LongNames.crowd), "Velvet Static's credit is read, shown or not: \(velvet.label)")
            if size == .standard {
                // Each a title, an artist and how it mixes after Low Orbit, a line each.
                assertRowsDontGrow([
                    ("Night Ferry", rows.matching(identifier: "jot.row.song.local:night-ferry").firstMatch),
                    ("Glasshouse", rows.matching(identifier: "jot.row.song.local:glasshouse-club").firstMatch),
                    ("Tidewater", rows.matching(identifier: "jot.row.song.local:tidewater-extended").firstMatch),
                    ("Velvet Static", velvet),
                ], on: "Jot's Into list (\(name))")
            }
            into.terminate()
        }
    }
}
