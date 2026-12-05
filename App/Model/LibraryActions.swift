import Foundation
import Observation
import os
import StarhopCore
import StarhopStore

/// Every edit a window makes to the library, and its undo (docs/design/m1-screens.md, Undo and deleting).
/// One per window, made beside its `AppModel` by `RootView`, in the environment and in the menus' focused
/// values. Screens call it rather than `database.editor`, so every edit is an undo step on the window's
/// `UndoManager`: ⌘Z and the Edit menu on iPad and the Mac, shake and the three-finger gestures on iPhone.
/// No toasts or banners.
///
/// - **One step per committed change,** named for the Edit menu ("Undo Delete Transition"): a rating tap, a
///   picker choice, a menu item, leaving a text field. Text fields keep typing out of the undo stack: they
///   save drafts with `saveDraft(_:in:)` as they go and `commit(_:in:)` once when they're left, and the
///   whole run undoes as one step.
/// - **Each step puts back only what its action changed** (`EditStep`), so later work survives: an undone
///   edit restores only the fields it changed, and only where they still hold its values; an undone delete
///   clears only its own tombstones.
/// - **Redo** is the system's: undoing a step registers the step that reverses it.
/// - **Errors** are logged and change nothing on screen. The library's observations redraw every screen
///   after a write, so nothing here holds a copy of the data.
///
/// Writes are synchronous on the main actor: single rows on a phone-sized library (docs/plans/m1-step1.md,
/// section 5).
@Observable @MainActor
final class LibraryActions {
    /// A text field whose drafts make one undo step when it's committed.
    enum EditableText: Hashable, Sendable {
        /// A transition's notes.
        case notes(transitionID: String)
        /// A set or chain's name.
        case setName(setID: String)
    }

    /// The window's undo manager (`@Environment(\.undoManager)`), handed over by `RootView`. Without one,
    /// edits still save; they just can't be undone.
    @ObservationIgnored weak var undoManager: UndoManager? {
        didSet {
            guard let undoManager, undoManager !== oldValue else { return }
            undoManager.levelsOfUndo = Self.levelsOfUndo
        }
    }

    @ObservationIgnored private let library: LibraryModel
    /// Text fields with drafts saved since they were last committed: the step reversing all of them.
    @ObservationIgnored private var openDrafts: [EditableText: EditStep] = [:]

