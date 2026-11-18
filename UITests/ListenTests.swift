import XCTest

/// Listen in Jot (docs/design/listen.md), on starhop-phone and starhop-ipad. The simulator has no microphone,
/// so `-StarhopListen` gives each Listen a canned answer (`DebugListen`): the library's own songs by title,
/// as Shazam would name them, or no match, offline or a refused microphone. Each step waits for what it shows
/// and attaches the art director's gate shot, named "<phone|ipad>-listen-<state>"
/// (Tools/uitests/extract-shots.sh pulls them out). Nick's library, so the songs have Apple Music IDs and the
/// footnote has its Apple Music link.
final class ListenTests: StarhopUITestCase {
    /// On iPad the results' last row, at the sheet's bottom edge, sometimes fails contrast in any Jot audit (on
    /// main too); it's accepted in every Listen audit there, never on Listen's own words.
    @MainActor private var padResults: [KnownIssue] { isPad ? [.jotResultsContrastPad] : [] }

    @MainActor
    private func openJot(_ listen: String, delay: String = "2.5", _ more: String...) throws -> XCUIApplication {
        let app = try launch(.nicks, arguments: ["-StarhopSection", "library", "-StarhopListen", listen,
                                                 "-StarhopListenDelay", delay, "-StarhopJot", "open"] + more)
        waitFor(byID(app, "jot.listen.from"), "Listen in Jot's From field", settle: 0.8)
        return app
    }

    /// The field has keyboard focus (within a few seconds). On iPhone the keyboard is up too.
    @MainActor
    private func assertFocused(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(4)
        var focused = false
        while Date() < deadline {
            if (element.value(forKey: "hasKeyboardFocus") as? Bool) == true { focused = true; break }
            pause(0.2)
        }
        XCTAssertTrue(focused, message, file: file, line: line)
        if !isPad {
            XCTAssertTrue(XCUIApplication().keyboards.firstMatch.waitForExistence(timeout: 3), "the keyboard, after: " + message,
                          file: file, line: line)
        }
    }

    @MainActor
    private func field(_ app: XCUIApplication, _ label: String, holds title: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ AND value BEGINSWITH %@", label, title)).firstMatch
    }

    /// The party: Listen in From names Ritual, Listen in Into names Saving Up, the pair saves as Heard with
    /// the dated note, and the sheet stays with Saving Up moved up into From, listening for the next song.
    @MainActor
    func testHeardPairSavesAndListensOn() throws {
        let app = try openJot("match:Ritual,Saving Up,Wasted")
        XCTAssertTrue(byID(app, "jot.listen.into").exists, "Listen in Into too")
        if app.keyboards.firstMatch.waitForExistence(timeout: 3) { pause(1.5) }
        attachShot("listen-idle")

        byID(app, "jot.listen.from").tap()
        waitFor(byID(app, "jot.listening"), "From listening", settle: 0.6)
        XCTAssertTrue(byID(app, "jot.listen.stop").exists, "Stop while listening")
        attachShot("listen-listening", settle: 0.3)

        waitFor(byID(app, "jot.listen.matched.from"), "Matched by Shazam under From", settle: 1)
        XCTAssertTrue(field(app, "From", holds: "Ritual").exists, "Ritual in From")
        XCTAssertTrue(byID(app, "jot.listen.appleMusic.from").exists, "the Apple Music link for a match on Apple Music")
        XCTAssertEqual(byID(app, "jot.into").placeholderValue, "Listen for the next song")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "no keyboard after a match")
        attachShot("listen-from-matched")
        try audit(app, "Jot, From heard", known: [.chips, .jotChips] + padResults, modal: true)

        byID(app, "jot.listen.into").tap()
        waitFor(byID(app, "jot.listen.savesAsHeard"), "Saves as Heard, both songs heard", settle: 1)
        XCTAssertTrue(field(app, "Into", holds: "Saving Up").exists, "Saving Up in Into")
        let notes = byID(app, "jot.notes")
        XCTAssertTrue(notes.placeholderValue?.hasPrefix("Heard ") == true, "the dated note: \(notes.placeholderValue ?? "none")")
        attachShot("listen-both-matched")
        try audit(app, "Jot, both heard", known: [.chips, .jotChips] + padResults, modal: true)

        let save = byID(app, "jot.save")
        XCTAssertTrue(save.isEnabled, "Save, once both songs are in")
        save.tap()
        let movedUp = field(app, "From", holds: "Saving Up")
        waitFor(movedUp, "Saving Up moved up into From after Save", settle: 1)
        XCTAssertTrue(byID(app, "jot.listen.into").exists, "Into empty, Listen ready")
        XCTAssertEqual(byID(app, "jot.into").placeholderValue, "Listen for the next song")
        XCTAssertTrue(byID(app, "jot.save").exists, "the sheet stayed open")
        attachShot("listen-after-save")

