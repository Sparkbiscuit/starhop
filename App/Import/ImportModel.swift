import Foundation
import Observation
import StarhopCore
import StarhopStore

/// One import at a time, from any of the three ways in (docs/design/m0-screens.md, Import): Open Backup…
/// (`fileImporter`), a drop anywhere on the window, or a file opened from Files, AirDrop or Finder. The
/// file is read inside security-scoped access and imported off the main actor through `BackupImporter`,
/// keeping its real name (an enriched seed's values stay preview estimates). Each window has its own.
///
/// On the Mac it also runs Import from djay (`importFromDjay`, `DjayImport`), whose result shows in the same
/// sheet; `origin` tells the sheet which words to use.
///
/// The same three ways in take a rekordbox collection (.xml), a CSV playlist (.csv) and music files
/// (`ImportFileKind`). Those are read off the main actor (`FileImportReader`) and open their review
/// (`review`, `FileImportSheet`); a file that doesn't read says why in the import sheet.
@Observable @MainActor
final class ImportModel {
    enum State: Equatable, Sendable {
        case reading(fileName: String)
        case finished(BackupOpeningReport)
        case failed(BackupOpeningFailure)
        /// Import from djay (Mac) didn't finish.
        case djayFailed(DjayImportFailure)
        /// A rekordbox collection, CSV playlist or music files didn't read.
        case fileFailed(FileImportFailure)
    }

    /// Where the import in `state` comes from, which picks the sheet's words.
    enum Origin: Equatable, Sendable {
        /// A backup file: Open Backup…, a drop, or a file opened from elsewhere.
        case backup
        /// The djay library on this Mac (`DjayImport`).
        case djay
        /// A rekordbox collection, a CSV playlist or music files, read for their review.
        case file
    }

    /// What the sheet shows; nil when there's no import.
    private(set) var state: State?
    private(set) var origin: Origin = .backup
    /// The reading state shows only after 300ms, so a quick import goes straight to its result.
    private(set) var isReadingVisible = false
    /// The file picker.
    var isImporterPresented = false
    /// The review of a rekordbox collection, CSV playlist or music files that has read.
    var review: FileImportModel?
    /// Bumped when an import ends, for the success or error haptic.
    private(set) var finishedCount = 0
    private(set) var lastSucceeded = false

    @ObservationIgnored private let library: LibraryModel

    init(library: LibraryModel) {
        self.library = library
    }

    /// The sheet is up for a result, or for a read that's taking a while.
    var isSheetPresented: Bool {
        switch state {
        case .none: false
        case .reading: isReadingVisible
        case .finished, .failed, .djayFailed, .fileFailed: true
        }
    }

    var isBusy: Bool {
        if case .reading = state { return true }
        return false
    }

    func presentImporter() {
        guard !isBusy else { return }
        state = nil
        isImporterPresented = true
    }

    func dismiss() {
        guard !isBusy else { return }
        state = nil
        isReadingVisible = false
    }

    /// The file picker's answer: one file, or several music files.
    func handlePicked(_ result: Result<[URL], any Error>) {
        switch result {
        case let .success(urls): importFiles(urls)
        case .failure: break
        }
    }

    /// Dropped items: their file URLs import. Returns false when there's nothing to take.
    @discardableResult
    func importDropped(_ urls: [URL]) -> Bool {
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty, !isBusy else { return false }
        importFiles(files)
        return true
    }

    /// Imports what was picked, dropped or opened: when the first is a music file, every music file among
    /// them, in one review; otherwise the first file, whatever it is.
    func importFiles(_ urls: [URL]) {
        guard !isBusy, let first = urls.first else { return }
        if ImportFileKind(first) == .audio {
            readForReview(urls.filter { ImportFileKind($0) == .audio }, kind: .audio)
        } else {
            importFile(at: first)
        }
    }

    /// Imports the file and shows the sheet. With `showSheet` false (the debug harness), the result is kept
    /// but no sheet comes up. A rekordbox collection, CSV playlist or music file opens its review instead.
    func importFile(at url: URL, showSheet: Bool = true) {
        guard !isBusy else { return }
        let kind = ImportFileKind(url)
        guard kind == .backup else {
            readForReview([url], kind: kind)
            return
        }
        // Busy at once, so nothing else (a second drop, Import from djay) starts in the meantime.
        origin = .backup
        state = .reading(fileName: url.lastPathComponent)
        isReadingVisible = false
        Task { _ = await run(url, showSheet: showSheet) }
    }

