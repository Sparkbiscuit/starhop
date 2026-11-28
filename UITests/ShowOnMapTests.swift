import UIKit
import XCTest

/// Show in Star Map (was Show on Map), and the map coming back after its focus moved off screen: the
/// regression tests for TestFlight build 40, where Show on Map on Wayside while it played froze the whole iOS
/// app, which then crashed. Wayside has nothing before it and mixes into Dummo Loop; at launch the map is in
/// One Song on the chain start, brand new chanel$, so Wayside isn't on it and its tree jumps, while Wasted is
/// (after it), so Wasted's hops. Each test takes one path to the map, most with Wayside's preview playing
/// (muted), and expects the app to go idle after the tap. Show in Star Map lands in the sky (Links, from One
/// Song) with the song's star selected and its nameplate up, while the tree under it takes the focus; the
/// test then picks One Song and expects the tree around the song within 5 seconds with its focus card drawn,
/// whole on screen and where the camera puts it (in the middle of the map, or the tree centred around it),
/// and the app still answering.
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
/// - Off screen (iPhone): a jump made under the Library tab or a pushed Song page reaches a scroll view that
///   can't act. The camera holds it and asks again when the map is back (`MapScrollRequests`), and these
///   check the map is right when it is.
final class ShowOnMapTests: StarhopUITestCase {
    /// The map opened on Wayside while it plays, no Show in Star Map. On iPhone it's the control: the focus
    /// card is drawn, so the checks can tell a drawn card from an empty sky. On iPad it froze: the player's
    /// capsule raised the map's bottom inset about 100ms into the jump to Wayside, while the scroll view
    /// still owed the launch's placement.
    @MainActor
    func testMapOpenedOnWaysideWhilePlaying() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wayside", "-StarhopPlay", "Wayside")
        expectMap(app, after: "the map opened on Wayside while it plays") {
            // Nothing to tap: the map hops to Wayside as its preview starts, and fits 900ms later.
            pause(4)
        }
        if app.state == .runningForeground { waitForPlayer(app) }
    }

    /// iPhone, the Song page's Show in Star Map button (pushed on the Library).
    @MainActor
    func testSongTileWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSection", "library", "-StarhopSong", "Wayside", "-StarhopPlay", "Wayside")
        waitForSong(app)
        waitForPlayer(app)
        expectMap(app, viaSky: true, after: "Show in Star Map from the Song page's tile while Wayside plays") {
            app.buttons["Show in Star Map"].firstMatch.tap()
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
        expectMap(app, viaSky: true, after: "Show in Star Map from the row's context menu while Wayside plays") {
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
        expectMap(app, viaSky: true, after: "Show in Star Map from the row's leading swipe while Wayside plays") {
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
        let tile = app.buttons["Show in Star Map"].firstMatch
        let start = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -120)))
        pause(1)
        logTabBar(app, "after scrolling the Song page")
        expectMap(app, viaSky: true, after: "Show in Star Map from the Song page's tile, scrolled a little, while Wayside plays") {
            tile.tap()
        }
    }

    /// iPhone, the context menu of a row in a Library scrolled down (tab bar minimized). It froze.
    @MainActor
    func testRowMenuFromScrolledLibraryWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSection", "library", "-StarhopSort", "title", "-StarhopPlay", "Wayside")
        waitForLibrary(app)
        waitForPlayer(app)
        let row = scrollToRow(app, waysideRow(app))
        expectMap(app, viaSky: true, after: "Show in Star Map from the scrolled Library's context menu while Wayside plays") {
            showOnMapFromMenu(app, row: row)
        }
    }

    /// iPhone, the leading swipe of a row in a Library scrolled down (tab bar minimized). It froze.
    @MainActor
    func testRowSwipeFromScrolledLibraryWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSection", "library", "-StarhopSort", "title", "-StarhopPlay", "Wayside")
        waitForLibrary(app)
        waitForPlayer(app)
        let row = scrollToRow(app, waysideRow(app))
        expectMap(app, viaSky: true, after: "Show in Star Map from the scrolled Library's leading swipe while Wayside plays") {
            showOnMapFromSwipe(app, row: row)
        }
    }

    /// iPhone, the build 40 freeze as a hop: a Library scrolled down until the tab bar has minimized, while
    /// Wayside plays, and Show in Star Map on Wasted, which is on the map already, from its leading swipe. The map
    /// was seen first, so the focus moves under the Library and the map morphs to Wasted as it comes back.
    @MainActor
    func testHopFromScrolledLibraryWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSort", "title", "-StarhopPlay", "Wayside")
        waitFor(element(app, label: "Map around brand new chanel$"), "the map around brand new chanel$", settle: 1)
        waitForPlayer(app)
        app.buttons["Library"].firstMatch.tap()
        waitForLibrary(app)
        let row = scrollToRow(app, app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Wasted, Tiësto, Matthew Koma, ")).firstMatch)
        XCTAssertFalse(isTabBarExpanded(app), "the tab bar should have minimized as the Library scrolled down")
        expectMap(app, around: .wasted, viaSky: true, after: "a hop to Wasted from the scrolled Library's leading swipe while Wayside plays") {
            showOnMapFromSwipe(app, row: row)
        }
    }

    /// iPhone, the tile on a Song page pushed over the map (the Map tab), once the map has been placed: the
    /// focus moves while the page still covers the map, and the jump to Wayside is made as it pops.
    @MainActor
    func testSongPushedOnMapTab() throws {
        let app = try launchOnPhone("-StarhopSong", "Wayside", "-StarhopSongDelay", "3")
        waitFor(element(app, label: "Map around brand new chanel$"), "the map around brand new chanel$", settle: 0)
        waitForSong(app)
        expectMap(app, viaSky: true, after: "Show in Star Map from a Song page pushed on the Map tab") {
            app.buttons["Show in Star Map"].firstMatch.tap()
        }
    }

    /// The same while Wayside plays: the player sits under the page and stays as the map comes back.
    @MainActor
    func testSongPushedOnMapTabWhilePlaying() throws {
        let app = try launchOnPhone("-StarhopSong", "Wayside", "-StarhopSongDelay", "3", "-StarhopPlay", "Wayside")
        waitFor(element(app, label: "Map around brand new chanel$"), "the map around brand new chanel$", settle: 0)
        waitForSong(app)
        waitForPlayer(app)
        expectMap(app, viaSky: true, after: "Show in Star Map from a Song page pushed on the Map tab while Wayside plays") {
            app.buttons["Show in Star Map"].firstMatch.tap()
        }
    }

    /// iPhone, the focus moved while the Library tab was showing: the jump to Wayside reached a scroll view
    /// that wasn't on screen, and the map has to be right when its tab comes back.
    @MainActor
    func testBackToMapTabAfterFocusMovedUnderLibrary() throws {
        let app = try launchOnPhone("-StarhopHop", "Wayside", "-StarhopHopDelay", "\(Self.offScreenHop)")
        let shown = waitForFirstMap(app)
        pause(1)
        app.buttons["Library"].firstMatch.tap()
        waitForLibrary(app)
        waitPastOffScreenHop(since: shown)
        expectMap(app, after: "the Map tab again, after the focus moved under the Library") {
            app.buttons["Star Map"].firstMatch.tap()
        }
    }

    /// iPhone, the focus moved under a Song page pushed over the map: the map has to be right when the page
    /// pops.
    @MainActor
    func testBackFromSongAfterFocusMovedUnderIt() throws {
        let app = try launchOnPhone(
            "-StarhopSong", "Dummo", "-StarhopSongDelay", "2", "-StarhopHop", "Wayside", "-StarhopHopDelay", "\(Self.offScreenHop)"
        )
        let shown = waitForFirstMap(app)
        waitForSong(app)
        waitPastOffScreenHop(since: shown)
        expectMap(app, after: "back from a Song page, after the focus moved under it") {
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    /// iPad in landscape, the inspector's Show in Star Map, from the Library. The detail column makes the Map
    /// screen anew when its section comes back, so the map is placed on Wayside rather than jumping there
    /// off screen, with the player's capsule already in place.
    @MainActor
    func testInspectorWhilePlaying() throws {
        try XCTSkipUnless(isPad, "the inspector is iPad's")
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wayside", "-StarhopPlay", "Wayside")
        waitForSong(app)
        waitForPlayer(app)
        expectMap(app, viaSky: true, after: "Show in Star Map from the iPad inspector while Wayside plays") {
            app.buttons["Show in Star Map"].firstMatch.tap()
        }
    }
}

/// A song the map should end up around: the map's label reads "Map around <title>", and its focus card's
/// starts with `card`.
struct MapTarget {
    let title: String
    let card: String
    /// Where the camera puts the focus card: in the middle of the map (Wayside's tree is centred on its
    /// focus: nothing before it, one song after), or where the tree, centred, has it.
    let isCentred: Bool

    static let wayside = MapTarget(title: "Wayside", card: "Wayside, Ninajirachi. ", isCentred: true)
    /// brand new chanel$ before it, Ritual and then Saving Up after: the tree's middle is below the card.
    static let wasted = MapTarget(title: "Wasted", card: "Wasted, Tiësto, Matthew Koma. ", isCentred: false)
}

@MainActor
private extension ShowOnMapTests {
    /// How long after launch the off-screen tests move the focus (`-StarhopHopDelay`): time to see the map
    /// and leave it first.
    static let offScreenHop: TimeInterval = 8

    func launchOnPhone(_ arguments: String...) throws -> XCUIApplication {
        try XCTSkipIf(isPad, "these paths are iPhone's")
        return try launch(.nicks, arguments: arguments)
    }

    /// The map at launch, around the chain start: when it showed, which is about when the launch flags'
    /// clocks started (they run once the library is in).
    func waitForFirstMap(_ app: XCUIApplication) -> Date {
        waitFor(element(app, label: "Map around brand new chanel$"), "the map around brand new chanel$", settle: 0)
        return Date()
    }

    /// Waits until the off-screen focus change, `offScreenHop` seconds after `shown`, has been made and the
    /// camera has had time to give up on it (it once did, about 0.8 seconds in).
    func waitPastOffScreenHop(since shown: Date) {
        let left = Self.offScreenHop + 2.5 - Date().timeIntervalSince(shown)
        print("OFF SCREEN: waiting \(Self.seconds(max(left, 0))) for the focus to move")
        if left > 0 { pause(left) }
    }

    /// Wayside's row in the Library: its button reads the title, artists, key and tempo (the player bar's
    /// reads only "Wayside, Ninajirachi").
    func waysideRow(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Wayside, Ninajirachi, ")).firstMatch
    }

    /// Scrolls the Library (sorted by title) down until `row` is on screen. The tab bar minimizes on the
    /// way, and the player goes inline beside it.
    func scrollToRow(_ app: XCUIApplication, _ row: XCUIElement) -> XCUIElement {
        // Clear of the tab bar too: a row whose top 10pt peek out above the minimized bar counts as hittable,
        // and a swipe across its middle lands on the bar (Wasted, 2026-11-18, twice).
        let tabBar = app.tabBars.firstMatch
        func isClear() -> Bool {
            guard row.exists, row.isHittable else { return false }
            return !tabBar.exists || row.frame.maxY <= tabBar.frame.minY
        }
        for _ in 0..<8 where !isClear() {
            app.collectionViews.firstMatch.swipeUp(velocity: .slow)
            pause(0.5)
        }
        waitFor(row, "the row after scrolling", settle: 0.5, timeout: 3)
        logTabBar(app, "after scrolling the Library")
        return row
    }

    /// Minimized, the tab bar shows only the selected tab, so the other one's button is gone.
    func isTabBarExpanded(_ app: XCUIApplication) -> Bool {
        app.buttons["Star Map"].firstMatch.exists && app.buttons["Library"].firstMatch.exists
    }

    func logTabBar(_ app: XCUIApplication, _ when: String) {
        print("TAB BAR: \(isTabBarExpanded(app) ? "expanded" : "minimized") \(when)")
    }

    func showOnMapFromMenu(_ app: XCUIApplication, row: XCUIElement) {
        row.press(forDuration: 1.2)
        let item = app.buttons["Show in Star Map"].firstMatch
        waitFor(item, "the row's context menu", settle: 0.5, timeout: 5)
        item.tap()
    }

    /// Far enough to show the action, short of a full swipe, then its button.
    func showOnMapFromSwipe(_ app: XCUIApplication, row: XCUIElement) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 110, dy: 0)))
        let action = app.buttons["Show in Star Map"].firstMatch
        waitFor(action, "the row's swipe action", settle: 0.5, timeout: 5)
        action.tap()
    }

    /// The player bar with Wayside in it (every test that plays, plays Wayside).
    func playerBar(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["Wayside, Ninajirachi"].firstMatch
    }

    /// The player bar, with Wayside in it and its preview playing (or, if it can't stream here, loaded).
    func waitForPlayer(_ app: XCUIApplication) {
        waitFor(playerBar(app), "the player bar with Wayside", settle: 0.5)
        let playing = app.buttons["Pause Preview"].firstMatch.waitForExistence(timeout: 10)
        print("PLAYER: Wayside \(playing ? "playing" : "loaded but not playing")")
    }

    /// Runs `action` (a Show in Star Map, a tab or a back button) and expects: the app idle again soon after
    /// the tap (a frozen app never is, and XCUITest gives up waiting after 60 seconds) and answering a
    /// snapshot within 10 seconds (on a frozen app a query fails the test outright, so this comes first);
    /// `viaSky` (Show in Star Map): the sky with `target`'s nameplate up within 5 seconds, then One Song
    /// picked on the view control, and the same checks again; the map around `target` within 5 seconds; its
    /// focus card drawn (the card is in the accessibility tree even at opacity 0, so this reads its pixels),
    /// whole on screen and where the camera puts it, within 30pt; and the app answering a snapshot within 2
    /// seconds, three times over three seconds.
    func expectMap(_ app: XCUIApplication, around target: MapTarget = .wayside, viaSky: Bool = false, after what: String,
                   file: StaticString = #filePath, line: UInt = #line, _ action: () -> Void) {
        var problems: [String] = []
        var started = Date()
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
            if viaSky {
                problems += skyProblems(app, around: target, started: started)
                let sky = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                sky.name = "the sky after \(what)"
                sky.lifetime = .keepAlways
                add(sky)
                started = Date()
                showView(app, "One Song")
                if let frozen = frozenSnapshot(app) { problems.append("the app froze after One Song: \(frozen)") }
            }
            problems += mapProblems(app, around: target, started: started)
        }
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "the map after \(what)"
        shot.lifetime = .keepAlways
        add(shot)
        guard !problems.isEmpty else {
            print("SHOW ON MAP OK [\(what)]")
            return
        }
        if app.state != .notRunning { app.terminate() }
        print("SHOW ON MAP FAILED [\(what)] " + problems.joined(separator: "; "))
        XCTFail("The map after \(what): " + problems.joined(separator: "; "), file: file, line: line)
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

    /// Show in Star Map's landing: the sky, with `target`'s star selected and its nameplate up (its label
    /// starts as the focus card's does), and Path From Here on it.
    func skyProblems(_ app: XCUIApplication, around target: MapTarget, started: Date) -> [String] {
        let nameplate = app.buttons.matching(identifier: "starMap.nameplate").firstMatch
        guard nameplate.waitForExistence(timeout: 5) else {
            return ["no nameplate in the sky \(Self.seconds(Date().timeIntervalSince(started))) after the tap"]
        }
        pause(1)
        var problems: [String] = []
        if !nameplate.label.hasPrefix(target.card) {
            problems.append("the sky's nameplate is \(nameplate.label.prefix(40)), not \(target.title)")
        }
        if !app.buttons.matching(identifier: "starMap.pathFromHere").firstMatch.exists {
            problems.append("no Path From Here on the nameplate")
        }
        if !viewControl(app).buttons["Links"].isSelected {
            problems.append("Show in Star Map from One Song should land in Links")
        }
        print("SHOW IN STAR MAP: nameplate \(NSCoder.string(for: nameplate.frame)) \(nameplate.label.prefix(40))")
        return problems
    }

    func mapProblems(_ app: XCUIApplication, around target: MapTarget, started: Date) -> [String] {
        let map = element(app, label: "Map around \(target.title)")
        guard map.waitForExistence(timeout: 5) else {
            return ["no map around \(target.title) \(Self.seconds(Date().timeIntervalSince(started))) after the tap"]
        }
        // A jump's fade-in is over in under half a second, a hop's lines in under one.
        pause(1.5)
        var problems: [String] = []
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", target.card)).firstMatch
        if !card.exists {
            problems.append("no \(target.title) focus card on the map")
        } else {
            let frame = card.frame
            // The card's own screenshot: in landscape the screen's comes back in portrait pixels, so its
            // frame can't crop it.
            let image = card.screenshot().image
            let drawn = drawnShare(of: image)
            let attachment = XCTAttachment(image: image)
            attachment.name = "\(target.title)'s focus card"
            attachment.lifetime = .keepAlways
            add(attachment)
            print("SHOW ON MAP: focus card \(NSCoder.string(for: frame)), image \(NSCoder.string(for: image.size)), \(Int(drawn * 100))% of it brighter than the sky")
            if drawn < 0.05 {
                problems.append("the map is blank: the focus card isn't drawn (\(Int(drawn * 100))% of its pixels brighter than the sky)")
            }
            let window = app.windows.firstMatch.frame
            if !window.contains(frame) {
                problems.append("the focus card \(NSCoder.string(for: frame)) isn't whole on screen \(NSCoder.string(for: window))")
            }
            if let off = cameraProblem(app, target: target, card: frame, window: window) { problems.append(off) }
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

    /// The camera: the focus card where it should be in what the bars leave, between the navigation bar and
    /// the player (or, with nothing loaded, the tab bar). The iPad's map beside the inspector once stayed
    /// 140pt low, at the top of its range; off screen, a jump once had nothing to make it right but luck.
    func cameraProblem(_ app: XCUIApplication, target: MapTarget, card: CGRect, window: CGRect) -> String? {
        let bar = app.navigationBars.firstMatch.frame
        let player = playerBar(app)
        let tabBar = app.tabBars.firstMatch
        let bottom: CGFloat
        if player.exists, player.frame.maxY <= window.maxY {
            bottom = player.frame.minY
        } else if tabBar.exists {
            bottom = tabBar.frame.minY
        } else {
            bottom = 0
        }
        let middle = (bar.maxY + bottom) / 2
        let expected = target.isCentred ? middle : middle + treeOffset(app, around: target, card: card)
        print("SHOW ON MAP: navigation bar \(NSCoder.string(for: bar)), player \(player.exists ? NSCoder.string(for: player.frame) : "none"), tab bar \(tabBar.exists ? NSCoder.string(for: tabBar.frame) : "none"), card's middle \(card.midY) against \(expected) (the map's middle \(middle))")
        guard bar.maxY > 0, bottom > bar.maxY else {
            return "the camera wasn't checked: no bars to measure the map's middle from (navigation bar \(NSCoder.string(for: bar)), bottom \(bottom))"
        }
        guard abs(card.midY - expected) <= 30 else {
            return "the camera is off: the focus card's middle is at \(card.midY), it should be at \(expected)"
        }
        return nil
    }

    /// How far the focus card sits from the middle of its tree, centred: the tree is every card on the map.
    func treeOffset(_ app: XCUIApplication, around target: MapTarget, card: CGRect) -> CGFloat {
        guard let screen = try? screen(app), let map = screen.map else { return 0 }
        let cards = screen.elements.filter { $0.type == .button && $0.isInside(map) }
        let tree = cards.map(\.frame).reduce(card) { $0.union($1) }
        for element in cards {
            print("SHOW ON MAP: card \(NSCoder.string(for: element.frame)) \(element.label.prefix(40))")
        }
        print("SHOW ON MAP: the tree \(NSCoder.string(for: tree)), \(cards.count) cards")
        return card.midY - tree.midY
    }

    /// The share of `image`'s pixels brighter than the night sky: under 1% where only stars show, 10% or
    /// more where a card's art and text are drawn (Wasted's dark cover gives about 10%, Wayside's 35%).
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
