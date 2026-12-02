import UIKit
import XCTest

/// What every Starhop UI test shares: launching the Debug app with its `-Starhop*` flags
/// (App/Debug/DebugLaunch.swift) and a library, waiting for a screen, and reading the screen in one
/// snapshot. Each test is one launch and one screen, on starhop-phone and starhop-ipad alike
/// (UITests/README.md).
class StarhopUITestCase: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }
}

/// The library a launch starts with. Every launch resets the database first.
enum TestLibrary {
    /// None: first launch.
    case empty
    /// Nick's library, "DJ notes.enriched.segue.json": personal and gitignored, so a test that needs it
    /// skips on a checkout without it.
    case nicks
    /// UITests/Fixtures/made-up-library.json: Night Drive into Low Tide into Warehouse Edit, which has no
    /// key and no tempo.
    case madeUp
    /// UITests/Fixtures/long-names-library.json, the whole-names audit's long titles and credits
    /// (docs/design/whole-names.md): Low Orbit into Glasshouse Summer Anthem (Club Edit), and Tidewater (Extended
    /// Night Version) into both. Loaded as the demo store (`-StarhopDemoStoreDir`), so Apple Music is never asked
    /// and Jot's and Paste Notes' lists hold only these songs.
    case longNames
}

/// A text size for a launch, by its content size category's name.
enum TextSize: String {
    /// The default, Large.
    case standard = "UICTContentSizeCategoryL"
    /// xLarge, a size up.
    case xLarge = "UICTContentSizeCategoryXL"
    /// AX1, the first accessibility size.
    case ax1 = "UICTContentSizeCategoryAccessibilityM"
    /// AX3.
    case ax3 = "UICTContentSizeCategoryAccessibilityXL"
    /// xLarge, the first size past the default.
    case xLarge = "UICTContentSizeCategoryXL"
    /// AX5, the largest.
    case ax5 = "UICTContentSizeCategoryAccessibilityXXXL"

    /// "default", "ax1", "ax3", "xlarge", "ax5": in a shot's name.
    var shotName: String {
        switch self {
        case .standard: "default"
        case .xLarge: "xlarge"
        case .ax1: "ax1"
        case .ax3: "ax3"
        case .xLarge: "xlarge"
        case .ax5: "ax5"
        }
    }
}

/// One element on screen, read from a single snapshot of the app.
struct ScreenElement {
    /// Its place in the snapshot's walk, outermost first.
    let index: Int
    let type: XCUIElement.ElementType
    let label: String
    let identifier: String
    let frame: CGRect
    /// The indices of the elements it sits in, outermost first.
    let ancestors: [Int]
    let ancestorTypes: [XCUIElement.ElementType]
    /// False for a control that's off (Song's No Preview without a preview, say), and its words.
    var isEnabled = true
    /// Its value as words, when it has one (Jot's From and Into hold their song there).
    var value = ""

    func isInside(_ container: ScreenElement) -> Bool {
        ancestors.contains(container.index)
    }

    /// Inside a navigation bar, tab bar, toolbar, search field or the keyboard: the system's own chrome.
    var isSystemChrome: Bool {
        !Set(ancestorTypes + [type]).isDisjoint(with: Self.chrome)
    }

    private static let chrome: Set<XCUIElement.ElementType> = [.navigationBar, .tabBar, .toolbar, .keyboard, .searchField, .statusBar]
}

/// The parts of a screen the checks need to tell apart, found in one snapshot.
struct Screen {
    let elements: [ScreenElement]
    let window: CGRect

    /// The map's canvas ("Map around …") and its cards' texts.
    var map: ScreenElement? {
        elements.first { $0.label.hasPrefix("Map around ") }
    }

    /// The iPad Library's table: the collection view whose header reads "Title". iPad draws that header
    /// itself, just above the rows and outside the collection view (LibraryTable's ColumnHeader), so the
    /// table is the collection view right under it; a header the system draws sits inside it.
    var table: ScreenElement? {
        guard let title = titleHeader else { return nil }
        if let inside = title.ancestors.reversed().map({ elements[$0] }).first(where: { $0.type == .collectionView }) {
            return inside
        }
        return elements.first { element in
            element.type == .collectionView && element.label != "Sidebar"
                && element.frame.minX <= title.frame.midX && title.frame.midX <= element.frame.maxX
                && abs(element.frame.minY - title.frame.maxY) <= 2
        }
    }

    /// The table's column headers (iPad): the buttons in the "Title" header's row.
    var tableHeaders: [ScreenElement] {
        guard let title = titleHeader else { return [] }
        let row = title.frame.minY...title.frame.maxY
        let parent = title.ancestors.last
        return elements.filter { $0.type == .button && $0.ancestors.last == parent && row.contains($0.frame.midY) }
    }

    /// The table's "Title" column header, inside the table or just above it.
    private var titleHeader: ScreenElement? {
        elements.first { $0.type == .button && $0.label == "Title" && !$0.isSystemChrome }
    }

    /// The iPad and Mac sidebar.
    var sidebar: ScreenElement? {
        elements.first { $0.type == .collectionView && $0.label == "Sidebar" }
    }

