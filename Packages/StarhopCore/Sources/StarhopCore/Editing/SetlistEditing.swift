import Foundation

// Editing a set or chain's running order: the web's createSet, addToSet, moveInSet, removeFromSet, and the
// set half of deleteTracks, deleteSet and their undos (web/src/lib/state.ts). Values in, values out:
// StarhopStore's `LibraryEditor` reads the rows, calls these, and writes the results in one transaction.

extension Setlist {
    /// A slot taken out of a running order, with the index it had, so undo can put it back in place.
    public struct RemovedItem: Sendable, Hashable {
        /// Its index in the running order just before it was removed.
        public var index: Int
        public var item: SetItem

        public init(index: Int, item: SetItem) {
            self.index = index
            self.item = item
        }
    }

    /// The running order with a new slot for each of `songIDs` at `index`, in order (the web's `addToSet`).
    /// Nil adds them at the end; an index outside the order is clamped into it.
    public func inserting(
        songIDs: [String],
        at index: Int? = nil,
        makeItemID: () -> String = { UUID().uuidString }
    ) -> Setlist {
        var setlist = self
        let position = min(max(index ?? items.count, 0), items.count)
        setlist.items.insert(contentsOf: songIDs.map { SetItem(itemID: makeItemID(), songID: $0) }, at: position)
        return setlist
    }

    /// The running order with the slot at `source` moved so it ends up at `destination` (the web's
    /// `moveInSet`): `destination` counts in the order without the moved slot, and is clamped into it. A
    /// `source` outside the order changes nothing.
    ///
    /// SwiftUI's `onMove` gives an offset in the order before the move instead; convert it with
    /// `Setlist.destination(movingFrom:toOffset:)`.
    public func movingItem(from source: Int, to destination: Int) -> Setlist {
        guard items.indices.contains(source) else { return self }
        var setlist = self
        let item = setlist.items.remove(at: source)
        setlist.items.insert(item, at: min(max(destination, 0), setlist.items.count))
        return setlist
    }

    /// Where a slot moved by SwiftUI's `onMove` (`move(fromOffsets:toOffset:)`) ends up: `offset` is the
    /// index it goes in front of, counted before the move, so moving down lands one earlier.
    public static func destination(movingFrom source: Int, toOffset offset: Int) -> Int {
        offset > source ? offset - 1 : offset
    }

    /// One slot sent to an index: a step of `slotMoves(inOrder:fromOffsets:toOffset:)`, in `movingItem(from:to:)`'s
    /// terms (the index counts the order without that slot).
    public struct SlotMove: Sendable, Hashable {
        public var itemID: String
        public var index: Int

        public init(itemID: String, index: Int) {
            self.itemID = itemID
            self.index = index
        }
    }

    /// The moves that carry out SwiftUI's `onMove` (`move(fromOffsets:toOffset:)` over `order`, the slots'
    /// IDs): one for each dragged slot that isn't already where it's going, to be applied in order, each to
    /// the running order the one before left. Dragging a song from the top to slot 30 is one move, not the
    /// thirty a slot-by-slot walk made (thirty writes, undo steps and sync changes).
    ///
    /// The dragged slots keep their order among themselves and land together in front of the slot at
    /// `offset`. Those from above it go to the end of the run in front of it, which is where
    /// `destination(movingFrom:toOffset:)` puts each, and each from `offset` on goes one place after the last,
    /// working down the dragged slots in order. Offsets that name no slot are ignored.
    public static func slotMoves(inOrder order: [String], fromOffsets offsets: IndexSet, toOffset offset: Int) -> [SlotMove] {
        var moves: [SlotMove] = []
        var current = order
        var placedAfter = 0
        for source in offsets where order.indices.contains(source) {
            let destination: Int
            if source < offset {
                destination = Self.destination(movingFrom: source, toOffset: offset)
            } else {
                destination = offset + placedAfter
                placedAfter += 1
            }
            let itemID = order[source]
            guard let from = current.firstIndex(of: itemID) else { continue }
            let clamped = min(max(destination, 0), current.count - 1)
            guard clamped != from else { continue }
            current.remove(at: from)
            current.insert(itemID, at: clamped)
            moves.append(SlotMove(itemID: itemID, index: clamped))
        }
        return moves
    }

