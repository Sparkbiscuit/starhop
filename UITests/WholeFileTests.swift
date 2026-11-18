import XCTest

/// A music file read from start to end after its import (docs/plans/analyzer.md, step 3): the import's
/// review, Import, then the song's BPM and key from the whole file, through the real path (the file's tags,
/// `FullTrackQueue`, `FullTrackAnalyzer`). The file is analyzer step 1's synthetic fixture: five seconds of
/// a drum loop at 124 BPM over an A minor pad, with no tags, so it comes in titled by its name. Apple Music
/// isn't asked (`-StarhopNoCatalog`), so the song is the file's own.
final class WholeFileTests: StarhopUITestCase {
    @MainActor
    func testImportedFileGetsBPMAndKey() throws {
        let path = try Self.fixtureAudio()
        let app = try launch(.empty, "-StarhopSection", "library", "-StarhopNoCatalog", "YES", "-StarhopImportMusic", path)
        let importButton = byID(app, "fileImport.import")
        waitFor(importButton, "the review's Import")
        XCTAssertTrue(importButton.isEnabled, "Import, once the file is in the review")
        importButton.tap()
        let done = byID(app, "fileImport.done")
        waitFor(done, "the summary's Done")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5), "the sheet leaves after Done")

        waitForLibrary(app)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "loop-124-a-minor")).firstMatch
        waitFor(row, "the file's row in the Library", settle: 0.5)
        row.tap()
        waitForSong(app)

        // The whole-file reading takes about a second; the page says so once all three are in.
        let wholeFile = byID(app, "stat.wholeFile")
        XCTAssertTrue(wholeFile.waitForExistence(timeout: 30), "the Song page says the values came from the whole file")
        XCTAssertEqual(wholeFile.label, "Read from the whole file")
        let bpm = byID(app, "stat.bpm")
        let key = byID(app, "stat.key")
        XCTAssertTrue(bpm.exists && key.exists, "the BPM and key tiles")
        XCTAssertNotNil(bpm.label.range(of: #"\b12[34](\.\d)?\b"#, options: .regularExpression), "124 BPM, read: \(bpm.label)")
        XCTAssertTrue(key.label.contains("8A") || key.label.contains("A minor"), "A minor, read: \(key.label)")
        attachShot("song-whole-file", settle: 0.3)
    }

    /// Analyzer step 1's MP3 fixture, read by the app from this checkout on the Mac's disk by its path.
    private static func fixtureAudio() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appending(path: "Packages/StarhopAnalysis/Tests/StarhopAnalysisTests/Fixtures/loop-124-a-minor.mp3")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("no fixture at \(url.path)")
        }
        return url.path
    }
}
