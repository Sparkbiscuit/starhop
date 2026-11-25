import Foundation
import Testing
@testable import StarhopCore

@Suite("Editing a set's running order")
struct SetlistEditingTests {
    let day = Date(timeIntervalSince1970: 1_763_164_800)

    func set(_ songIDs: [String]) -> Setlist {
        Setlist(id: "set:s", name: "S", items: songIDs.enumerated().map { SetItem(itemID: "i\($0.offset)", songID: $0.element) },
                createdAt: day)
    }

    func ids() -> () -> String {
        var next = 0
        return {
            next += 1
            return "new\(next)"
        }
    }

    @Test("Songs go in at an index, at the end by default, and an index outside the order is clamped")
    func inserting() {
        let s = set(["a", "b", "c"])
        #expect(s.inserting(songIDs: ["x", "y"], makeItemID: ids()).songIDs == ["a", "b", "c", "x", "y"])
        #expect(s.inserting(songIDs: ["x", "y"], at: 1, makeItemID: ids()).songIDs == ["a", "x", "y", "b", "c"])
        #expect(s.inserting(songIDs: ["x"], at: 0, makeItemID: ids()).songIDs == ["x", "a", "b", "c"])
        #expect(s.inserting(songIDs: ["x"], at: 99, makeItemID: ids()).songIDs == ["a", "b", "c", "x"])
        #expect(s.inserting(songIDs: ["x"], at: -2, makeItemID: ids()).songIDs == ["x", "a", "b", "c"])

        let added = s.inserting(songIDs: ["x", "x"], at: 1, makeItemID: ids())
        #expect(added.items.map(\.itemID) == ["i0", "new1", "new2", "i1", "i2"], "each slot is its own, even for the same song")
        #expect(added.updatedAt == s.updatedAt, "the store stamps the change")
        #expect(set([]).inserting(songIDs: ["x"], at: 3, makeItemID: ids()).songIDs == ["x"])
    }

    @Test("A move lands at its index in the order without the moved slot, as the web's moveInSet")
    func moving() {
        let s = set(["a", "b", "c", "d"])
        #expect(s.movingItem(from: 0, to: 2).songIDs == ["b", "c", "a", "d"])
        #expect(s.movingItem(from: 3, to: 0).songIDs == ["d", "a", "b", "c"])
        #expect(s.movingItem(from: 1, to: 3).songIDs == ["a", "c", "d", "b"])
        #expect(s.movingItem(from: 2, to: 2) == s)
        #expect(s.movingItem(from: 1, to: 99).songIDs == ["a", "c", "d", "b"], "clamped to the end")
        #expect(s.movingItem(from: 2, to: -1).songIDs == ["c", "a", "b", "d"], "clamped to the start")
        #expect(s.movingItem(from: 4, to: 0) == s, "no slot there")
        #expect(s.movingItem(from: -1, to: 0) == s)
        #expect(s.movingItem(from: 0, to: 2).items.map(\.itemID) == ["i1", "i2", "i0", "i3"], "slots keep their IDs")
    }

    @Test("SwiftUI's onMove offset converts to the index the slot ends up at")
    func swiftUIDestination() {
        let s = set(["a", "b", "c", "d"])
        // (source, offset before the move, the order SwiftUI's move(fromOffsets:toOffset:) gives)
        let cases: [(Int, Int, [String])] = [
            (0, 4, ["b", "c", "d", "a"]),
            (0, 2, ["b", "a", "c", "d"]),
            (0, 1, ["a", "b", "c", "d"]),
            (0, 0, ["a", "b", "c", "d"]),
            (3, 0, ["d", "a", "b", "c"]),
            (2, 1, ["a", "c", "b", "d"]),
            (1, 3, ["a", "c", "b", "d"]),
        ]
        for (source, offset, expected) in cases {
            let to = Setlist.destination(movingFrom: source, toOffset: offset)
            #expect(s.movingItem(from: source, to: to).songIDs == expected, "\(source) to offset \(offset)")
        }
    }

