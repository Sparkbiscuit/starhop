import Foundation
import StarhopCore

/// One destructive edit, and what undoing it puts back (`LibraryEditor.undo(_:at:)`).
///
/// Only destructive actions make one, as on the web: deleting a transition, songs, a set or an idea, and
/// removing slots from a set. Edits don't; the app reverses those with `EditStep`s. An entry keeps IDs and the delete's tombstone stamp, never copies of the
/// rows, so undo restores the rows the database still holds: it clears `deletedAt` only where it still
/// equals the stamp. A row added again or deleted again since is left alone, as the web's `putBack` never
/// writes over newer records, which also makes undoing an entry a second time do nothing.
///
/// Values only: `action` carries the names the app needs to word the undo (its action name and banner),
/// taken when the action happened, since the songs or set may be gone by the time it's shown.
public struct UndoEntry: Sendable, Hashable, Identifiable {
    /// What the entry undoes.
    public enum Action: Sendable, Hashable {
        /// A transition or mashup deleted. The titles are nil for a song the library doesn't have.
        case deleteTransition(kind: TransitionKind, fromTitle: String?, toTitle: String?)
        /// Songs deleted, with their transitions and set slots. Titles in the order the delete named them.
        case deleteSongs(titles: [String])
        /// One slot removed from a set or chain.
        case removeFromSetlist(setlistName: String, kind: Setlist.Kind, songTitle: String?)
        /// A set or chain deleted.
        case deleteSetlist(name: String, kind: Setlist.Kind)
        /// An idea deleted. The web had no undo for this; the M1 look does (docs/design/m1-screens.md, Undo
        /// and deleting).
        case deleteIdea(text: String)
    }

    /// Unique per entry, for the banner and the undo stack.
    public let id: UUID
    public let action: Action
    /// When the action happened, to the millisecond. For a delete it's also the tombstone stamp on every row
    /// it removed.
    public let date: Date
    /// Songs the action tombstoned.
    public let songIDs: [String]
    /// Transitions the action tombstoned.
    public let transitionIDs: [String]
    /// Sets and chains the action tombstoned.
    public let setlistIDs: [String]
    /// Slots the action took out of live sets, by set ID, each with its old index, in running order.
    public let removedSlots: [String: [Setlist.RemovedItem]]
    /// Ideas the action tombstoned.
    public let ideaIDs: [String]

    init(
        action: Action,
        date: Date,
        songIDs: [String] = [],
        transitionIDs: [String] = [],
        setlistIDs: [String] = [],
        removedSlots: [String: [Setlist.RemovedItem]] = [:],
        ideaIDs: [String] = []
    ) {
        self.id = UUID()
        self.action = action
        self.date = date
        self.songIDs = songIDs
        self.transitionIDs = transitionIDs
        self.setlistIDs = setlistIDs
        self.removedSlots = removedSlots
        self.ideaIDs = ideaIDs
    }
}
