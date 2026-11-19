import Foundation

/// When the engine fetches and sends. `CloudSyncEngine` runs `CKSyncEngine` with `automaticallySync` off
/// and lets this decide, because the soak (docs/plans/sync.md, 2026-11-18) found that CKSyncEngine's own
/// scheduling only fetches when a push says something changed: started from saved state it doesn't fetch
/// at launch ("not scheduling sync because we have nothing to do"), and its `fetchChanges()` returns at
/// once without asking the server ("no zone IDs needing to be fetched"). So whatever the other device
/// changed while this app was closed (a quit Mac app, a phone the push didn't wake) waited for the next
/// push, which comes only when the other device changes something again. With automatic sync off, every
/// fetch asks the server.
///
/// - **Fetch** at launch, when the app comes to the front (`syncNow()`), and on every push (`fetchNow()`),
///   one at a time: a request while one runs makes one more after it.
/// - **Send** after every change handed to the engine (`sendSoon()`), a moment later so a burst of edits
///   goes in one send, one at a time, and never while a fetch is out: the fetch's merges go up with it.
/// - **Back off** while sends fail or leave changes behind (offline, a conflict being merged, a busy
///   server): 2 seconds, then 4, 8, up to 5 minutes, until a send goes through. Only launch and coming to
///   the front (`syncNow()`) cut a backoff short; new changes join the next try, so a send that keeps
///   failing can't spin.
public actor SyncScheduler {
    public struct Timing: Sendable {
        /// How long a send waits for more changes to join it.
        public var gather: Duration
        /// The first wait after a send that failed or left changes behind; it doubles each time.
        public var firstRetry: Duration
        public var longestRetry: Duration

        public init(gather: Duration = .milliseconds(300), firstRetry: Duration = .seconds(2), longestRetry: Duration = .seconds(300)) {
            self.gather = gather
            self.firstRetry = firstRetry
            self.longestRetry = longestRetry
        }
    }

    private let timing: Timing
    private let fetch: @Sendable () async throws -> Void
    private let send: @Sendable () async throws -> Void
    /// Whether the engine still holds changes to send (records or the zone).
    private let hasChangesToSend: @Sendable () -> Bool

    private var sending: Task<Void, Never>?
    private var sendGeneration = 0
    private var sendAgain = false
    private var backingOff = false
    private var failedSends = 0
    private var fetching: Task<Void, Never>?
    private var fetchAgain = false

    /// How many fetches and sends have run, and the last error one threw, for the debug row and tests.
    public private(set) var fetchCount = 0
    public private(set) var sendCount = 0
    public private(set) var lastError: String?

    public init(
        timing: Timing = Timing(),
        fetch: @escaping @Sendable () async throws -> Void,
        send: @escaping @Sendable () async throws -> Void,
        hasChangesToSend: @escaping @Sendable () -> Bool
    ) {
        self.timing = timing
        self.fetch = fetch
        self.send = send
        self.hasChangesToSend = hasChangesToSend
    }

    /// Launch, the app coming to the front: fetch, then send what's waiting (the fetch's merges included),
    /// without waiting out a backoff.
    public func syncNow() async {
        failedSends = 0
        await fetchNow()
        if backingOff {
            startSending()
        } else {
            sendSoon()
        }
    }

    /// Fetches now (or once more after the fetch that's running) and returns when it's done, so a push
    /// that woke the app in the background is answered before the system suspends it.
    public func fetchNow() async {
        if let fetching {
            fetchAgain = true
            await fetching.value
            return
        }
        let task = Task { await runFetches() }
        fetching = task
        await task.value
    }

    private func runFetches() async {
        repeat {
            fetchAgain = false
            fetchCount += 1
            do {
                try await fetch()
            } catch {
                lastError = "fetch: \(error)"
            }
        } while fetchAgain
        fetching = nil
    }

    /// The engine has changes to send: sends a moment from now, or once more after the send that's running
    /// (after its backoff, if it's backing off).
    public func sendSoon() {
        if sending != nil {
            sendAgain = true
        } else {
            startSending()
        }
    }

    private func startSending() {
        sending?.cancel()
        backingOff = false
        sendGeneration += 1
        let generation = sendGeneration
        sending = Task { await runSends(generation) }
    }

    private func runSends(_ generation: Int) async {
        try? await Task.sleep(for: timing.gather)
        repeat {
            // A fetch that's running is applied first, so what goes up is already merged with it: at launch
            // the pending changes are handed over while the launch's fetch is still out, and sending them
            // then only meets a conflict and goes round again (seen on every launch in the soak).
            while let fetching {
                await fetching.value
            }
            guard !Task.isCancelled else { return }
            sendAgain = false
            sendCount += 1
            var failed = false
            do {
                try await send()
            } catch {
                failed = true
                lastError = "send: \(error)"
            }
            if failed || hasChangesToSend() {
                failedSends += 1
                backingOff = true
                try? await Task.sleep(for: retryDelay)
                guard !Task.isCancelled else { return }
                backingOff = false
                sendAgain = true
            } else {
                failedSends = 0
            }
        } while sendAgain
        if generation == sendGeneration { sending = nil }
    }

    private var retryDelay: Duration {
        let doublings = min(max(failedSends - 1, 0), 16)
        return min(timing.firstRetry * (1 << doublings), timing.longestRetry)
    }

    /// Stops sending and retrying; changes stay in the database for the next launch.
    public func stop() {
        sending?.cancel()
        sending = nil
        backingOff = false
    }
}
