import XCTest

/// The common tasks' key controls as VoiceOver and Voice Control meet them (the App Store's accessibility
/// labels, 1.1): each one's label, and where it matters its value, traits, actions and Voice Control's names.
/// Read from the app's own accessibility tree (`axElements`, App/Debug/AccessibilityDump.swift), which has what
/// XCUITest can't see: traits, hints, custom actions and input labels. One launch per screen.
///
/// Voice Control's rule here: a control answers to the words it shows. A row whose spoken label says more than
/// its title (artists, key, tempo, the mix check) answers to the title (`accessibilityInputLabels`).
final class VoiceControlTests: StarhopUITestCase {
    // MARK: 1. Add songs

    /// Jot: the key button answers to the key it shows and says it in words; From and Into say which song they
    /// hold; the note field has a name; Mashup is a toggle.
    @MainActor
    func testJot() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopJot", "Wasted|Ritual")
        waitFor(byID(app, "jot.save"), "Jot's Save")
        let ax = try axElements(app, "vc-jot")
        let key = try element(ax, label: "Into plays in")
        XCTAssertEqual(key.value, "2B, F sharp major", "sharps as words")
        XCTAssertEqual(key.voiceControlNames, ["2B", "Into plays in"])
        XCTAssertTrue(try element(ax, label: "Save").isButton)
        XCTAssertTrue(try element(ax, label: "Into").value.hasPrefix("Ritual, Tiësto"))
        XCTAssertTrue(try element(ax, label: "From").value.hasPrefix("Wasted, Tiësto"))
        XCTAssertTrue(ax.contains { $0.label == "Notes" && !$0.traits.contains("header") }, "the note field has a name")
        XCTAssertTrue(try element(ax, label: "Mashup").traits.contains("toggle"))
        XCTAssertTrue(try element(ax, label: "Rating").traits.contains("adjustable"))
        // The key's menu reads its keys in words too.
        byID(app, "jot.key").tap()
        pause(1.5)
        let menu = try axElements(app, "vc-jot-key-menu")
        XCTAssertTrue(menu.contains { $0.label == "2B, F sharp major" }, "the menu's 2B in words")
        XCTAssertFalse(menu.contains { $0.label.contains("♯") || $0.label.contains("♭") }, "no sharp or flat signs read")
    }

    /// Add Songs: each way in answers to its title, not its title and its line.
    @MainActor
    func testAddSongs() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "import")
        waitFor(byID(app, "importHome.ways"), "Add Songs' ways in", settle: 1)
        let ax = try axElements(app, "vc-import")
        for title in ["Jot a Transition", "Paste Notes…", "Read Screenshots…", "Import a File…"] {
            let way = try element(ax, labelPrefix: title + ",")
            XCTAssertTrue(way.isButton, "\(way)")
            XCTAssertEqual(way.voiceControlNames, [title])
        }
    }

    // MARK: 2. Browse

    /// The Library: a row answers to its title; on iPhone its swipes are actions.
    @MainActor
    func testLibraryRow() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopSearch", "wasted")
        waitForLibrary(app)
        let ax = try axElements(app, "vc-library")
        let row = try element(ax, labelPrefix: "Wasted, Tiësto", where: { $0.isButton })
        XCTAssertEqual(row.voiceControlNames, ["Wasted"])
        if !isPad {
            XCTAssertTrue(row.actions.contains("Show in Star Map"), "\(row)")
            XCTAssertTrue(row.actions.contains("Delete Song"), "\(row)")
        }
        // Apple Music's Add says which song it adds.
        XCTAssertTrue(ax.contains { $0.label == "Add" && $0.isButton && !$0.value.isEmpty }, "Add, and its song")
    }

    /// Song: the Mixes Into and Try Next rows answer to the song's title and have their named actions; the key
    /// answers to its code. The transition: the rating and the heart say their state, the notes have a name.
    @MainActor
    func testSongAndTransition() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted")
        waitForSong(app)
        var ax = try axElements(app, "vc-song")
        let ritual = try element(ax, labelPrefix: "Ritual, Tiësto, Jonas Blue & Rita Ora. 2B")
        XCTAssertTrue(ritual.isButton)
        XCTAssertEqual(ritual.voiceControlNames, ["Ritual"])
        XCTAssertTrue(ritual.actions.contains("Show Song") && ritual.actions.contains("Show in Star Map"), "\(ritual)")
        let tryNext = try XCTUnwrap(ax.first { $0.actions.contains { $0.hasPrefix("Jot ") && $0.hasSuffix(" Next") } }, "a Try Next row")
        XCTAssertEqual(tryNext.voiceControlNames.count, 1)
        XCTAssertTrue(tryNext.label.hasPrefix(tryNext.voiceControlNames[0] + ", "), "\(tryNext)")
        let key = try element(ax, label: "10B, D major", where: { $0.isButton })
        XCTAssertEqual(key.voiceControlNames, ["10B", "Key"])
        XCTAssertEqual(key.hint, "Opens a menu to correct it.")
        XCTAssertEqual(try element(ax, labelPrefix: "Energy ", where: { $0.isButton }).voiceControlNames, ["Energy"])

        let editor = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopTransition", "Wasted|Ritual")
        waitForTransitionEditor(editor)
        ax = try axElements(editor, "vc-transition")
        let rating = try element(ax, label: "Rating")
        XCTAssertTrue(rating.traits.contains("adjustable"), "\(rating)")
        XCTAssertTrue(rating.value == "Not rated" || rating.value.hasPrefix("Rated "), "\(rating)")
        let heart = try element(ax, label: "Favorite")
        XCTAssertTrue(heart.traits.contains("toggle"), "\(heart)")
        XCTAssertEqual(try element(ax, label: "Share").hint, "Share as an image")
        // The two songs over the pair open their pages, as buttons that answer to their titles.
        let wasted = try element(ax, labelPrefix: "Wasted, Tiësto", where: { $0.hint == "Opens the song." })
        XCTAssertTrue(wasted.isButton, "\(wasted)")
        XCTAssertEqual(wasted.voiceControlNames, ["Wasted"])
        scrollEditor(editor, to: "transition.notes")
        ax = try axElements(editor, "vc-transition-notes")
        XCTAssertTrue(ax.contains { $0.label == "Notes" && !$0.traits.contains("header") }, "the note field has a name")
    }

    // MARK: 3. The Star Map

    /// The selected star's nameplate answers to its title or Show Song and reads before the stars; the star
    /// has its actions; the view control's segments are their words.
    @MainActor
    func testStarMap() throws {
        let app = try walkLaunch(.nicks, "-StarhopMapMode", "keys", "-StarhopNetworkSelect", "Wasted")
        waitFor(viewControl(app), "the view control", settle: 4)
        let ax = try axElements(app, "vc-map")
        let plate = try element(ax, labelPrefix: "Wasted, Tiësto", where: { $0.hint == "Show Song" })
        XCTAssertEqual(plate.voiceControlNames, ["Wasted", "Show Song"])
        let star = try element(ax, labelPrefix: "Wasted, Tiësto", where: { $0.traits.contains("selected") })
        XCTAssertEqual(star.voiceControlNames, ["Wasted"])
        for action in ["Show in One Song", "Show Song", "Path From Here", "Add Next…", "Play Preview"] {
            XCTAssertTrue(star.actions.contains(action), "\(action): \(star)")
        }
        let plateIndex = try XCTUnwrap(ax.firstIndex { $0.label == plate.label && $0.hint == "Show Song" })
        let starIndex = try XCTUnwrap(ax.firstIndex { $0.label == star.label && $0.traits.contains("selected") })
        XCTAssertLessThan(plateIndex, starIndex, "the nameplate reads before the stars")
        for segment in ["Keys", "Links", "One Song"] {
            XCTAssertTrue(ax.contains { $0.label == segment && $0.isButton }, "the view control's \(segment)")
        }
        XCTAssertTrue(ax.contains { $0.label == "Go to Song" && $0.isButton }, "Go to Song")
    }

    // MARK: 4. Sets

    /// A set's song is a button that answers to its title and moves by action; the line between two songs
    /// answers to what it does, and only it speaks for the line.
    @MainActor
    func testSetPage() throws {
        let app = try walkLaunch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest")
        waitFor(setRows(app).firstMatch, "the set page's first song", settle: 2)
        let ax = try axElements(app, "vc-set")
        let row = try element(ax, labelPrefix: "1. ")
        XCTAssertTrue(row.isButton, "\(row)")
        XCTAssertEqual(row.voiceControlNames.count, 1)
        XCTAssertTrue(row.label.hasPrefix("1. " + row.voiceControlNames[0] + ", "), "\(row)")
        for action in ["Move Up", "Move Down", "Show in Star Map", "Remove from Set"] {
            XCTAssertTrue(row.actions.contains(action), "\(action): \(row)")
        }
        let between = try element(ax, labelPrefix: row.voiceControlNames[0] + " to ")
        XCTAssertTrue(between.isButton)
        XCTAssertTrue(["Edit Transition", "Save Transition"].contains(between.voiceControlNames.first ?? ""), "\(between)")
        // The line's drawn parts are hidden: its button has said them.
        let drawn = ax.filter { ($0.traits.contains("image") && ["Down", "Light Bulb"].contains($0.label)) || $0.label.hasPrefix("In G") }
        XCTAssertTrue(drawn.isEmpty, "the line's own parts read again: \(drawn)")
        XCTAssertTrue(ax.contains { $0.label == "Booth" && $0.isButton }, "Booth")
        XCTAssertTrue(ax.contains { $0.label == "Set flow" }, "the flow chart")
    }

    // MARK: 5. Find a Path

    /// The ends answer to their titles or From and To; Songs Between is adjustable; Save as Chain answers to its
    /// title.
    @MainActor
    func testFindAPath() throws {
        let app = try walkLaunch(.nicks, "-StarhopSection", "library", "-StarhopRoute", "Wasted|Saving", "-StarhopRouteBetween", "1")
        waitFor(byID(app, "route.between"), "Songs Between", settle: 2)
        let ax = try axElements(app, "vc-path")
        let from = try element(ax, labelPrefix: "From, Wasted")
        XCTAssertEqual(from.voiceControlNames, ["Wasted", "From"])
        XCTAssertEqual(from.hint, "Pick a song")
        XCTAssertEqual(try element(ax, labelPrefix: "To, Saving Up").voiceControlNames, ["Saving Up", "To"])
        let between = try element(ax, label: "Songs Between")
        XCTAssertEqual(between.value, "1")
        XCTAssertTrue(between.traits.contains("adjustable"), "\(between)")
        XCTAssertEqual(try element(ax, labelPrefix: "Save as Chain").voiceControlNames, ["Save as Chain"])
        XCTAssertEqual(try element(ax, label: "Share").hint, "Share as an image")
    }

    // MARK: 6. Booth

    /// Mixed In is a button with its action; an option answers to its title; Back answers to Back.
    @MainActor
    func testBooth() throws {
        let app = try walkLaunch(.nicks, "-StarhopDemoSet", "YES", "-StarhopBooth", "Longest", "-StarhopBoothMixed", "1",
                                 "-StarhopBoothDemo", "after", "-StarhopBoothUpNext", "proven")
        waitFor(byID(app, "booth.mixedIn"), "Mixed In", settle: 2)
        let ax = try axElements(app, "vc-booth")
        let mixedIn = try element(ax, label: "Mixed In", where: { $0.isButton })
        XCTAssertFalse(mixedIn.traits.contains("disabled"), "Up Next is picked: \(mixedIn)")
        XCTAssertTrue(mixedIn.actions.contains("Mixed In"), "\(mixedIn)")
        XCTAssertEqual(try element(ax, labelPrefix: "Back").voiceControlNames.first, "Back")
        XCTAssertTrue(try element(ax, label: "Request").isButton)
        XCTAssertTrue(try element(ax, label: "End").isButton)
        XCTAssertNotNil(ax.first { $0.label.hasPrefix("Now playing, ") }, "Now")
        // Request: its search field has a name, whatever's typed in it.
        byID(app, "booth.request").tap()
        waitFor(byID(app, "booth.search"), "Request's search", settle: 1)
        let request = try axElements(app, "vc-booth-request")
        XCTAssertTrue(request.contains { $0.label == "Title, artist, key or BPM" && $0.id == "booth.search" }, "the search field's name")
        XCTAssertTrue(request.contains { $0.label == "Request" && $0.traits.contains("header") }, "the sheet's heading")
        let options = ax.filter { $0.isButton && $0.input.count == 1 && $0.label.hasPrefix($0.input[0] + ", ") && $0.label.contains(" BPM") }
        XCTAssertFalse(options.isEmpty, "Booth's options answer to their titles")
    }

    // MARK: 7. Share

    /// A share link's sheet: its name is a heading, Add is a button, and a song already in the library says so
    /// without reading as selected.
    @MainActor
    func testShare() throws {
        let app = try walkLaunch(.madeUp, "-StarhopOpenShare", "mix")
        waitFor(byID(app, "shared.add"), "the shared sheet's Add", settle: 2)
        let ax = try axElements(app, "vc-shared")
        XCTAssertTrue(try element(ax, label: "Add").isButton)
        XCTAssertTrue(try element(ax, label: "Cancel").isButton)
        let inLibrary = ax.filter { $0.label.contains("In your library") }
        XCTAssertFalse(inLibrary.isEmpty)
        for row in inLibrary { XCTAssertFalse(row.traits.contains("selected"), "\(row)") }
    }

    // MARK: 8. Plans and About

    @MainActor
    func testPlansAndAbout() throws {
        let app = try walkLaunch(.madeUp, "-StarhopPro", "free", "-StarhopPlans", "upgrade")
        // It opens once the library is in: the made-up library, as PlansScreenTests have it (Nick's, on the free
        // plan, now and then never showed it within 45 seconds).
        waitFor(byID(app, "plans.title"), "the plans screen", settle: 1, timeout: 45)
        var ax = try axElements(app, "vc-plans")
        XCTAssertTrue(try element(ax, label: "Restore Purchases").isButton)
        XCTAssertTrue(try element(ax, label: "Redeem Code").isButton)
        XCTAssertTrue(try element(ax, label: "Starhop Pro").traits.contains("header"))

        let about = try walkLaunch(.madeUp, "-StarhopPro", "free", "-StarhopAbout", "YES")
        waitFor(byID(about, "about.done"), "About", settle: 1)
        ax = try axElements(about, "vc-about")
        XCTAssertTrue(try element(ax, label: "Done").isButton)
        XCTAssertTrue(try element(ax, label: "Restore Purchases").isButton)
        XCTAssertTrue(try element(ax, label: "Support").traits.contains("link"))
        // The sheet's heading (the iPad's sidebar has an About Starhop button behind it).
        XCTAssertTrue(ax.contains { $0.label == "About Starhop" && $0.traits.contains("header") }, "About's heading")
    }

    // MARK: 9. Onboarding

    @MainActor
    func testOnboarding() throws {
        let app = try walkLaunch(.empty, "-StarhopOnboarding", "YES", "-StarhopOnboardingPage", "2", "-StarhopPro", "free")
        waitFor(byID(app, "onboarding.continue"), "onboarding's Continue", settle: 2)
        let ax = try axElements(app, "vc-onboarding")
        XCTAssertTrue(try element(ax, label: "Continue").isButton)
        XCTAssertTrue(try element(ax, label: "Skip").isButton)
        XCTAssertNotNil(ax.first { $0.label == "Page 2 of 4" }, "the page it's on")
        XCTAssertNotNil(ax.first { $0.traits.contains("header") && $0.label == "Find the way to any request." }, "the page's heading")
    }
}

@MainActor
private extension VoiceControlTests {
    func element(_ elements: [AXElement], label: String, where condition: (AXElement) -> Bool = { _ in true },
                 file: StaticString = #filePath, line: UInt = #line) throws -> AXElement {
        try XCTUnwrap(elements.first { $0.label == label && condition($0) }, "no element labelled '\(label)'", file: file, line: line)
    }

    func element(_ elements: [AXElement], labelPrefix prefix: String, where condition: (AXElement) -> Bool = { _ in true },
                 file: StaticString = #filePath, line: UInt = #line) throws -> AXElement {
        try XCTUnwrap(elements.first { $0.label.hasPrefix(prefix) && condition($0) }, "no element starting '\(prefix)'", file: file, line: line)
    }
}
