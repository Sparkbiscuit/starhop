import XCTest

/// The whole-file reading's states as the Song page, the Library and the Star Map say them
/// (docs/design/analyzer-states.md), on the songs `-StarhopDemoFiles` puts in each state through the real
/// `localFile` rows and queue. App/Debug/DebugFileStates.swift lists the titles: Velvet Receipt is
/// copy-protected, Broken Halo damaged (its file is real, so Read Again reads it), Lost Harbour's file is
/// gone, and `failed` leaves the queue empty so the run is over and the Library's notice shows.
///
/// The two Song pages the audit reads open from the Star Map, as AuditTests' and DynamicTypeTests' do on
/// iPad: beside the Library, the table's selected row is in the audit too, and its 6A badge on the selection
/// reads 4.5:1 only at larger sizes (a finding for the table's owner, not these lines).
final class FileStatesTests: StarhopUITestCase {
    /// A copy-protected file (6): the line says so once, with no action, since nothing he does changes it.
    @MainActor
    func testProtectedFileSaysSo() throws {
        let app = try launch(.empty, "-StarhopDemoFiles", "states", "-StarhopFocus", "Velvet Receipt", "-StarhopSong", "Velvet Receipt")
        waitForSong(app)
        let line = byID(app, "stat.file")
        waitFor(line, "the copy-protected file's line")
        XCTAssertEqual(line.label, "This file is copy-protected, so Starhop can't read it. Nothing is wrong with the file.")
        XCTAssertFalse(byID(app, "stat.file.readAgain").exists, "no Read Again for a copy-protected file")
        XCTAssertFalse(byID(app, "stat.file.locate").exists, "no Locate File… for a file that's there")
        attachShot("file-protected")
        try audit(app, "a copy-protected file's line", known: isPad ? [.sidebar, .inspectorTitle, .tryNextMixLine] : [], checkedAtAX5: true)
    }