    /// `move(fromOffsets:toOffset:)`'s result, as SwiftUI's List asks for it: the dragged ones, in order, go in
    /// front of the one at `offset`, counted before the move.
    private func swiftUIMove(_ order: [String], _ offsets: IndexSet, _ offset: Int) -> [String] {
        var rest: [String] = []
        var insertion = 0
        for (index, id) in order.enumerated() where !offsets.contains(index) {
            if index < offset { insertion += 1 }
            rest.append(id)
        }
        rest.insert(contentsOf: offsets.filter(order.indices.contains).map { order[$0] }, at: insertion)
        return rest
    }

    @Test("A drag is one move for each dragged slot, not one for each slot it passes")
    func dragMovesAreOnePerDraggedSlot() {
        let order = (0..<31).map { "i\($0)" }
        // The first song to slot 30: the thirty-write walk this replaces.
        let forward = Setlist.slotMoves(inOrder: order, fromOffsets: [0], toOffset: 31)
        #expect(forward == [Setlist.SlotMove(itemID: "i0", index: 30)])
        let back = Setlist.slotMoves(inOrder: order, fromOffsets: [30], toOffset: 0)
        #expect(back == [Setlist.SlotMove(itemID: "i30", index: 0)])
        #expect(Setlist.slotMoves(inOrder: order, fromOffsets: [5], toOffset: 5).isEmpty, "dropped where it was")
        #expect(Setlist.slotMoves(inOrder: order, fromOffsets: [5], toOffset: 6).isEmpty, "dropped just after itself is where it was too")
        #expect(Setlist.slotMoves(inOrder: order, fromOffsets: [], toOffset: 3).isEmpty)
        #expect(Setlist.slotMoves(inOrder: order, fromOffsets: [99], toOffset: 3).isEmpty, "no slot there")
        let several = Setlist.slotMoves(inOrder: order, fromOffsets: [0, 1, 2], toOffset: 31)
        #expect(several.count == 3, "three dragged, three writes")
    }

    @Test("The moves, applied one after another, give SwiftUI's order for every drag of up to six songs")
    func dragMovesGiveSwiftUIOrder() {
        for count in 1...6 {
            let order = (0..<count).map { "i\($0)" }
            for mask in 0..<(1 << count) {
                let offsets = IndexSet((0..<count).filter { mask & (1 << $0) != 0 })
                for offset in 0...count {
                    let moves = Setlist.slotMoves(inOrder: order, fromOffsets: offsets, toOffset: offset)
                    #expect(moves.count <= offsets.count, "at most one move for each dragged slot")
                    var set = Setlist(id: "set:s", name: "S", items: order.map { SetItem(itemID: $0, songID: "s\($0)") }, createdAt: day)
                    for move in moves {
                        guard let source = set.items.firstIndex(where: { $0.itemID == move.itemID }) else {
                            Issue.record("no slot \(move.itemID)")
                            continue
                        }
                        set = set.movingItem(from: source, to: move.index)
                    }
                    let expected = swiftUIMove(order, offsets, offset)
                    #expect(set.items.map(\.itemID) == expected, "\(count) songs, dragging \(Array(offsets)) to offset \(offset)")
                }
            }
        }
    }

    @Test("Removing a slot gives back the slot and where it was")
    func removingOne() throws {
        let s = set(["a", "b", "a"])
        let removal = try #require(s.removingItem(id: "i2"))
        #expect(removal.setlist.songIDs == ["a", "b"])
        #expect(removal.removed == Setlist.RemovedItem(index: 2, item: SetItem(itemID: "i2", songID: "a")))
        #expect(s.removingItem(id: "nope") == nil)
    }

    @Test("Removing songs takes every slot holding them, and remembers each in running order")
    func removingSongs() {
        let s = set(["a", "b", "c", "b", "d"])
        let removal = s.removingSongs(["b", "d"])
        #expect(removal.setlist.songIDs == ["a", "c"])
        #expect(removal.removed.map(\.index) == [1, 3, 4])
        #expect(removal.removed.map(\.item.itemID) == ["i1", "i3", "i4"])
        #expect(s.removingSongs(["z"]).removed.isEmpty)
        #expect(s.removingSongs(["z"]).setlist == s)
    }

