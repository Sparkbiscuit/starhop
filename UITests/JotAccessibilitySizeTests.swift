import SwiftUI
import UIKit
import XCTest

/// Jot at accessibility sizes (docs/design/art-gaps.md, "Jot keeps what you type and what it finds in view"; 1.1.1),
/// on the demo library the gate's 1.1 twins were shot on, on starhop-phone and starhop-ipad. At every size the
/// sheet's height above the keyboard is claimed in this order: the field being typed in (or listening) keeps its
/// block in view, its label, line and footnote; whenever there are results, their header and the first result whole,
/// and the top of the next; then the rest of the fields, only whole: where they don't fit beside the results, their
/// window is the block alone (the gate, 2026-12-03). Each frame is the gate's (`attachShot`, "<device>-jot-ax-…"),
/// and each is checked for the gate's pass condition. Large is checked against 1.1's own frames.
final class JotAccessibilitySizeTests: StarhopUITestCase {
    /// What Jot shows as it opens.
    enum State: String {
        /// Recently Added, From focused and empty.
        case open
        /// "Gol" typed in From.
        case typed
        /// "Glasshouse > Go": Glasshouse picked in From, "Go" typed in Into.
        case into
        /// Listen in From with the microphone refused: "Starhop can't listen without the microphone." and Open
        /// Settings under From, Recently Added under them (ListenTests.testDenied's frame).
        case denied

        var jot: String {
            switch self {
            case .open, .denied: "open"
            case .typed: "Gol"
            case .into: "Glasshouse > Go"
            }
        }

        /// The field being typed in.
        var field: String { self == .into ? "jot.into" : "jot.from" }

        /// The results' header, where one shows.
        var header: String? {
            switch self {
            case .open, .denied: "Recently Added"
            case .typed, .into: nil
            }
        }
    }

    // MARK: - The gate's frames

    /// iPhone with the keyboard up: AX5 open, typing in From and typing in Into, and AX3 typing in Into. At AX5 the
    /// first result may run under the keyboard, its title and artist above it (the gate's ruling, 2026-12-03).
    /// iPad in landscape: AX3 and AX5, each open, typing in From and typing in Into, with the top of the next result.
    @MainActor
    func testAccessibilitySizes() throws {
        if isPad {
            for size in [TextSize.ax3, .ax5] {
                for state in [State.open, .typed, .into] {
                    try check(state, size, portrait: false, peek: true)
                }
            }
        } else {
            for state in [State.open, .typed, .into] {
                try check(state, .ax5, peek: false)
            }
            try check(.into, .ax3, peek: true)
        }
    }

    /// iPad upright: AX3 and AX5, each open, typing in From and typing in Into.
    @MainActor
    func testAccessibilitySizesUpright() throws {
        guard isPad else { return }
        for size in [TextSize.ax3, .ax5] {
            for state in [State.open, .typed, .into] {
                try check(state, size, portrait: true, peek: true)
            }
        }
    }

    /// The microphone refused at AX5, in landscape on the iPad: From's block with its footnote and Open Settings, and
    /// the results under it. 1.1 left the results 0pt here, the header past the sheet's edge. The block wins over the
    /// results' floor: on the phone the results get what's left, which is little.
    @MainActor
    func testMicrophoneRefusedAtLargestText() throws {
        try check(.denied, .ax5, portrait: false, peek: !isPad ? false : true)
    }

    /// Large, as 1.1 had it: typing in From and in Into (and on the iPad in landscape, the microphone refused), each
    /// field, the results list and its first result in the same place to half a point. 1.1's frames are from this
    /// file's measurement on b02d769e (the 1.1 candidate's Jot).
    @MainActor
    func testLargeUnchanged() throws {
        let expected = isPad ? Self.padLarge : Self.phoneLarge
        for (name, then) in expected.sorted(by: { $0.key < $1.key }) {
            let parts = name.split(separator: "-")
            let portrait = parts[0] == "port"
            guard let state = State(rawValue: String(parts[1])) else { continue }
            let app = try openJot(state, .standard, portrait: portrait)
            let found = try frames(in: app, state)
            print("LARGE \(deviceName) \(name) \(found.map { "\($0.key)=\(describe($0.value))" }.sorted().joined(separator: " "))")
            for (what, frame) in then {
                guard let now = found[what] else {
                    XCTFail("\(what) not found (\(name) at Large)")
                    continue
                }
                for (a, b) in [(now.minX, frame.minX), (now.minY, frame.minY), (now.width, frame.width), (now.height, frame.height)] {
                    XCTAssertEqual(a, b, accuracy: 0.5, "\(what) at Large (\(name)): \(describe(now)), 1.1 had \(describe(frame))")
                }
            }
            attachShot("jot-ax-\(parts[0])-large-\(state.rawValue)", settle: 0.2)
            app.terminate()
        }
    }

