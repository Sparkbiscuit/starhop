import notify
import XCTest

/// The VoiceOver and Voice Control walk of the common tasks (the App Store's accessibility labels, 1.1): each
/// screen as XCUITest sees it (`A11Y-WALK`: type, label, value, identifier, state, and the words a control
/// shows), then as the app's own accessibility tree has it (`A11Y-AX`: traits, hint, custom actions and Voice
/// Control's input labels, from App/Debug/AccessibilityDump.swift). On iOS 27 and later the simulator runs
/// VoiceOver itself (`XCUIVoiceOverService`), and the walk adds what it speaks, element by element (`A11Y-VO`).
/// Evidence, not checks (VoiceControlTests pins the key controls): run it with
/// `Tools/uitests/run.sh phone|ipad|ipad13 -only-testing:StarhopUITests/AccessibilityWalkTests`.
final class AccessibilityWalkTests: StarhopUITestCase {
    @MainActor func testWalkLibraryAndSong() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "library")
        waitForLibrary(app)
        try walk(app, "library")
        let app2 = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted")
        waitForSong(app2)
        try walk(app2, "song")
        app2.swipeUp(); app2.swipeUp(); pause(1)
        try walk(app2, "song-lower", speak: false)
    }

    @MainActor func testWalkTransitionEditor() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopTransition", "Wasted|Ritual")
        waitForTransitionEditor(app)
        try walk(app, "transition")
        app.swipeUp(); app.swipeUp(); pause(1)
        try walk(app, "transition-lower", speak: false)
    }

    @MainActor func testWalkJot() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopJot", "Wasted|Messy")
        pause(3)
        try walk(app, "jot")
        // The key button's menu: the 24 keys, as VoiceOver reads them.
        let key = byID(app, "jot.key")
        if key.waitForExistence(timeout: 5) {
            key.tap()
            pause(1.5)
            try walk(app, "jot-key-menu")
        }
    }

    @MainActor func testWalkAddSongs() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "import")
        waitFor(byID(app, "importHome.ways"), "Add Songs' ways in", settle: 1)
        try walk(app, "import-home")
        let paste = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopPasteNotes", "YES")
        pause(3)
        try walk(paste, "paste-notes")
        let review = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopPasteNotes", "YES",
                                "-StarhopPasteNotesText", "Wasted>Ritual🔥🔥🔥|Ritual>Saving🔥🔥|Messy>Language",
                                "-StarhopPasteNotesRead", "YES")
        pause(3)
        try walk(review, "paste-review", speak: false)
    }

    @MainActor func testWalkStarMap() throws {
        let app = try walkLaunch(.nicks, "-StarhopMapMode", "keys", "-StarhopNetworkSelect", "Wasted")
        pause(5)
        try walk(app, "map-keys-selected")
        let links = try walkLaunch(.nicks, "-StarhopMapMode", "links")
        pause(5)
        try walk(links, "map-links", speak: false)
        let one = try walkLaunch(.nicks, "-StarhopFocus", "Wasted")
        waitForMap(one, around: "Wasted")
        try walk(one, "map-onesong", speak: false)
        let goTo = try walkLaunch(.nicks, "-StarhopMapMode", "keys", "-StarhopGoToSong", "YES", "-StarhopGoToQuery", "wa")
        pause(4)
        try walk(goTo, "goto-song", speak: false)
    }

    @MainActor func testWalkSets() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "sets", "-StarhopDemoSet", "YES")
        pause(3)
        try walk(app, "sets")
        let page = try walkLaunch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest")
        waitFor(setRows(page).firstMatch, "the set page's first song", settle: 2)
        try walk(page, "set-page")
        // Edit in the bar, or in the title's menu (an iPhone on iOS 26, and above the default size).
        tapSetEdit(page, title: "Longest chain")
        pause(1.5)
        try walk(page, "set-edit", speak: false)
        let empty = try walkLaunch(.nicks, "-StarhopDemoEmptySet", "YES", "-StarhopSet", "Friday")
        pause(3)
        try walk(empty, "set-empty", speak: false)
    }

    @MainActor func testWalkPath() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopRoute", "Wasted|Saving", "-StarhopRouteBetween", "3")
        pause(4)
        try walk(app, "path")
    }

    @MainActor func testWalkBooth() throws {
        let app = try walkLaunch(.nicks, "-StarhopDemoSet", "YES", "-StarhopBooth", "Longest", "-StarhopBoothDemo", "YES",
                             "-StarhopBoothUpNext", "proven")
        pause(4)
        try walk(app, "booth")
        let end = try walkLaunch(.nicks, "-StarhopDemoSet", "YES", "-StarhopBooth", "Longest", "-StarhopBoothMixed", "2",
                             "-StarhopBoothSheet", "end")
        pause(4)
        try walk(end, "booth-end", speak: false)
        let request = try walkLaunch(.nicks, "-StarhopDemoSet", "YES", "-StarhopBooth", "Longest", "-StarhopBoothSheet", "request")
        pause(4)
        try walk(request, "booth-request", speak: false)
    }

    @MainActor func testWalkShare() throws {
        let app = try walkLaunch(.madeUp, "-StarhopOpenShare", "mix")
        pause(4)
        try walk(app, "share-link")
        let set = try walkLaunch(.madeUp, "-StarhopOpenShare", "set")
        pause(4)
        try walk(set, "share-link-set", speak: false)
    }

    @MainActor func testWalkPlansAndAbout() throws {
        let app = try walkLaunch(.madeUp, "-StarhopPro", "free", "-StarhopPlans", "upgrade")
        waitFor(byID(app, "plans.title"), "the plans screen", settle: 1, timeout: 45)
        waitForPrices(app)
        try walk(app, "plans")
        let about = try walkLaunch(.madeUp, "-StarhopPro", "free", "-StarhopAbout", "YES")
        pause(3)
        try walk(about, "about")
    }

    @MainActor func testWalkOnboarding() throws {
        let app = try walkLaunch(.empty, "-StarhopOnboarding", "YES", "-StarhopPro", "free")
        pause(3)
        try walk(app, "onboarding-1")
        for page in 2...4 {
            let next = try walkLaunch(.empty, "-StarhopOnboarding", "YES", "-StarhopOnboardingPage", "\(page)", "-StarhopPro", "free")
            pause(3)
            try walk(next, "onboarding-\(page)", speak: false)
        }
        let sample = try walkLaunch(.empty, "-StarhopMapMode", "keys")
        pause(4)
        try walk(sample, "sample-sky")
        let first = try walkLaunch(.empty, "-StarhopSection", "library")
        pause(3)
        try walk(first, "first-launch-library", speak: false)
    }

    @MainActor func testWalkTapTempoAndPicker() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted", "-StarhopTapTempo", "YES")
        pause(3)
        try walk(app, "tap-tempo")
        let picker = try walkLaunch(.nicks, "-StarhopFocus", "Wasted", "-StarhopPicker", "after")
        pause(3)
        try walk(picker, "picker", speak: false)
    }
}