    /// The system's bars, and the bars the app draws itself (`appBars`): rows scroll under both.
    var bars: [CGRect] {
        elements.filter { [.navigationBar, .tabBar, .toolbar].contains($0.type) || Self.appBars.contains($0.identifier) }
            .map(\.frame)
    }

    /// Bars the app draws itself, by identifier. The player bar (NowPlayingBar's "player.bar"): rows scroll
    /// under its night-tinted glass as they do under the tab bar's, dimmed on purpose (the whole-app audit,
    /// item 6). Booth's bottom bar, over its options.
    static let appBars: Set<String> = ["player.bar", "booth.foot"]

    /// Some text of the app's own sits under a bar: a row scrolled beneath the tab bar's glass.
    var hasTextUnderBars: Bool {
        let bars = bars
        return elements.contains { element in
            element.type == .staticText && !element.isSystemChrome && bars.contains { $0.intersects(element.frame) }
        }
    }

    /// The keyboard, with the shortcut bar (undo, redo, paste) iPadOS puts beside its keys. In landscape
    /// the keyboard reports a portrait frame, so the margin goes both ways.
    var keyboard: CGRect? {
        elements.first { $0.type == .keyboard }.map { $0.frame.insetBy(dx: -60, dy: -60) }
    }

    /// Where the iPad inspector starts: the leading edge of Song's row of actions.
    var inspectorMinX: CGFloat? {
        guard let showInStarMap = elements.first(where: { $0.type == .button && $0.label == "Show in Star Map" && !$0.isSystemChrome }) else {
            return nil
        }
        let row = showInStarMap.frame.minY...showInStarMap.frame.maxY
        return elements.filter { $0.type == .button && !$0.isSystemChrome && row.contains($0.frame.midY) }.map(\.frame.minX).min()
    }

    func inside(_ container: ScreenElement?, _ frame: CGRect) -> Bool {
        guard let container else { return false }
        return container.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
    }
}

@MainActor
extension StarhopUITestCase {
    var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// Launches the app on a fresh database with `library`, muted, plus `arguments`. With `largestText`,
    /// the text size is the largest accessibility size (AX5).
    @discardableResult
    func launch(_ library: TestLibrary, _ arguments: String..., largestText: Bool = false, appearance: String = "dark",
                portrait: Bool = false, textSize: TextSize? = nil) throws -> XCUIApplication {
        try launch(library, arguments: arguments, largestText: largestText, appearance: appearance, portrait: portrait,
                   textSize: textSize)
    }

    /// With `portrait`, the iPad launches upright instead of in landscape. `textSize` sets another text size
    /// than the simulator's (`largestText` is AX5).
    @discardableResult
    func launch(_ library: TestLibrary, arguments: [String], largestText: Bool = false, appearance: String = "dark",
                portrait: Bool = false, textSize: TextSize? = nil) throws -> XCUIApplication {
        // -StarhopNoTips: the Star Map's one tip would otherwise pop over the screens the tests audit.
        // -StarhopSyncOff: iCloud sync never starts under a test (the simulator keeps it off too; this says so
        // even if a test passes -StarhopSyncOn).
        var launchArguments = ["-StarhopReset", "YES", "-StarhopAppearance", appearance, "-StarhopMute", "YES",
                               "-StarhopNoTips", "YES", "-StarhopSyncOff", "YES"]
        switch library {
        case .empty: break
        case .nicks: launchArguments += ["-StarhopImport", try Self.nicksLibrary()]
        case .madeUp: launchArguments += ["-StarhopImport", try Self.madeUpLibrary()]
        case .longNames: launchArguments += ["-StarhopDemoStore", "YES", "-StarhopDemoStoreDir", try Self.longNamesFolder()]
        }
        // The Star Map opens on Keys, the sky (2026-11-17); the tests written for the tree open on One Song
        // unless they ask for another view with their own -StarhopMapMode (keys, links, onesong).
        if !arguments.contains("-StarhopMapMode") {
            launchArguments += ["-StarhopMapMode", "tree"]
        }
        // Starhop Pro, so the free plan's limits don't stop tests written before it; a test of the free plan
        // passes its own -StarhopPro (ProGateTests).
        if !arguments.contains("-StarhopPro") {
            launchArguments += ["-StarhopPro", "pro"]
        }
        launchArguments += arguments
        if largestText {
            launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        } else if let textSize {
            launchArguments += ["-UIPreferredContentSizeCategoryName", textSize.rawValue]
        }
        // iPad in landscape, as the shots are: in portrait the Library beside the inspector is a compact
        // table with no column header (UITests/README.md).
        // A turn settles before the launch: an app launched mid-turn came up in the old orientation, and the
        // upright sidebar's first-launch opening missed it (SidebarTests, 2026-11-18).
        if isPad && portrait {
            if XCUIDevice.shared.orientation != .portrait {
                XCUIDevice.shared.orientation = .portrait
                Thread.sleep(forTimeInterval: 1.5)
            }
        } else if isPad && !XCUIDevice.shared.orientation.isLandscape {
            XCUIDevice.shared.orientation = .landscapeLeft
            Thread.sleep(forTimeInterval: 1.5)
        }
        let app = XCUIApplication()
        app.launchArguments = launchArguments
        app.launch()
        return app
    }

