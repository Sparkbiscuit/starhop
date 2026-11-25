import Foundation

/// Which songs the catalog backfill has asked Apple Music about this launch, and which of those it couldn't
/// ask, so a lookup that failed for want of a connection is tried again without a relaunch, and one that
/// fails for good never loops.
///
/// - A song that was asked and answered (found, or no sure match) is done until the next launch.
/// - A song whose ask failed (`CatalogBackfill.Result.failed`: no connection, a busy service) is
///   *unanswered*. It waits for a reason to try again:
///   - **conditions changed**: the app came to the front, or the network path changed. These aren't the
///     song's doing and are rare, so each one gives every unanswered song a fresh start, and the timer's
///     rounds begin again;
///   - **the timer**: a minute after a run that left songs unanswered, as the analysis queue waits on a
///     failed preview. It tries up to `timerRetryLimit` times in a row; after that only a change in the
///     conditions asks again, so a song or a service that always fails costs five asks, not a loop.
public struct BackfillAttempts: Sendable {
    /// How many times in a row the timer may free the unanswered songs before it stops.
    public static let timerRetryLimit = 5

    /// Every song asked this launch, answered or not.
    public private(set) var asked: Set<String> = []
    /// The asked songs whose ask failed.
    public private(set) var unanswered: Set<String> = []
    /// Timer rounds since the conditions last changed or a run last ended with nothing unanswered.
    public private(set) var timerRounds = 0

    public init() {}

    public func wasAsked(_ id: String) -> Bool {
        asked.contains(id)
    }

    /// These songs are being asked now.
    public mutating func asking(_ ids: some Sequence<String>) {
        asked.formUnion(ids)
    }

    /// The ask for `id` failed: it waits for a retry.
    public mutating func couldNotAsk(_ id: String) {
        unanswered.insert(id)
    }

    /// The ask for `id` came back with an answer, a match or none: it's done, even if an earlier ask failed.
    public mutating func answered(_ id: String) {
        unanswered.remove(id)
    }

    /// The songs that still want something are `wanted`: an unanswered song that has since been filled in,
    /// or deleted, isn't waiting for anything.
    public mutating func keepUnanswered(among wanted: Set<String>) {
        unanswered.formIntersection(wanted)
    }

    /// A run ended. With nothing unanswered the timer's count starts over.
    public mutating func runEnded() {
        if unanswered.isEmpty { timerRounds = 0 }
    }

    /// Whether the timer should be set: songs are unanswered and it hasn't used up its rounds.
    public var wantsTimer: Bool {
        !unanswered.isEmpty && timerRounds < Self.timerRetryLimit
    }

    /// The timer went off: the unanswered songs may be asked again, and this was one of the timer's rounds.
    /// Returns whether there were any to free.
    @discardableResult
    public mutating func timerFired() -> Bool {
        guard wantsTimer else { return false }
        timerRounds += 1
        return freeUnanswered()
    }

    /// The app came to the front, or the network path changed: every unanswered song may be asked again, and
    /// the timer's rounds start over. Returns whether there were any to free.
    @discardableResult
    public mutating func conditionsChanged() -> Bool {
        timerRounds = 0
        return freeUnanswered()
    }

    private mutating func freeUnanswered() -> Bool {
        guard !unanswered.isEmpty else { return false }
        asked.subtract(unanswered)
        unanswered = []
        return true
    }
}
