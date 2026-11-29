import XCTest

/// The smoke test for M1 (docs/plans/m1-step1.md, packet G): the app launches, imports Nick's library, and
/// each screen it has is reachable and passes Apple's accessibility audit: the map after the import, a Song,
/// a set's page (with `-StarhopDemoSet`), Ideas, and the Network. One launch and one screen each, on
/// starhop-phone and starhop-ipad alike. Known issues the audit finds on the iPad's chrome are marked as the
/// M0 tests mark them (Audit.swift, UITests/README.md).
final class SmokeTests: StarhopUITestCase {
    /// Launch and import: the map opens around the start of the longest chain, with its cards, and the
    /// library behind it has every song.
    @MainActor
    func testLaunchImportsTheLibrary() throws {
        let app = try launch(.nicks)
        waitForMap(app, around: "brand new chanel$")
        let problems = try mapShortfalls(app, around: "brand new chanel$", focusCard: "brand new chanel$, Slayyyter. ", minimumCards: 4)
        XCTAssertTrue(problems.isEmpty, "the map after the import: " + problems.joined(separator: "; "))
        try audit(app, "the map after the import", known: isPad ? [.sidebar] : [])
    }

    /// A Song, opened by tapping its row in the Library (pushed on iPhone, the inspector on iPad).
    @MainActor
    func testOpenSong() throws {
        // The search leaves the one row on screen: the Library's list draws only the rows it shows.
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSearch", "Wasted")
        waitForLibrary(app)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Wasted, Tiësto, Matthew Koma")).firstMatch
        waitFor(row, "Wasted's row in the Library", settle: 0.5)
        row.tap()
        waitForSong(app)
        XCTAssertTrue(byID(app, "song.add.next").waitForExistence(timeout: 5), "Song's Add Next… row")
        // On iPad the Library is still beside the inspector with the search in its field, and the field's
        // clear button is the system's, 20pt: put the search away so the audit sees what the M0 Song tests see.
        let clear = app.buttons["Clear text"].firstMatch
        if clear.exists {
            clear.tap()
            pause(1)
        }
        try audit(app, "Song", known: isPad ? [.libraryTable, .sidebar, .inspectorTitle] : [], checkedAtAX5: true)
    }

    /// A set's page: the demo set (the longest chain) from the Sets list, with its flow chart, songs and the
    /// line between each pair.
    @MainActor
    func testOpenSet() throws {
        let app = try launch(.nicks, "-StarhopSection", "sets", "-StarhopDemoSet", "YES")
        let row = byIDPrefix(app, "sets.row.")
        waitFor(row, "the demo set in the Sets list", settle: 0.5)
        row.tap()
        waitFor(byID(app, "set.add.row"), "the set page")
        XCTAssertGreaterThanOrEqual(setRows(app).count, 4, "the songs of the longest chain")
        XCTAssertTrue(byID(app, "set.flow").exists, "the set's flow chart")
        // No rails or chips to forgive since the rows redesign (docs/design/rows.md, 2 and 3): the position
        // stands where the rails were, and the relation is one element in words. The lines between songs keep
        // to one line below accessibility sizes, ending in "…", and wrap whole above them, which
        // DynamicTypeTests.testSetPageAtLargestText checks.
        let page: [KnownIssue] = [.titleMenu, .setPageUnnamed, .setPageText]
        try audit(app, "the set page", known: isPad ? page + [.sidebar] : page, checkedAtAX5: true)
    }

    /// Ideas: pushed from the Library's Ideas row on iPhone, the sidebar's Ideas row on iPad.
    @MainActor
    func testOpenIdeas() throws {
        if isPad {
            let app = try launch(.nicks, "-StarhopSection", "ideas")
            waitFor(byID(app, "ideas.list"), "Ideas")
            try audit(app, "Ideas", known: [.sidebar, .ideasLine])
        } else {
            let app = try launch(.nicks, "-StarhopSection", "library")
            waitForLibrary(app)
            let row = byID(app, "ideas.libraryRow")
            waitFor(row, "the Library's Ideas row", settle: 0.5)
            row.tap()
            waitFor(byID(app, "ideas.list"), "Ideas")
            try audit(app, "Ideas", known: [.ideasLine])
        }
    }

    /// The Network: the whole library as a star chart, at Fit, as the Map opens it with `-StarhopMapMode`.
    @MainActor
    func testNetwork() throws {
        let app = try launch(.nicks, "-StarhopMapMode", "network")
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Star Map, ")).firstMatch
        waitFor(chart, "the Star Map", settle: 2.5)
        try audit(app, "the Network", known: isPad ? [.sidebar] : [])
    }
}