    // MARK: - Libraries

    /// Nick's library: `STARHOP_SEED` (Tools/uitests/run.sh passes it), else this checkout's root, else the
    /// main checkout's when this is a worktree under .claude/worktrees. The app on the simulator reads it
    /// from the Mac's disk by its path.
    private static func nicksLibrary() throws -> String {
        let name = "DJ notes.enriched.segue.json"
        var candidates: [String] = []
        if let seed = ProcessInfo.processInfo.environment["STARHOP_SEED"], !seed.isEmpty { candidates.append(seed) }
        var folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for _ in 0..<4 {
            candidates.append(folder.appending(path: name).path)
            folder = folder.deletingLastPathComponent()
        }
        guard let path = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) else {
            throw XCTSkip("Nick's library (\(name)) isn't on this Mac; set STARHOP_SEED to its path.")
        }
        return path
    }

    /// A folder holding long-names-library.json as the demo store's library file (`DemoStore.libraryFileName`).
    private static func longNamesFolder() throws -> String {
        guard let path = Bundle(for: StarhopUITestCase.self).path(forResource: "long-names-library", ofType: "json") else {
            throw XCTSkip("long-names-library.json isn't in the test bundle")
        }
        let folder = FileManager.default.temporaryDirectory.appending(path: "LongNames", directoryHint: .isDirectory)
        let file = folder.appending(path: "Starhop Demo.segue.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: file)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: file)
        return folder.path
    }

    private static func madeUpLibrary() throws -> String {
        guard let path = Bundle(for: StarhopUITestCase.self).path(forResource: "made-up-library", ofType: "json") else {
            throw XCTSkip("made-up-library.json isn't in the test bundle")
        }
        return path
    }

    // MARK: - Waiting

    /// The Star Map's view control (Keys · Links · One Song): bottom centre on iPhone, in the toolbar on iPad.
    func viewControl(_ app: XCUIApplication) -> XCUIElement {
        app.segmentedControls["starMap.view"].firstMatch
    }

    /// Chooses a view on the Star Map's control.
    func showView(_ app: XCUIApplication, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let segment = viewControl(app).buttons[name]
        XCTAssertTrue(segment.waitForExistence(timeout: 10), "the view control's \(name) never showed", file: file, line: line)
        segment.tap()
        // On iPhone, right after Show in Star Map switched tabs with the tab bar minimized, a synthesized tap on
        // the segment was now and then dropped: nothing changed, and the app wasn't frozen (2026-11-18, twice
        // in five runs; the recording shows no flicker). Tapped again and logged, so a real dead control still
        // fails the caller's checks and the drops can be counted.
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: segment)
        if XCTWaiter.wait(for: [selected], timeout: 2) != .completed {
            print("VIEW CONTROL: the tap on \(name) was dropped; tapping again")
            segment.tap()
        }
    }

    /// The first element of any kind whose label is `label`.
    func element(_ app: XCUIApplication, label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Waits for `element`, then for animations to settle, so the checks never see a screen mid-move.
    func waitFor(_ element: XCUIElement, _ what: String, settle: TimeInterval = 1.5, timeout: TimeInterval = 20,
                 file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "\(what) never showed", file: file, line: line)
        pause(settle)
    }

    func pause(_ seconds: TimeInterval) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: seconds)
    }

    /// The Map, with the focus song's title.
    func waitForMap(_ app: XCUIApplication, around title: String, file: StaticString = #filePath, line: UInt = #line) {
        // The focus flag hops to the song and fits 900ms later; the camera then settles.
        waitFor(element(app, label: "Map around \(title)"), "the map around \(title)", settle: 2.5, file: file, line: line)
    }

    /// The Library, once its search field and first rows are in.
    func waitForLibrary(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(app.searchFields["Title, artist, key or BPM"].firstMatch, "the Library's search field", file: file, line: line)
    }

    /// Song, on the iPhone page or in the iPad inspector.
    func waitForSong(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(app.buttons["Show in Star Map"].firstMatch, "Song's actions", file: file, line: line)
    }

    // MARK: - Snapshot

    /// Every element on screen, outermost first, from one snapshot.
    func screen(_ app: XCUIApplication) throws -> Screen {
        let root = try app.snapshot()
        var result: [ScreenElement] = []
        func visit(_ node: any XCUIElementSnapshot, ancestors: [Int], types: [XCUIElement.ElementType]) {
            let index = result.count
            result.append(ScreenElement(
                index: index, type: node.elementType, label: node.label, identifier: node.identifier,
                frame: node.frame, ancestors: ancestors, ancestorTypes: types, isEnabled: node.isEnabled,
                value: node.value as? String ?? ""
            ))
            for child in node.children {
                visit(child, ancestors: ancestors + [index], types: types + [node.elementType])
            }
        }
        visit(root, ancestors: [], types: [])
        return Screen(elements: result, window: app.windows.firstMatch.frame)
    }
}
