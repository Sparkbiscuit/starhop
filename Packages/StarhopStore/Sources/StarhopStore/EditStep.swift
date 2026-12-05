import Foundation
import GRDB
import StarhopCore

/// One step of the app's undo and redo (docs/design/m1-screens.md, Undo and deleting): an edit
/// `LibraryEditor.perform(_:at:)` can run, which hands back the step that reverses it.
///
/// The app registers the step an edit returns as its undo; undoing performs it and registers what that
/// returns as the redo, and so on. Every step puts back only what its own action changed, the web's rule, so
/// work done since survives:
/// - A field step changes a field only while it still holds the value the step expects. A field edited
///   again since, here or in another window, is left alone, which also makes a second run do nothing.
/// - A restore clears only its own tombstones (`LibraryEditor.undo(_:at:)`), and a delete only removes
///   what's live.
/// - Slot steps find slots by their own IDs, wherever they've moved to.
///
/// A step that would change nothing returns nil from `perform`, so the app registers nothing for it.
public enum EditStep: Sendable, Hashable {
    /// Sets each editable field (`TransitionField`) of a live transition that differs between `from` and
    /// `to` to `to`'s value, where it still holds `from`'s. Only those fields count; the IDs, dates and the
    /// rest of the two values are ignored.
    case transitionFields(id: String, from: Transition, to: Transition)
    /// The same for a live set's fields (`SetlistField`): its name, kind, notes, venue, date, target length
    /// and energy shape. Never its slots; they have their own steps.
    case setlistFields(id: String, from: Setlist, to: Setlist)
    /// A song's own corrections: the BPM, key and energy overrides (the Song page's menus).
    case songFields(id: String, from: Song, to: Song)
    /// Moves a live set's slot, wherever it is now, to `index` in the running order without it (as
    /// `LibraryEditor.moveInSetlist` counts).
    case moveSlot(setlistID: String, itemID: String, index: Int)
    /// Takes slots out of a live set.
    case removeSlots(setlistID: String, itemIDs: [String])
    case deleteTransition(id: String)
    case deleteSetlist(id: String)
    case deleteIdea(id: String)
    /// Deletes live songs; a song the catalog backfill re-keyed since (it moved to an `am:` ID, it didn't merge
    /// into one the library had) goes under its new ID (`LibraryEditor.deleteSongs(ids:followingMoves:at:)`).
    case deleteSongs(ids: [String])
    /// Puts back what a delete removed (`LibraryEditor.undo(_:at:)`).
    case restore(UndoEntry)
}

extension EditStep {
    /// One step reversing two edits made one after the other, where `self` reverses the earlier edit and
    /// `later` the later one: what a text field's drafts come to when the field is committed, so the whole
    /// run undoes as one step. Each field ends up going back to its value before the earlier edit.
    /// - Returns: nil unless both are field steps for the same transition or the same set.
    public func coalescing(_ later: EditStep) -> EditStep? {
        switch (self, later) {
        case let (.transitionFields(id, earlierAfter, earlierBefore), .transitionFields(laterID, laterAfter, laterBefore))
            where id == laterID:
            let (from, to) = Field.coalesce(
                TransitionField.all, earlier: (earlierAfter, earlierBefore), later: (laterAfter, laterBefore)
            )
            return .transitionFields(id: id, from: from, to: to)
        case let (.setlistFields(id, earlierAfter, earlierBefore), .setlistFields(laterID, laterAfter, laterBefore))
            where id == laterID:
            let (from, to) = Field.coalesce(
                SetlistField.all, earlier: (earlierAfter, earlierBefore), later: (laterAfter, laterBefore)
            )
            return .setlistFields(id: id, from: from, to: to)
        case let (.songFields(id, earlierAfter, earlierBefore), .songFields(laterID, laterAfter, laterBefore))
            where id == laterID:
            let (from, to) = Field.coalesce(
                SongField.all, earlier: (earlierAfter, earlierBefore), later: (laterAfter, laterBefore)
            )
            return .songFields(id: id, from: from, to: to)
        default:
            return nil
        }
    }
}