    /// The running order without the slot `itemID` (the web's `removeFromSet`), and that slot with its old
    /// index. Nil when there's no such slot.
    public func removingItem(id itemID: String) -> (setlist: Setlist, removed: RemovedItem)? {
        guard let index = items.firstIndex(where: { $0.itemID == itemID }) else { return nil }
        var setlist = self
        let item = setlist.items.remove(at: index)
        return (setlist, RemovedItem(index: index, item: item))
    }

    /// The running order without any slot holding one of `songIDs`, as deleting those songs leaves it, and
    /// the removed slots with their old indices, in running order.
    public func removingSongs(_ songIDs: Set<String>) -> (setlist: Setlist, removed: [RemovedItem]) {
        var setlist = self
        var removed: [RemovedItem] = []
        for (index, item) in items.enumerated() where songIDs.contains(item.songID) {
            removed.append(RemovedItem(index: index, item: item))
        }
        setlist.items.removeAll { songIDs.contains($0.songID) }
        return (setlist, removed)
    }

    /// The running order with `removed` slots put back, the web's undo of removeFromSet and deleteTracks:
    /// each, in order, goes back at its old index, or at the end when the order is shorter now. A slot
    /// that's already there stays where it is, and one whose song isn't in `liveSongIDs` stays out, so
    /// whatever was added or moved since survives.
    public func restoring(_ removed: [RemovedItem], liveSongIDs: Set<String>) -> Setlist {
        var setlist = self
        for slot in removed {
            guard liveSongIDs.contains(slot.item.songID),
                  !setlist.items.contains(where: { $0.itemID == slot.item.itemID })
            else { continue }
            setlist.items.insert(slot.item, at: min(max(slot.index, 0), setlist.items.count))
        }
        return setlist
    }

    /// The running order with only the slots whose songs are in `liveSongIDs`, as a deleted set comes back.
    public func keepingSlots(liveSongIDs: Set<String>) -> Setlist {
        var setlist = self
        setlist.items.removeAll { !liveSongIDs.contains($0.songID) }
        return setlist
    }

    /// This set after `change`, stamped as changed at `date`; nil when `change` changed nothing. Its ID,
    /// `createdAt` and tombstone are the store's, so `change` can't move them, and it never needs to set
    /// `updatedAt`.
    public func edited(at date: Date, _ change: (inout Setlist) -> Void) -> Setlist? {
        var setlist = self
        change(&setlist)
        setlist.id = id
        setlist.createdAt = createdAt
        setlist.deletedAt = deletedAt
        setlist.updatedAt = updatedAt
        guard setlist != self else { return nil }
        setlist.updatedAt = date
        return setlist
    }

    /// This deleted set brought back, as undo does: only while its tombstone is still `stamp`, the delete
    /// being undone (a set restored or deleted again since is left alone), and with only the slots whose
    /// songs are in `liveSongIDs`. Stamped as changed at `date`, so sync carries it.
    public func restored(stamp: Date, liveSongIDs: Set<String>, at date: Date) -> Setlist? {
        guard Tombstone.matches(deletedAt, stamp) else { return nil }
        var setlist = keepingSlots(liveSongIDs: liveSongIDs)
        setlist.deletedAt = nil
        setlist.updatedAt = date
        return setlist
    }
}

/// Tombstone stamps compare to the millisecond, the precision the database keeps them at.
enum Tombstone {
    static func matches(_ deletedAt: Date?, _ stamp: Date) -> Bool {
        guard let deletedAt else { return false }
        return EpochMilliseconds.milliseconds(deletedAt) == EpochMilliseconds.milliseconds(stamp)
    }
}
