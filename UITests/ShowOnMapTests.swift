import UIKit
import XCTest

/// Show on Map while a preview plays: the regression tests for TestFlight build 40, where Show on Map on
/// Wayside while it played froze the whole iOS app, which then crashed. Wayside has nothing before it and
/// mixes into Dummo Loop; at launch the map is on the chain start, so Wayside isn't on it and Show on Map
/// jumps. Each test plays Wayside's preview (muted), takes one path to Show on Map, and expects the app to
/// go idle after the tap, the map around Wayside within 5 seconds with its focus card drawn, whole on
/// screen and in the middle of the map, and the app still answering.
///
/// What they hold (UITests/README.md):
/// - The freeze: the map's bottom inset changed (the player bar came, went inline or folded away) while
///   its scroll view still owed a `scrollTo`, and `MapModel.viewportChanged` sent another one inside that
///   update; the scroll view then wrote the two requests (two `ScrollPosition` seeds) back into
///   `MapModel.position` in turn without end. iPhone: Show on Map with the tab bar minimized (the Library or
///   the Song page scrolled down). iPad: the map opened on Wayside as its preview starts. A freeze shows as
///   a tap that takes over 20 seconds, or a snapshot that fails or takes over 10, so a frozen test takes 80
///   to 100 seconds to fail.
/// - The blank map: a jump to a song that isn't on the map, made while the map was off screen (iPhone),
///   left the new tree at opacity 0.
/// - The camera: the iPad's map placed beside the inspector took its position as it appeared and stayed at
///   the top of its range, with nothing to report, so the card sat 140pt low.
final class ShowOnMapTests: StarhopUITestCase {
    /// The map opened on Wayside while it plays, no Show on Map. On iPhone it's the control: the focus
    /// card is drawn, so the checks can tell a drawn card from an empty sky. On iPad it froze: the player's
    /// capsule raised the map's bottom inset about 100ms into the jump to Wayside, while the scroll view
    /// still owed the launch's placement.
    @MainActor
    func testMapOpenedOnWaysideWhilePlaying() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wayside", "-StarhopPlay", "Wayside")
        expectMap(app, path: "the map opened on Wayside") {
            // Nothing to tap: the map hops to Wayside as its preview starts, and fits 900ms later.
            pause(4)
        }
        if app.state == .runningForeground { waitForPlayer(app) }
    }

    /// iPhone, the Song page's Show on Map tile (pushed on the Library).
    @MainActor
    func testSongTileWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSection", "library", "-StarhopSong", "Wayside", "-StarhopPlay", "Wayside")
        waitForSong(app)
        waitForPlayer(app)
        expectMap(app, path: "the Song page's tile") {
            app.buttons["Show on Map"].firstMatch.tap()
        }
    }

    /// iPhone, the Library row's context menu.
    @MainActor
    func testRowMenuWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSection", "library", "-StarhopSearch", "Wayside", "-StarhopPlay", "Wayside")
        waitForLibrary(app)
        waitForPlayer(app)
        let row = waysideRow(app)
        waitFor(row, "Wayside's row", settle: 0.5)
        expectMap(app, path: "the row's context menu") {
            showOnMapFromMenu(app, row: row)
        }
    }

    /// iPhone, the Library row's leading swipe.
    @MainActor
    func testRowSwipeWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSection", "library", "-StarhopSearch", "Wayside", "-StarhopPlay", "Wayside")
        waitForLibrary(app)
        waitForPlayer(app)
        let row = waysideRow(app)
        waitFor(row, "Wayside's row", settle: 0.5)
        expectMap(app, path: "the row's leading swipe") {
            showOnMapFromSwipe(app, row: row)
        }
    }

    /// iPhone, the Song page scrolled down a little (to its sections, say), then its tile: the tab bar has
    /// minimized and the player sits inline beside it. It froze.
    @MainActor
    func testSongTileAfterScrollingWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSection", "library", "-StarhopSong", "Wayside", "-StarhopPlay", "Wayside")
        waitForSong(app)
        waitForPlayer(app)
        let tile = app.buttons["Show on Map"].firstMatch
        let start = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -120)))
        pause(1)
        logTabBar(app, "after scrolling the Song page")
        expectMap(app, path: "the Song page's tile, scrolled a little") {
            tile.tap()
        }
    }

    /// iPhone, the context menu of a row in a Library scrolled down (tab bar minimized). It froze.
    @MainActor
    func testRowMenuFromScrolledLibraryWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSection", "library", "-StarhopSort", "title", "-StarhopPlay", "Wayside")
        waitForLibrary(app)
        waitForPlayer(app)
        let row = scrollToWaysideRow(app)
        expectMap(app, path: "the scrolled Library's context menu") {
            showOnMapFromMenu(app, row: row)
        }
    }

    /// iPhone, the leading swipe of a row in a Library scrolled down (tab bar minimized). It froze.
    @MainActor
    func testRowSwipeFromScrolledLibraryWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSection", "library", "-StarhopSort", "title", "-StarhopPlay", "Wayside")
        waitForLibrary(app)
        waitForPlayer(app)
        let row = scrollToWaysideRow(app)
        expectMap(app, path: "the scrolled Library's leading swipe") {
            showOnMapFromSwipe(app, row: row)
        }
    }

    /// iPad in landscape, the inspector's Show on Map, from the Library. The detail column makes the Map
    /// screen anew when its section comes back, so the map is placed on Wayside rather than jumping there
    /// off screen, with the player's capsule already in place.
    @MainActor
    func testInspectorWhilePlaying() throws {
        try XCTSkipUnless(isPad, "the inspector is iPad's")
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wayside", "-StarhopPlay", "Wayside")
        waitForSong(app)
        waitForPlayer(app)
        expectMap(app, path: "the iPad inspector") {
            app.buttons["Show on Map"].firstMatch.tap()
        }
    }
}

