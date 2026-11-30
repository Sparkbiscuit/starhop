import Foundation

// Editing transitions: the web's addLink, updateLink and the undo of deleteLink (web/src/lib/state.ts).
// Values in, values out: StarhopStore's `LibraryEditor` reads the rows, calls these, and writes the results
// in one transaction.

/// What saving a transition between two songs comes to (`Transition.adding`).
public struct TransitionAddition: Sendable, Hashable {
    /// The transition as it should be stored.
    public var transition: Transition
    /// True when a live transition was already saved for the pair and kind. A tombstoned one doesn't count:
    /// adding it again writes a fresh row under the same ID.
    public var existed: Bool
    /// False only when the live transition already had everything the addition brings, so there's nothing
    /// to write.
    public var changed: Bool

    public init(transition: Transition, existed: Bool, changed: Bool) {
        self.transition = transition
        self.existed = existed
        self.changed = changed
    }
}

extension Transition {
    /// Saving a transition from `from` to `to`, the web's `addLink`, given `existing`, the row stored under
    /// the pair's ID (live, tombstoned, or nil). The ID is derived from the pair and kind, so a mashup is
    /// found from either side.
    ///
    /// - A live transition is never overwritten: `filling` only fills its gaps (an unrated rating, empty
    ///   notes, a missing technique, bars or cue point) and moves its status forward, never back
    ///   (`fillingGaps(from:)`, as re-importing does).
    /// - Otherwise it's a fresh transition with `filling`'s details (its own ends and kind are ignored),
    ///   created at `date`. That includes a tombstoned pair, which comes back as a new row under the same ID.
    public static func adding(
        from: String,
        to: String,
        kind: TransitionKind = .transition,
        filling: Transition? = nil,
        existing: Transition?,
        at date: Date
    ) -> TransitionAddition {
        let incoming = fresh(from: from, to: to, kind: kind, filling: filling, at: date)
        guard let existing, !existing.isDeleted else {
            return TransitionAddition(transition: incoming, existed: false, changed: true)
        }
        var filled = existing.fillingGaps(from: incoming)
        guard filled != existing else {
            return TransitionAddition(transition: existing, existed: true, changed: false)
        }
        filled.updatedAt = date
        return TransitionAddition(transition: filled, existed: true, changed: true)
    }

    /// A new transition with `filling`'s details. A mashup's details saved the other way round are turned
    /// to match, so its cue points stay on their songs.
    static func fresh(from: String, to: String, kind: TransitionKind, filling: Transition?, at date: Date) -> Transition {
        guard let filling else {
            return Transition(from: from, to: to, kind: kind, createdAt: date)
        }
        let flipped = kind == .mashup && filling.from == to && filling.to == from && from != to
        return Transition(
            from: from, to: to, kind: kind, rating: filling.rating, technique: filling.technique, bars: filling.bars,
            outAt: flipped ? filling.inAt : filling.outAt, inAt: flipped ? filling.outAt : filling.inAt,
            notes: filling.notes, fromKey: flipped ? filling.toKey : filling.fromKey,
            toKey: flipped ? filling.fromKey : filling.toKey, status: filling.status, source: filling.source, starred: filling.starred,
            createdAt: date
        )
    }

    /// This transition after `change`, stamped as changed at `date`; nil when `change` changed nothing. Its
    /// ID, ends and kind are constants, and `createdAt` and the tombstone are the store's, so `change` can't
    /// move them, and it never needs to set `updatedAt`. Any status can be chosen here: only adding and
    /// merging keep it from moving back.
    public func edited(at date: Date, _ change: (inout Transition) -> Void) -> Transition? {
        var transition = self
        change(&transition)
        transition.createdAt = createdAt
        transition.deletedAt = deletedAt
        transition.updatedAt = updatedAt
        guard transition != self else { return nil }
        transition.updatedAt = date
        return transition
    }

    /// This deleted transition brought back, as undo does: only while its tombstone is still `stamp`, the
    /// delete being undone (one added again or deleted again since is left alone), and only when both its
    /// songs are in `liveSongIDs`. Stamped as changed at `date`, so sync carries it.
    public func restored(stamp: Date, liveSongIDs: Set<String>, at date: Date) -> Transition? {
        guard Tombstone.matches(deletedAt, stamp), liveSongIDs.contains(from), liveSongIDs.contains(to) else { return nil }
        var transition = self
        transition.deletedAt = nil
        transition.updatedAt = date
        return transition
    }

    /// How many live transitions in `transitions` touch `songID`, out of it or into it (a mashup once, and one
    /// from the song to itself too): what deleting the song takes with it (`LibraryEditor.deleteSongs`), so
    /// its dialog can say how many.
    public static func count(touching songID: String, in transitions: some Sequence<Transition>) -> Int {
        transitions.reduce(0) { count, transition in
            count + (!transition.isDeleted && (transition.from == songID || transition.to == songID) ? 1 : 0)
        }
    }
}
