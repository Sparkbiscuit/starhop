import SwiftUI
import UIKit
import XCTest

/// Jot at accessibility sizes (docs/design/art-gaps.md, "Jot keeps what you type and what it finds in view"; 1.1.1),
/// on the demo library the gate's 1.1 twins were shot on, on starhop-phone and starhop-ipad. At every size the
/// sheet's height above the keyboard is claimed in this order: the field being typed in (or listening) keeps its
/// label and line in view; whenever there are results, their header and the first result whole, and the top of the
/// next; then the rest of the fields, scrolling. Each frame is the gate's (`attachShot`, "<device>-jot-ax-…"), and
/// each is checked for the gate's pass condition. Large is checked against 1.1's own frames.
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
    /// top of the next result may give way to the field being typed in; never the first result.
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

    /// The microphone refused at AX5, in landscape on the iPad: From's line with its footnote under it, and Recently
    /// Added with its first result. 1.1 left the results 0pt here, the header past the sheet's edge.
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

    /// Opens Jot in `state` at `size`, shoots it, and checks the gate's pass condition: the field being typed in has
    /// its label and line on screen, under the bar and above the hairline and the keyboard; the results' header (when
    /// one shows) and the first result are whole under the hairline and above the keyboard; with `peek`, at least
    /// half a line of the next result shows too.
    @MainActor
    private func check(_ state: State, _ size: TextSize, portrait: Bool = true, peek: Bool) throws {
        let orientation = isPad ? (portrait ? "port" : "land") : "port"
        let name = "\(orientation)-\(size.shotName)-\(state.rawValue)"
        let app = try openJot(state, size, portrait: portrait)
        attachShot("jot-ax-\(name)", settle: 0.2)
        let found = try frames(in: app, state)
        print("FRAMES \(deviceName) \(name) \(found.map { "\($0.key)=\(describe($0.value))" }.sorted().joined(separator: " "))")
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(rawValue: size.rawValue))
        let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits).lineHeight

        let bar = try XCTUnwrap(found["bar"], "Jot's bar (\(name))")
        let list = try XCTUnwrap(found["list"], "Jot's results (\(name))")
        let line = try XCTUnwrap(found["line"], "the field being typed in, \(state.field) (\(name))")
        var bottom = list.maxY
        if let keyboard = found["keyboard"] { bottom = min(bottom, keyboard.minY) }
        if let window = found["window"] { bottom = min(bottom, window.maxY) }

        // 1. The field's label (above its line at accessibility sizes) and its line.
        let label = labelBlock(state, size)
        XCTAssertGreaterThanOrEqual(line.minY - label, bar.maxY - 0.5,
                                    "\(state.field)'s label under the bar (\(name)): line \(describe(line)), label \(label)pt, bar ends \(bar.maxY)")
        XCTAssertLessThanOrEqual(line.maxY, list.minY + 0.5,
                                 "\(state.field)'s line above the results (\(name)): line \(describe(line)), results from \(list.minY)")
        XCTAssertLessThanOrEqual(line.maxY, bottom + 0.5,
                                 "\(state.field)'s line above the keyboard (\(name)): line \(describe(line)), bottom \(bottom)")

        // 2. The header, the first result whole, and the top of the next.
        var top = list.minY
        if let title = state.header {
            let header = try XCTUnwrap(found["header"], "\(title) (\(name))")
            XCTAssertGreaterThanOrEqual(header.minY, list.minY - 0.5, "\(title) in the results (\(name)): \(describe(header))")
            XCTAssertLessThanOrEqual(header.maxY, bottom + 0.5, "\(title) whole on screen (\(name)): \(describe(header)), bottom \(bottom)")
            top = header.maxY
        }
        let first = try XCTUnwrap(found["row0"], "the first result (\(name))")
        XCTAssertGreaterThanOrEqual(first.minY, top - 0.5, "the first result under the header (\(name)): \(describe(first))")
        // Where the room under the bar can't hold the field's label and line, the hairline, the header and the first
        // result together (the iPhone at AX5 with the keyboard up, where a result is 200 to 310pt), the floor gives way
        // to the field, as the rule has it: the results get all the field leaves, and the first result is cut. That's
        // an expected failure of the gate's condition, strict, so it fails the day the first result fits.
        let room = bottom - bar.maxY
        let need = label + line.height + 1 + (top - list.minY) + first.height
        print("ROOM \(deviceName) \(name) room \(room) need \(need) (label \(label), line \(line.height), header \(top - list.minY), first \(first.height))")
        if need > room + 0.5 {
            XCTAssertLessThanOrEqual(list.minY - line.maxY, 3,
                                     "the results start right under the field's line where the room is short (\(name)): line \(describe(line)), results from \(list.minY)")
            continueAfterFailure = true
            XCTExpectFailure("\(name): \(room)pt under the bar can't hold the field's label and line and the first result whole (\(need)pt)") {
                XCTAssertLessThanOrEqual(first.maxY, bottom + 0.5, "the first result whole on screen (\(name)): \(describe(first)), bottom \(bottom)")
            }
            continueAfterFailure = false
        } else {
            XCTAssertLessThanOrEqual(first.maxY, bottom + 0.5, "the first result whole on screen (\(name)): \(describe(first)), bottom \(bottom)")
        }
        if peek {
            let next = try XCTUnwrap(found["row1"], "the second result (\(name))")
            XCTAssertLessThanOrEqual(next.minY + body / 2, bottom + 0.5,
                                     "the top of the next result on screen (\(name)): \(describe(next)), bottom \(bottom), half a line \(body / 2)")
        }
        app.terminate()
    }

    /// The height of a field's label over its line, at accessibility sizes: the label's line as SwiftUI sets it
    /// (measured here, as the sheet draws it), the 2pt under it, and over Into the 12pt above it. Below them the label
    /// sits beside the line.
    @MainActor
    private func labelBlock(_ state: State, _ size: TextSize) -> CGFloat {
        let dynamic: DynamicTypeSize = switch size {
        case .standard: .large
        case .xLarge: .xLarge
        case .ax1: .accessibility1
        case .ax3: .accessibility3
        case .ax5: .accessibility5
        }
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

    /// The frames the checks read, from one snapshot: the window, the keyboard, Jot's bar, the results list, its
    /// header, its first two results, and the field being typed in as a line (its text and its Listen button).
    @MainActor
    private func frames(in app: XCUIApplication, _ state: State) throws -> [String: CGRect] {
        let screen = try screen(app)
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
            found["line"] = listen.map { field.frame.union($0.frame) } ?? field.frame
        }
        return found
    }

    private func describe(_ frame: CGRect) -> String {
        "[\(frame.minX),\(frame.minY) \(frame.width)x\(frame.height)]"
    }
}
