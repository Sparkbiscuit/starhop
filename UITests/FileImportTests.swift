import XCTest

/// A file's review (rekordbox XML, CSV, music files), on the made-up files Debug builds carry
/// (`-StarhopFileReview`, App/Debug/ImportReviewFixtures.swift). Apple Music isn't touched: the rekordbox
/// collection is matched to the library only.
final class FileImportTests: StarhopUITestCase {
    /// rekordbox: the review lists the collection, a playlist is ticked as a set and the history's pairs are
    /// all kept, it passes the audit, and Import brings it in with a summary.
    @MainActor
    func testRekordboxReviewImports() throws {
        let app = try launch(.madeUp, "-StarhopSection", "library", "-StarhopFileReview", "rekordbox")
        let importButton = byID(app, "fileImport.import")
        waitFor(importButton, "the review's Import")
        XCTAssertTrue(importButton.isEnabled, "Import, once the collection is matched to the library")
        byID(app, "fileImport.playlist.p0").tap()
        byID(app, "fileImport.selectAllSuggestions").tap()
        try audit(app, "rekordbox review", known: isPad ? [.fileReviewHeader, .fileReviewUnnamed] : [], modal: true)
        importButton.tap()
        let done = byID(app, "fileImport.done")
        waitFor(done, "the summary's Done")
        try audit(app, "rekordbox summary", modal: true)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5), "the sheet leaves after Done")
    }

    // MARK: - A big folder, a slow catalog

    /// Nick pass, 2026-11-25: a folder of 150 music files sat at "Matching 0 of 150" with Import greyed, and
    /// matching held Import. The catalog here is a stand-in (`-StarhopSlowCatalog`) that takes two seconds
    /// over each request, allows a few at once and then one every two seconds, and has none of the songs.
    /// Import is gold the moment the review opens, the count moves while matching goes on, and pressing
    /// Import before it's done brings every song in.
    @MainActor
    func testBigFolderImportsWhileMatching() throws {
        let folder = try makeCrate(count: 150)
        let app = try launch(
            .empty, "-StarhopSection", "library", "-StarhopSlowCatalog", "2000", "-StarhopImportMusic", folder.path
        )
        // Reading 150 files takes seconds on a quiet Mac and minutes on a loaded one (the simulators share the
        // machine with other work); the wait is for that, and the claim below is that Import isn't held by
        // matching once it's up.
        let reading = Date()
        let importButton = byID(app, "fileImport.import")
        waitFor(importButton, "the review's Import", timeout: 300)
        print("FileImportTests: 150 files read and the review up after \(Int(Date().timeIntervalSince(reading))) seconds")
        XCTAssertTrue(importButton.isEnabled, "Import, though matching has only begun")
        let matching = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Matching")).firstMatch
        XCTAssertTrue(matching.waitForExistence(timeout: 10), "the review's title counts the matching")
        XCTAssertTrue(matching.label.hasSuffix("of 150"), "the count is of 150: \(matching.label)")

        // The count moves as answers come in.
        let deadline = Date().addingTimeInterval(60)
        var counted = 0
        while Date() < deadline {
            counted = Int(matching.label.split(separator: " ").dropFirst().first ?? "") ?? 0
            if counted >= 3 { break }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertGreaterThanOrEqual(counted, 3, "the count moved off 0 within a minute: \(matching.label)")
        XCTAssertLessThan(counted, 150, "matching is still going when Import is pressed")

        importButton.tap()
        let done = byID(app, "fileImport.done")
        waitFor(done, "the summary's Done", timeout: 30)
        // Every song came in, the ones with no answer yet as their tags have them.
        let headline = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "150")).firstMatch
        XCTAssertTrue(headline.waitForExistence(timeout: 5), "the summary says 150 songs came in")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5), "the sheet leaves after Done")
    }

    /// Two playlists dropped together are two reviews, one after the other: the second opens once the first
    /// is done and its sheet has gone (a sheet asked for while another is leaving is dropped on iOS, which
    /// left the second one unopened and the import stuck until Import… was chosen).
    @MainActor
    func testTwoPlaylistsOpenOneAfterTheOther() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let folder = root.appending(path: "build/uitest-crates/playlists-\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw XCTSkip("can't write \(folder.path): \(error)")
        }
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        var paths: [String] = []
        for (name, titles) in [("Friday", ["Lantern Road", "Paper Comets"]), ("Saturday", ["Glass Sky", "Low Tide"])] {
            let csv = "Title,Artist\n" + titles.map { "\($0),Mira Vale" }.joined(separator: "\n") + "\n"
            let url = folder.appending(path: name + ".csv")
            try csv.write(to: url, atomically: true, encoding: .utf8)
            paths.append(url.path)
        }
        let app = try launch(.empty, "-StarhopSection", "library", "-StarhopNoCatalog", "YES", "-StarhopImportMusic", paths.joined(separator: "|"))
        for name in ["Friday.csv", "Saturday.csv"] {
            let importButton = byID(app, "fileImport.import")
            waitFor(importButton, "the review of \(name)", timeout: 40)
            XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 10), "\(name)'s review is the one up")
            importButton.tap()
            let done = byID(app, "fileImport.done")
            waitFor(done, "the summary's Done for \(name)", timeout: 20)
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 5), "the sheet leaves after Done for \(name)")
        }
    }

    /// A folder says how many of how many files it has read, as the Library's line does, and Cancel stops the
    /// reading.
    @MainActor
    func testFolderReadingSaysHowManyOfHowMany() throws {
        let folder = try makeCrate(count: 400)
        let app = try launch(.empty, "-StarhopSection", "library", "-StarhopNoCatalog", "YES", "-StarhopImportMusic", folder.path)
        let reading = byID(app, "import.readingTitle")
        XCTAssertTrue(reading.waitForExistence(timeout: 30), "the reading sheet")
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline, !reading.label.contains("of 400") { Thread.sleep(forTimeInterval: 0.25) }
        XCTAssertTrue(reading.label.contains("of 400"), "the reading says how many of how many: \(reading.label)")
        let cancel = byID(app, "import.cancelReading")
        XCTAssertTrue(cancel.exists, "Cancel is on the reading sheet")
        cancel.tap()
        XCTAssertTrue(reading.waitForNonExistence(timeout: 10), "the reading stops and the sheet leaves")
        XCTAssertFalse(byID(app, "fileImport.import").exists, "no review opens after Cancel")
    }

    /// Read Screenshots (docs/design/screenshot-import.md) on djay's history list, one of the reader's fixtures, for
    /// the art director's shots. `-StarhopReadScreenshots <png> -StarhopPasteNotesScroll transitions` opens the
    /// review scrolled to its Transitions: with the switch off it's the list's last row, so it comes up at the foot
    /// (fourteen songs push it below the screen until the review scrolls). `-StarhopLinkInOrder YES` opens it with the
    /// switch on, and the review rests on it with the chain it makes below.
    @MainActor
    func testReadScreenshotsOpensAtLinkThemInOrder() throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Packages/StarhopSources/Tests/StarhopSourcesTests/Screenshots/Fixtures/djay-ipad-dark.png")
        guard FileManager.default.fileExists(atPath: fixture.path) else { throw XCTSkip("no fixture at \(fixture.path)") }
        for linked in [false, true] {
            let app = try launch(.empty, arguments: ["-StarhopReadScreenshots", fixture.path, "-StarhopPasteNotesScroll", "transitions"]
                + (linked ? ["-StarhopLinkInOrder", "YES"] : []))
            let link = byID(app, "pasteNotes.linkInOrder")
            waitFor(link, "Link Them in Order, scrolled to", settle: 2.5, timeout: 40)
            XCTAssertTrue(link.isHittable, "Link Them in Order on screen (\(linked ? "on" : "off"))")
            let window = app.windows.firstMatch.frame
            XCTAssertLessThanOrEqual(link.frame.maxY, window.maxY, "Link Them in Order whole on screen: \(link.frame)")
            XCTAssertEqual(link.value as? String, linked ? "1" : "0", "Link Them in Order \(linked ? "on" : "off")")
            if linked {
                XCTAssertLessThan(link.frame.midY, window.midY, "the review rests on Link Them in Order: \(link.frame)")
            }
            attachShot("screenshots-link-in-order-\(linked ? "on" : "off")", settle: 0.3)
            app.terminate()
        }
    }

    /// Read Screenshots on a screenshot with no songs in it (Settings, one of the reader's fixtures): the empty page's
    /// way on, Choose Other Screenshots…, is its gold in-page action (docs/design/screenshot-import.md, When nothing
    /// is found), under the line and leading-aligned with it, on a 44pt target. Shot: `screenshots-found-nothing`.
    @MainActor
    func testReadScreenshotsFindingNothingOffersOthers() throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Packages/StarhopSources/Tests/StarhopSourcesTests/Screenshots/Fixtures/settings-iphone-dark.png")
        guard FileManager.default.fileExists(atPath: fixture.path) else { throw XCTSkip("no fixture at \(fixture.path)") }
        let app = try launch(.empty, arguments: ["-StarhopReadScreenshots", fixture.path])
        let choose = byID(app, "pasteNotes.chooseScreenshots")
        waitFor(choose, "Choose Other Screenshots… on the empty page", settle: 1, timeout: 40)
        XCTAssertTrue(choose.isHittable, "Choose Other Screenshots… can be tapped")
        XCTAssertEqual(choose.label, "Choose Other Screenshots…", "the action keeps its words, and only them")
        XCTAssertGreaterThanOrEqual(choose.frame.height, 44, "a 44pt target: \(choose.frame)")
        let line = app.staticTexts["Try a screenshot that shows the song titles, like a playlist or a history."]
        XCTAssertTrue(line.exists, "the empty page's line")
        XCTAssertEqual(choose.frame.minX, line.frame.minX, accuracy: 1, "leading-aligned with the line: \(choose.frame), \(line.frame)")
        // 24pt from the line to the words: the target's own room above the words takes some of it.
        let gap = choose.frame.minY - line.frame.maxY
        XCTAssertTrue((8...24).contains(gap), "the action sits under the line, about 24pt to its words: a \(gap)pt gap to its target")
        attachShot("screenshots-found-nothing", settle: 0.3)
        try audit(app, "Read Screenshots, nothing found", modal: true)
    }

    /// Long names in Paste Notes' review (docs/design/whole-names.md, N8), on the long-names library, at the default
    /// size, AX1 and (on the phone) AX3. VoiceOver reads every name whole at every size. At the default size each
    /// title and artist is one line ending in "…" (N8): Glasshouse's song row is as tall as Low Orbit's, and
    /// Glasshouse Summer Anthem (Club Edit) → Tidewater (Extended Night Version) stays one line, less than a line
    /// taller than Low Orbit → Night Ferry for the note it carries. At accessibility sizes the rows are as 1.0 and 5f300d1a had them: the titles wrap whole, and
    /// the long link stacks (From with its rating, then → Into) and takes more room than the short one. The last
    /// line, a new song whose title is one word wider than the row, draws that title at 85% there. Shots:
    /// `<device>-n8-names-paste-songs-<size>`, `-paste-links-<size>`.
    @MainActor
    func testPasteNotesReviewLongNames() throws {
        let token = "Nachtschwärmerhymnenmaschinerieklub"
        let notes = "\(LongNames.glasshouse) > \(LongNames.tidewater) 🔥🔥🔥🔥|Low Orbit > Night Ferry 🔥🔥|"
            + "\(LongNames.tidewater) - \(LongNames.tidewaterArtists)|\(token)"
        for size in longNamesSizes {
            let name = size.shotName
            for part in ["songs", "links"] {
                let app = try launch(.longNames, arguments: [
                    "-StarhopSection", "library", "-StarhopPasteNotes", "YES", "-StarhopPasteNotesText", notes,
                    "-StarhopPasteNotesRead", "YES",
                ] + (part == "links" ? ["-StarhopPasteNotesScroll", "transitions"] : []), textSize: size)
                let first = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "pasteNotes.row.", LongNames.glasshouse))
                    .firstMatch
                waitFor(first, "the review's Glasshouse row (\(name))", settle: 3, timeout: 30)
                if part == "songs" {
                    try assertNamesRead(app, [LongNames.glasshouse, LongNames.glasshouseArtists], on: "Paste Notes' songs (\(name))")
                    if size == .standard {
                        let lowOrbit = app.descendants(matching: .any)
                            .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "pasteNotes.row.", "Low Orbit, "))
                            .firstMatch
                        assertRowsDontGrow([("Low Orbit", lowOrbit), ("Glasshouse", first)], on: "Paste Notes' songs (\(name))")
                    }
                } else {
                    let long = app.descendants(matching: .any).matching(NSPredicate(
                        format: "label BEGINSWITH %@ AND label CONTAINS %@", LongNames.glasshouse, LongNames.tidewater
                    )).firstMatch
                    let short = app.descendants(matching: .any).matching(NSPredicate(
                        format: "label BEGINSWITH %@ AND label CONTAINS %@", "Low Orbit", "Night Ferry"
                    )).firstMatch
                    scrollIntoView(app, long, "the Glasshouse → Tidewater link (\(name))")
                    try assertNamesRead(app, [LongNames.glasshouse, LongNames.tidewater, token], on: "Paste Notes' transitions (\(name))")
                    // One line or stacked, it reads From, then Into, then the rating.
                    let label = long.label
                    if let from = label.range(of: LongNames.glasshouse), let into = label.range(of: LongNames.tidewater),
                       let rating = label.range(of: "Rated 4 of 5") {
                        XCTAssertTrue(from.lowerBound < into.lowerBound && into.lowerBound < rating.lowerBound,
                                      "From, Into, then the rating: \(label)")
                    } else {
                        XCTFail("the long link reads From, Into and its rating: \(label)")
                    }
                    if size == .standard, short.exists {
                        // One line, not stacked: the long link reads its note ("Extended Night Version", from the
                        // title's brackets) under it, which the short one hasn't, but no title line more (a body line
                        // is 22 pt; the short row sits at the list's 52 pt).
                        XCTAssertLessThan(long.frame.height, short.frame.height + 12,
                                          "the long link on one line: \(long.frame) beside \(short.frame)")
                    } else if short.exists {
                        XCTAssertGreaterThan(long.frame.height, short.frame.height + 12,
                                             "the long link stacked and grew: \(long.frame) beside \(short.frame)")
                    }
                }
                attachShot("n8-names-paste-\(part)-\(name)")
                app.terminate()
            }
        }
    }

    /// A folder of `count` copies of analyzer step 1's MP3 fixture, each with its own title and artist tag in
    /// front (the Nick pass's crate), written under this checkout's `build/` and removed after the test.
    private func makeCrate(count: Int) throws -> URL {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let fixture = root.appending(path: "Packages/StarhopAnalysis/Tests/StarhopAnalysisTests/Fixtures/loop-124-a-minor.mp3")
        guard FileManager.default.fileExists(atPath: fixture.path) else { throw XCTSkip("no fixture at \(fixture.path)") }
        let audio = try Data(contentsOf: fixture)
        let folder = root.appending(path: "build/uitest-crates/crate-\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw XCTSkip("can't write \(folder.path): \(error)")
        }
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        for n in 1...count {
            let name = String(format: "Crate Track %03d", n)
            let tag = Self.id3(title: name, artist: "Crate Artist \(n)")
            try (tag + audio).write(to: folder.appending(path: name + ".mp3"))
        }
        return folder
    }

    /// An ID3v2.3 tag with a title and an artist.
    private static func id3(title: String, artist: String) -> Data {
        func frame(_ id: String, _ text: String) -> [UInt8] {
            let body: [UInt8] = [0] + Array(text.utf8)
            let size = UInt32(body.count)
            return Array(id.utf8) + [UInt8(size >> 24), UInt8(size >> 16 & 0xFF), UInt8(size >> 8 & 0xFF), UInt8(size & 0xFF), 0, 0] + body
        }
        let frames = frame("TIT2", title) + frame("TPE1", artist)
        let size = frames.count
        let syncsafe = [UInt8(size >> 21 & 0x7F), UInt8(size >> 14 & 0x7F), UInt8(size >> 7 & 0x7F), UInt8(size & 0x7F)]
        return Data(Array("ID3".utf8) + [3, 0, 0] + syncsafe + frames)
    }
}