/// What `LibraryEditor.addSongs(_:reviving:at:)` did. Values only: the app words it.
public struct SongAddition: Sendable, Hashable {
    /// Each incoming song's ID, and the live library song it landed on (its own ID when it was added). A
    /// song kept deleted isn't here.
    public var songIDs: [String: String]
    /// Deletes the songs the add brought in, new or revived, or nil when it brought in none. Undoing a
    /// revive tombstones the song again with the undo's date, the way undoing a re-added transition does, so
    /// the undo also wins on other devices; the original delete's own undo then leaves the song alone.
    public var undo: EditStep?
    /// The deleted songs the add brought back (only with `reviving`), in the order the incoming songs named
    /// them. Also among `undo`'s songs.
    public var revivedSongIDs: [String]
    /// How many incoming songs matched only a deleted song and stayed deleted (only without `reviving`).
    public var keptDeleted: Int

    public init(songIDs: [String: String] = [:], undo: EditStep? = nil, revivedSongIDs: [String] = [], keptDeleted: Int = 0) {
        self.songIDs = songIDs
        self.undo = undo
        self.revivedSongIDs = revivedSongIDs
        self.keptDeleted = keptDeleted
    }
}

// MARK: - Fields

/// One editable field of a value, by key path, with what a field step needs: whether two values differ in
/// it, and copying it from one value to another.
struct Field<Root> {
    let differs: (Root, Root) -> Bool
    let copy: (inout Root, Root) -> Void

    init<Value: Equatable>(_ keyPath: WritableKeyPath<Root, Value>) {
        differs = { $0[keyPath: keyPath] != $1[keyPath: keyPath] }
        copy = { $0[keyPath: keyPath] = $1[keyPath: keyPath] }
    }

    /// `current` with each of `fields` that differs between `from` and `to` set to `to`'s value, where
    /// `current` still holds `from`'s.
    static func applying(_ fields: [Field], from: Root, to: Root, onto current: Root) -> Root {
        var next = current
        for field in fields where field.differs(from, to) && !field.differs(current, from) {
            field.copy(&next, to)
        }
        return next
    }

    /// The (from, to) of one step reversing two edits, given each one's reversing step as (after, before):
    /// a field the later edit changed goes from its value after that edit; a field only the earlier one
    /// changed, from its value after the earlier edit. Either way it goes back to its value before the
    /// first edit that changed it.
    static func coalesce(_ fields: [Field], earlier: (after: Root, before: Root), later: (after: Root, before: Root))
        -> (from: Root, to: Root) {
        var from = later.after
        var to = later.after
        for field in fields {
            let earlierChanged = field.differs(earlier.after, earlier.before)
            if field.differs(later.after, later.before) {
                field.copy(&to, earlierChanged ? earlier.before : later.before)
            } else if earlierChanged {
                field.copy(&from, earlier.after)
                field.copy(&to, earlier.before)
            }
        }
        return (from, to)
    }
}

/// The transition fields an edit can change, and so a field step can put back: rating, technique, bars,
/// the cue points, notes, status and star. The ID, ends, kind, source and dates aren't edits.
enum TransitionField {
    static var all: [Field<Transition>] {
        [
            Field(\.rating), Field(\.technique), Field(\.bars), Field(\.outAt), Field(\.inAt), Field(\.notes),
            Field(\.fromKey), Field(\.toKey), Field(\.status), Field(\.starred),
        ]
    }
}

/// The song fields an edit can change, and so a field step can put back: the user's corrections. Everything
/// else on a song comes from its sources.
enum SongField {
    static var all: [Field<Song>] {
        [Field(\.bpmOverride), Field(\.keyOverride), Field(\.energyOverride)]
    }
}

/// The set fields an edit can change, and so a field step can put back. Slots aren't among them.
enum SetlistField {
    static var all: [Field<Setlist>] {
        [
            Field(\.name), Field(\.kind), Field(\.notes), Field(\.venue), Field(\.date), Field(\.energyShape),
            Field(\.targetMinutes),
        ]
    }
}