@MainActor
private extension ShowOnMapTests {
    func launchOnPhone(_ arguments: String...) throws -> XCUIApplication {
        try XCTSkipIf(isPad, "these paths are iPhone's")
        return try launch(.nicks, arguments: arguments)
    }

    /// Wayside's row in the Library: its button reads the title, artists, key and tempo (the player bar's
    /// reads only "Wayside, Ninajirachi").
    func waysideRow(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Wayside, Ninajirachi, ")).firstMatch
    }

    /// Scrolls the Library (sorted by title) down until Wayside's row is on screen. The tab bar minimizes
    /// on the way, and the player goes inline beside it.
    func scrollToWaysideRow(_ app: XCUIApplication) -> XCUIElement {
        let row = waysideRow(app)
        for _ in 0..<8 where !(row.exists && row.isHittable) {
            app.collectionViews.firstMatch.swipeUp(velocity: .slow)
            pause(0.5)
        }
        waitFor(row, "Wayside's row after scrolling", settle: 0.5, timeout: 3)
        logTabBar(app, "after scrolling the Library")
        return row
    }

    /// Minimized, the tab bar shows only the selected tab, so the other one's button is gone.
    func logTabBar(_ app: XCUIApplication, _ when: String) {
        let expanded = app.buttons["Map"].firstMatch.exists && app.buttons["Library"].firstMatch.exists
        print("TAB BAR: \(expanded ? "expanded" : "minimized") \(when)")
    }

    func showOnMapFromMenu(_ app: XCUIApplication, row: XCUIElement) {
        row.press(forDuration: 1.2)
        let item = app.buttons["Show on Map"].firstMatch
        waitFor(item, "the row's context menu", settle: 0.5, timeout: 5)
        item.tap()
    }

