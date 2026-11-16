import Foundation
import Observation
import StarhopCore
import StarhopStore

/// One import at a time, from any of the three ways in (docs/design/m0-screens.md, Import): Open Backup…
/// (`fileImporter`), a drop anywhere on the window, or a file opened from Files, AirDrop or Finder. The
/// file is read inside security-scoped access and imported off the main actor through `BackupImporter`,
/// keeping its real name (an enriched seed's values stay preview estimates). Each window has its own.
@Observable @MainActor
final class ImportModel {
    enum State: Equatable, Sendable {
        case reading(fileName: String)
        case finished(BackupOpeningReport)
        case failed(BackupOpeningFailure)
    }

    /// What the sheet shows; nil when there's no import.
    private(set) var state: State?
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
        case .finished, .failed: true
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
        Task { _ = await run(url, showSheet: showSheet) }
    }

    /// Imports and returns the report, for the debug harness and the done sheet alike.
    func run(_ url: URL, showSheet: Bool) async -> BackupOpeningReport? {
        state = .reading(fileName: url.lastPathComponent)
        isReadingVisible = false
        await library.open()
        guard let database = library.database else {
            finish(.failed(.unreadable), showSheet: showSheet)
            return nil
        }
        let reveal = Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled, case .reading = state, showSheet { isReadingVisible = true }
        }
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

    private func finish(_ result: State, showSheet: Bool) {
        if case .failed = result { lastSucceeded = false } else { lastSucceeded = true }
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
        do {
            return .success(try database.importer.open(data, fileName: url.lastPathComponent))
        } catch {
            return .failure(error)
        }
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
