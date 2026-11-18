import XCTest

/// What VoiceOver reads (docs/design/m0-screens.md, Haptics and accessibility). The map's canvas is one
/// container, "Map around Wasted", holding only the cards, in play order (before, the focus, after); each
/// node card carries its line's facts; keys are spoken with sharps and flats as words, and a missing key
/// is "Key unknown". Song's transition rows read the same way. The simulators run iOS 26.5, older than
/// XCUITest's VoiceOver service (iOS 27), so these read the accessibility tree VoiceOver walks.
final class VoiceOverTests: StarhopUITestCase {
    /// Wasted in focus: brand new chanel$ before it, Ritual and then Saving Up after.
    @MainActor
    func testWastedMapReadsInPlayOrder() throws {
        let app = try launch(.nicks, "-StarhopFocus", "Wasted")
        waitForMap(app, around: "Wasted")
        let labels = try mapLabels(app, around: "Wasted")
        XCTAssertEqual(labels.map(title), ["brand new chanel$", "Wasted", "Ritual", "Saving Up"], "play order")
        guard labels.count == 4 else { return }

        // The focus: its name, key, tempo and energy.
        assertMatches(labels[1], #"^Wasted, Tiësto, Matthew Koma\. 10B, D major\. 112 BPM\. Energy \d+ of 10\.$"#)
        // The spec's own example: an idea after Wasted, a clash, 2.7% faster.
        XCTAssertEqual(labels[2], "Ritual, Tiësto, Jonas Blue & Rita Ora. 2B, F sharp major. 115 BPM. After Wasted. Idea. Clash, up 2.7 percent.")
        // Rated lines say so; step 2 names the song it follows.
        assertMatches(labels[0], #"^brand new chanel\$, Slayyyter\. 2B, F sharp major\. 126 BPM\. Before Wasted\. Tested\. Rated 3 of 5\. .+\.$"#)
        assertMatches(labels[3], #"^Saving Up, Dom Dolla\. 2A, E flat minor\. 130 BPM\. After Ritual\. Tested\. Rated 5 of 5\. .+\.$"#)
        for label in labels {
            XCTAssertFalse(label.contains("♯") || label.contains("♭"), "sharps and flats are words: \(label)")
        }
    }

    /// A song with no key reads "Key unknown" (and "BPM unknown"), on the made-up library.
    @MainActor
    func testMissingKeyReadsKeyUnknown() throws {
        let app = try launch(.madeUp, "-StarhopFocus", "Low Tide")
        waitForMap(app, around: "Low Tide")
        let labels = try mapLabels(app, around: "Low Tide")
        XCTAssertEqual(labels.map(title), ["Night Drive", "Low Tide", "Warehouse Edit"], "play order")
        guard labels.count == 3 else { return }
        XCTAssertEqual(labels[2], "Warehouse Edit, Pier Nine. Key unknown. BPM unknown. After Low Tide. Idea.")
        XCTAssertEqual(labels[1], "Low Tide, Glass Harbor. 2B, F sharp major. 126 BPM. Energy 7 of 10.")
        assertMatches(labels[0], #"^Night Drive, Glass Harbor\. 8A, A minor\. 124 BPM\. Before Low Tide\. Tested\. Rated 3 of 5\. .+\.$"#)
    }

    /// Song's transition rows read like the map's cards: who first, then key, tempo and the line's facts.
    @MainActor
    func testSongTransitionRowsReadLikeTheMap() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSong", "Wasted")
        waitForSong(app)
        let into = app.buttons["Ritual, Tiësto, Jonas Blue & Rita Ora. 2B, F sharp major. 115 BPM. Idea. Clash, up 2.7 percent."]
        XCTAssertTrue(into.exists, "the Mixes Into row for Ritual")
        let from = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "brand new chanel$, Slayyyter. 2B, F sharp major. 126 BPM. Tested. Rated 3 of 5. ")).firstMatch
        XCTAssertTrue(from.exists, "the Comes From row for brand new chanel$")
        // The key badge in the stat strip.
        XCTAssertTrue(element(app, label: "10B, D major").exists, "Wasted's key badge")
        // The length, credited to Apple Music: it came in a web backup on a song with an Apple Music ID.
        let length = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", "Length ", ". Apple Music")).firstMatch
        XCTAssertTrue(length.exists, "Wasted's length, from Apple Music")
    }

    /// A song with no length reads "Length unknown", as a missing key reads "Key unknown".
    @MainActor
    func testMissingLengthReadsLengthUnknown() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopSong", "Low Tide")
        waitForSong(app)
        XCTAssertTrue(element(app, label: "Length unknown").exists, "Low Tide's length")
    }

    /// Each Library row's art says whose preview it plays: "Play Preview", then the song. (Every row's art
    /// read "Play Preview" and nothing more: Mac gate.) Apple Music's songs show under the library's own while
    /// a search is on (LibraryCatalog.swift), with art of their own, so only the library's rows count here.
    @MainActor
    func testLibraryArtSaysWhosePreviewItPlays() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopSearch", "tiesto")
        waitForLibrary(app)
        let art = app.buttons.matching(NSPredicate(format: "label == %@", "Play Preview"))
        waitFor(art.firstMatch, "the rows' art", settle: 0.5)
        // One snapshot, so Apple Music's results arriving midway can't count twice or not at all.
        var values: [String] = []
        func collect(_ element: XCUIElementSnapshot, inCatalog: Bool) {
            let inCatalog = inCatalog || element.identifier.hasPrefix("library.catalog.row.")
            if !inCatalog, element.elementType == .button, element.label == "Play Preview", let value = element.value as? String {
                values.append(value)
            }
            for child in element.children { collect(child, inCatalog: inCatalog) }
        }
        collect(try app.snapshot(), inCatalog: false)
        XCTAssertEqual(values.sorted(), ["Ritual", "Wasted"], "each row's art names its song")
    }
}

@MainActor
private extension VoiceOverTests {
    /// What VoiceOver stops on inside the map's container, in the order the accessibility tree gives it,
    /// which is VoiceOver's: the outermost labelled elements. A card is one element that ignores its
    /// children, so these are the cards, and the test fails if anything else speaks (the lines are
    /// hidden).
    func mapLabels(_ app: XCUIApplication, around title: String) throws -> [String] {
        let screen = try screen(app)
        guard let map = screen.map, map.label == "Map around \(title)" else {
            XCTFail("no element labelled Map around \(title)")
            return []
        }
        let inside = screen.elements.filter { $0.isInside(map) && !$0.label.isEmpty }
        let stops = inside.filter { element in !inside.contains { element.isInside($0) } }
        let others = stops.filter { $0.type != .button }
        XCTAssertTrue(others.isEmpty, "only the cards speak on the map: " + others.map { "'\($0.label)'" }.joined(separator: ", "))
        return stops.map(\.label)
    }

    func title(_ label: String) -> String {
        label.components(separatedBy: ", ").first ?? label
    }

    func assertMatches(_ text: String, _ pattern: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertNotNil(text.range(of: pattern, options: .regularExpression), "\(text) doesn't match \(pattern)", file: file, line: line)
    }
}
