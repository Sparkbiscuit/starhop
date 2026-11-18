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
}