    /// Far enough to show the action, short of a full swipe, then its button.
    func showOnMapFromSwipe(_ app: XCUIApplication, row: XCUIElement) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 110, dy: 0)))
        let action = app.buttons["Show on Map"].firstMatch
        waitFor(action, "the row's swipe action", settle: 0.5, timeout: 5)
        action.tap()
    }

    /// The player bar, with Wayside in it and its preview playing (or, if it can't stream here, loaded).
    func waitForPlayer(_ app: XCUIApplication) {
        waitFor(app.buttons["Wayside, Ninajirachi"].firstMatch, "the player bar with Wayside", settle: 0.5)
        let playing = app.buttons["Pause Preview"].firstMatch.waitForExistence(timeout: 10)
        print("PLAYER: Wayside \(playing ? "playing" : "loaded but not playing")")
    }

    /// Runs `action`, a Show on Map, and expects: the app idle again soon after the tap (a frozen app never
    /// is, and XCUITest gives up waiting after 60 seconds) and answering a snapshot within 10 seconds (on a
    /// frozen app a query fails the test outright, so this comes first); the map around Wayside within 5
    /// seconds; its focus card drawn (the card is in the accessibility tree even at opacity 0, so this
    /// reads its pixels), whole on screen and within 30pt of the middle between the bars; and the app
    /// answering a snapshot within 2 seconds, three times over three seconds.
    func expectMap(_ app: XCUIApplication, path: String, file: StaticString = #filePath, line: UInt = #line,
                   _ action: () -> Void) {
        var problems: [String] = []
        let started = Date()
        action()
        let tapTook = Date().timeIntervalSince(started)
        if tapTook > 20 {
            // Every query from here would wait out its own timeout on the frozen main thread.
            problems.append("the app froze: it never went idle after the tap (\(Self.seconds(tapTook)))")
        } else if let frozen = frozenSnapshot(app) {
            // A query on a frozen app fails the test outright after about two minutes; a snapshot
            // only throws.
            problems.append("the app froze: \(frozen)")
        } else {
            problems += mapProblems(app, started: started)
        }
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "after Show on Map from \(path)"
        shot.lifetime = .keepAlways
        add(shot)
        guard !problems.isEmpty else {
            print("SHOW ON MAP OK [\(path)]")
            return
        }
        if app.state != .notRunning { app.terminate() }
        print("SHOW ON MAP FAILED [\(path)] " + problems.joined(separator: "; "))
        XCTFail("Show on Map from \(path) while Wayside plays: " + problems.joined(separator: "; "), file: file, line: line)
    }

    /// Why the app counts as frozen, or nil: it stopped running, or a snapshot of it failed or took over
    /// 10 seconds.
    func frozenSnapshot(_ app: XCUIApplication) -> String? {
        guard app.state == .runningForeground else { return "the app stopped running (state \(app.state.rawValue))" }
        let asked = Date()
        let answered = (try? app.snapshot()) != nil
        let took = Date().timeIntervalSince(asked)
        print("SHOW ON MAP: a snapshot \(answered ? "came back" : "failed") in \(Self.seconds(took))")
        guard answered, took <= 10 else {
            return "a snapshot \(answered ? "took" : "failed after") \(Self.seconds(took))"
        }
        return nil
    }

    func mapProblems(_ app: XCUIApplication, started: Date) -> [String] {
        let map = element(app, label: "Map around Wayside")
        guard map.waitForExistence(timeout: 5) else {
            return ["no map around Wayside \(Self.seconds(Date().timeIntervalSince(started))) after the tap"]
        }
        // A jump's fade-in is over in under half a second.
        pause(1.5)
        var problems: [String] = []
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Wayside, Ninajirachi. ")).firstMatch
        if !card.exists {
            problems.append("no Wayside focus card on the map")
        } else {
            let frame = card.frame
            // The card's own screenshot: in landscape the screen's comes back in portrait pixels, so its
            // frame can't crop it.
            let image = card.screenshot().image
            let drawn = drawnShare(of: image)
            let attachment = XCTAttachment(image: image)
            attachment.name = "Wayside's focus card"
            attachment.lifetime = .keepAlways
            add(attachment)
            print("SHOW ON MAP: focus card \(NSCoder.string(for: frame)), image \(NSCoder.string(for: image.size)), \(Int(drawn * 100))% of it brighter than the sky")
            if drawn < 0.08 {
                problems.append("the map is blank: the focus card isn't drawn (\(Int(drawn * 100))% of its pixels brighter than the sky)")
            }
            let window = app.windows.firstMatch.frame
            if !window.contains(frame) {
                problems.append("the focus card \(NSCoder.string(for: frame)) isn't whole on screen \(NSCoder.string(for: window))")
            }
            // The camera: Wayside's tree is centred on its focus card (nothing before it, one song after),
            // so the card sits in the middle of what the bars leave, between the navigation bar and the
            // player. The iPad's map beside the inspector once stayed 140pt low, at the top of its range.
            let bar = app.navigationBars.firstMatch.frame
            let player = app.buttons["Wayside, Ninajirachi"].firstMatch.frame
            let middle = (bar.maxY + player.minY) / 2
            print("SHOW ON MAP: navigation bar \(NSCoder.string(for: bar)), player \(NSCoder.string(for: player)), card's middle \(frame.midY) against \(middle)")
            if bar.maxY > 0, player.minY > bar.maxY, player.maxY <= window.maxY, abs(frame.midY - middle) > 30 {
                problems.append("the camera is off: the focus card's middle is at \(frame.midY), the map's at \(middle)")
            }
        }
        for check in 1...3 {
            pause(1)
            let asked = Date()
            let running = app.state == .runningForeground
            let answered = running && (try? app.snapshot()) != nil
            let took = Date().timeIntervalSince(asked)
            if !running {
                problems.append("the app stopped running (state \(app.state.rawValue)) by check \(check)")
                break
            }
            if !answered || took > 2 {
                problems.append("the app froze: check \(check), a snapshot \(answered ? "took" : "failed after") \(Self.seconds(took))")
                break
            }
        }
        return problems
    }

    /// The share of `image`'s pixels brighter than the night sky: under 1% where only stars show, far more
    /// where a card's art and text are drawn.
    func drawnShare(of image: UIImage) -> Double {
        guard let crop = image.cgImage, crop.width > 0, crop.height > 0 else { return 0 }
        let width = crop.width, height = crop.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(crop, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return 0 }
        var bright = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let luma = 0.2126 * Double(pixels[i]) + 0.7152 * Double(pixels[i + 1]) + 0.0722 * Double(pixels[i + 2])
            if luma > 70 { bright += 1 }
        }
        return Double(bright) / Double(width * height)
    }

    static func seconds(_ interval: TimeInterval) -> String {
        String(format: "%.1fs", interval)
    }
}