    /// 1.1's frames at Large ("<port|land>-<state>": element: frame), measured on starhop-phone (iPhone 17 Pro, iOS
    /// 26.5) and starhop-ipad (iPad 11", iPadOS 26.5) with the demo library.
    static let phoneLarge: [String: [String: CGRect]] = [
        "port-open": [
            "field": CGRect(x: 98, y: 156.333, width: 244, height: 22), "line": CGRect(x: 98, y: 146.667, width: 300, height: 44),
            "list": CGRect(x: 0, y: 318, width: 402, height: 556), "header": CGRect(x: 0, y: 340, width: 402, height: 34),
            "row0": CGRect(x: 0, y: 374, width: 402, height: 60),
        ],
        "port-typed": [
            "field": CGRect(x: 98, y: 156.333, width: 244, height: 22), "line": CGRect(x: 98, y: 146.667, width: 300, height: 44),
            "list": CGRect(x: 0, y: 292.333, width: 402, height: 581.667), "row0": CGRect(x: 0, y: 292.333, width: 402, height: 60),
        ],
        "port-into": [
            "field": CGRect(x: 98, y: 240.333, width: 244, height: 22), "line": CGRect(x: 98, y: 230.667, width: 300, height: 44),
            "list": CGRect(x: 0, y: 292.333, width: 402, height: 581.667), "row0": CGRect(x: 0, y: 292.333, width: 402, height: 66),
        ],
    ]
    static let padLarge: [String: [String: CGRect]] = [
        "land-open": [
            "field": CGRect(x: 413, y: 139, width: 422, height: 22), "line": CGRect(x: 413, y: 129, width: 478, height: 44),
            "list": CGRect(x: 315, y: 301, width: 580, height: 399.5), "header": CGRect(x: 315, y: 323, width: 580, height: 34),
            "row0": CGRect(x: 315, y: 357, width: 580, height: 60),
        ],
        "land-typed": [
            "field": CGRect(x: 413, y: 139, width: 422, height: 22), "line": CGRect(x: 413, y: 129, width: 478, height: 44),
            "list": CGRect(x: 315, y: 275, width: 580, height: 425.5), "row0": CGRect(x: 315, y: 275, width: 580, height: 60),
        ],
        "land-into": [
            "field": CGRect(x: 413, y: 223, width: 422, height: 22), "line": CGRect(x: 413, y: 213, width: 478, height: 44),
            "list": CGRect(x: 315, y: 275, width: 580, height: 425.5), "row0": CGRect(x: 315, y: 275, width: 580, height: 66.5),
        ],
        // ListenTests.testDenied's frame: the results list 335.5pt high.
        "land-denied": [
            "field": CGRect(x: 413, y: 139, width: 422, height: 22), "line": CGRect(x: 413, y: 129, width: 478, height: 44),
            "list": CGRect(x: 315, y: 365, width: 580, height: 335.5), "header": CGRect(x: 315, y: 387, width: 580, height: 34),
            "row0": CGRect(x: 315, y: 421, width: 580, height: 60),
        ],
        "port-open": [
            "field": CGRect(x: 225, y: 327, width: 422, height: 22), "line": CGRect(x: 225, y: 317, width: 478, height: 44),
            "list": CGRect(x: 127, y: 489, width: 580, height: 399.5), "header": CGRect(x: 127, y: 511, width: 580, height: 34),
            "row0": CGRect(x: 127, y: 545, width: 580, height: 60),
        ],
        "port-typed": [
            "field": CGRect(x: 225, y: 327, width: 422, height: 22), "line": CGRect(x: 225, y: 317, width: 478, height: 44),
            "list": CGRect(x: 127, y: 463, width: 580, height: 425.5), "row0": CGRect(x: 127, y: 463, width: 580, height: 60),
        ],
        "port-into": [
            "field": CGRect(x: 225, y: 411, width: 422, height: 22), "line": CGRect(x: 225, y: 401, width: 478, height: 44),
            "list": CGRect(x: 127, y: 463, width: 580, height: 425.5), "row0": CGRect(x: 127, y: 463, width: 580, height: 66.5),
        ],
    ]

