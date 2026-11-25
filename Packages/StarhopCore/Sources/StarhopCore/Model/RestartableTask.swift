import Foundation

/// A piece of background work that can be stopped and started again, and is never running twice at once:
/// the review's matching.
///
/// The matching was a task started once (`start()` did nothing if there was one) and cancelled when the
/// review's view disappeared. On iPhone the sheet's root view appears, disappears and appears again within
/// twenty milliseconds as it's presented: the disappearance cancelled the work, and the second appearance
/// found a task still held and started nothing, so nothing was ever matched (Nick pass, 2026-11-25: "Matching
/// 0 of 150"). Here a stop lets go of the task, so the next start runs, and each run has a number, so an answer
/// that arrives from a run that has been stopped can tell, and be dropped.
@MainActor
public final class RestartableTask {
    private var task: Task<Void, Never>?
    private var generation = 0

    public init() {}

    /// Whether a run is going: started, and neither finished nor stopped.
    public var isRunning: Bool {
        task != nil
    }

    /// Starts `work` unless a run is going (that start is nothing, and returns false). `work` is given the
    /// number of its run, to ask `isCurrent` with.
    @discardableResult
    public func start(_ work: @escaping @MainActor (_ run: Int) async -> Void) -> Bool {
        guard task == nil else { return false }
        generation += 1
        let run = generation
        task = Task { [weak self] in
            await work(run)
            // Finished by itself: it's no longer running, so a later start can run it again. A run that was
            // stopped, or started over, has let go already.
            if self?.generation == run { self?.task = nil }
        }
        return true
    }

    /// Cancels the run and lets go of it: a start after this runs again, and the stopped run's late answers
    /// aren't current.
    public func stop() {
        task?.cancel()
        task = nil
        generation += 1
    }

    /// Whether `run` is the run now going, not one that has since been stopped or started over.
    public func isCurrent(_ run: Int) -> Bool {
        run == generation && task != nil
    }
}