// MARK: - Reversible edits

extension LibraryEditor {
    /// Runs `step`, in one transaction (a restore or delete in the call's own).
    /// - Returns: the step that reverses it, or nil when it changed nothing (the row isn't live, a field
    ///   was edited again since, the tombstone isn't the step's, and so on).
    @discardableResult
    public func perform(_ step: EditStep, at: Date = Date()) throws -> EditStep? {
        switch step {
        case let .transitionFields(id, from, to):
            return try changeTransitionFields(id: id, from: from, to: to, at: at)
        case let .setlistFields(id, from, to):
            return try changeSetlistFields(id: id, from: from, to: to, at: at)
        case let .songFields(id, from, to):
            return try changeSongFields(id: id, from: from, to: to, at: at)
        case let .moveSlot(setlistID, itemID, index):
            return try moveSlot(setlistID: setlistID, itemID: itemID, to: index, at: at)
        case let .removeSlots(setlistID, itemIDs):
            return try removeFromSetlist(id: setlistID, itemIDs: itemIDs, at: at).map(EditStep.restore)
        case let .deleteTransition(id):
            return try deleteTransition(id: id, at: at).map(EditStep.restore)
        case let .deleteSetlist(id):
            return try deleteSetlist(id: id, at: at).map(EditStep.restore)
        case let .deleteIdea(id):
            return try deleteIdea(id: id, at: at).map(EditStep.restore)
        case let .deleteSongs(ids):
            // An add's undo: a song the catalog backfill re-keyed since is followed to where it lives now.
            return try deleteSongs(ids: ids, followingMoves: true, at: at).map(EditStep.restore)
        case let .restore(entry):
            guard try undo(entry, at: at) else { return nil }
            return Self.deleting(whatRestores: entry)
        }
    }