    // MARK: - Checking a frame

    /// Opens Jot in `state` at `size`, shoots it, and checks the gate's pass condition (art-gaps.md, the gate,
    /// 2026-12-03):
    /// 1. The field being typed in has its block on screen: its label, its line and its footnote (with Open Settings
    ///    hittable when the microphone is refused), under the bar and above the hairline and the keyboard.
    /// 2. No element of the fields crosses the fields' top edge (the bar's bottom) or their bottom edge (the hairline):
    ///    each is whole in view or a scroll away. The fields' scroll itself starts at the bar's bottom, not under it.
    /// 3. The results' header (when one shows), the first result whole, and with `peek` at least half a line of the
    ///    next. Where the room can't hold the block and those together, the block wins: the fields' window is the
    ///    block alone, and what the results get is checked as far as it reaches. On the phone at AX5 the first
    ///    result may run under the keyboard, with its title and artist above it.
    @MainActor
    private func check(_ state: State, _ size: TextSize, portrait: Bool = true, peek: Bool) throws {
        let orientation = isPad ? (portrait ? "port" : "land") : "port"
        let name = "\(orientation)-\(size.shotName)-\(state.rawValue)"
        let app = try openJot(state, size, portrait: portrait)
        attachShot("jot-ax-\(name)", settle: 0.2)
        let look = try look(in: app, state)
        let found = look.frames
        print("FRAMES \(deviceName) \(name) \(found.map { "\($0.key)=\(describe($0.value))" }.sorted().joined(separator: " "))")
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(rawValue: size.rawValue))
        let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits).lineHeight

        let bar = try XCTUnwrap(found["bar"], "Jot's bar (\(name))")
        let list = try XCTUnwrap(found["list"], "Jot's results (\(name))")
        let block = try XCTUnwrap(found["block"], "the field being typed in, \(state.field) (\(name))")
        var bottom = list.maxY
        if let keyboard = found["keyboard"] { bottom = min(bottom, keyboard.minY) }
        if let window = found["window"] { bottom = min(bottom, window.maxY) }

        // 1. The field's block: its label (above its line at accessibility sizes), its line and its footnote.
        let label = labelBlock(state, size)
        let blockTop = block.minY - label
        XCTAssertGreaterThanOrEqual(blockTop, bar.maxY - 0.5,
                                    "\(state.field)'s label under the bar (\(name)): block \(describe(block)), label \(label)pt, bar ends \(bar.maxY)")
        XCTAssertLessThanOrEqual(block.maxY, list.minY + 0.5,
                                 "\(state.field)'s line and footnote above the results (\(name)): block \(describe(block)), results from \(list.minY)")
        XCTAssertLessThanOrEqual(block.maxY, bottom + 0.5,
                                 "\(state.field)'s line and footnote above the keyboard (\(name)): block \(describe(block)), bottom \(bottom)")
        if state == .denied {
            XCTAssertTrue(byID(app, "jot.listen.openSettings").isHittable, "Open Settings hittable (\(name))")
        }

        // 2. The fields' pieces: whole in their window or a scroll away, never across its top or bottom edge.
        let edgeTop = bar.maxY, edgeBottom = list.minY - 1
        // The scroll itself ends at the bar: what it scrolls above its window never draws under the bar's glass.
        if let scroll = found["scroll"] {
            XCTAssertGreaterThanOrEqual(scroll.minY, edgeTop - 0.5, "the fields' scroll runs on under the bar (\(name)): \(describe(scroll)), bar ends \(edgeTop)")
        }
        // The sheet's own pieces: not the system's dimming overlay round a selection, wider than the sheet.
        for piece in look.pieces where piece.frame.height > 0 && piece.frame.width <= bar.width + 1 {
            let f = piece.frame
            XCTAssertFalse(f.minY < edgeTop - 1.5 && f.maxY > edgeTop + 1.5,
                           "\(piece.what) crosses the fields' top edge, \(edgeTop) (\(name)): \(describe(f))")
            // Two and a half points at the bottom: the window is a point or two over the block, and the piece under it
            // starts with blank room.
            XCTAssertFalse(f.minY < edgeBottom - 2.5 && f.maxY > edgeBottom + 1.5,
                           "\(piece.what) crosses the fields' bottom edge, \(edgeBottom) (\(name)): \(describe(f))")
        }

        // 3. The results: as much of the header, the first result and the next as the room under the block holds.
        let first = try XCTUnwrap(found["row0"], "the first result (\(name))")
        let header = state.header == nil ? nil : found["header"]
        if state.header != nil { XCTAssertNotNil(header, "\(state.header ?? "") (\(name))") }
        let headerSpace = header.map { $0.maxY - list.minY } ?? 0
        let avail = bottom - list.minY
        let room = bottom - bar.maxY
        let fitsWhole = avail >= headerSpace + first.height - 0.5
        print("ROOM \(deviceName) \(name) room \(room) block \(block.maxY - blockTop) results \(avail) (header \(headerSpace), first \(first.height))")
        if !fitsWhole {
            // The block wins: where the results can't have their first result whole, the fields' window is the block
            // alone.
            XCTAssertLessThanOrEqual(abs(list.minY - 1 - block.maxY), 2.5,
                                     "the fields' window is the block alone where the room is short (\(name)): block \(describe(block)), results from \(list.minY)")
        }
        if let header, avail >= headerSpace - 0.5 {
            XCTAssertGreaterThanOrEqual(header.minY, list.minY - 0.5, "\(state.header ?? "") in the results (\(name)): \(describe(header))")
            XCTAssertLessThanOrEqual(header.maxY, bottom + 0.5, "\(state.header ?? "") whole on screen (\(name)): \(describe(header)), bottom \(bottom)")
        } else if header != nil {
            XCTAssertEqual(state, .denied, "only the refusal's block leaves the header no room (\(name))")
            print("SHORT \(deviceName) \(name): the results get \(avail)pt under the block, the header needs \(headerSpace)")
        }
        XCTAssertGreaterThanOrEqual(first.minY, list.minY + headerSpace - 0.5, "the first result under the header (\(name)): \(describe(first))")
        if fitsWhole {
            XCTAssertLessThanOrEqual(first.maxY, bottom + 0.5, "the first result whole on screen (\(name)): \(describe(first)), bottom \(bottom)")
            if peek, avail >= headerSpace + first.height + body / 2 {
                let next = try XCTUnwrap(found["row1"], "the second result (\(name))")
                XCTAssertLessThanOrEqual(next.minY + body / 2, bottom + 0.5,
                                         "the top of the next result on screen (\(name)): \(describe(next)), bottom \(bottom), half a line \(body / 2)")
            } else if peek {
                XCTFail("no room for the top of the next result (\(name)): results \(avail), header \(headerSpace), first \(first.height)")
            }
        } else if state != .denied {
            // The ruling: the first result may run under the keyboard (the phone at AX5); its title and artist are
            // above it, to the artist's baseline.
            let names = firstNames[state] ?? ("", "")
            XCTAssertTrue(look.firstLabel.hasPrefix(names.title), "the first result is \(names.title) (\(name)): \(look.firstLabel)")
            let baseline = first.minY + 4 + titleAndArtist(names, size, width: first.width - 84)
            XCTAssertLessThanOrEqual(baseline, bottom + 0.5,
                                     "the first result's title and artist above the keyboard (\(name)): artist's baseline at \(baseline), bottom \(bottom)")
            print("SHORT \(deviceName) \(name): the first result runs \(first.maxY - bottom)pt under the keyboard; its artist's baseline is \(bottom - baseline)pt above it")
        } else {
            print("SHORT \(deviceName) \(name): the results get \(avail)pt under the refusal's block")
        }
        app.terminate()
    }

    /// Each state's first result in the demo library: its title and artist.
    private let firstNames: [State: (title: String, artist: String)] = [
        .open: ("Afterparty Rules", "Joni Kessler"),
        .typed: ("Gold Collar", "Romy Hale"),
        .into: ("Gold Collar", "Romy Hale"),
    ]

    /// From a result's top inset to its artist's baseline: the title as a result sets it at accessibility sizes
    /// (`.body`, as many lines as it takes in `width`, the row less its insets, art and gap), the 2pt under it, and
    /// the artist's line (`.subheadline`) to its baseline. Measured with SwiftUI here, at the size the sheet is in.
    @MainActor
    private func titleAndArtist(_ names: (title: String, artist: String), _ size: TextSize, width: CGFloat) -> CGFloat {
        let title = UIHostingController(rootView: Text(verbatim: names.title).font(.body).dynamicTypeSize(dynamicSize(size)))
        let height = title.sizeThatFits(in: CGSize(width: width, height: 2000)).height
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(rawValue: size.rawValue))
        let artist = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traits)
        return height + 2 + artist.ascender
    }

    private func dynamicSize(_ size: TextSize) -> DynamicTypeSize {
        switch size {
        case .standard: .large
        case .xLarge: .xLarge
        case .ax1: .accessibility1
        case .ax3: .accessibility3
        case .ax5: .accessibility5
        }
    }

    /// The height of a field's label over its line, at accessibility sizes: the label's line as SwiftUI sets it
    /// (measured here, as the sheet draws it), the 2pt under it, and over Into the 12pt above it. Below them the label
    /// sits beside the line.
    @MainActor
    private func labelBlock(_ state: State, _ size: TextSize) -> CGFloat {
        let dynamic = dynamicSize(size)
        guard dynamic.isAccessibilitySize else { return 0 }
        let label = UIHostingController(rootView: Text(verbatim: state == .into ? "Into" : "From")
            .font(.subheadline.weight(.semibold)).dynamicTypeSize(dynamic))
        return label.sizeThatFits(in: CGSize(width: 1000, height: 1000)).height + 2 + (state == .into ? 12 : 0)
    }

    // MARK: - Opening and reading

    /// The demo library (Tools/storeshots/demo, made by make_demo.py and not checked in), as the gate's 1.1 twins
    /// were shot.
    private func demoFolder() throws -> String {
        var folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<5 {
            folder = folder.deletingLastPathComponent()
            let candidate = folder.appending(path: "Tools/storeshots/demo")
            if FileManager.default.fileExists(atPath: candidate.appending(path: "Starhop Demo.segue.json").path) {
                return candidate.path
            }
        }
        throw XCTSkip("the demo library (Tools/storeshots/demo) isn't on this Mac")
    }

    @MainActor
    private func openJot(_ state: State, _ size: TextSize, portrait: Bool) throws -> XCUIApplication {
        var arguments = ["-StarhopDemoStore", "YES", "-StarhopDemoStoreDir", try demoFolder(), "-StarhopSection", "library",
                         "-StarhopJot", state.jot]
        if state == .denied { arguments += ["-StarhopListen", "denied", "-StarhopListenDelay", "1"] }
        let app = try launch(.empty, arguments: arguments, portrait: portrait, textSize: size)
        let what = "\(state.rawValue), \(size.shotName)"
        waitFor(byID(app, "jot.save"), "Jot (\(what))", settle: 0.5)
        let typed = { (id: String, text: String) in
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND value == %@", id, text)).firstMatch
        }
        switch state {
        case .open:
            waitFor(byIDPrefix(app, "jot.row."), "Jot's first result (\(what))", settle: 0.5)
        case .typed:
            waitFor(typed("jot.from", "Gol"), "Gol typed in From (\(what))", settle: 0.5)
        case .into:
            waitFor(typed("jot.into", "Go"), "Go typed in Into, Glasshouse in From (\(what))", settle: 0.5)
        case .denied:
            byID(app, "jot.listen.from").tap()
            waitFor(byID(app, "jot.listen.openSettings"), "Open Settings (\(what))", settle: 0.5)
        }
        waitFor(byIDPrefix(app, "jot.row."), "Jot's results (\(what))", settle: 0.3)
        if !isPad, state != .denied, !app.keyboards.firstMatch.waitForExistence(timeout: 4) {
            // 1.1 too, at AX1 and AX3: after "Glasshouse > Go" splits, focus moves to Into but the keyboard sometimes
            // goes down. A person taps the field; so does the test, and says so.
            print("KEYBOARD \(deviceName) \(what): down after the split; tapping \(state.field)")
            byID(app, state.field).tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4), "the keyboard (\(what))")
        }
        waitUntilKeyboardSteady(app)
        // The fields' scroll to the field being typed in, and the list's rows, settle.
        pause(1.2)
        return app
    }

    /// What the checks read, from one snapshot.
    struct Look {
        /// The window, the keyboard, Jot's bar, the results list, its header, its first two results, the field being
        /// typed in as a line (its text and its Listen button), and its block (the line and the footnote under it).
        var frames: [String: CGRect] = [:]
        /// Every element in the fields' scroll, with what it is.
        var pieces: [(what: String, frame: CGRect)] = []
        /// The first result's label.
        var firstLabel = ""
    }

    @MainActor
    private func frames(in app: XCUIApplication, _ state: State) throws -> [String: CGRect] {
        try look(in: app, state).frames
    }

    @MainActor
    private func look(in app: XCUIApplication, _ state: State) throws -> Look {
        let screen = try screen(app)
        var look = Look()
        var found: [String: CGRect] = [:]
        found["window"] = screen.elements.first { $0.type == .window }?.frame
        // The keyboard from the top of the strip over its keys (QuickType's, 44pt on the phone), which the keyboard's
        // own frame leaves out.
        if var keyboard = screen.elements.first(where: { $0.type == .keyboard })?.frame {
            if let strip = screen.elements.first(where: { $0.type == .scrollView && abs($0.frame.maxY - keyboard.minY) < 1
                && $0.frame.minY < keyboard.minY && $0.frame.width >= keyboard.width * 0.9 }) {
                keyboard = keyboard.union(strip.frame)
            }
            found["keyboard"] = keyboard
        }
        let save = screen.elements.first { $0.identifier == "jot.save" }
        let bar = save.flatMap { save in screen.elements.first { $0.type == .navigationBar && save.isInside($0) } }
        found["bar"] = bar?.frame
        let rows = screen.elements.filter { $0.type == .button && $0.identifier.hasPrefix("jot.row.") }
        let list = rows.first.flatMap { row in screen.elements.last { $0.type == .collectionView && row.isInside($0) } }
        found["list"] = list?.frame
        if let header = state.header {
            found["header"] = screen.elements.first { $0.label == header && $0.type == .staticText }?.frame
        }
        for (index, row) in rows.prefix(2).enumerated() { found["row\(index)"] = row.frame }
        let field = screen.elements.first { $0.identifier == state.field }
        let listen = screen.elements.first { $0.identifier == state.field.replacingOccurrences(of: "jot.", with: "jot.listen.") }
        if let field {
            found["field"] = field.frame
            let line = listen.map { field.frame.union($0.frame) } ?? field.frame
            found["line"] = line
            // The footnote under the field: Listen's note and its Try Again or Open Settings.
            let side = state.field == "jot.into" ? "into" : "from"
            let footnote = screen.elements.filter {
                ["jot.listen.note.\(side)", "jot.listen.matched.\(side)", "jot.listen.appleMusic.\(side)"].contains($0.identifier)
                    || (side == "from" && ["jot.listen.tryAgain", "jot.listen.openSettings"].contains($0.identifier))
            }
            found["block"] = footnote.reduce(line) { $0.union($1.frame) }
            // The fields' scroll (accessibility sizes): every element in it.
            if let scroll = field.ancestors.reversed().first(where: { screen.elements[$0].type == .scrollView }) {
                found["scroll"] = screen.elements[scroll].frame
                // Not the scroll's own content container, which has no words and spans its whole height.
                look.pieces = screen.elements.filter { $0.ancestors.contains(scroll) && !($0.label.isEmpty && $0.identifier.isEmpty) }
                    .map { (what: "\($0.type.rawValue) '\($0.label)' \($0.identifier)", frame: $0.frame) }
            }
        }
        look.firstLabel = rows.first?.label ?? ""
        look.frames = found
        return look
    }

    private func describe(_ frame: CGRect) -> String {
        "[\(frame.minX),\(frame.minY) \(frame.width)x\(frame.height)]"
    }
}
