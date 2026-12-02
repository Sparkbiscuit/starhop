import XCTest

/// Mix check (docs/spec/mix-check.md; sprint 2026-11-17, B) on starhop-phone and starhop-ipad, with Nick's
/// library: Try Next on the Song page jots its link with both songs in and the mix check's line under them,
/// and the Library's Fits filter shows its token and clears.
final class MixCheckUITests: StarhopUITestCase {
    /// Try Next: Wasted's page suggests songs it doesn't mix into yet; a tap opens Jot with both songs in, the
    /// mix check's line under them and Save ready.
    @MainActor
    func testTryNextJotsTheLink() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted")
        waitForSong(app)
        let row = byIDPrefix(app, "song.tryNext.")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Try Next on Wasted's page")
        // Drag the page (on iPad, the inspector: the row's own column) up until the row is on screen.
        for _ in 0..<6 where !row.isHittable {
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: row.frame.midX, dy: app.frame.height * 0.75))
            start.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: row.frame.midX, dy: app.frame.height * 0.35)))
            pause(0.5)
        }
        XCTAssertTrue(row.exists && row.isHittable, "a Try Next row on Wasted's page")
        row.tap()
        let save = byID(app, "jot.save")
        waitFor(save, "Jot's Save", settle: 1)
        XCTAssertTrue(save.isEnabled, "Save, with both songs in")
        XCTAssertTrue(byID(app, "jot.mixCheck").exists, "the mix check's line under the hop")
        // No audit here: with both songs in, Jot's song lines, key codes and names failed it (they did before
        // the mix check); SprintTests audits Jot with From alone, ListenTests with both songs heard.
    }

    /// Whole names on the Song page (docs/design/whole-names.md, 1.1), at the default size and AX1: Low Orbit's
    /// Mixes Into (Glasshouse Summer Anthem (Club Edit)), Comes From and Try Next (Tidewater (Extended Night
    /// Version)) read their titles and artists whole, inside the window. On iPhone at the default size the long
    /// rows take more room than Night Ferry's, whose name fits beside its key and BPM: the facts went under the
    /// names. Shots: `<device>-whole-names-song-links-<size>`, `-song-trynext-<size>`.
    @MainActor
    func testSongPageKeepsNamesWhole() throws {
        for size in wholeNamesSizes {
            let name = size.shotName
            let app = try launch(.longNames, "-StarhopSection", "library", "-StarhopSong", "Low Orbit", textSize: size)
            waitForSong(app)
            let into = transitionRow(app, titled: LongNames.glasshouse, artists: LongNames.glasshouseArtists)
            scrollIntoView(app, into, "Mixes Into's Glasshouse row (\(name))")
            try assertNamesWhole(app, [LongNames.glasshouse, LongNames.glasshouseArtists], on: "Mixes Into (\(name))")
            attachShot("whole-names-song-links-\(name)")
            let from = transitionRow(app, titled: LongNames.tidewater, artists: LongNames.tidewaterArtists)
            scrollIntoView(app, from, "Comes From's Tidewater row (\(name))")
            try assertNamesWhole(app, [LongNames.tidewater, LongNames.tidewaterArtists], on: "Comes From (\(name))")
            let tryNext = byID(app, "song.tryNext.local:tidewater-extended")
            scrollIntoView(app, tryNext, "Try Next's Tidewater row (\(name))")
            try assertNamesWhole(app, [LongNames.tidewater, LongNames.tidewaterArtists], on: "Try Next (\(name))")
            let short = byID(app, "song.tryNext.local:night-ferry")
            if size == .standard, !isPad, short.exists {
                XCTAssertGreaterThan(tryNext.frame.height, short.frame.height + 12,
                                     "Tidewater's Try Next row grew, its facts under the names: \(tryNext.frame) beside \(short.frame)")
            }
            attachShot("whole-names-song-trynext-\(name)")
            app.terminate()
        }
    }

    /// A transition row's facts at the largest size (AX5): the key, the BPM and the rating's star under the names,
    /// read whole on the phone's Song page and in the iPad's 360 pt inspector (the 1.1 code review: on one line there
    /// the BPM could be cut to "1…"). The long-names library's Low Orbit, then the demo library's Glasshouse (10A into
    /// Low Orbit, rated 5), when its file is on this Mac. VoiceOver reads the row whole either way, so the shots are
    /// the check: `<device>-ax5-facts-long-into`, `-long-from`, `-demo`.
    @MainActor
    func testTransitionRowFactsAtTheLargestSize() throws {
        let app = try launch(.longNames, "-StarhopSection", "library", "-StarhopSong", "Low Orbit", largestText: true)
        waitForSong(app)
        let into = transitionRow(app, titled: LongNames.glasshouse, artists: LongNames.glasshouseArtists)
        scrollIntoView(app, into, "Mixes Into's Glasshouse row (AX5)")
        try assertNamesWhole(app, [LongNames.glasshouse], on: "Mixes Into (AX5)")
        attachShot("ax5-facts-long-into")
        let from = transitionRow(app, titled: LongNames.tidewater, artists: LongNames.tidewaterArtists)
        scrollIntoView(app, from, "Comes From's Tidewater row (AX5)")
        attachShot("ax5-facts-long-from")
        app.terminate()

        // The demo library (Tools/storeshots/demo), made by make_demo.py and not checked in.
        var folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        var demo: String?
        for _ in 0..<5 where demo == nil {
            folder = folder.deletingLastPathComponent()
            let candidate = folder.appending(path: "Tools/storeshots/demo")
            if FileManager.default.fileExists(atPath: candidate.appending(path: "Starhop Demo.segue.json").path) {
                demo = candidate.path
            }
        }
        guard let demo else { return }
        let demoApp = try launch(.empty, "-StarhopDemoStore", "YES", "-StarhopDemoStoreDir", demo, "-StarhopSection", "library",
                                 "-StarhopSong", "Glasshouse", largestText: true)
        waitForSong(demoApp)
        let lowOrbit = demoApp.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT (identifier BEGINSWITH %@)",
                                                            "Low Orbit, ", "song.tryNext.")).firstMatch
        scrollIntoView(demoApp, lowOrbit, "Mixes Into's Low Orbit row (AX5, demo)")
        attachShot("ax5-facts-demo")
    }

    /// The Fits filter: the token over the list, and its button shows every song again.
    @MainActor
    func testLibraryFitsFilter() throws {
        let app = try launch(.nicks, "-StarhopFits", "Wasted")
        let token = byID(app, "library.fits")
        waitFor(token, "the Fits token", settle: 1)
        // Each row's band follows the artist, which truncates first (desk 2026-11-18-mixcheck);
        // DynamicTypeTests/testLibraryFitsAtLargestText reads the same list at AX5, where the artist wraps
        // and the band goes under it.
        try audit(app, "the Library filtered to fit Wasted", known: isPad ? [.libraryTable, .sidebar] : [], checkedAtAX5: true)
        byID(app, "library.fits.clear").tap()
        XCTAssertTrue(token.waitForNonExistence(timeout: 5), "the token leaves once cleared")
    }
}
