import Foundation
import Testing
@testable import StarhopCore

/// The review's matching survives the sheet that presents it appearing, disappearing and appearing again
/// within twenty milliseconds (iPhone; Nick pass, 2026-11-25).
@MainActor
@Suite("Restartable task: stopped and started again, never twice at once")
struct RestartableTaskTests {
    /// Waits, a few milliseconds at a time, until `condition` holds (up to ten seconds).
    private func until(_ condition: () -> Bool) async {
        for _ in 0..<1_000 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    /// Work that runs until it's cancelled, and says it started and how it ended.
    private final class Log {
        var started: [Int] = []
        var cancelled: [Int] = []
        var finished: [Int] = []
    }

    private func longWork(_ log: Log) -> @MainActor (Int) async -> Void {
        { run in
            log.started.append(run)
            do {
                try await Task.sleep(for: .seconds(60))
                log.finished.append(run)
            } catch {
                log.cancelled.append(run)
            }
        }
    }

    @Test("Appear, disappear, appear: the stop cancels the first run and the second start runs")
    func theFlicker() async {
        let log = Log()
        let matching = RestartableTask()
        // The sheet's root appears (.task starts the work), disappears (stop), and appears again (start).
        #expect(matching.start(longWork(log)))
        await until { log.started.count == 1 }
        matching.stop()
        #expect(matching.start(longWork(log)))
        await until { log.started.count == 2 }
        // The first run was cancelled; the second is the one going.
        await until { log.cancelled.count == 1 }
        #expect(log.started.count == 2 && log.started[0] != log.started[1])
        #expect(log.cancelled == [log.started[0]])
        #expect(matching.isRunning)
        #expect(!matching.isCurrent(log.started[0]))
        #expect(matching.isCurrent(log.started[1]))
        matching.stop()
        await until { log.cancelled.count == 2 }
        #expect(!matching.isRunning)
    }

    @Test("The old design: a stop that doesn't let go leaves every later start a no-op")
    func theOldDesignFailed() async {
        // What FileImportModel did: cancel, keep the task, and start only when there's none.
        var held: Task<Void, Never>?
        var starts = 0
        func start() {
            guard held == nil else { return }
            starts += 1
            held = Task { try? await Task.sleep(for: .seconds(60)) }
        }
        start()
        held?.cancel()
        start()
        #expect(starts == 1)
        held?.cancel()
    }

    @Test("A second start while a run is going is nothing")
    func startTwice() async {
        let log = Log()
        let matching = RestartableTask()
        #expect(matching.start(longWork(log)))
        #expect(!matching.start(longWork(log)))
        await until { log.started.count == 1 }
        #expect(log.started.count == 1)
        matching.stop()
        await until { log.cancelled.count == 1 }
    }

    @Test("A run that finishes by itself lets go, so a later start runs again")
    func finishThenStart() async {
        let matching = RestartableTask()
        var runs = 0
        #expect(matching.start { _ in runs += 1 })
        await until { !matching.isRunning }
        #expect(runs == 1)
        #expect(matching.start { _ in runs += 1 })
        await until { runs == 2 && !matching.isRunning }
        #expect(runs == 2)
    }

    @Test("Answers from a stopped run aren't current; the new run's are")
    func staleAnswers() async {
        let matching = RestartableTask()
        var seen: [Int] = []
        let log = Log()
        matching.start { run in
            seen.append(run)
            await longWork(log)(run)
        }
        await until { seen.count == 1 }
        let first = seen[0]
        #expect(matching.isCurrent(first))
        matching.stop()
        #expect(!matching.isCurrent(first))
        matching.start { run in
            seen.append(run)
            await longWork(log)(run)
        }
        await until { seen.count == 2 }
        #expect(!matching.isCurrent(first))
        #expect(matching.isCurrent(seen[1]))
        matching.stop()
    }

    @Test("Stopping with nothing running is nothing")
    func stopWithNothing() {
        let matching = RestartableTask()
        matching.stop()
        #expect(!matching.isRunning)
        #expect(matching.start { _ in })
    }
}
