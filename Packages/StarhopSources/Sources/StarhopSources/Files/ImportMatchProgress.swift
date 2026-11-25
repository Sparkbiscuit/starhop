import Foundation

/// Where a file import's matching is, and whether Import may run: the gate on the review's button.
///
/// The gate used to be a count (tracks matched fewer than tracks in the file). A choice made by hand on a
/// track still being matched counted, so Import could open with matching still running, and a late result
/// then overwrote the choice; and a resolver that never reported a track kept Import shut for good. The gate
/// is now the matching being finished, which only `finish()` says, and a result for a track the person
/// already chose by hand is refused.
public struct ImportMatchProgress: Sendable, Equatable {
    public let total: Int
    /// Tracks with an answer: matched, or chosen by hand. The count the review's title shows.
    public private(set) var matched: Set<String> = []
    /// Tracks the person chose for.
    public private(set) var chosenByHand: Set<String> = []
    public private(set) var isFinished: Bool

    /// A review of nothing has nothing to wait for.
    public init(total: Int) {
        self.total = total
        isFinished = total == 0
    }

    public var matchedCount: Int {
        matched.count
    }

    /// Matching is still going: Import waits.
    public var isMatching: Bool {
        !isFinished
    }

    /// A track matched.
    public mutating func match(_ id: String) {
        matched.insert(id)
    }

    /// Several tracks matched at once.
    public mutating func match(_ ids: some Sequence<String>) {
        matched.formUnion(ids)
    }

    /// The person chose for a track: it has its answer, and a result that comes later doesn't replace it.
    public mutating func choose(_ id: String) {
        chosenByHand.insert(id)
        matched.insert(id)
    }

    /// Whether a match result for `id` may be taken: not if the person chose for it.
    public func accepts(_ id: String) -> Bool {
        !chosenByHand.contains(id)
    }

    /// Matching ended: every track has what it's going to have, an answer or the file's own. Import may run.
    public mutating func finish() {
        isFinished = true
    }
}
