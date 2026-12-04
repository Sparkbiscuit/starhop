import XCTest

/// Apple's accessibility audit (contrast, element detection, hit regions, clipped text, Dynamic Type,
/// traits and labels) on each M0 screen, one launch each. On iPad, Song is the inspector beside the
/// Library's table, so the table's known issue shows up there too.
final class AuditTests: StarhopUITestCase {
    @MainActor
    func testFirstLaunch() throws {
        let app = try launch(.empty)
        waitFor(app.buttons["empty.jot"].firstMatch, "the empty state's Jot a Transition")
        // The iPad's in landscape here, which shoot.sh can't turn it to (rows.md, For the shots kit).
        attachShot("map-empty", settle: 0.3)
        try audit(app, "first launch", known: isPad ? [.sidebar] : [.firstLaunchButtons])
    }

    @MainActor
    func testMapWithWasted() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wasted")
        waitForMap(app, around: "Wasted")
        try audit(app, "the map", known: isPad ? [.sidebar] : [])
    }

    @MainActor
    func testLibrary() throws {
        let app = try launch(.nicks, "-StarhopSection", "library")
        waitForLibrary(app)
        try audit(app, "the library", known: isPad ? [.libraryTable, .sidebar] : [], checkedAtAX5: true)
    }

    @MainActor
    func testLibraryLight() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", appearance: "light")
        waitForLibrary(app)
        try audit(app, "the library, light", known: isPad ? [.libraryTable, .sidebar] : [], checkedAtAX5: true)
    }

    @MainActor
    func testSongWasted() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted")
        waitForSong(app)
        try audit(app, "Song", known: isPad ? [.libraryTable, .sidebar, .inspectorTitle] : [], checkedAtAX5: true)
    }

    @MainActor
    func testSongWastedLight() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted", appearance: "light")
        waitForSong(app)
        try audit(app, "Song, light", known: isPad ? [.libraryTable, .sidebar, .inspectorTitle] : [], checkedAtAX5: true)
    }

    @MainActor
    func testImportDone() throws {
        let app = try launch(.nicks, "-StarhopShowImportSheet", "YES")
        waitFor(byID(app, "import.done"), "the import sheet (Show in Star Map, or Open Set when the backup brought sets)")
        try audit(app, "the import sheet", known: isPad ? [] : [.importSheet], modal: true)
    }

    @MainActor
    func testGoToSong() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopGoToSong", "YES")
        waitFor(app.searchFields["Title, artist, key or BPM"].firstMatch, "Go to Song")
        try audit(app, "Go to Song", modal: true)
    }
}
