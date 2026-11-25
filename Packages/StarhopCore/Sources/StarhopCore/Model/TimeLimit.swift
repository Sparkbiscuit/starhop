import Foundation

/// A time limit on one piece of work that may never come back: a music file on a drive that stopped
/// answering, an iCloud file that won't download, a coordinated read that waits for a lock (the import's
/// reading had no limit, and a stuck file held the whole import in "Reading the file…" with nothing to press).
public enum TimeLimit {
    /// The result of `operation`, or nil when it hasn't finished in `limit`, or the caller was cancelled
    /// first. The operation is cancelled when time runs out. One that ignores cancellation (a blocking call)
    /// is left to finish on its own, and its result thrown away: the caller gets its answer on time either way.
    public static func run<Value: Sendable>(
        _ limit: Duration, _ operation: @escaping @Sendable () async -> Value
    ) async -> Value? {
        let race = Race<Value>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Value?, Never>) in
                race.install(continuation)
                race.add(Task { race.finish(await operation()) })
                race.add(Task {
                    try? await Task.sleep(for: limit)
                    race.finish(nil)
                })
            }
        } onCancel: {
            race.finish(nil)
        }
    }

    /// The first of the work and the timer to finish answers; the other is cancelled.
    private final class Race<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Value?, Never>?
        private var tasks: [Task<Void, Never>] = []
        private var answer: Value??

        func install(_ continuation: CheckedContinuation<Value?, Never>) {
            lock.lock()
            // Cancelled before it started: answered already.
            if let answer {
                lock.unlock()
                continuation.resume(returning: answer)
            } else {
                self.continuation = continuation
                lock.unlock()
            }
        }

        func add(_ task: Task<Void, Never>) {
            lock.lock()
            let finished = answer != nil
            if !finished { tasks.append(task) }
            lock.unlock()
            if finished { task.cancel() }
        }

        func finish(_ value: Value?) {
            lock.lock()
            guard answer == nil else {
                lock.unlock()
                return
            }
            answer = .some(value)
            let waiting = continuation
            continuation = nil
            let running = tasks
            tasks = []
            lock.unlock()
            for task in running { task.cancel() }
            waiting?.resume(returning: value)
        }
    }
}
