import Foundation
import Observation
import StarhopCore
import StarhopSources
import StarhopStore

/// One import at a time, from any of the three ways in (docs/design/m0-screens.md, Import): Open Backup…
/// (`fileImporter`), a drop anywhere on the window, or a file opened from Files, AirDrop or Finder. The
/// file is read inside security-scoped access and imported off the main actor through `BackupImporter`,
/// keeping its real name for the report (the name changes nothing about what's read). Each window has its own.
///
/// On the Mac it also runs Import from djay (`importFromDjay`, `DjayImport`), whose result shows in the same
/// sheet; `origin` tells the sheet which words to use.
///
/// The same three ways in take a rekordbox collection (.xml), a CSV playlist (.csv) and music files and
/// folders of them (`ImportFileKind`). Those are read off the main actor (`FileImportReader`) and open their
/// review (`review`, `FileImportSheet`); a file that doesn't read says why in the import sheet.
///
/// Several files at once are several jobs (`ImportJobs`): every music file and folder is one review, and each
/// other file has its own, one after another as each is finished with. Reading a file for its review can be
/// cancelled, and a file that takes too long is given up on (`FileImportReader.readTimeLimit`).
///
/// Imports are never gated: a free library takes everything a file brings. Once the last sheet has gone, if
/// the imports brought a free library over the 20 transitions, the plans sheet offers to keep them all
/// (`PlansReason.bigImport`, through `proGate`). Onboarding (track A2) may take that moment over.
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
    /// The sets the last backup brought into the library (new, or back from a tombstone), newest change first: the
    /// done sheet then leads with Open Set (1.1.1). Empty for djay, which makes none.
    private(set) var madeSetIDs: [String] = []
    private(set) var origin: Origin = .backup
    /// The reading state shows only after 300ms, so a quick import goes straight to its result.
    private(set) var isReadingVisible = false
    /// How many music files are read, of how many, while a folder or several files are: "Reading 37 of 150".
    private(set) var readProgress: ReadProgress?

    struct ReadProgress: Equatable, Sendable {
        var done: Int
        var total: Int
    }
    /// The file picker.
    var isImporterPresented = false
    /// The review of a rekordbox collection, CSV playlist or music files that has read. Its matching stops
    /// when it's let go; the next job starts once its sheet has gone (`sheetDidDismiss`).
    var review: FileImportModel? {
        didSet {
            if review?.id != oldValue?.id { oldValue?.stop() }
        }
    }
    /// Bumped when an import ends, for the success or error haptic.
    private(set) var finishedCount = 0
    private(set) var lastSucceeded = false

    @ObservationIgnored private let library: LibraryModel
    /// The reading of a collection, playlist or music files for its review, so it can be cancelled.
    @ObservationIgnored private var readTask: Task<Void, Never>?
    /// What else was picked, dropped or opened with it: started as each job before it is finished with.
    @ObservationIgnored private var queued: [ImportJobs.Job] = []
    /// The window's free plan, for the offer after an import (`RootView` sets it).
    @ObservationIgnored var proGate = ProGate.allowAll
    /// The library's transitions before the first of the imports now on screen or waiting.
    @ObservationIgnored private var transitionsBefore: Int?

    init(library: LibraryModel) {
        self.library = library
    }

    /// An iPad scene that closes with its review up lets this go; `review`'s `didSet` doesn't run then, so
    /// the matching it started would run on, with no one to see it, until it had asked about every file.
    isolated deinit {
        review?.stop()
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

    /// Closes the sheet. A collection, playlist or music files being read stop being read (that's what Cancel
    /// does); a backup or djay's library being imported is let finish.
    func dismiss() {
        if case .reading = state, origin == .file {
            cancelReading()
            return
        }
        guard !isBusy else { return }
        state = nil
        isReadingVisible = false
    }

    /// A sheet (the import's, or a review) has finished leaving: the next job's sheet may be asked for. Asked
    /// for any sooner, while the old one is still on its way out, iOS drops it, `state` stays set, and later
    /// drops wait until Import… is chosen; so this is the sheet's own `onDismiss`, not a guess at how long
    /// the animation takes.
    func sheetDidDismiss() {
        if releasePendingReview() { return }
        startNextJob()
        if !isOccupied, queued.isEmpty { offerToKeepImports() }
    }

    /// Notes the library's transitions before an import, once the library is open: the first job's count
    /// holds until every job has finished.
    private func countTransitionsBefore() {
        guard transitionsBefore == nil else { return }
        transitionsBefore = try? library.database?.transitions.count()
    }

    /// Every import has finished and its sheets have gone: a free library they took over the limit is
    /// offered the plans, "Keep all N transitions", 0.6s later, once (docs/design/plans-screen.md). Not if
    /// another import has started by then: it never comes up over one.
    private func offerToKeepImports() {
        guard let before = transitionsBefore else { return }
        transitionsBefore = nil
        guard let after = try? library.database?.transitions.count(),
              let reason = PlanAllowance.afterImport(isPro: proGate.isPro, transitionsBefore: before, transitionsAfter: after)
        else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !isOccupied, queued.isEmpty else { return }
            proGate.present(reason)
        }
    }

    /// A review that waits for the reading sheet to leave before its own is asked for.
    @ObservationIgnored private var pendingReview: FileImportModel?

    /// Puts up the review that was waiting for the reading sheet to go. Returns whether there was one.
    @discardableResult
    private func releasePendingReview() -> Bool {
        guard let waiting = pendingReview else { return false }
        pendingReview = nil
        review = waiting
        readTask = nil
        return true
    }

    /// Stops reading a collection, playlist or music files, and drops whatever was waiting behind it: the
    /// reading ends at the next file, and its results are thrown away.
    func cancelReading() {
        readTask?.cancel()
        readTask = nil
        pendingReview = nil
        queued = []
        readProgress = nil
        state = nil
        isReadingVisible = false
    }

    /// A count from the reading, which arrives from off the main actor and may arrive out of order: the
    /// furthest one is kept, and none after the reading is over.
    private func noteReadProgress(done: Int, total: Int) {
        guard case .reading = state, origin == .file, total > 1, done >= (readProgress?.done ?? 0) else { return }
        readProgress = ReadProgress(done: done, total: total)
    }

    /// The file picker's answer: one file, or several music files.
    func handlePicked(_ result: Result<[URL], any Error>) {
        switch result {
        case let .success(urls): importFiles(urls)
        case .failure: break
        }
    }

    /// Dropped items: their file URLs import (files and folders). Returns false when there's nothing to take.
    @discardableResult
    func importDropped(_ urls: [URL]) -> Bool {
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty else { return false }
        importFiles(files)
        return true
    }

    /// Imports what was picked, dropped or opened, all of it: every music file and folder in one review, each
    /// other file in a review or sheet of its own, one after another. What's given while an import is on
    /// screen waits for it.
    func importFiles(_ urls: [URL]) {
        queued += ImportJobs.plan(urls)
        startNextJob()
    }

    /// Something is on screen or being read: the sheet, a review, a read (up to its review's opening).
    private var isOccupied: Bool {
        state != nil || review != nil || readTask != nil
    }

    /// The longest a review waits for the reading sheet to say it has gone before it's put up anyway.
    static let sheetGap: Duration = .seconds(3)

    private func startNextJob() {
        guard !isOccupied, !queued.isEmpty else { return }
        switch queued.removeFirst() {
        case let .music(files, folders):
            readForReview(files, kind: .audio, folders: folders)
        case let .file(url, kind):
            if kind == .backup {
                importFile(at: url)
            } else {
                readForReview([url], kind: kind)
            }
        case .unsupported:
            origin = .file
            finish(.fileFailed(.unsupported), showSheet: true)
        }
    }

    /// Imports the file and shows the sheet. With `showSheet` false (the debug harness), the result is kept
    /// but no sheet comes up. A rekordbox collection, CSV playlist or music file opens its review instead.
    func importFile(at url: URL, showSheet: Bool = true) {
        guard !isOccupied else {
            // Something is being read, or is on screen: this one waits its turn (a few files opened from
            // elsewhere arrive one URL at a time).
            queued += ImportJobs.plan([url])
            return
        }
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
        if showSheet { countTransitionsBefore() }
        madeSetIDs = []
        let setsBefore = Set(((try? database.setlists.all()) ?? []).map(\.id))
        let reveal = revealReadingAfterDelay(showSheet: showSheet)
        let outcome = await Self.read(url, into: database)
        reveal.cancel()
        switch outcome {
        case let .success(report):
            // The sets the backup brought, newest change first as the Sets list has them, for Open Set (1.1.1).
            if report.summary.setlists.added > 0 {
                madeSetIDs = ((try? database.setlists.all()) ?? []).map(\.id).filter { !setsBefore.contains($0) }
            }
            finish(.finished(report), showSheet: showSheet)
            return report
        case let .failure(failure):
            finish(.failed(failure), showSheet: showSheet)
            return nil
        }
    }

    // MARK: - rekordbox, CSV and music files

    /// Reads a rekordbox collection, CSV playlist or music files (and the music in `folders`) off the main
    /// actor, then opens the review. A file that doesn't read shows why in the import sheet. The reading can
    /// be cancelled (`cancelReading`).
    func readForReview(_ urls: [URL], kind: ImportFileKind, folders: [URL] = []) {
        guard !isBusy, let first = urls.first ?? folders.first else { return }
        origin = .file
        let name = urls.count == 1 && folders.isEmpty ? first.lastPathComponent : String(localized: .fileImportFileCount(urls.count))
        state = .reading(fileName: name)
        isReadingVisible = false
        readProgress = nil
        readTask = Task {
            guard kind != .unsupported else {
                finish(.fileFailed(.unsupported), showSheet: true)
                readTask = nil
                return
            }
            let reveal = revealReadingAfterDelay(showSheet: true)
            let outcome = await FileImportReader.read(urls, folders: folders, kind: kind) { [weak self] done, total in
                Task { @MainActor in self?.noteReadProgress(done: done, total: total) }
            }
            reveal.cancel()
            readProgress = nil
            // Cancelled while it read: the sheet is gone already, and the results (and the scopes they hold)
            // go with them.
            guard !Task.isCancelled else { return }
            // Still the read's until its review is up or its failure is on screen: the next job waits for that.
            switch outcome {
            case let .success(read):
                await library.open()
                countTransitionsBefore()
                let wasShowing = isReadingVisible
                state = nil
                isReadingVisible = false
                var matchesCatalog = true
                #if DEBUG
                // The whole-file UI test: the file comes in as its tags have it, with no Apple Music lookup.
                if DebugFlags.bool("StarhopNoCatalog") { matchesCatalog = false }
                #endif
                // A folder's files aren't counted until they're read: name the review for the folder, or by how
                // many files came out of it.
                let reviewName = folders.isEmpty ? name
                    : urls.isEmpty && folders.count == 1 ? folders[0].lastPathComponent
                    : String(localized: .fileImportFileCount(read.batch.tracks.count))
                let ready = FileImportModel(batch: read.batch, fileName: reviewName, files: read.files, matchesCatalog: matchesCatalog)
                if wasShowing {
                    // A sheet asked for while another is still leaving is dropped on iOS (the review "never
                    // showed", on the iPad, once in a full run): so the review waits for the reading sheet's own
                    // onDismiss (`sheetDidDismiss`), and for no more than `sheetGap` if that never comes.
                    pendingReview = ready
                    try? await Task.sleep(for: Self.sheetGap)
                    releasePendingReview()
                } else {
                    review = ready
                    readTask = nil
                }
            case let .failure(failure):
                finish(.fileFailed(failure), showSheet: true)
                readTask = nil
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
        countTransitionsBefore()
        madeSetIDs = []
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
    /// and imports it. Off the main actor. A backup's reading has no Cancel, so the read has the review files'
    /// time limit (`FileData`): one in iCloud Drive that won't download, or on a drive that stopped answering,
    /// held the sheet on "Reading the file…" for good, and every import after it waited behind it.
    @concurrent
    private nonisolated static func read(_ url: URL, into database: StarhopDatabase) async -> Result<BackupOpeningReport, BackupOpeningFailure> {
        guard let data = await FileData.read(url, within: FileImportReader.readTimeLimit) else { return .failure(.unreadable) }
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
}
