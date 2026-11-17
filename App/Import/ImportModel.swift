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
@Observable @MainActor
final class ImportModel {
    enum State: Equatable, Sendable {
        case reading(fileName: String)
        case finished(BackupOpeningReport)
        case failed(BackupOpeningFailure)
        /// Import from djay (Mac) didn't finish.
        case djayFailed(DjayImportFailure)
    }

    /// Where the import in `state` comes from, which picks the sheet's words.
    enum Origin: Equatable, Sendable {
        /// A backup file: Open Backup…, a drop, or a file opened from elsewhere.
        case backup
        /// The djay library on this Mac (`DjayImport`).
        case djay
    }

    /// What the sheet shows; nil when there's no import.
    private(set) var state: State?
    private(set) var origin: Origin = .backup
    /// The reading state shows only after 300ms, so a quick import goes straight to its result.
    private(set) var isReadingVisible = false
    /// The file picker.
    var isImporterPresented = false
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
        case .finished, .failed, .djayFailed: true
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

    /// The file picker's answer.
    func handlePicked(_ result: Result<URL, any Error>) {
        switch result {
        case let .success(url): importFile(at: url)
        case .failure: break
        }
    }

    /// Dropped items: the first file URL imports. Returns false when there's nothing to take.
    @discardableResult
    func importDropped(_ urls: [URL]) -> Bool {
        guard let url = urls.first(where: \.isFileURL), !isBusy else { return false }
        importFile(at: url)
        return true
    }

    /// Imports the file and shows the sheet. With `showSheet` false (the debug harness), the result is kept
    /// but no sheet comes up.
    func importFile(at url: URL, showSheet: Bool = true) {
        guard !isBusy else { return }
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
        case .failed, .djayFailed: lastSucceeded = false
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