    /// Imports and returns the report, for the debug harness and the done sheet alike.
    func run(_ url: URL, showSheet: Bool) async -> BackupOpeningReport? {
        origin = .backup
        state = .reading(fileName: url.lastPathComponent)
        isReadingVisible = false
        await library.open()
        guard let database = library.database else {
            finish(.failed(.unreadable), showSheet: showSheet)
            return nil
        }
        let reveal = revealReadingAfterDelay(showSheet: showSheet)
        let outcome = await Self.read(url, into: database)
        reveal.cancel()
        switch outcome {
        case let .success(report):
            finish(.finished(report), showSheet: showSheet)
            return report
        case let .failure(failure):
            finish(.failed(failure), showSheet: showSheet)
            return nil
        }
    }

    // MARK: - rekordbox, CSV and music files

    /// Reads a rekordbox collection, CSV playlist or music files off the main actor, then opens the review.
    /// A file that doesn't read shows why in the import sheet.
    func readForReview(_ urls: [URL], kind: ImportFileKind) {
        guard !isBusy, let first = urls.first else { return }
        origin = .file
        let name = urls.count == 1 ? first.lastPathComponent : String(localized: .fileImportFileCount(urls.count))
        state = .reading(fileName: name)
        isReadingVisible = false
        Task {
            guard kind != .unsupported else {
                finish(.fileFailed(.unsupported), showSheet: true)
                return
            }
            let reveal = revealReadingAfterDelay(showSheet: true)
            let outcome = await FileImportReader.read(urls, kind: kind)
            reveal.cancel()
            switch outcome {
            case let .success(read):
                await library.open()
                let wasShowing = isReadingVisible
                state = nil
                isReadingVisible = false
                // A sheet asked for while another is still going is dropped on iOS: let the reading one go.
                if wasShowing { try? await Task.sleep(for: .milliseconds(450)) }
                var matchesCatalog = true
                #if DEBUG
                // The whole-file UI test: the file comes in as its tags have it, with no Apple Music lookup.
                if DebugFlags.bool("StarhopNoCatalog") { matchesCatalog = false }
                #endif
                review = FileImportModel(batch: read.batch, fileName: name, files: read.files, matchesCatalog: matchesCatalog)
            case let .failure(failure):
                finish(.fileFailed(failure), showSheet: true)
            }
        }
    }

    #if os(macOS)
    /// Import from djay: reads the djay library on this Mac (a copy of it, off the main actor) and shows the
    /// result in the same sheet as a backup's.
    func importFromDjay() {
        guard !isBusy else { return }
        // Busy at once, so a second click can't start a second import.
        origin = .djay
        state = .reading(fileName: "")
        isReadingVisible = false
        Task { await runDjay() }
    }

    private func runDjay() async {
        await library.open()
        guard let database = library.database else {
            finish(.djayFailed(.unreadable), showSheet: true)
            return
        }
        let reveal = revealReadingAfterDelay(showSheet: true)
        let outcome = await DjayImport.run(into: database)
        reveal.cancel()
        switch outcome {
        case let .success(report):
            // The sheet shows no file name for djay (`ImportSheet`).
            finish(.finished(report.openingReport(named: "")), showSheet: true)
        case let .failure(failure):
            finish(.djayFailed(failure), showSheet: true)
        }
    }
    #endif

    /// Shows the reading state once a read has taken 300ms, so a quick one goes straight to its result.
    private func revealReadingAfterDelay(showSheet: Bool) -> Task<Void, Never> {
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled, case .reading = state, showSheet { isReadingVisible = true }
        }
    }

    private func finish(_ result: State, showSheet: Bool) {
        switch result {
        case .failed, .djayFailed, .fileFailed: lastSucceeded = false
        case .reading, .finished: lastSucceeded = true
        }
        finishedCount += 1
        state = showSheet ? result : nil
        isReadingVisible = false
    }

    /// Reads the file inside its security scope (coordinated, so a file in iCloud Drive downloads first)
    /// and imports it. Off the main actor.
    @concurrent
    private nonisolated static func read(_ url: URL, into database: StarhopDatabase) async -> Result<BackupOpeningReport, BackupOpeningFailure> {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = coordinatedRead(url) else { return .failure(.unreadable) }
        #if !DEBUG
        // Segue was the web prototype and never shipped, so a release build opens Starhop backups only
        // (Nick, 2026-11-17: "Nobody's ever going to use that"). Debug builds keep it for the seed and tests.
        if isSegueBackup(data) { return .failure(.notBackup) }
        #endif
        do {
            return .success(try database.importer.open(data, fileName: url.lastPathComponent))
        } catch {
            return .failure(error)
        }
    }

    /// Whether `data` is a Segue (web prototype) library, by its `app` key.
    nonisolated static func isSegueBackup(_ data: Data) -> Bool {
        struct Header: Decodable { let app: String? }
        return (try? JSONDecoder().decode(Header.self, from: data))?.app == BackupApp.segue.rawValue
    }

    private nonisolated static func coordinatedRead(_ url: URL) -> Data? {
        var data: Data?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinationError) { readURL in
            data = try? Data(contentsOf: readURL)
        }
        return data ?? (try? Data(contentsOf: url))
    }
}
