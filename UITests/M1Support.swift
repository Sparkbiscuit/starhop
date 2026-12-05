import UIKit
import UniformTypeIdentifiers
import XCTest

/// What the M1 screens' tests share (SmokeTests, EditingTests, GateShots): finding things by the accessibility
/// identifiers the app sets, the picker and the rating star, the hardware keyboard on iPad, whole-map checks, and
/// attaching a full-screen shot. Identifiers are listed in UITests/README.md.
@MainActor
extension StarhopUITestCase {
    /// "phone" or "ipad": the prefix of every gate shot's name.
    var deviceName: String { isPad ? "ipad" : "phone" }

    /// A line in the log with the clock (seconds within the last 1000), to find where a slow test spends its time.
    func mark(_ step: String) {
        print("STEP \(String(format: "%7.1f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))) \(step)")
    }

    // MARK: - Finding

    /// The element, of any type, with this accessibility identifier.
    func byID(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Whether the set page's Edit is in its bar: the iPad's, and an iPhone's on iOS 27 at the default size. On an
    /// iPhone on iOS 26 it's in the title's menu at every size, so Booth keeps the bar (the AD's call, 2026-12-05), and
    /// above the default size on any iPhone.
    var setEditIsInTheBar: Bool {
        if isPad { return true }
        if #available(iOS 27, *) { return true }
        return false
    }

    /// Edit on the set page: in the bar where it's there, else the title's menu (`set.edit.menu`), whose title
    /// button's label holds `title`. After it, Done (`set.edit`) is in the bar.
    func tapSetEdit(_ app: XCUIApplication, title: String, file: StaticString = #filePath, line: UInt = #line) {
        let inBar = app.navigationBars.buttons["set.edit"]
        if inBar.waitForExistence(timeout: 3) {
            inBar.tap()
            return
        }
        let menu = app.navigationBars.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "Edit, or the title's menu holding it", file: file, line: line)
        menu.tap()
        let item = app.buttons.matching(NSPredicate(format: "identifier == 'set.edit.menu' OR label == 'Edit'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Edit in the title's menu", file: file, line: line)
        item.tap()
    }

    /// The set page's song lines. Each is one button (`set.row.<itemID>`; it was one element that wasn't a button
    /// until the 1.1 VoiceOver walk); asking for that type is much cheaper than for any type, which on the iPad's
    /// set page, with its chart and every line's parts in the tree, took a minute a query.
    func setRows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "set.row."))
    }

    /// The first element, of any type, whose identifier starts with `prefix`.
    func byIDPrefix(_ app: XCUIApplication, _ prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    /// Every element, of any type, whose identifier starts with `prefix`: the rows of a set, of the Sets list
    /// and of Ideas.
    func elements(_ app: XCUIApplication, withIDPrefix prefix: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
    }

    /// A song's row in the Song Picker, found by its title: the row's label reads "Title, Artists. Key. ...".
    func pickerRow(_ app: XCUIApplication, titled title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "picker.row.", title + ", "))
            .firstMatch
    }

    /// A transition's row on a Song page: "Title, Artists. Key. BPM. ..." (the Library's rows have a comma
    /// where this one has the full stop after the artists). Try Next's suggestions read the same way and
    /// aren't transitions, so they're left out: this is Mixes Into's and Comes From's rows only.
    func transitionRow(_ app: XCUIApplication, titled title: String, artists: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT (identifier BEGINSWITH %@)",
                                         "\(title), \(artists). ", "song.tryNext.")).firstMatch
    }

    /// The Song Picker's rows, top to bottom as far as they're listed.
    func pickerRows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "picker.row."))
    }

    /// Taps the Song Picker's own search field. "picker.search" is the list's identifier, not the field's, and
    /// on iPad the Library's search field is still in the tree behind the sheet, so the field is the one that
    /// lies inside the picker's frame.
    func tapPickerSearchField(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let list = byID(app, "picker.search")
        guard let screen = try? screen(app),
              let field = screen.elements.first(where: { $0.type == .searchField && list.frame.contains($0.frame) }) else {
            return XCTFail("the picker's search field isn't on screen", file: file, line: line)
        }
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: field.frame.midX, dy: field.frame.midY)).tap()
        pause(0.8)
    }

    /// Whether the Song Picker is up.
    func isPickerUp(_ app: XCUIApplication) -> Bool {
        byID(app, "picker.search").exists
    }

    // MARK: - Keyboard

    /// The simulator takes XCUITest's first key event as a keyboard being plugged in and drops it, so a lone
    /// Shift goes first (KeyboardTests does the same).
    func connectHardwareKeyboard(_ app: XCUIApplication) {
        app.typeKey(XCUIKeyboardKey.shift.rawValue, modifierFlags: [])
        pause(0.5)
    }

    /// As `connectHardwareKeyboard`, with two Shifts a second apart: ⌘O and the arrow keys were still lost now and
    /// then right after one (2026-11-18, iPad, two class runs in four), with the launch busier than it was.
    /// KeyboardTests and SampleSkyTests (⌘2 and ⌘5 between places) use it.
    func connectKeyboard(_ app: XCUIApplication) {
        app.typeKey(XCUIKeyboardKey.shift.rawValue, modifierFlags: [])
        pause(0.5)
        app.typeKey(XCUIKeyboardKey.shift.rawValue, modifierFlags: [])
        pause(1)
    }

    /// ⌘Z, and ⇧⌘Z for redo, as a hardware keyboard sends them to the window's undo manager.
    func undoWithKeyboard(_ app: XCUIApplication, redo: Bool = false) {
        app.typeKey("z", modifierFlags: redo ? [.command, .shift] : .command)
        pause(1.2)
    }

    // MARK: - The transition editor

    /// The rating star's value: "Rated 3 of 5" or "Not rated".
    func ratingValue(_ app: XCUIApplication) -> String? {
        byID(app, "transition.ratingStar").value as? String
    }

    /// Taps a sector of the rating star, clockwise from the top. In a Form row the star is the row's
    /// only accessibility element, so the element reports the whole row's frame, not the star's 88 pt
    /// target. Either way the star's centre sits about 45 pt in from the frame's leading edge (the
    /// row's 20 pt inset plus half the 50 pt star) and level with its middle, so the tap aims from
    /// there, 28 pt out: past the point's tip and inside the target.
    func tapRatingPoint(_ number: Int, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let star = byID(app, "transition.ratingStar")
        if !(star.exists && star.isHittable) {
            scrollEditor(app, to: "transition.ratingStar", file: file, line: line)
        }
        XCTAssertTrue(star.waitForExistence(timeout: 10), "the rating star never showed", file: file, line: line)
        let angle = -Double.pi / 2 + Double(number - 1) * 2 * .pi / 5
        let centre = star.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .withOffset(CGVector(dx: 45, dy: 0))
        centre.withOffset(CGVector(dx: 28 * cos(angle), dy: 28 * sin(angle))).tap()
        pause(0.8)
    }

    /// The transition editor on screen: the sheet on iPhone, the inspector on iPad.
    func waitForTransitionEditor(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(byID(app, "transition.editor"), "the transition editor", file: file, line: line)
    }

    /// The editor's form is longer than the sheet or the inspector (the notes and Delete Transition sit below
    /// the fold, where the form doesn't list them): drags it up from its scroll bar's edge until the element
    /// with this identifier is on screen, and returns it.
    @discardableResult
    func scrollEditor(_ app: XCUIApplication, to identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let target = byID(app, identifier)
        let editor = byID(app, "transition.editor")
        // Whole inside the form, not just touching it: a row half under the sheet's bottom edge is "hittable"
        // but its middle isn't where a tap would land.
        func isOnScreen() -> Bool {
            target.exists && target.isHittable && editor.frame.contains(target.frame)
        }
        for _ in 0..<8 where !isOnScreen() {
            editor.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.45))
                .press(forDuration: 0.05, thenDragTo: editor.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.2)))
            pause(0.6)
        }
        XCTAssertTrue(isOnScreen(), "\(identifier) never came on screen as the editor scrolled", file: file, line: line)
        return target
    }

    /// Back to the top of the editor's form.
    func scrollEditorToTop(_ app: XCUIApplication) {
        // Dragged on the window, not the form: at accessibility sizes the form's own element isn't in the
        // tree right after a menu closes.
        let window = app.windows.firstMatch
        for _ in 0..<5 {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.25))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.75)))
            pause(0.4)
        }
    }

    /// A rating of 3, the favorite star, and Blend from the technique menu: the state the gate's editor shots have.
    func rateStarAndBlend(_ app: XCUIApplication) {
        byID(app, "transition.star").tap()
        pause(0.6)
        XCTAssertTrue(isStarOn(app), "the star")
        tapRatingPoint(3, in: app)
        XCTAssertEqual(ratingValue(app), "Rated 3 of 5")
        scrollEditor(app, to: "transition.technique").tap()
        let blend = app.buttons["Blend"].firstMatch
        if blend.waitForExistence(timeout: 5) {
            blend.tap()
            pause(0.8)
        } else {
            // Keep the shots coming, and say what the tap did.
            attachShot("technique-menu-missing")
            continueAfterFailure = true
            XCTFail("Blend never showed in the technique menu")
            continueAfterFailure = false
        }
    }

    /// The set page's one Add: the gold "Add Songs…" row under the last song (the toolbar's + went in
    /// usability-2, 6). Drags the page up until the row is on screen, clear of the tab bar, and taps it.
    func tapAddSongsRow(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let row = byID(app, "set.add.row")
        let window = app.windows.firstMatch
        let tabBar = app.tabBars.firstMatch
        func isOnScreen() -> Bool {
            guard row.exists, row.isHittable else { return false }
            let bottom = tabBar.exists ? tabBar.frame.minY : window.frame.maxY
            return row.frame.minY >= window.frame.minY + 100 && row.frame.maxY <= bottom - 8
        }
        for _ in 0..<12 where !isOnScreen() {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.7))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.45)))
            pause(0.5)
        }
        XCTAssertTrue(isOnScreen(), "the set page's Add Songs… row never came on screen", file: file, line: line)
        row.tap()
    }

    /// From the set page: Add Songs…, Cops & Robbers (no transition leads to it from Saving Up), Done.
    func addCopsAndRobbersToTheSet(_ app: XCUIApplication) {
        tapAddSongsRow(app)
        waitFor(byID(app, "picker.search"), "the Add Songs picker", settle: 1.5)
        let cops = pickerRow(app, titled: "Cops & Robbers")
        waitFor(cops, "Cops & Robbers in the picker", settle: 0.4)
        cops.tap()
        pause(0.8)
        app.buttons["Done"].firstMatch.tap()
        // Not counted: at accessibility sizes the list draws only the rows it shows.
        waitFor(setRows(app).firstMatch, "the set page after Done", settle: 1.5)
        scrollSetPageToTop(app)
    }

    /// Back to the top of the set page, its flow chart under the bar, as it was when Add Songs was in the bar
    /// and the page never scrolled to reach it. At accessibility sizes the row is screens down the page.
    func scrollSetPageToTop(_ app: XCUIApplication) {
        let flow = byID(app, "set.flow")
        let window = app.windows.firstMatch
        for _ in 0..<14 where !(flow.exists && flow.isHittable && flow.frame.minY >= window.frame.minY + 60) {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.3))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.75)))
            pause(0.4)
        }
        pause(0.6)
    }

    /// Whether the transition's star is on: it's a toggle, whose value is "1" when it's on.
    func isStarOn(_ app: XCUIApplication) -> Bool {
        (byID(app, "transition.star").value as? String) == "1"
    }

    /// The status the editor shows: the selected segment of "transition.status" (Idea, Heard, Tested, Played).
    func statusSelected(_ app: XCUIApplication) -> String? {
        ["Idea", "Heard", "Tested", "Played"].first { byID(app, "transition.status").buttons[$0].isSelected }
    }

    // MARK: - Whole-map checks

    /// The share of `image`'s pixels brighter than the night sky: under 1% where only stars show, 10% or more
    /// where a card's art and text are drawn.
    func brightShare(of image: UIImage) -> Double {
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

    /// What's wrong with the map around `title`, or nothing: the map is there, its focus card is drawn (read
    /// from its pixels: the card is in the accessibility tree even at opacity 0) and whole on screen, and at
    /// least `minimumCards` cards are on it, each drawn inside the window. A card is a button inside the
    /// map's element.
    func mapShortfalls(_ app: XCUIApplication, around title: String, focusCard: String, minimumCards: Int) throws -> [String] {
        var problems: [String] = []
        let map = element(app, label: "Map around \(title)")
        guard map.waitForExistence(timeout: 8) else { return ["no map around \(title)"] }
        pause(1.5)
        let screen = try screen(app)
        let window = screen.window
        guard let canvas = screen.map else { return ["no map around \(title) in the snapshot"] }
        let cards = screen.elements.filter { $0.type == .button && $0.isInside(canvas) }
        if cards.count < minimumCards {
            problems.append("only \(cards.count) cards on the map, expected at least \(minimumCards)")
        }
        let focus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", focusCard)).firstMatch
        if !focus.exists {
            problems.append("no \(title) focus card")
        } else {
            let frame = focus.frame
            let share = brightShare(of: focus.screenshot().image)
            if share < 0.05 {
                problems.append("the map is blank: \(title)'s focus card isn't drawn (\(Int(share * 100))% of its pixels brighter than the sky)")
            }
            if !window.contains(frame) {
                problems.append("\(title)'s focus card \(NSCoder.string(for: frame)) isn't whole on screen \(NSCoder.string(for: window))")
            }
        }
        return problems
    }

    /// The app answers: it's running and a snapshot comes back within `limit` seconds, `times` times over.
    func appAnswers(_ app: XCUIApplication, times: Int = 3, limit: TimeInterval = 2) -> String? {
        for check in 1...times {
            pause(1)
            guard app.state == .runningForeground else { return "the app stopped running (state \(app.state.rawValue)) by check \(check)" }
            let asked = Date()
            let answered = (try? app.snapshot()) != nil
            let took = Date().timeIntervalSince(asked)
            if !answered || took > limit {
                return "the app froze: check \(check), a snapshot \(answered ? "took" : "failed after") \(String(format: "%.1fs", took))"
            }
        }
        return nil
    }

    // MARK: - Whole names

    /// The long-names library's titles and credits (UITests/Fixtures/long-names-library.json): the audit's two long
    /// titles, 37 and 34 characters, and long credits of three artists joined with " & ".
    enum LongNames {
        static let glasshouse = "Glasshouse Summer Anthem (Club Edit)"
        static let glasshouseArtists = "Wren & Mica & The Harbour Lights Collective"
        static let tidewater = "Tidewater (Extended Night Version)"
        static let tidewaterArtists = "Juno Ardell & Sable Coast & Marlowe Rey"
        /// Velvet Static's credit: one line ending in "…" below accessibility sizes, and more than two lines in a
        /// phone's row at them, so it's left out there.
        static let crowd = "Pier Nine, Glass Harbor, Wren & Mica, Juno Ardell, Sable Coast, Marlowe Rey & The Harbour Lights Collective"
    }

    /// The sizes the long-names gate is shot at: the phone at the default size, AX1 and AX3, the iPad at the default
    /// size and AX1 (docs/design/whole-names.md, the re-gate and N8).
    var longNamesSizes: [TextSize] {
        isPad ? [.standard, .ax1] : [.standard, .ax1, .ax3]
    }

    /// Each name read whole: an element of the app's own reads it in full, in its label or its value, and lies inside
    /// the window; and none reads it cut, a start of it followed by "…". Below accessibility sizes a row draws a long
    /// name on one line ending in "…" (N8) and VoiceOver still reads it whole; at them the row draws it whole
    /// (docs/design/whole-names.md, N8). The shots are the look and this is the floor.
    func assertNamesRead(_ app: XCUIApplication, _ names: [String], on what: String,
                         file: StaticString = #filePath, line: UInt = #line) throws {
        let screen = try screen(app)
        let window = screen.window.insetBy(dx: -0.5, dy: -0.5)
        let own = screen.elements.filter { !$0.isSystemChrome }
        for name in names {
            let holders = own.filter { $0.label.contains(name) || $0.value.contains(name) }
            XCTAssertFalse(holders.isEmpty, "\(what): nothing reads “\(name)” whole", file: file, line: line)
            XCTAssertTrue(holders.contains { window.contains($0.frame) },
                          "\(what): “\(name)” isn't inside the window \(screen.window): \(holders.map(\.frame))", file: file, line: line)
            let cuts = (4..<name.count).map { String(name.prefix($0)) + "…" }
            let cut = own.filter { element in cuts.contains { element.label.contains($0) || element.value.contains($0) } }
            XCTAssertTrue(cut.isEmpty, "\(what): “\(name)” reads cut: \(cut.map(\.label))", file: file, line: line)
        }
    }

    /// One line a name, below accessibility sizes (N8): a long title or credit doesn't grow its row. `rows` are
    /// (what, element) pairs, the first a row built alike with short names; none of the others is taller than it, to
    /// within a point. (It may be a point or two shorter: an idea's bulb stands a little taller than its line.)
    func assertRowsDontGrow(_ rows: [(String, XCUIElement)], on what: String,
                            file: StaticString = #filePath, line: UInt = #line) {
        guard let (shortName, short) = rows.first else { return }
        XCTAssertTrue(short.exists, "\(what): \(shortName)'s row", file: file, line: line)
        for (name, row) in rows.dropFirst() {
            XCTAssertTrue(row.exists, "\(what): \(name)'s row", file: file, line: line)
            guard short.exists, row.exists else { continue }
            XCTAssertLessThanOrEqual(row.frame.height, short.frame.height + 1,
                                     "\(what): \(name)'s row \(row.frame) no taller than \(shortName)'s \(short.frame), its names one line each",
                                     file: file, line: line)
        }
    }

    /// Drags the page up (on iPad, in the element's own column) until `element` is whole on screen.
    func scrollIntoView(_ app: XCUIApplication, _ element: XCUIElement, _ what: String,
                        file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(what) never showed", file: file, line: line)
        let window = app.windows.firstMatch.frame
        for _ in 0..<8 where !(element.isHittable && window.contains(element.frame) && element.frame.maxY < window.maxY - 90) {
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: element.frame.midX, dy: window.height * 0.7))
            start.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: element.frame.midX, dy: window.height * 0.4)))
            pause(0.6)
        }
        XCTAssertTrue(element.isHittable, "\(what) on screen", file: file, line: line)
    }

    // MARK: - Shots

    /// Attaches the whole screen, upright, as "<device>-<name>" (XCTAttachment, kept always), after a moment
    /// for whatever just moved to settle. Tools/uitests/extract-shots.sh pulls them out of the result bundle.
    func attachShot(_ name: String, settle: TimeInterval = 1.2) {
        pause(settle)
        let shot = XCUIScreen.main.screenshot().image
        // In landscape the bitmap is portrait with an orientation flag; drawing it applies the flag.
        let format = UIGraphicsImageRendererFormat()
        format.scale = shot.scale
        let upright = UIGraphicsImageRenderer(size: shot.size, format: format).image { _ in shot.draw(at: .zero) }
        let attachment = XCTAttachment(data: upright.pngData() ?? Data(), uniformTypeIdentifier: UTType.png.identifier)
        attachment.name = "\(deviceName)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
        print("SHOT \(deviceName)-\(name) \(Int(shot.size.width))x\(Int(shot.size.height))")
    }
}