    /// A file that's gone (10): the line and its Locate File… link, which opens the system's picker;
    /// Cancel leaves everything as it was.
    @MainActor
    func testMissingFileOffersLocate() throws {
        let app = try launch(.empty, "-StarhopDemoFiles", "states", "-StarhopFocus", "Lost Harbour", "-StarhopSong", "Lost Harbour")
        waitForSong(app)
        let line = byID(app, "stat.file")
        waitFor(line, "the missing file's line")
        XCTAssertEqual(line.label, "Starhop can't find this song's file. It may have moved, or its drive isn't connected.")
        let locate = byID(app, "stat.file.locate")
        XCTAssertTrue(locate.exists, "Locate File… after the words")
        XCTAssertEqual(locate.label, "Locate File…")
        XCTAssertGreaterThanOrEqual(locate.frame.height, 44, "the link's target is 44pt tall")
        attachShot("file-not-found")
        try audit(app, "a missing file's line", known: isPad ? [.sidebar, .inspectorTitle, .tryNextMixLine] : [], checkedAtAX5: true)

        locate.tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "the system's file picker")
        attachShot("file-locate-picker")
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "the picker leaves on Cancel")
        XCTAssertTrue(line.waitForExistence(timeout: 2), "Cancel leaves the line as it was")
        XCTAssertEqual(line.label, "Starhop can't find this song's file. It may have moved, or its drive isn't connected.")
    }

    /// A damaged file (7): Read Again puts it at the front of the queue. The song has estimates, so the line
    /// goes away rather than turning to reading, and this file, a real one, reads: the values come from
    /// the whole file. With `failed`, not `states`: the front of the queue still waits for a free reader,
    /// and `states` keeps the iPhone's one reader on a file that never finishes.
    @MainActor
    func testReadAgainReadsTheFile() throws {
        let app = try launch(.empty, "-StarhopDemoFiles", "failed", "-StarhopSection", "library", "-StarhopSong", "Broken Halo")
        waitForSong(app)
        let line = byID(app, "stat.file")
        waitFor(line, "the damaged file's line")
        XCTAssertEqual(line.label, "Starhop couldn't read this file. It may be damaged.")
        let readAgain = byID(app, "stat.file.readAgain")
        XCTAssertEqual(readAgain.label, "Read Again")
        attachShot("file-damaged")
        readAgain.tap()
        XCTAssertTrue(line.waitForNonExistence(timeout: 10), "the line leaves once the file is being read")
        let wholeFile = byID(app, "stat.wholeFile")
        let read = wholeFile.waitForExistence(timeout: 30)
        attachShot(read ? "file-read-again" : "file-read-again-unread")
        XCTAssertTrue(read, "the file read: its values are the whole file's")
        XCTAssertFalse(line.exists, "it didn't fail again")
    }

    /// The run is over and four files failed (16): one notice heads the Library. Opening it shows those
    /// songs, each with its reason after the artist, with "4 couldn't be read" as the subtitle and Show All in
    /// the toolbar (no token); leaving the list doesn't bring the notice back for the same files.
    @MainActor
    func testNoticeOpensTheList() throws {
        let app = try launch(.empty, "-StarhopDemoFiles", "failed", "-StarhopSection", "library")
        waitForLibrary(app)
        let notice = byID(app, "library.filesNotice")
        waitFor(notice, "the notice about files that couldn't be read", timeout: 30)
        XCTAssertEqual(notice.label, "4 files couldn't be read, Show")
        if isPad {
            XCTAssertEqual(byID(app, "library.filesNotice.dismiss").label, "Dismiss")
        }
        attachShot("library-files-notice")
        try audit(app, "the Library's notice", known: isPad ? [.libraryTable, .sidebar, .demoBPMCells] : [])

        notice.tap()
        // No token: Show All in the toolbar, and the subtitle counts them.
        let clear = byID(app, "library.unread.clear")
        waitFor(clear, "the Couldn't Read list's Show All")
        XCTAssertTrue(element(app, label: "4 couldn't be read").exists, "the subtitle counts them")
        for reason in ["File not found", "Damaged", "Copy-protected", "Over 15 minutes"] {
            let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", reason)).firstMatch
            XCTAssertTrue(row.exists, "a row says \(reason)")
        }
        let read = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Glass Elevator")).firstMatch
        XCTAssertFalse(read.exists, "a song whose file was read isn't in the list")
        attachShot("library-couldnt-read")
        try audit(app, "the Couldn't Read list", known: isPad ? [.libraryTable, .sidebar, .demoBPMCells] : [])

        XCTAssertEqual(clear.label, "Show All Songs")
        clear.tap()
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5), "Show All Songs leaves the list")
        pause(1)
        XCTAssertFalse(notice.exists, "the notice doesn't come back for the same files")
    }

    /// iPad and the Mac: the notice's ✕ puts it away for those files, and the Library stays as it was.
    @MainActor
    func testDismissPutsTheNoticeAway() throws {
        guard isPad else { throw XCTSkip("iPhone's notice is a row with no ✕") }
        let app = try launch(.empty, "-StarhopDemoFiles", "failed", "-StarhopSection", "library")
        waitForLibrary(app)
        let notice = byID(app, "library.filesNotice")
        waitFor(notice, "the notice", timeout: 30)
        byID(app, "library.filesNotice.dismiss").tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5), "✕ puts the notice away")
        XCTAssertFalse(byID(app, "library.unread.clear").exists, "and doesn't open the list")
        try audit(app, "the Library, its notice put away", known: [.libraryTable, .sidebar, .demoBPMCells])
    }

    /// Files being read: the sky's line says so in the Library's words, "Reading files, 3 of 12".
    @MainActor
    func testStarMapSaysFilesAreRead() throws {
        let app = try launch(.empty, "-StarhopDemoFiles", "reading", "-StarhopMapMode", "network")
        let line = byID(app, "starMap.keyFinding")
        waitFor(line, "the sky's line", settle: 0.5, timeout: 30)
        // Apple Music looks for the twelve first (they're made up, so it finds none), then the files show.
        let deadline = Date().addingTimeInterval(60)
        while line.exists, line.label != "Reading files, 3 of 12", Date() < deadline { pause(0.5) }
        XCTAssertEqual(line.label, "Reading files, 3 of 12")
        attachShot("map-reading-files")
    }
}

extension KnownIssue {
    /// The iPad table's BPM cells, which aren't controls (the row is the target, 52pt tall), read by the
    /// audit as hit regions too small, on the `-StarhopDemoFiles` songs (two with no BPM) and not on Nick's
    /// library. Seen with the files notice put away too, so it isn't the notice's (2026-11-18).
    static var demoBPMCells: KnownIssue {
        KnownIssue(name: "the iPad table's BPM cells on the demo songs, as small hit regions", types: .hitRegion,
                   place: .labels(#"^(\d+ BPM|BPM unknown)$"#))
    }

    /// Try Next's mix line in the iPad inspector ("Should work: 122 to 122 BPM (±0.0%), both 6A, same energy,
    /// keys estimated"), which the audit predicts clipped at larger sizes; it isn't the file line's. Since the
    /// rows redesign (docs/design/rows.md, 3) the band's word leads the line, and for Needs a trick the trick
    /// comes before the tempo ("Needs a trick: ride the pitch, 145 to 153 BPM …").
    static var tryNextMixLine: KnownIssue {
        KnownIssue(name: "Try Next's mix line in the iPad inspector", types: .textClipped,
                   place: .labels(#"^([A-Z][a-z]+( [a-z]+)*: )?([^:]+, )?\d+ to \d+ BPM"#))
    }
}
