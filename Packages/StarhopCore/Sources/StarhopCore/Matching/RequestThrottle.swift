import Foundation

/// Spaces out requests to a service with a rate limit: a bucket of `burst` requests that refills one every
/// `refillEvery`, as the web's iTunes queue does (12 at once, one more every 3.1 seconds, a little under the
/// public API's 20 a minute). `acquire()` waits for a request's turn; `cooldown(_:)` holds every request
/// back after the service says it's busy.
public actor RequestThrottle {
    private let capacity: Int
    private let refillInterval: Duration
    private let clock = ContinuousClock()
    private var tokens: Int
    private var lastRefill: ContinuousClock.Instant
    private var pausedUntil: ContinuousClock.Instant?

    public init(burst: Int = 12, refillEvery: Duration = .milliseconds(3100)) {
        capacity = max(1, burst)
        refillInterval = refillEvery
        tokens = max(1, burst)
        lastRefill = ContinuousClock().now
    }

    /// Returns when a request may go. Throws if the task is cancelled while it waits.
    public func acquire() async throws {
        while true {
            try Task.checkCancellation()
            let now = clock.now
            refill(at: now)
            var wait = Duration.zero
            if let pausedUntil, pausedUntil > now {
                wait = pausedUntil - now
            }
            if tokens <= 0 {
                wait = max(wait, refillInterval - (now - lastRefill))
            }
            if wait <= .zero {
                tokens -= 1
                return
            }
            try await clock.sleep(for: wait)
        }
    }

    /// Holds every request for `duration` from now (never shortening a hold already in place).
    public func cooldown(_ duration: Duration) {
        let until = clock.now.advanced(by: duration)
        if let pausedUntil, pausedUntil > until { return }
        pausedUntil = until
    }

    private func refill(at now: ContinuousClock.Instant) {
        let intervals = Int((now - lastRefill) / refillInterval)
        guard intervals > 0 else { return }
        tokens = min(capacity, tokens + intervals)
        lastRefill = lastRefill.advanced(by: refillInterval * intervals)
    }
}
