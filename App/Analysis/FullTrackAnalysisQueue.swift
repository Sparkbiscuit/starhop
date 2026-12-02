import Foundation
import StarhopAnalysis
import StarhopCore
import StarhopStore
import SwiftUI

/// The app's whole-file reading (docs/plans/analyzer.md, 3.2 to 3.4): `FullTrackQueue` (StarhopStore, where
/// its tests drive it with a stub) reading with `FullTrackAnalyzer`, told what the device is doing, and
/// started at launch (`FullTrackLaunch`).
///
/// Files come from the file import (`FileImportModel.performImport`), each with its security scope still
/// held: the queue keeps a bookmark for each (`localFile`, local only), so a file not read before a quit is
/// read on the next launch, and a file is read again when the analyzer improves. One per app, shared by
/// every window.
extension FullTrackQueue {
    static func app() -> FullTrackQueue {
        #if os(macOS)
        let onMac = true
        #else
        let onMac = false
        #endif
        #if DEBUG
        let read = DebugFileStates.reading(readWholeFile)
        #else
        let read = readWholeFile
        #endif
        return FullTrackQueue(
            versions: Analyzer.fullTrackVersions, maxConcurrent: concurrency(onMac: onMac), bookmarks: .system, read: read
        )
    }

    /// `FullTrackAnalyzer` as the queue asks it: the result as `fullTrackAnalysis` values, each failure as
    /// the queue's own. The analyzer decodes on its own GCD thread, never the cooperative pool.
    nonisolated static let readWholeFile: Read = { url, tempoRange in
        do {
            let result = try await FullTrackAnalyzer.analyze(url, tempoRange: tempoRange)
            let date = EpochMilliseconds.normalized(Date())
            return .read(result.estimates(source: Analyzer.valueSource(fullTrack: true), at: date))
        } catch let error as FullTrackError {
            switch error {
            case .cancelled: return .cancelled
            case .notFound: return .failed(.notFound)
            case .noAudio: return .failed(.noAudio)
            case .protected: return .failed(.protected)
            case .damaged: return .failed(.damaged)
            case .tooLong: return .failed(.tooLong)
            case .silent: return .failed(.silent)
            case .timedOut: return .failed(.timedOut)
            }
        } catch {
            return Task.isCancelled ? .cancelled : .failed(.damaged)
        }
    }
}

/// Starts the whole-file reading at launch and looks again for missing files later. One per app.
///
/// - **At launch,** once the library is open: every song's file state at once (`loadFiles`), then a few
///   seconds on, so launch never waits on it, the look at every file (`checkFiles`): bookmarks resolved,
///   stale ones refreshed, missing files marked, and the files whose song could take a new reading queued.
/// - **Back in front,** when some file was missing or in iCloud: another look, at most every ten minutes, so a
///   drive plugged back in or a download that finished is read without a relaunch.
@MainActor
final class FullTrackLaunch {
    /// How long after the library opens the first look starts.
    static let launchDelay: Duration = .seconds(3)
    /// The least time between two looks for missing files.
    static let lookAgainAfter: TimeInterval = 10 * 60

    private let queue: FullTrackQueue
    private var started = false

    init(queue: FullTrackQueue) {
        self.queue = queue
    }

    /// Later calls do nothing.
    func start(library: LibraryModel) async {
        // Never the sample sky's library (App/Sample/SampleSky.swift): only the person's is ever given here.
        guard !started, !library.isSample else { return }
        started = true
        await library.open()
        guard let database = library.database else { return }
        await queue.loadFiles(from: database)
        try? await Task.sleep(for: Self.launchDelay)
        await queue.checkFiles(in: database)
    }

    func appBecameActive(library: LibraryModel) {
        guard started, queue.hasMissingFiles, let database = library.database,
              let last = queue.lastChecked, Date().timeIntervalSince(last) >= Self.lookAgainAfter else { return }
        Task { await queue.checkFiles(in: database) }
    }
}

/// What the device is doing, for the whole-file queue: Low Power Mode, heat (`thermalState` serious or
/// worse), and on iPhone and iPad whether the app is in the background (the Mac reads on behind other apps).
/// The preview queue hears Low Power Mode and heat too, as nothing new starts for it either.
@MainActor
final class FullTrackConditions {
    private let queue: FullTrackQueue
    private let previews: PreviewAnalysisQueue?
    private var isInBackground = false
    private var observers: [any NSObjectProtocol] = []

    init(queue: FullTrackQueue, previews: PreviewAnalysisQueue? = nil) {
        self.queue = queue
        self.previews = previews
    }

    /// Starts listening. Later calls do nothing.
    func start() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            })
        }
        update()
    }

    /// The app's scene phase: in the background on iPhone and iPad, the file in flight is cancelled and
    /// nothing new starts until the app is back in front.
    func scenePhaseChanged(_ phase: ScenePhase) {
        #if os(iOS)
        switch phase {
        case .background: isInBackground = true
        case .active: isInBackground = false
        default: return
        }
        update()
        #endif
    }

    private func update() {
        let info = ProcessInfo.processInfo
        var conditions = FullTrackQueue.Conditions(
            isLowPower: info.isLowPowerModeEnabled,
            isHot: info.thermalState == .serious || info.thermalState == .critical,
            isInBackground: isInBackground
        )
        // The device's own state, before the debug harness stands in for it on the files.
        previews?.setConditions(isLowPower: conditions.isLowPower, isHot: conditions.isHot)
        #if DEBUG
        DebugFileStates.pause(&conditions)
        #endif
        queue.setConditions(conditions)
    }
}
