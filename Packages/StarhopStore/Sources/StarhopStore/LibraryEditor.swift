import Foundation
import GRDB
import StarhopCore

/// Why an edit was refused.
public enum LibraryEditorError: Error, Sendable, Hashable {
    /// A transition needs two different songs.
    case sameSong
    /// No live song has this ID.
    case missingSong(String)
}

/// The library's edits and their undo: the web's actions (web/src/lib/state.ts) on the database, with
/// tombstones for sync (docs/plans/m1-step1.md, section 5).
///
/// - Every call is one transaction, so an edit lands whole or not at all.
/// - Every date is kept to the millisecond, as the database stores it, so a returned value equals what a
///   later read gives back.
/// - Only destructive calls (deleting a transition, songs, a set or an idea, removing slots from a set)
///   return an `UndoEntry`, as on the web. A delete stamps `deletedAt` with one value, the call's date, on
///   every row it removes, and `undo(_:at:)` clears it only where it's still that stamp.
/// - An edit that changes nothing writes nothing, so observations don't fire and the map stays put.
/// - The app's undo and redo go through `EditStep`s (EditStep.swift): the calls there hand back the step
///   that reverses them, edits included, and `perform(_:at:)` runs one.
///
/// A value over the shared, thread-safe GRDB writer, like the repositories: it's `Sendable`, holds no
/// state, and its calls are synchronous, so the app calls it straight from the main actor. That's fine for
/// single-row edits on a phone-sized library; bulk work (an importer) should run off the main actor.
public struct LibraryEditor: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    // MARK: - Transitions

    /// Saves a transition from `from` to `to`, the web's `addLink`. Its ID is derived from the pair and
    /// `kind`, so a mashup is found from either side.
    ///
    /// A live transition there already is never overwritten: `filling` only fills its gaps and moves its
    /// status forward, never back (`Transition.adding`). Otherwise a fresh one is written with `filling`'s
    /// details, under the same ID when the pair was deleted before.
    /// - Returns: the transition as stored, and whether a live one already existed.
    /// - Throws: `LibraryEditorError` when the ends are the same song or either isn't a live song.
    @discardableResult
    public func addTransition(
        from: String,
        to: String,
        kind: TransitionKind = .transition,
        filling: Transition? = nil,
        at: Date = Date()
    ) throws -> (transition: Transition, existed: Bool) {
        let saved = try saveTransition(from: from, to: to, kind: kind, filling: filling, at: at)
        return (saved.transition, saved.existed)
    }

    /// Edits a live transition: its rating, technique, cue points, notes, status or star. The ID, ends and
    /// kind can't change (reversing or making a mashup is a delete plus an add), and `updatedAt` is set here.
    /// Edits make no undo entry, as on the web.
    /// - Returns: the transition after the edit, or nil when there's no live transition `id`.
    @discardableResult
    public func updateTransition(id: String, at: Date = Date(), _ change: (inout Transition) -> Void) throws -> Transition? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try TransitionRepository.transition(db, id: id) else { return nil }
            guard let edited = current.edited(at: date, change) else { return current }
            try TransitionRecord(edited).save(db)
            return edited
        }
    }

    /// Deletes a live transition, the web's `deleteLink`.
    /// - Returns: its undo, or nil when there's no live transition `id`.
    @discardableResult
    public func deleteTransition(id: String, at: Date = Date()) throws -> UndoEntry? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let transition = try TransitionRepository.transition(db, id: id) else { return nil }
            _ = try TransitionRepository.tombstone(db, ids: [id], at: date)
            let titles = try Self.titles(db, of: [transition.from, transition.to])
            return UndoEntry(
                action: .deleteTransition(kind: transition.kind, fromTitle: titles[transition.from], toTitle: titles[transition.to]),
                date: date,
                transitionIDs: [id]
            )
        }
    }

    // MARK: - Songs

    /// Deletes songs, the web's `deleteTracks`: each live song in `ids`, every live transition touching
    /// one, and their slots in every live set, all stamped with `at`. IDs that aren't live songs are
    /// skipped.
    /// - Returns: its undo, or nil when none of `ids` is a live song.
    @discardableResult
    public func deleteSongs(ids: [String], at: Date = Date()) throws -> UndoEntry? {
        try deleteSongs(ids: ids, followingMoves: false, at: at)
    }

    /// `deleteSongs(ids:at:)`; with `followingMoves`, an ID that's no longer live because the catalog backfill
    /// re-keyed its song (a placeholder moved to its `am:` ID, `SongRekey`) is followed through its alias to
    /// the song it lives under now, which goes instead. That's what undoing an add is: the add's IDs can have
    /// moved in the two seconds before the backfill got to them.
    ///
    /// Only a song that *moved* is followed to, never one it *merged* into (a song the library already had,
    /// which the re-key keeps as it was). A moved song takes the old one's `addedAt` (`SongRekey`); a merged
    /// one keeps its own. So the live song goes only when its `addedAt` is the re-keyed song's: a song that
    /// was here before the add is never deleted by it.
    func deleteSongs(ids: [String], followingMoves: Bool, at: Date) throws -> UndoEntry? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            var seen: Set<String> = []
            let unique = ids.filter { seen.insert($0).inserted }
            let found = try SongRepository.live.filter(keys: unique).fetchAll(db).map(\.song)
            let byID = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var songs: [Song] = []
            var picked: Set<String> = []
            var aliases: SongAliasMap?
            for id in unique {
                let song: Song?
                if let live = byID[id] {
                    song = live
                } else if followingMoves {
                    let map = try aliases ?? SongAliasRepository.map(db)
                    aliases = map
                    song = try Self.songMoved(db, from: id, aliases: map)
                } else {
                    song = nil
                }
                if let song, picked.insert(song.id).inserted { songs.append(song) }
            }
            guard !songs.isEmpty else { return nil }
            let songIDs = songs.map(\.id)
            let removing = Set(songIDs)

            let transitionIDs = try TransitionRepository.touching(db, songIDs: songIDs).map(\.id).sorted()
            _ = try SongRepository.tombstone(db, ids: songIDs, at: date)
            _ = try TransitionRepository.tombstone(db, ids: transitionIDs, at: date)

            var removedSlots: [String: [Setlist.RemovedItem]] = [:]
            for setlist in try SetlistRepository.live.fetchAll(db).map(\.setlist) {
                let removal = setlist.removingSongs(removing)
                guard !removal.removed.isEmpty else { continue }
                var changed = removal.setlist
                changed.updatedAt = date
                try SetlistRecord(changed).save(db)
                removedSlots[setlist.id] = removal.removed
            }

            return UndoEntry(
                action: .deleteSongs(titles: songs.map(\.title)),
                date: date,
                songIDs: songIDs,
                transitionIDs: transitionIDs,
                removedSlots: removedSlots
            )
        }
    }

    /// The live song that re-keyed song `id` moved to, or nil when `id` is no re-keyed song, the song it went to
    /// is gone, or it merged into one the library had (its `addedAt` isn't the re-keyed song's).
    private static func songMoved(_ db: Database, from id: String, aliases: SongAliasMap) throws -> Song? {
        guard let old = try SongRecord.fetchOne(db, key: id)?.song, old.isDeleted else { return nil }
        let now = aliases.resolve(id)
        guard now != id, let song = try SongRepository.song(db, id: now), song.addedAt == old.addedAt else { return nil }
        return song
    }

    // MARK: - Sets and chains

    /// Makes a set or chain, the web's `createSet`, with a slot for each of `songIDs` that's a live song.
    @discardableResult
    public func createSetlist(name: String, kind: Setlist.Kind, songIDs: [String] = [], at: Date = Date()) throws -> Setlist {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            let live = try Self.liveSongIDs(db, among: songIDs)
            let setlist = Setlist(kind: kind, name: name, createdAt: date)
                .inserting(songIDs: songIDs.filter(live.contains))
            try SetlistRecord(setlist).insert(db)
            return setlist
        }
    }

    /// Edits a live set or chain: its name, kind, notes, venue, date, target length or energy shape. The ID
    /// can't change, and `updatedAt` is set here. Edits make no undo entry; take slots out with
    /// `removeFromSetlist(id:itemID:at:)`, which does.
    /// - Returns: the set after the edit, or nil when there's no live set `id`.
    @discardableResult
    public func updateSetlist(id: String, at: Date = Date(), _ change: (inout Setlist) -> Void) throws -> Setlist? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try SetlistRepository.setlist(db, id: id) else { return nil }
            guard let edited = current.edited(at: date, change) else { return current }
            try SetlistRecord(edited).save(db)
            return edited
        }
    }

    /// Adds a slot for each of `songIDs` that's a live song to a live set, the web's `addToSet`: at `index`,
    /// clamped into the running order, or at the end when it's nil. Nothing happens for a set that isn't
    /// live.
    ///
    /// Section 5 of the plan named the index parameter `at index:`, beside `at: Date`; Swift then binds a
    /// lone `at: date` to the index and the call doesn't compile, so the index is `index:`.
    /// - Returns: the slots added, in running order (empty when nothing was added), so the app can take
    ///   them out again on undo (`EditStep.removeSlots`).
    @discardableResult
    public func addToSetlist(id: String, songIDs: [String], index: Int? = nil, at: Date = Date()) throws -> [SetItem] {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try SetlistRepository.setlist(db, id: id) else { return [] }
            let live = try Self.liveSongIDs(db, among: songIDs)
            let adding = songIDs.filter(live.contains)
            guard !adding.isEmpty else { return [] }
            var changed = current.inserting(songIDs: adding, at: index)
            changed.updatedAt = date
            try SetlistRecord(changed).save(db)
            let before = Set(current.items.map(\.itemID))
            return changed.items.filter { !before.contains($0.itemID) }
        }
    }

    /// Moves the slot at `from` so it ends up at `to`, the web's `moveInSet`: `to` counts in the running
    /// order without the moved slot (convert SwiftUI's `onMove` offset with
    /// `Setlist.destination(movingFrom:toOffset:)`). Nothing happens for a set that isn't live, an index
    /// outside the order, or a move that leaves it as it was.
    public func moveInSetlist(id: String, from: Int, to: Int, at: Date = Date()) throws {
        let date = EpochMilliseconds.normalized(at)
        try writer.write { db in
            guard let current = try SetlistRepository.setlist(db, id: id) else { return }
            var changed = current.movingItem(from: from, to: to)
            guard changed.items != current.items else { return }
            changed.updatedAt = date
            try SetlistRecord(changed).save(db)
        }
    }

    /// Takes one slot out of a live set, the web's `removeFromSet`.
    /// - Returns: its undo, or nil when there's no live set `id` or it has no slot `itemID`.
    @discardableResult
    public func removeFromSetlist(id: String, itemID: String, at: Date = Date()) throws -> UndoEntry? {
        try removeFromSetlist(id: id, itemIDs: [itemID], at: at)
    }

    /// Takes slots out of a live set in one go, as undoing "Add to Set" does. Slot IDs the set doesn't hold
    /// are skipped.
    /// - Returns: one undo for all of them (its `songTitle` is the slot's song when there's one slot), or nil
    ///   when there's no live set `id` or it holds none of `itemIDs`.
    @discardableResult
    public func removeFromSetlist(id: String, itemIDs: [String], at: Date = Date()) throws -> UndoEntry? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try SetlistRepository.setlist(db, id: id) else { return nil }
            let removing = Set(itemIDs)
            // Old indices in running order, so `Setlist.restoring` puts each back where it was.
            let removed = current.items.enumerated()
                .filter { removing.contains($0.element.itemID) }
                .map { Setlist.RemovedItem(index: $0.offset, item: $0.element) }
            guard !removed.isEmpty else { return nil }
            var changed = current
            changed.items.removeAll { removing.contains($0.itemID) }
            changed.updatedAt = date
            try SetlistRecord(changed).save(db)
            let songTitle = removed.count == 1
                ? try Self.titles(db, of: [removed[0].item.songID])[removed[0].item.songID]
                : nil
            return UndoEntry(
                action: .removeFromSetlist(setlistName: current.name, kind: current.kind, songTitle: songTitle),
                date: date,
                removedSlots: [id: removed]
            )
        }
    }

    /// Deletes a live set or chain, the web's `deleteSet`.
    /// - Returns: its undo, or nil when there's no live set `id`.
    @discardableResult
    public func deleteSetlist(id: String, at: Date = Date()) throws -> UndoEntry? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try SetlistRepository.setlist(db, id: id) else { return nil }
            try Self.tombstone(SetlistRepository.live.filter(key: id), db, at: date)
            return UndoEntry(action: .deleteSetlist(name: current.name, kind: current.kind), date: date, setlistIDs: [id])
        }
    }

    // MARK: - Ideas

    /// Deletes a live idea, the web's `deleteIdea`. The web had no undo for it; the M1 look does, so this
    /// returns one like the other deletes.
    /// - Returns: its undo, or nil when there's no live idea `id`.
    @discardableResult
    public func deleteIdea(id: String, at: Date = Date()) throws -> UndoEntry? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let idea = try IdeaRepository.live.filter(key: id).fetchOne(db)?.idea else { return nil }
            try Self.tombstone(IdeaRepository.live.filter(key: id), db, at: date)
            return UndoEntry(action: .deleteIdea(text: idea.text), date: date, ideaIDs: [id])
        }
    }

    // MARK: - Undo

    /// Puts back what `entry`'s action removed, by the web's rules, never over anything newer:
    /// - A song, transition, set or idea comes back only while its tombstone is still the entry's stamp, so
    ///   one added again or deleted again since is left alone.
    /// - A transition comes back only when both its songs are live.
    /// - A deleted set comes back with only the slots whose songs are live.
    /// - A removed slot comes back, at its old index or the end of a shorter order, when its set is live,
    ///   the slot isn't there already and its song is live.
    ///
    /// Everything restored is stamped as changed at `at`, so sync carries it.
    /// - Returns: true when anything came back. Undoing the same entry again returns false.
    @discardableResult
    public func undo(_ entry: UndoEntry, at: Date = Date()) throws -> Bool {
        let date = EpochMilliseconds.normalized(at)
        let stamp = EpochMilliseconds.milliseconds(entry.date)
        return try writer.write { db in
            var restored = false

            if !entry.songIDs.isEmpty {
                let count = try Self.clearTombstones(SongRecord.filter(keys: entry.songIDs), stamp: stamp, db, at: date)
                restored = restored || count > 0
            }
            if !entry.ideaIDs.isEmpty {
                let count = try Self.clearTombstones(IdeaRecord.filter(keys: entry.ideaIDs), stamp: stamp, db, at: date)
                restored = restored || count > 0
            }

            let transitions = try TransitionRecord.fetchAll(db, keys: entry.transitionIDs).map(\.transition)
            let setlists = try SetlistRecord.fetchAll(db, keys: entry.setlistIDs).map(\.setlist)
            var named = Set(transitions.flatMap { [$0.from, $0.to] })
            named.formUnion(setlists.flatMap(\.songIDs))
            named.formUnion(entry.removedSlots.values.flatMap { $0.map(\.item.songID) })
            let live = try Self.liveSongIDs(db, among: named)

            for transition in transitions {
                guard let back = transition.restored(stamp: entry.date, liveSongIDs: live, at: date) else { continue }
                try TransitionRecord(back).save(db)
                restored = true
            }

            for setlist in setlists {
                guard let back = setlist.restored(stamp: entry.date, liveSongIDs: live, at: date) else { continue }
                try SetlistRecord(back).save(db)
                restored = true
            }

            for (setlistID, removed) in entry.removedSlots.sorted(by: { $0.key < $1.key }) {
                guard let current = try SetlistRepository.setlist(db, id: setlistID) else { continue }
                var back = current.restoring(removed, liveSongIDs: live)
                guard back.items != current.items else { continue }
                back.updatedAt = date
                try SetlistRecord(back).save(db)
                restored = true
            }
            return restored
        }
    }

    // MARK: - Helpers

    /// Which of `ids` are live songs.
    static func liveSongIDs(_ db: Database, among ids: some Collection<String>) throws -> Set<String> {
        guard !ids.isEmpty else { return [] }
        return try Set(String.fetchAll(db, SongRepository.live.filter(keys: Array(Set(ids))).select(StoreColumn.id)))
    }

    /// The titles of the songs with `ids`, deleted or not, by ID. A song the library doesn't have is left out.
    static func titles(_ db: Database, of ids: [String]) throws -> [String: String] {
        let songs = try SongRecord.fetchAll(db, keys: Array(Set(ids))).map(\.song)
        return Dictionary(songs.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
    }

    /// Brings back the rows `request` selects whose tombstone is still `stamp`, stamped as changed at `date`.
    static func clearTombstones<Record: TableRecord>(
        _ request: QueryInterfaceRequest<Record>, stamp: Int64, _ db: Database, at date: Date
    ) throws -> Int {
        try request.filter(StoreColumn.deletedAt == stamp).updateAll(
            db, StoreColumn.deletedAt.set(to: nil),
            StoreColumn.updatedAt.set(to: EpochMilliseconds.milliseconds(date)),
            StoreColumn.v.set(to: StarhopSchema.recordVersion)
        )
    }

    /// Tombstones the live rows `request` selects, stamped with `date`.
    @discardableResult
    static func tombstone<Record: TableRecord>(_ request: QueryInterfaceRequest<Record>, _ db: Database, at date: Date) throws -> Int {
        let stamp = EpochMilliseconds.milliseconds(date)
        return try request.updateAll(
            db, StoreColumn.deletedAt.set(to: stamp), StoreColumn.updatedAt.set(to: stamp),
            StoreColumn.v.set(to: StarhopSchema.recordVersion)
        )
    }
}