    /// As many steps as the web kept.
    static let levelsOfUndo = 40

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "edits")

    init(library: LibraryModel) {
        self.library = library
    }

    // MARK: - Transitions

    /// Saves a transition from `from` to `to`, as the Song Picker's Add Next… and Add Before… do, or Save
    /// Transition on a set page: status Idea, rating 0, source manual. A pair already saved comes back as
    /// it is, with no undo step, so picking it can open it instead.
    /// - Returns: the transition as stored, or nil if it couldn't be saved.
    @discardableResult
    func addTransition(from: String, to: String, kind: TransitionKind = .transition) -> Transition? {
        attempt("save a transition") { editor in
            let saved = try editor.saveTransition(from: from, to: to, kind: kind)
            register(saved.undo, named: .undoAddTransition)
            return saved.transition
        }
    }

    /// Sets the rating, 0 to 5 (0 clears it). Rating an idea makes it Tested in the same undo step
    /// (call 6). Clearing the rating keeps its status.
    func setRating(_ rating: Int, for transitionID: String) {
        editTransition(transitionID) { transition in
            transition.rating = Rating(rating)
            if transition.rating > .unrated, transition.status == .idea {
                transition.status = .tested
            }
        }
        if rating > 0 { judged(transitionID) }
    }

    func setStatus(_ status: TransitionStatus, for transitionID: String) {
        editTransition(transitionID) { $0.status = status }
        if PairVerdicts.isVerdict(status: status, rating: 0) { judged(transitionID) }
    }

    /// A pair just got a verdict: the rating prompt hears of it, for a set that may now be finished (`ReviewPrompt`).
    private func judged(_ transitionID: String) {
        guard let transition = library.transition(transitionID) else { return }
        judged(transition)
    }

    /// A mashup joins its songs either way round, so a set may hold them in either order.
    private func judged(_ transition: Transition) {
        ReviewPrompt.shared.pairJudged(from: transition.from, to: transition.to, in: library)
        if transition.kind == .mashup {
            ReviewPrompt.shared.pairJudged(from: transition.to, to: transition.from, in: library)
        }
    }

    /// The key a song is played in for this transition (nil: its own key). `into` picks the To song's.
    func setPlayedKey(_ key: MusicalKey?, into: Bool, for transitionID: String) {
        editTransition(transitionID) { transition in
            if into { transition.toKey = key } else { transition.fromKey = key }
        }
    }

    /// Nil is "None".
    func setTechnique(_ technique: Technique?, for transitionID: String) {
        editTransition(transitionID) { $0.technique = technique }
    }

    func setStarred(_ starred: Bool, for transitionID: String) {
        editTransition(transitionID) { $0.starred = starred }
    }

    /// Where the mix leaves the first song, in seconds into it; nil clears it.
    func setOutAt(_ seconds: Double?, for transitionID: String) {
        editTransition(transitionID) { $0.outAt = seconds }
    }

    /// Where the mix lands in the second song, in seconds into it; nil clears it.
    func setInAt(_ seconds: Double?, for transitionID: String) {
        editTransition(transitionID) { $0.inAt = seconds }
    }

    /// Deletes a transition. The Transition menu's ⌘⌫ calls this straight away; the editor's button asks
    /// first (call 5). Undo brings it back while both its songs are there.
    func deleteTransition(_ transitionID: String) {
        attempt("delete a transition") { editor in
            register(try editor.deleteTransition(id: transitionID).map(EditStep.restore), named: .commandDeleteTransition)
        }
    }

    // MARK: - Text fields

    /// Saves a text field's draft without an undo step, for saving as the user types (the notes field's
    /// 400ms pause). `commit(_:in:)` closes the run as one step. A blank set name isn't saved.
    func saveDraft(_ text: String, in field: EditableText) {
        if case .setName = field, Self.isBlank(text) { return }
        attempt("save a draft") { editor in
            guard let step = try write(text, in: field, with: editor) else { return }
            // Drafts of one field always coalesce: the same row, field steps both.
            openDrafts[field] = openDrafts[field].flatMap { $0.coalescing(step) } ?? step
        }
    }

    /// Saves a text field's final value and makes everything since its last commit one undo step: call it
    /// when the field loses focus, on Return, and when its screen goes away. A blank set name puts back the
    /// name it had, with no step.
    func commit(_ text: String, in field: EditableText) {
        attempt("commit a text field") { editor in
            let drafted = openDrafts.removeValue(forKey: field)
            if case .setName = field, Self.isBlank(text) {
                if let drafted { try editor.perform(drafted) }
                return
            }
            let last = try write(text, in: field, with: editor)
            let run: EditStep? = switch (drafted, last) {
            case let (drafted?, last?): drafted.coalescing(last) ?? last
            case let (drafted?, nil): drafted
            case let (nil, last): last
            }
            register(run, named: undoName(for: field))
        }
    }

    /// Renames a set or chain in one step, as a rename field's Return does. A blank name changes nothing.
    func renameSet(_ setID: String, to name: String) {
        commit(name, in: .setName(setID: setID))
    }

    // MARK: - Sets and chains

    /// Makes a set ("Untitled Set") or chain ("Untitled Chain") holding `songIDs`, as New Set, New Chain
    /// and Add to Set ▸ New Set do. `AppModel.newSet(kind:using:)` also opens it, ready to rename.
    /// - Returns: the new set, or nil if it couldn't be saved.
    @discardableResult
    func newSet(kind: Setlist.Kind, songIDs: [String] = []) -> Setlist? {
        let name = switch kind {
        case .set: String(localized: .setDefaultName)
        case .chain: String(localized: .chainDefaultName)
        }
        return attempt("make a set") { editor in
            let setlist = try editor.createSetlist(name: name, kind: kind, songIDs: songIDs)
            register(.deleteSetlist(id: setlist.id), named: kind == .set ? .commandNewSet : .commandNewChain)
            return setlist
        }
    }

    /// Sets an import makes, each named and holding its songs, as one undo step ("Undo New Set"). The first is the
    /// newest by a millisecond for each after it, so they lead the Sets list and the sidebar (newest change first)
    /// in the import's own order, the first on top: an import's Open Set opens the first, and Back from it lands
    /// on the rest in order (1.1.1). A set with no live songs isn't made.
    /// - Returns: the sets made, in the order asked.
    @discardableResult
    func newSets(_ planned: [(name: String, songIDs: [String])], at date: Date = Date()) -> [Setlist] {
        let now = EpochMilliseconds.milliseconds(date)
        var made: [Setlist] = []
        undoManager?.beginUndoGrouping()
        defer {
            undoManager?.endUndoGrouping()
            // Only when a set was made: an empty group is dropped, and the name would land on the step before it
            // (the import's own songs) as "Undo New Set".
            if !made.isEmpty { undoManager?.setActionName(String(localized: .commandNewSet)) }
        }
        for (index, set) in planned.enumerated() where !set.songIDs.isEmpty {
            let name = set.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let stamp = EpochMilliseconds.date(now - Int64(index))
            let setlist = attempt("make an import's set") { editor in
                try editor.createSetlist(name: name.isEmpty ? String(localized: .setDefaultName) : name, kind: .set, songIDs: set.songIDs, at: stamp)
            }
            guard let setlist else { continue }
            register(.deleteSetlist(id: setlist.id), named: .commandNewSet)
            made.append(setlist)
        }
        return made
    }

    /// Duplicate: a copy named "Friday Late Copy", with the same songs and details.
    /// - Returns: the copy, or nil if the set isn't there or it couldn't be saved.
    @discardableResult
    func duplicateSet(_ setID: String) -> Setlist? {
        guard let setlist = library.setlist(setID) else { return nil }
        let copy = attempt("duplicate a set") { editor in
            try editor.duplicateSetlist(id: setID, name: String(localized: .setCopyName(setlist.name)))
        } ?? nil
        if let copy { register(.deleteSetlist(id: copy.id), named: .commandDuplicate) }
        return copy
    }

    /// Deletes a set or chain. Every way to it asks first (`AppModel.deleteSetRequest`); this doesn't.
    func deleteSet(_ setID: String) {
        let kind = library.setlist(setID)?.kind ?? .set
        attempt("delete a set") { editor in
            register(try editor.deleteSetlist(id: setID).map(EditStep.restore), named: kind == .set ? .commandDeleteSet : .commandDeleteChain)
        }
    }

    /// Adds a slot for each song, at `index` or the end, as Add to Set, the picker's add mode and the After
    /// section's ⊕ do. One undo step takes them all out again.
    func addSongs(_ songIDs: [String], toSet setID: String, at index: Int? = nil) {
        attempt("add songs to a set") { editor in
            let added = try editor.addToSetlist(id: setID, songIDs: songIDs, index: index)
            guard !added.isEmpty else { return }
            register(.removeSlots(setlistID: setID, itemIDs: added.map(\.itemID)), named: .commandAddToSet)
        }
    }

    /// Takes one slot out of a set (Remove from Set, the edit-mode delete, ⌫). It never asks; undo puts it
    /// back where it was.
    /// - Returns: false when the write failed, so the slot is still in the set.
    @discardableResult
    func removeSong(itemID: String, fromSet setID: String) -> Bool {
        let kind = library.setlist(setID)?.kind ?? .set
        return attempt("remove a song from a set") { editor in
            register(
                try editor.removeFromSetlist(id: setID, itemID: itemID).map(EditStep.restore),
                named: kind == .set ? .commandRemoveFromSet : .commandRemoveFromChain
            )
            return true
        } ?? false
    }

    /// Reorders a set from a List's `.onMove`: one write for each song dragged (`Setlist.slotMoves`), not one
    /// for each slot it passes. Several songs dragged at once are one undo step, which `register`'s steps
    /// grouped here put back in the reverse order they went.
    func moveSongs(inSet setID: String, fromOffsets offsets: IndexSet, toOffset offset: Int) {
        guard let setlist = library.setlist(setID) else { return }
        let moves = Setlist.slotMoves(inOrder: setlist.items.map(\.itemID), fromOffsets: offsets, toOffset: offset)
        guard !moves.isEmpty else { return }
        undoManager?.beginUndoGrouping()
        defer {
            undoManager?.endUndoGrouping()
            undoManager?.setActionName(String(localized: .undoMoveSong))
        }
        attempt("reorder a set") { editor in
            for move in moves {
                register(try editor.perform(.moveSlot(setlistID: setID, itemID: move.itemID, index: move.index)), named: .undoMoveSong)
            }
        }
    }

    /// Move Up (-1) and Move Down (+1) for one slot.
    func moveSong(itemID: String, inSet setID: String, by distance: Int) {
        guard let setlist = library.setlist(setID),
              let index = setlist.items.firstIndex(where: { $0.itemID == itemID })
        else { return }
        let destination = min(max(index + distance, 0), setlist.items.count - 1)
        guard destination != index else { return }
        attempt("move a song") { editor in
            register(try editor.perform(.moveSlot(setlistID: setID, itemID: itemID, index: destination)), named: .undoMoveSong)
        }
    }

    // MARK: - Jot

    /// One end of a jotted transition: a song already in the library, or a new one (typed, or found on
    /// Apple Music) that goes in with it.
    enum JotEnd: Hashable, Sendable {
        case library(String)
        case new(Song)

        var newSong: Song? {
            if case let .new(song) = self { song } else { nil }
        }

        /// The library ID once new songs have landed (`addSongs` maps each incoming ID to where it went).
        func id(landing ids: [String: String]) -> String {
            switch self {
            case let .library(id): id
            case let .new(song): ids[song.id] ?? song.id
            }
        }
    }

    /// Jot (docs/plans/sprint-2026-11-17.md): saves `from` into `to` in one go, adding either song first when
    /// it's new, with the rating and note if there are any. A rating means it's been tried, so a rated jot is
    /// Tested; otherwise it's an Idea. A pair heard with Listen passes `status: .heard` and `source: .shazam`
    /// (docs/design/listen.md, Saving). One undo step takes back the transition and any songs it added.
    /// - Returns: the transition as stored, or nil if it couldn't be saved (the same song twice, say).
    @discardableResult
    func jot(
        from: JotEnd, to: JotEnd, kind: TransitionKind, rating: Int, notes: String, toKey: MusicalKey? = nil,
        status: TransitionStatus? = nil, source: TransitionSource = .manual
    ) -> Transition? {
        undoManager?.beginUndoGrouping()
        defer {
            undoManager?.endUndoGrouping()
            undoManager?.setActionName(String(localized: .undoJot))
        }
        let saved: Transition? = attempt("jot a transition") { editor in
            var landed: [String: String] = [:]
            let newSongs = [from, to].compactMap(\.newSong)
            if !newSongs.isEmpty {
                let added = try editor.addSongs(newSongs, reviving: true)
                register(added.undo, named: .undoJot)
                landed = added.songIDs
            }
            let fromID = from.id(landing: landed), toID = to.id(landing: landed)
            let note = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            let details = Transition(
                from: fromID, to: toID, kind: kind, rating: Rating(rating), notes: note, toKey: toKey,
                status: status ?? (rating > 0 ? .tested : .idea), source: source
            )
            let saved = try editor.saveTransition(from: fromID, to: toID, kind: kind, filling: details)
            register(saved.undo, named: .undoJot)
            return saved.transition
        }
        // A jot that says how the pair went is a verdict, as a rating in the editor is.
        if let saved, PairVerdicts.isJudged(saved) { judged(saved) }
        return saved
    }

    /// Adds songs to the library (from Apple Music in the Library's search), merging any that match a song
    /// already there. One undo step takes back the ones it added.
    /// - Returns: each song's ID and the library song it landed on, or nil if it couldn't be saved.
    @discardableResult
    func addSongs(_ songs: [Song]) -> [String: String]? {
        attempt("add songs") { editor in
            let added = try editor.addSongs(songs, reviving: true)
            register(added.undo, named: .undoAddSongs)
            return added.songIDs
        }
    }

    /// Deletes a song, with every transition that touches it and its slots in sets. Every way to it asks
    /// first (`AppModel.deleteSongRequest`); this doesn't. One undo step brings them all back.
    func deleteSong(_ songID: String) {
        attempt("delete a song") { editor in
            register(try editor.deleteSongs(ids: [songID]).map(EditStep.restore), named: .commandDeleteSong)
        }
    }

    /// Corrects a song's BPM, key or energy (the Song page's menus): an override the estimate never
    /// replaces. One undo step each.
    func correctSong(_ songID: String, _ change: (inout Song) -> Void) {
        attempt("correct a song") { editor in
            register(try editor.editSong(id: songID, change), named: .undoCorrectSong)
        }
    }

    // MARK: - Ideas

    /// Saves a new idea typed in the app (New Idea's row on Return). Leading and trailing spaces are
    /// trimmed; a blank one isn't saved.
    /// - Returns: the idea, or nil when it's blank or couldn't be saved.
    @discardableResult
    func newIdea(text: String) -> Idea? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return attempt("save an idea") { editor in
            let idea = try editor.createIdea(text: trimmed)
            register(.deleteIdea(id: idea.id), named: .undoNewIdea)
            return idea
        }
    }

    /// Deletes an idea without asking; undo brings it back.
    func deleteIdea(_ ideaID: String) {
        attempt("delete an idea") { editor in
            register(try editor.deleteIdea(id: ideaID).map(EditStep.restore), named: .undoDeleteIdea)
        }
    }

    // MARK: - Selection

    /// What Delete (⌫, and Edit > Delete) acts on in `app`: the selected song on the set page on screen, the
    /// selected idea while Ideas shows, or the one song selected in the Library's table. Nil while a text
    /// field has focus, so ⌫ deletes text, and while Booth's cover is up, so a key pressed in the night
    /// doesn't take a song out of the set behind it.
    func deletableSelection(in app: AppModel) -> AppModel.DeletableSelection? {
        guard !app.isEditingText, !app.isBoothPresented else { return nil }
        if let setID = app.currentSetID, let itemID = app.selectedSetItemID,
           library.setlist(setID)?.items.contains(where: { $0.itemID == itemID }) == true {
            return .setItem(setID: setID, itemID: itemID)
        }
        if app.isIdeasShowing, let ideaID = app.selectedIdeaID, library.ideas.contains(where: { $0.id == ideaID }) {
            return .idea(ideaID)
        }
        if app.section == .library, !app.isCompact, app.libraryPath.isEmpty, app.pickerIntent == nil,
           app.selection.count == 1, let songID = app.selection.first, library.song(songID) != nil {
            return .song(songID)
        }
        return nil
    }

    /// Delete: removes the selected set song or deletes the selected idea, without asking (both undo). A
    /// selected Library song takes its transitions with it, so that one asks first.
    func deleteSelection(in app: AppModel) {
        switch deletableSelection(in: app) {
        case let .setItem(setID, itemID)?:
            removeSong(itemID: itemID, fromSet: setID)
            app.selectedSetItemID = nil
        case let .idea(ideaID)?:
            deleteIdea(ideaID)
            app.selectedIdeaID = nil
        case let .song(songID)?:
            app.requestDeleteSong(songID)
        case nil:
            break
        }
    }

    // MARK: - Undo

    /// Registers `step` as the undo of what just happened, named for the Edit menu. Performing it registers
    /// the step that reverses it, which lands on the redo stack while the manager is undoing, and back on the
    /// undo stack while it's redoing.
    func register(_ step: EditStep?, named name: LocalizedStringResource) {
        guard let step, let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { actions in
            actions.replay(step, named: name)
        }
        undoManager.setActionName(String(localized: name))
    }

    private func replay(_ step: EditStep, named name: LocalizedStringResource) {
        attempt("undo or redo") { editor in
            register(try editor.perform(step), named: name)
        }
    }

    // MARK: - Helpers

    private func editTransition(_ transitionID: String, _ change: (inout Transition) -> Void) {
        attempt("edit a transition") { editor in
            register(try editor.editTransition(id: transitionID, change), named: .commandEditTransition)
        }
    }

    private func write(_ text: String, in field: EditableText, with editor: LibraryEditor) throws -> EditStep? {
        switch field {
        case let .notes(transitionID):
            try editor.editTransition(id: transitionID) { $0.notes = text }
        case let .setName(setID):
            try editor.editSetlist(id: setID) { $0.name = text.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
    }

    private func undoName(for field: EditableText) -> LocalizedStringResource {
        switch field {
        case .notes: .commandEditTransition
        case let .setName(setID): library.setlist(setID)?.kind == .chain ? .undoRenameChain : .undoRenameSet
        }
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Runs an edit against the library's editor. A failure is logged and changes nothing on screen.
    /// - Returns: what `body` returns, or nil when it failed.
    @discardableResult
    func attempt<Result>(_ what: String, _ body: (LibraryEditor) throws -> Result) -> Result? {
        guard let editor = library.database?.editor else {
            Self.log.error("Couldn't \(what, privacy: .public): the library isn't open")
            return nil
        }
        do {
            return try body(editor)
        } catch {
            Self.log.error("Couldn't \(what, privacy: .public): \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}
