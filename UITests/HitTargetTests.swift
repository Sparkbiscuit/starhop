import XCTest

/// Every button on the M0 screens is at least 44×44pt (docs/design/m0-screens.md, "Targets are 44pt on
/// touch"), measured from its accessibility frame, which is what VoiceOver and Voice Control use.
final class HitTargetTests: StarhopUITestCase {
    @MainActor
    func testFirstLaunch() throws {
        let app = try launch(.empty)
        waitFor(app.buttons["empty.jot"].firstMatch, "the empty state's Jot a Transition")
        try assertHitTargets(app, "first launch")
    }

    @MainActor
    func testMapWithWasted() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wasted")
        waitForMap(app, around: "Wasted")
        try assertHitTargets(app, "the map")
    }

    @MainActor
    func testLibrary() throws {
        let app = try launch(.nicks, "-StarhopSection", "library")
        waitForLibrary(app)
        try assertHitTargets(app, "the library")
    }

    @MainActor
    func testSongWasted() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted")
        waitForSong(app)
        try assertHitTargets(app, "Song")
    }

    @MainActor
    func testImportDone() throws {
        let app = try launch(.nicks, "-StarhopShowImportSheet", "YES")
        waitFor(byID(app, "import.done"), "the import sheet (Show in Star Map, or Open Set when the backup brought sets)")
        try assertHitTargets(app, "the import sheet")
    }

    @MainActor
    func testGoToSong() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wasted", "-StarhopGoToSong", "YES")
        waitFor(app.searchFields["Title, artist, key or BPM"].firstMatch, "Go to Song")
        try assertHitTargets(app, "Go to Song")
    }

    /// The player over the Library: the song, play/pause and the Apple Music link (it was 36pt wide).
    @MainActor
    func testPlayerBar() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopPlay", "Wasted")
        let link = app.buttons["Open in Apple Music"].firstMatch
        waitFor(link, "the player's Apple Music link")
        XCTAssertGreaterThanOrEqual(link.frame.width, 44, "the Apple Music link's width")
        XCTAssertGreaterThanOrEqual(link.frame.height, 44, "the Apple Music link's height")
        let song = app.buttons["Wasted, Tiësto, Matthew Koma"].firstMatch
        XCTAssertGreaterThanOrEqual(song.frame.height, 44, "the player's song button's height")
        try assertHitTargets(app, "the player")
    }
}

@MainActor
extension StarhopUITestCase {
    /// Fails for every button or link on screen under 44pt either way. The system's own controls are left
    /// out: bar buttons draw a 36pt capsule but UIKit gives them a taller touch area, and the keyboard,
    /// search fields and the iPad table's column headers are the system's. So is iPadOS's floating Keyboard
    /// button (43×40), which shows in place of the keyboard while a hardware keyboard is attached and a
    /// field has focus; it sits in plain views, not under the keyboard, and no Starhop control is called
    /// "Keyboard".
    func assertHitTargets(_ app: XCUIApplication, _ name: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let screen = try screen(app)
        let headers = Set(screen.tableHeaders.map(\.index))
        let targets = screen.elements.filter { element in
            (element.type == .button || element.type == .link) && !element.frame.isEmpty && screen.window.intersects(element.frame)
                && !element.isSystemChrome && !headers.contains(element.index)
                && !(screen.keyboard.map { $0.intersects(element.frame) } ?? false)
                && !(element.type == .button && element.label == "Keyboard")
        }
        let small = targets.filter { $0.frame.width < 43.5 || $0.frame.height < 43.5 }
        print("TARGETS [\(name)] \(targets.count) checked, \(small.count) small")
        for target in small {
            print("SMALL [\(name)] '\(target.label)' \(NSCoder.string(for: target.frame)) in \(target.ancestorTypes.map(\.rawValue)) keyboard \(screen.keyboard.map { NSCoder.string(for: $0) } ?? "none")")
        }
        XCTAssertTrue(small.isEmpty, "\(name): under 44pt: " + small.map { "'\($0.label)' \(Int($0.frame.width))×\(Int($0.frame.height))" }.joined(separator: ", "),
                      file: file, line: line)
    }
}