    /// Saves a transition, as `addTransition` does, and gives back the step that reverses it: deleting a
    /// transition it wrote fresh, or putting back the gaps it filled in one already saved. Picking a pair
    /// that's already saved, with nothing to fill, changes nothing and has no undo.
    /// - Throws: `LibraryEditorError` when the ends are the same song or either isn't a live song.
    @discardableResult
    public func saveTransition(
        from: String,
        to: String,
        kind: TransitionKind = .transition,
        filling: Transition? = nil,
        at: Date = Date()
    ) throws -> (transition: Transition, existed: Bool, undo: EditStep?) {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            try Self.saveTransition(db, from: from, to: to, kind: kind, filling: filling, date: date)
        }
    }

    /// `saveTransition` inside a transaction that's already open (an import's).
    static func saveTransition(
        _ db: Database, from: String, to: String, kind: TransitionKind, filling: Transition?, date: Date
    ) throws -> (transition: Transition, existed: Bool, undo: EditStep?) {
        guard from != to else { throw LibraryEditorError.sameSong }
        let live = try Self.liveSongIDs(db, among: [from, to])
        if let missing = [from, to].first(where: { !live.contains($0) }) {
            throw LibraryEditorError.missingSong(missing)
        }
        let existing = try TransitionRepository.row(db, id: TransitionID.make(from: from, to: to, kind: kind))
        let addition = Transition.adding(from: from, to: to, kind: kind, filling: filling, existing: existing, at: date)
        guard addition.changed else { return (addition.transition, addition.existed, nil) }
        try TransitionRecord(addition.transition).save(db)
        let undo: EditStep = if addition.existed, let existing {
            .transitionFields(id: addition.transition.id, from: addition.transition, to: existing)
        } else {
            .deleteTransition(id: addition.transition.id)
        }
        return (addition.transition, addition.existed, undo)
    }

    /// Edits a live transition, as `updateTransition` does, and gives back the step that reverses it: the
    /// fields `change` changed go back to what they were.
    /// - Returns: nil when there's no live transition `id` or `change` changed nothing.
    @discardableResult
    public func editTransition(id: String, at: Date = Date(), _ change: (inout Transition) -> Void) throws -> EditStep? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try TransitionRepository.transition(db, id: id),
                  let edited = current.edited(at: date, change)
            else { return nil }
            try TransitionRecord(edited).save(db)
            return .transitionFields(id: id, from: edited, to: current)
        }
    }

    /// Marks the live transitions among `ids` Played, as ending a night does for the ones it went through:
    /// status only moves forward (idea, heard, tested, played), so one already Played is left alone. One
    /// transaction, and no undo step: nobody undoes the end of a night.
    /// - Returns: how many changed.
    @discardableResult
    public func markPlayed(transitionIDs ids: [String], at: Date = Date()) throws -> Int {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            var changed = 0
            for id in ids {
                guard let current = try TransitionRepository.transition(db, id: id),
                      let edited = current.edited(at: date, { $0.status = $0.status.advanced(to: .played) })
                else { continue }
                try TransitionRecord(edited).save(db)
                changed += 1
            }
            return changed
        }
    }

    /// Corrects a live song's BPM, key or energy (its overrides), and gives back the step that reverses it.
    /// Only the overrides change; anything else `change` touches is dropped.
    /// - Returns: nil when there's no live song `id` or nothing changed.
    @discardableResult
    public func editSong(id: String, at: Date = Date(), _ change: (inout Song) -> Void) throws -> EditStep? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try SongRepository.song(db, id: id), !current.isDeleted else { return nil }
            var proposed = current
            change(&proposed)
            var next = Field.applying(SongField.all, from: current, to: proposed, onto: current)
            guard next != current else { return nil }
            next.updatedAt = date
            try SongRecord(next).save(db)
            return .songFields(id: id, from: next, to: current)
        }
    }

    /// Edits a live set's fields (its name, notes and so on), as `updateSetlist` does, and gives back the
    /// step that reverses it. Its slots can't change here; `change`'s changes to them are dropped.
    /// - Returns: nil when there's no live set `id` or `change` changed nothing.
    @discardableResult
    public func editSetlist(id: String, at: Date = Date(), _ change: (inout Setlist) -> Void) throws -> EditStep? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try SetlistRepository.setlist(db, id: id),
                  let edited = current.edited(at: date, { setlist in
                      change(&setlist)
                      setlist.items = current.items
                  })
            else { return nil }
            try SetlistRecord(edited).save(db)
            return .setlistFields(id: id, from: edited, to: current)
        }
    }

    /// Makes a copy of a live set or chain named `name`: its kind, notes, venue, date, target length,
    /// energy shape and the slots whose songs are live, in order, each slot with a new ID. Undo it with
    /// `EditStep.deleteSetlist`.
    /// - Returns: the copy, or nil when there's no live set `id`.
    @discardableResult
    public func duplicateSetlist(id: String, name: String, at: Date = Date()) throws -> Setlist? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try SetlistRepository.setlist(db, id: id) else { return nil }
            let live = try Self.liveSongIDs(db, among: current.songIDs)
            let copy = Setlist(
                kind: current.kind, name: name, notes: current.notes, venue: current.venue, date: current.date,
                items: current.items.filter { live.contains($0.songID) }.map { SetItem(songID: $0.songID, note: $0.note) },
                energyShape: current.energyShape, targetMinutes: current.targetMinutes, createdAt: date
            )
            try SetlistRecord(copy).insert(db)
            return copy
        }
    }

    /// Saves a new idea, the web's `addIdeas` for one typed in the app. Undo it with `EditStep.deleteIdea`.
    @discardableResult
    public func createIdea(text: String, kind: Idea.Kind = .note, source: String? = nil, at: Date = Date()) throws -> Idea {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            let idea = Idea(text: text, kind: kind, source: source, createdAt: date)
            try IdeaRecord(idea, updatedAt: date).insert(db)
            return idea
        }
    }

    /// Adds songs typed or found in the app (Jot, Add from Apple Music, Booth, Paste Notes) or read from a
    /// file, merging each with a library song it matches the way a source import does (`SourceImporter`): a
    /// match fills only its gaps, and a song with no match goes in under its own ID.
    ///
    /// A song that matches only one the user deleted stays deleted unless `reviving` is on (`keptDeleted`
    /// counts them, and they're missing from `songIDs`). With `reviving`, the deleted song comes back: its
    /// tombstone is cleared, its gaps are filled, and it's stamped as changed after its delete, so the add
    /// wins over the delete on every device (docs/plans/sync.md, "Merge rules" 3). Its old transitions and set
    /// slots stay deleted. Turn it on for a song the user picked on purpose (Jot, the Library's Add from Apple
    /// Music, Booth's add, Paste Notes); leave it off for bulk imports (a file, CSV, rekordbox), which mustn't
    /// bring back what the user deleted.
    /// - Returns: each incoming song's ID and the live library song it landed on; the step that reverses the
    ///   add (deleting the songs it added or revived, so a revived song gets its tombstone back), or nil when
    ///   every one matched a live song already there; and what was revived or kept deleted.
    @discardableResult
    public func addSongs(_ songs: [Song], reviving: Bool = false, at: Date = Date()) throws -> SongAddition {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            try Self.addSongs(db, songs, reviving: reviving, date: date)
        }
    }

    /// `addSongs` inside a transaction that's already open (an import's).
    static func addSongs(_ db: Database, _ songs: [Song], reviving: Bool, date: Date) throws -> SongAddition {
        let report = try SourceImporter.merge(songs, transitions: [], into: db, at: date, reviving: reviving)
        let brought = Set(report.addedSongIDs + report.revivedSongIDs)
        var seen: Set<String> = []
        let added = songs.compactMap { report.songIDs[$0.id] }
            .filter { brought.contains($0) && seen.insert($0).inserted }
        return SongAddition(
            songIDs: report.songIDs,
            undo: added.isEmpty ? nil : .deleteSongs(ids: added),
            revivedSongIDs: report.revivedSongIDs,
            keptDeleted: report.keptDeleted
        )
    }

    // MARK: A file's import, in one transaction

    /// A set to make from an imported playlist, its songs by the IDs they came in under.
    public struct NewSet: Sendable, Hashable {
        public var name: String
        public var songIDs: [String]

        public init(name: String, songIDs: [String]) {
            self.name = name
            self.songIDs = songIDs
        }
    }

    /// What `importFile` wrote.
    public struct FileImportWrite: Sendable, Hashable {
        /// The songs: where each landed, and the step that takes back the ones it brought in.
        public var songs: SongAddition
        /// The transitions saved or filled in, each with its step. A transition whose ends turned out to be one
        /// song, or isn't between live songs, is left out.
        public var transitions: [SavedTransition]
        /// The sets made, in order.
        public var setlists: [Setlist]
    }

    /// A transition `importFile` saved, and the step that reverses it (nil when it was already saved with
    /// nothing to fill in).
    public struct SavedTransition: Sendable, Hashable {
        public var transition: Transition
        public var existed: Bool
        public var undo: EditStep?
    }

    /// Writes a reviewed file's import, songs then transitions then sets, in ONE transaction: it all goes in
    /// or none of it does. It was one transaction for each song batch, each transition and each set, so a
    /// failure part way (a full disk, a crash, sync's writer in between) left a half import, and a library
    /// of hundreds of transitions took hundreds of commits, each of which woke every observer.
    ///
    /// Songs merge with the library as `addSongs` does (never reviving what the user deleted); `transitions`
    /// name songs by the IDs they came in under, which this maps to where they landed; a set takes the live
    /// songs among its own, each once. The caller registers the undo steps it gets back, as for each single
    /// call.
    public func importFile(
        songs: [Song], transitions: [Transition] = [], sets: [NewSet] = [], at: Date = Date()
    ) throws -> FileImportWrite {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            var addition = SongAddition()
            if !songs.isEmpty {
                addition = try Self.addSongs(db, songs, reviving: false, date: date)
            }
            var saved: [SavedTransition] = []
            for planned in transitions {
                let from = addition.songIDs[planned.from] ?? planned.from
                let to = addition.songIDs[planned.to] ?? planned.to
                do {
                    let step = try Self.saveTransition(db, from: from, to: to, kind: planned.kind, filling: planned, date: date)
                    saved.append(SavedTransition(transition: step.transition, existed: step.existed, undo: step.undo))
                } catch is LibraryEditorError {
                    // Ends that are one song, or songs that aren't live: this pair is skipped, the import goes on.
                    continue
                }
            }
            var made: [Setlist] = []
            for (index, planned) in sets.enumerated() {
                var seen: Set<String> = []
                let ids = planned.songIDs.map { addition.songIDs[$0] ?? $0 }.filter { seen.insert($0).inserted }
                let live = try Self.liveSongIDs(db, among: ids)
                // A millisecond older for each set after the first: the Sets list is newest first, so the import's
                // sets sit at its top in the file's own order, the first on top (1.1.1; one stamp for all left the
                // order to their random IDs).
                let stamp = EpochMilliseconds.date(EpochMilliseconds.milliseconds(date) - Int64(index))
                let setlist = Setlist(kind: .set, name: planned.name, createdAt: stamp).inserting(songIDs: ids.filter(live.contains))
                try SetlistRecord(setlist).insert(db)
                made.append(setlist)
            }
            return FileImportWrite(songs: addition, transitions: saved, setlists: made)
        }
    }

    // MARK: Steps

    private func changeTransitionFields(id: String, from: Transition, to: Transition, at: Date) throws -> EditStep? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try TransitionRepository.transition(db, id: id) else { return nil }
            var next = Field.applying(TransitionField.all, from: from, to: to, onto: current)
            guard next != current else { return nil }
            next.updatedAt = date
            try TransitionRecord(next).save(db)
            return .transitionFields(id: id, from: next, to: current)
        }
    }

    private func changeSongFields(id: String, from: Song, to: Song, at: Date) throws -> EditStep? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try SongRepository.song(db, id: id), !current.isDeleted else { return nil }
            var next = Field.applying(SongField.all, from: from, to: to, onto: current)
            guard next != current else { return nil }
            next.updatedAt = date
            try SongRecord(next).save(db)
            return .songFields(id: id, from: next, to: current)
        }
    }

    private func changeSetlistFields(id: String, from: Setlist, to: Setlist, at: Date) throws -> EditStep? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try SetlistRepository.setlist(db, id: id) else { return nil }
            var next = Field.applying(SetlistField.all, from: from, to: to, onto: current)
            guard next != current else { return nil }
            next.updatedAt = date
            try SetlistRecord(next).save(db)
            return .setlistFields(id: id, from: next, to: current)
        }
    }

    private func moveSlot(setlistID: String, itemID: String, to index: Int, at: Date) throws -> EditStep? {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            guard let current = try SetlistRepository.setlist(db, id: setlistID),
                  let source = current.items.firstIndex(where: { $0.itemID == itemID })
            else { return nil }
            var moved = current.movingItem(from: source, to: index)
            guard moved.items != current.items else { return nil }
            moved.updatedAt = date
            try SetlistRecord(moved).save(db)
            // Its old index counts the same in the order without it, so moving it there puts it back.
            return .moveSlot(setlistID: setlistID, itemID: itemID, index: source)
        }
    }

    /// The step that removes again what restoring `entry` brought back: the redo of an undone delete.
    static func deleting(whatRestores entry: UndoEntry) -> EditStep? {
        switch entry.action {
        case .deleteTransition:
            entry.transitionIDs.first.map { .deleteTransition(id: $0) }
        case .deleteSongs:
            .deleteSongs(ids: entry.songIDs)
        case .removeFromSetlist:
            entry.removedSlots.first.map { .removeSlots(setlistID: $0.key, itemIDs: $0.value.map(\.item.itemID)) }
        case .deleteSetlist:
            entry.setlistIDs.first.map { .deleteSetlist(id: $0) }
        case .deleteIdea:
            entry.ideaIDs.first.map { .deleteIdea(id: $0) }
        }
    }
}