        // B to C, without leaving the sheet.
        byID(app, "jot.listen.into").tap()
        waitFor(field(app, "Into", holds: "Wasted"), "Wasted in Into", settle: 0.5)
        byID(app, "jot.save").tap()
        waitFor(field(app, "From", holds: "Wasted"), "Wasted moved up into From after the second Save", settle: 0.5)
    }

    /// Into hears the song From holds: it isn't filled, and the footnote says so.
    @MainActor
    func testSameSongAgain() throws {
        let app = try openJot("same", delay: "1")
        byID(app, "jot.listen.from").tap()
        waitFor(byID(app, "jot.listen.matched.from"), "From heard", settle: 0.5)
        byID(app, "jot.listen.into").tap()
        let note = byID(app, "jot.listen.note.into")
        waitFor(note, "the same-song footnote under Into", settle: 1)
        XCTAssertTrue(note.label.hasPrefix("Still "), note.label)
        XCTAssertTrue(byID(app, "jot.listen.into").exists, "Into stays empty with Listen ready")
        attachShot("listen-same")
    }

    /// No match: the field comes back with the plain footnote and Try Again.
    @MainActor
    func testNoMatch() throws {
        let app = try openJot("nomatch", delay: "1")
        byID(app, "jot.listen.from").tap()
        waitFor(byID(app, "jot.listen.tryAgain"), "Try Again after no match", settle: 1)
        XCTAssertEqual(byID(app, "jot.listen.note.from").label,
                       "Shazam couldn't name it. DJ edits and pitched mixes often don't match.")
        XCTAssertTrue(byID(app, "jot.from").exists, "From's field is back")
        assertFocused(byID(app, "jot.from"), "From takes focus after no match")
        if app.keyboards.firstMatch.waitForExistence(timeout: 3) { pause(1.5) }
        attachShot("listen-nomatch")
        try audit(app, "Jot, no match", known: padResults, modal: true)
    }

    /// Offline: the footnote says to type instead.
    @MainActor
    func testOffline() throws {
        let app = try openJot("offline", delay: "1")
        byID(app, "jot.listen.from").tap()
        let note = byID(app, "jot.listen.note.from")
        waitFor(note, "the offline footnote", settle: 1)
        XCTAssertEqual(note.label, "Listening needs the internet. Type the song instead.")
        assertFocused(byID(app, "jot.from"), "From takes focus after offline")
        if app.keyboards.firstMatch.waitForExistence(timeout: 3) { pause(1.5) }
        attachShot("listen-offline")
    }

    /// The microphone refused: nothing listens, and Open Settings is offered.
    @MainActor
    func testDenied() throws {
        let app = try openJot("denied", delay: "1")
        byID(app, "jot.listen.from").tap()
        waitFor(byID(app, "jot.listen.openSettings"), "Open Settings", settle: 1)
        XCTAssertFalse(byID(app, "jot.listening").exists, "nothing listened")
        XCTAssertEqual(byID(app, "jot.listen.note.from").label, "Starhop can't listen without the microphone.")
        attachShot("listen-denied")
        try audit(app, "Jot, microphone refused", known: padResults, modal: true)
    }

    /// Accessibility Large: the footnote wraps and nothing in the field pushes the Listen button out.
    @MainActor
    func testLargeText() throws {
        let app = try openJot("match:Ritual", delay: "1", "-UIPreferredContentSizeCategoryName",
                              "UICTContentSizeCategoryAccessibilityL")
        byID(app, "jot.listen.from").tap()
        waitFor(byID(app, "jot.listen.matched.from"), "From heard", settle: 1)
        let listen = byID(app, "jot.listen.into")
        XCTAssertTrue(listen.isHittable, "Into's Listen on screen at AX L")
        XCTAssertGreaterThanOrEqual(listen.frame.width, 44)
        let matched = byID(app, "jot.listen.matched.from"), link = byID(app, "jot.listen.appleMusic.from")
        XCTAssertGreaterThanOrEqual(link.frame.midY, matched.frame.maxY, "Apple Music under Matched by Shazam at AX L")
        XCTAssertLessThanOrEqual(abs(link.frame.minX - matched.frame.minX), 40, "both leading")
        XCTAssertGreaterThan(link.frame.width, link.frame.height, "Apple Music on one line, not a letter a line")
        attachShot("listen-axl")
    }

    /// `starhop://listen` (the Listen quick action and control): Jot opens with From already listening.
    @MainActor
    func testListenLinkOpensJotListening() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopListen", "match:Ritual",
                             "-StarhopListenDelay", "4")
        waitForLibrary(app)
        app.open(try XCTUnwrap(URL(string: "starhop://listen")))
        waitFor(byID(app, "jot.listening"), "From listening, after starhop://listen", settle: 0.3)
        waitFor(byID(app, "jot.listen.matched.from"), "From heard", settle: 0.3)
    }
}

extension KnownIssue {
    /// Jot's song chips, the Mashup capsule and the hop's relation word, which these tests are the first to
    /// audit with songs in Jot: a chip's title and artists keep to one line by design (JotChip) and VoiceOver
    /// reads the whole of both; Mashup is a 32pt capsule; "Relative" is a `.caption2` relation chip, as
    /// `chips` describes, in words. Matched on the songs these tests pick. Left to Jot's owner (2026-11-18).
    static var jotChips: KnownIssue {
        KnownIssue(name: "Jot's song chips, Mashup and the relation word as the audit predicts them",
                   types: [.textClipped, .dynamicType],
                   place: .labels("^(Ritual|Saving Up|Wasted|Tiësto, Jonas Blue & Rita Ora|Dom Dolla|Tiësto, Matthew Koma|Mashup|Relative)$"))
    }

    /// The iPad's Jot results: the audit fails the contrast of the last rows the sheet shows ("Sammy Virji &
    /// Skepta", "1A"; "Kein Kokain", "11B", "154"). SprintTests.testJotATransition fails the same way on
    /// main before Listen (build/uitests/ipad-20261118-082616.log in the main checkout). Left to Jot's owner.
    /// Listen's own words are left out, so a contrast failure on them still fails.
    static var jotResultsContrastPad: KnownIssue {
        KnownIssue(name: "the iPad Jot results' last rows as the audit measures their contrast", types: .contrast,
                   place: .labels(#"^(?!(Try Again|Open Settings|Matched by Shazam|Apple Music|Saves as Heard|Shazam couldn't.*|Listening needs.*|Starhop can't.*|Still .*)$).*$"#))
    }
}
