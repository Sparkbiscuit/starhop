import Foundation
import StarhopAnalysis
import StarhopCore
import StarhopStore
import SwiftUI

/// The app's whole-file reading (docs/plans/analyzer.md, 3.2): `FullTrackQueue` (StarhopStore, where its
/// tests drive it with a stub) reading with `FullTrackAnalyzer`, and told what the device is doing.
///
/// Files come from the file import (`FileImportModel.performImport`), each with its security scope still
/// held, and the reading lands on the song the file landed on. One per app, shared by every window.
///
/// The known limit until step 5's bookmarks: a file is readable only while this launch holds its scope, so a
/// quit mid-read leaves the rest unread until the files are imported again.
extension FullTrackQueue {
    static func app() -> FullTrackQueue {
        #if os(macOS)
        let onMac = true
        #else
        let onMac = false
        #endif
        return FullTrackQueue(
            versions: Analyzer.fullTrackVersions, maxConcurrent: concurrency(onMac: onMac), read: readWholeFile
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

/// What the device is doing, for the whole-file queue: Low Power Mode, heat (`thermalState` serious or
/// worse), and on iPhone and iPad whether the app is in the background (the Mac reads on behind other apps).
@MainActor
final class FullTrackConditions {
    private let queue: FullTrackQueue
    private var isInBackground = false
    private var observers: [any NSObjectProtocol] = []

    init(queue: FullTrackQueue) {
        self.queue = queue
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
        queue.setConditions(FullTrackQueue.Conditions(
            isLowPower: info.isLowPowerModeEnabled,
            isHot: info.thermalState == .serious || info.thermalState == .critical,
            isInBackground: isInBackground
        ))
    }
}