// MARK: - The walk

@MainActor
extension StarhopUITestCase {
    /// Where the app writes its accessibility dumps: build/a11y-dump in this checkout.
    static var a11yDumpFolder: String {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "build/a11y-dump").path
    }

    /// `launch`, with the app ready to dump its accessibility tree (`-StarhopA11yDump`).
    @discardableResult
    func walkLaunch(_ library: TestLibrary, _ arguments: String..., largestText: Bool = false) throws -> XCUIApplication {
        try? FileManager.default.createDirectory(atPath: Self.a11yDumpFolder, withIntermediateDirectories: true)
        return try launch(library, arguments: arguments + ["-StarhopA11yDump", Self.a11yDumpFolder], largestText: largestText)
    }

    /// The elements VoiceOver stops on, in its order, as the app reads them (`axDump`). SwiftUI's elements don't
    /// hand the app their identifiers, so each takes the identifier of the element XCUITest sees in the same
    /// place (the same frame, and the same label where several share it).
    func axElements(_ app: XCUIApplication, _ name: String, print printing: Bool = true) throws -> [AXElement] {
        guard axDump(name, print: printing) != nil,
              let data = FileManager.default.contents(atPath: "\(Self.a11yDumpFolder)/\(name).json"),
              var elements = try? JSONDecoder().decode([AXElement].self, from: data) else {
            XCTFail("the app didn't write its accessibility tree for \(name)")
            return []
        }
        let named = try screen(app).elements.filter { !$0.identifier.isEmpty }
        for index in elements.indices where elements[index].id.isEmpty {
            let element = elements[index]
            let frame = CGRect(x: element.frame[0], y: element.frame[1], width: element.frame[2], height: element.frame[3])
            let same = named.filter { $0.frame.isClose(to: frame) }
            if let match = same.first(where: { $0.label == element.label }) ?? (same.count == 1 ? same.first : nil) {
                elements[index].id = match.identifier
            }
        }
        return elements
    }

    /// The app's own reading of its accessibility tree (`AccessibilityDump`): one line per element VoiceOver
    /// stops on, with its traits, hint, custom actions and input labels. Nil if the app didn't answer.
    func axDump(_ name: String, print printing: Bool = true) -> [String]? {
        let folder = Self.a11yDumpFolder
        let file = "\(folder)/\(name).txt"
        try? FileManager.default.removeItem(atPath: file)
        try? name.write(toFile: "\(folder)/request", atomically: true, encoding: .utf8)
        let done = XCTDarwinNotificationExpectation(notificationName: "com.christoforakis.starhop.a11yDumped")
        notify_post("com.christoforakis.starhop.a11yDump")
        _ = XCTWaiter.wait(for: [done], timeout: 10)
        guard let text = try? String(contentsOfFile: file, encoding: .utf8) else {
            print("A11Y-AX [\(name)] no dump")
            return nil
        }
        let lines = text.split(separator: "\n").map(String.init)
        if printing { for line in lines { print("A11Y-AX [\(name)] \(line)") } }
        return lines
    }

    private static let controlTypes: Set<XCUIElement.ElementType> = [
        .button, .link, .switch, .toggle, .menuItem, .textField, .secureTextField, .searchField, .slider, .stepper,
        .segmentedControl, .tab, .radioButton, .checkBox, .popUpButton, .menuButton, .pickerWheel, .textView, .cell,
    ]

    /// Prints the screen's tree and, where the simulator runs VoiceOver, what it speaks.
    func walk(_ app: XCUIApplication, _ name: String, speak: Bool = true) throws {
        let root = try app.snapshot()
        var count = 0
        func texts(_ node: any XCUIElementSnapshot) -> [String] {
            node.children.flatMap { child -> [String] in
                (child.elementType == .staticText && !child.label.isEmpty ? [child.label] : []) + texts(child)
            }
        }
        func visit(_ node: any XCUIElementSnapshot, depth: Int) {
            let value = node.value.map { "\($0)" } ?? ""
            let control = Self.controlTypes.contains(node.elementType)
            let named = !node.label.isEmpty || !value.isEmpty || !node.identifier.isEmpty
            if (control || named) && node.elementType != .application && node.elementType != .window {
                count += 1
                var line = String(repeating: "  ", count: min(depth, 12)) + Self.typeName(node.elementType)
                line += " '\(node.label)'"
                if !value.isEmpty { line += " value='\(value)'" }
                if !node.identifier.isEmpty { line += " id=\(node.identifier)" }
                if let placeholder = node.placeholderValue, !placeholder.isEmpty { line += " placeholder='\(placeholder)'" }
                if node.isSelected { line += " SELECTED" }
                if !node.isEnabled { line += " DISABLED" }
                if control {
                    let shown = texts(node)
                    if !shown.isEmpty { line += " shows=\(shown)" }
                }
                let f = node.frame
                line += " @(\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height)))"
                print("A11Y-WALK [\(name)] \(line)")
            }
            for child in node.children { visit(child, depth: depth + 1) }
        }
        visit(root, depth: 0)
        print("A11Y-WALK [\(name)] \(count) elements")
        _ = axDump(name)
        attachShot("walk-\(name)", settle: 0.2)
        if speak { speakThrough(name) }
    }

    /// VoiceOver itself, where the simulator has it (iOS 27): forward from the first element until it comes
    /// round again or 45 steps.
    func speakThrough(_ name: String, limit: Int = 45) {
        guard #available(iOS 27.0, *) else { return }
        let voiceOver = XCUIDevice.shared.voiceOverService
        do {
            try voiceOver.enable()
            pause(2)
            var spoken: [String] = []
            if let first = try? voiceOver.currentSpeech() { spoken.append(first.utterance) }
            for _ in 0..<limit {
                let next = try voiceOver.moveForward().utterance
                if spoken.count > 2, next == spoken[0] || next == spoken.last { break }
                spoken.append(next)
            }
            for (index, line) in spoken.enumerated() { print("A11Y-VO [\(name)] \(index): \(line)") }
            try voiceOver.disable()
            pause(1)
        } catch {
            print("A11Y-VO [\(name)] VoiceOver: \(error)")
            try? voiceOver.disable()
        }
    }

    private static func typeName(_ type: XCUIElement.ElementType) -> String {
        switch type {
        case .button: "button"
        case .staticText: "text"
        case .image: "image"
        case .other: "other"
        case .cell: "cell"
        case .link: "link"
        case .switch: "switch"
        case .toggle: "toggle"
        case .textField: "textField"
        case .searchField: "searchField"
        case .textView: "textView"
        case .slider: "slider"
        case .segmentedControl: "segmented"
        case .navigationBar: "navBar"
        case .tabBar: "tabBar"
        case .toolbar: "toolbar"
        case .table: "table"
        case .collectionView: "collection"
        case .scrollView: "scroll"
        case .menuItem: "menuItem"
        case .menuButton: "menuButton"
        case .popUpButton: "popUp"
        case .sheet: "sheet"
        case .alert: "alert"
        case .group: "group"
        case .ratingIndicator: "rating"
        case .stepper: "stepper"
        case .pickerWheel: "pickerWheel"
        case .map: "map"
        case .keyboard: "keyboard"
        case .key: "key"
        case .progressIndicator: "progress"
        case .activityIndicator: "activity"
        case .webView: "web"
        default: "type\(type.rawValue)"
        }
    }
}

/// One element VoiceOver stops on, as the app reads it (App/Debug/AccessibilityDump.swift).
struct AXElement: Decodable, CustomStringConvertible {
    let label: String
    let value: String
    let traits: [String]
    let hint: String
    let actions: [String]
    /// Voice Control's names for it (`accessibilityInputLabels`); empty means its label.
    let input: [String]
    var id: String
    let frame: [Double]

    /// What Voice Control answers to: its input labels, else its label.
    var voiceControlNames: [String] { input.isEmpty ? [label] : input }
    var isButton: Bool { traits.contains("button") }

    var description: String {
        "'\(label)' value='\(value)' traits=\(traits) actions=\(actions) input=\(input) id=\(id)"
    }
}
