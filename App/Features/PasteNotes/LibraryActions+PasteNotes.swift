import Foundation
import StarhopCore
import StarhopStore

extension LibraryActions {
    /// What importing pasted notes did.
    struct NotesImportResult: Hashable, Sendable {
        /// Songs new to the library.
        var newSongs = 0
        /// Transitions saved or filled in (one already saved with nothing to add isn't counted).
        var transitions = 0
        var ideas = 0
        /// The song to show first on the Star Map, as it's stored.
        var showSongID: String?

        var isNothingNew: Bool {
            newSongs == 0 && transitions == 0 && ideas == 0
        }
    }

    /// Paste Notes' Import (docs/plans/sprint-2026-11-17.md): adds the plan's songs (merging with the
    /// library), saves its transitions between them and keeps its ideas, as one undo step, "Undo Import
    /// Notes", that takes the lot back. A transition whose ends turn out to be one song is skipped.
    /// - Returns: what went in, or nil when it couldn't be saved.
    @discardableResult
    func importNotes(_ plan: NotesImport) -> NotesImportResult? {
        undoManager?.beginUndoGrouping()
        defer {
            undoManager?.endUndoGrouping()
            undoManager?.setActionName(String(localized: .undoImportNotes))
        }
        return attempt("import notes") { editor in
            var result = NotesImportResult()
            var landed: [String: String] = [:]
            if !plan.songs.isEmpty {
                let added = try editor.addSongs(plan.songs, reviving: true)
                register(added.undo, named: .undoImportNotes)
                landed = added.songIDs
                if case let .deleteSongs(ids)? = added.undo { result.newSongs = ids.count }
            }
            for planned in plan.transitions {
                let from = landed[planned.from] ?? planned.from
                let to = landed[planned.to] ?? planned.to
                let details = Transition(
                    from: from, to: to, kind: planned.kind, rating: Rating(planned.rating), notes: planned.notes,
                    toKey: planned.toKey, status: planned.status, source: .notes
                )
                // Two lines that were one song, or a song that's gone, skip that transition and nothing else.
                guard let saved = try? editor.saveTransition(from: from, to: to, kind: planned.kind, filling: details) else { continue }
                register(saved.undo, named: .undoImportNotes)
                if saved.undo != nil { result.transitions += 1 }
            }
            for planned in plan.ideas {
                let idea = try editor.createIdea(text: planned.text, kind: planned.kind, source: NotesImport.ideaSource)
                register(.deleteIdea(id: idea.id), named: .undoImportNotes)
                result.ideas += 1
            }
            result.showSongID = plan.firstSongID.map { landed[$0] ?? $0 }
            return result
        }
    }
}