    // The set half of web/src/lib/state.test.ts, "puts deleted songs back with their links and set slots" and
    // "restores a removed set slot in place".
    @Test("Removed slots go back in their old places")
    func restoringInPlace() throws {
        let s = set(["a", "b", "c"])
        let removal = s.removingSongs(["b"])
        #expect(removal.setlist.songIDs == ["a", "c"])
        #expect(removal.setlist.restoring(removal.removed, liveSongIDs: ["a", "b", "c"]) == s)

        let first = try #require(set(["a", "b"]).removingItem(id: "i0"))
        #expect(first.setlist.restoring([first.removed], liveSongIDs: ["a", "b"]).songIDs == ["a", "b"])
    }

    @Test("Restoring keeps what was added since, and goes at the end of an order that got shorter")
    func restoringAroundChanges() {
        let s = set(["a", "b", "c", "d"])
        let removal = s.removingSongs(["c", "d"])
        let live: Set<String> = ["a", "b", "c", "d", "x"]

        let grown = removal.setlist.inserting(songIDs: ["x"], at: 0, makeItemID: ids())
        #expect(grown.restoring(removal.removed, liveSongIDs: live).songIDs == ["x", "a", "c", "d", "b"])

        var emptied = removal.setlist
        emptied.items = []
        // min(2, 0) then min(3, 1): each goes at the end of what's there.
        #expect(emptied.restoring(removal.removed, liveSongIDs: live).songIDs == ["c", "d"])
    }

    @Test("A slot already there, or whose song is gone, isn't put back")
    func restoringSkips() {
        let s = set(["a", "b", "c"])
        let removal = s.removingSongs(["a", "c"])
        let back = removal.setlist.restoring(removal.removed, liveSongIDs: ["a", "b", "c"])
        #expect(back == s)
        #expect(back.restoring(removal.removed, liveSongIDs: ["a", "b", "c"]) == s, "restoring twice changes nothing")
        #expect(removal.setlist.restoring(removal.removed, liveSongIDs: ["b", "c"]).songIDs == ["b", "c"])
    }

    @Test("Only slots with live songs are kept")
    func keepingLiveSlots() {
        let s = set(["a", "b", "a", "c"])
        #expect(s.keepingSlots(liveSongIDs: ["a", "c"]).songIDs == ["a", "a", "c"])
        #expect(s.keepingSlots(liveSongIDs: []).items.isEmpty)
    }

    @Test("An edit stamps the set, can't move its ID, creation or tombstone, and is nil when nothing changed")
    func editing() throws {
        let s = set(["a"])
        let later = day.addingTimeInterval(60)
        let renamed = try #require(s.edited(at: later) { $0.name = "Friday" })
        #expect(renamed.name == "Friday" && renamed.updatedAt == later && renamed.createdAt == day)
        #expect(s.edited(at: later) { $0.name = "S" } == nil)
        #expect(s.edited(at: later) { $0.updatedAt = later } == nil)

        let pinned = try #require(s.edited(at: later) {
            $0.id = "set:other"
            $0.createdAt = later
            $0.deletedAt = later
            $0.kind = .chain
        })
        #expect(pinned.id == "set:s" && pinned.createdAt == day && pinned.deletedAt == nil && pinned.kind == .chain)
    }

    @Test("A deleted set comes back only from its own delete, with only the slots whose songs are live")
    func restoringDeletedSet() throws {
        let stamp = day.addingTimeInterval(10)
        let now = day.addingTimeInterval(20)
        var deleted = set(["a", "b", "c"])
        deleted.deletedAt = stamp
        deleted.updatedAt = stamp

        let back = try #require(deleted.restored(stamp: stamp, liveSongIDs: ["a", "c"], at: now))
        #expect(back.songIDs == ["a", "c"])
        #expect(back.deletedAt == nil && back.updatedAt == now)
        #expect(deleted.restored(stamp: stamp.addingTimeInterval(0.001), liveSongIDs: ["a"], at: now) == nil, "deleted again since")
        #expect(set(["a"]).restored(stamp: stamp, liveSongIDs: ["a"], at: now) == nil, "already live")
        #expect(deleted.restored(stamp: stamp.addingTimeInterval(0.0001), liveSongIDs: ["a"], at: now) != nil,
                "stamps compare to the millisecond")
    }
}
