import Foundation
import StarhopCore
import StarhopSources
import StarhopStore

extension LibraryActions {
    /// What importing a reviewed file did.
    struct FileImportResult: Hashable, Sendable {
        /// Songs new to the library.
        var newSongs = 0
        /// Songs the library had already, which the file only filled in where they had gaps.
        var songsAlreadyHere = 0
        /// Transitions saved or filled in.
        var transitions = 0
        /// The names of the sets made.
        var setNames: [String] = []
        /// The sets made, in the same order, for the summary's Open Set (1.1.1).
        var setIDs: [String] = []
        /// The song to show first on the Star Map, as it's stored.
        var showSongID: String?
        /// The live library song each of the plan's songs landed on, by its incoming ID.
        var landedSongIDs: [String: String] = [:]

        var isNothingNew: Bool {
            newSongs == 0 && transitions == 0 && setNames.isEmpty
        }
    }

    /// Imports a reviewed rekordbox collection, CSV playlist or music files (`ImportPlan`): adds its songs
    /// (merging each with the library song it matches, gaps only, a BPM or key only from a better tier), saves
    /// the transitions the user kept between them, and makes the sets, in one database transaction
    /// (`LibraryEditor.importFile`) and as one undo step, "Undo Import File". A transition whose ends turn out
    /// to be one song is skipped.
    /// - Returns: what went in, or nil when it couldn't be saved.
    @discardableResult
    func importFile(_ plan: ImportPlan) -> FileImportResult? {
        undoManager?.beginUndoGrouping()
        defer {
            undoManager?.endUndoGrouping()
            undoManager?.setActionName(String(localized: .undoImportFile))
        }
        return attempt("import a file") { editor in
            // Songs, transitions and sets in one transaction: all of it goes in or none of it does.
            let sets = plan.sets.map { planned in
                LibraryEditor.NewSet(
                    name: planned.name.isEmpty ? String(localized: .setDefaultName) : planned.name, songIDs: planned.songIDs
                )
            }
            let written = try editor.importFile(songs: plan.songs, transitions: plan.transitions, sets: sets)
            var result = FileImportResult()
            let landed = written.songs.songIDs
            if !plan.songs.isEmpty {
                register(written.songs.undo, named: .undoImportFile)
                if case let .deleteSongs(ids)? = written.songs.undo { result.newSongs = ids.count }
                result.songsAlreadyHere = Set(landed.values).count - result.newSongs
            }
            for saved in written.transitions {
                register(saved.undo, named: .undoImportFile)
                if saved.undo != nil { result.transitions += 1 }
            }
            for setlist in written.setlists {
                register(.deleteSetlist(id: setlist.id), named: .undoImportFile)
                result.setNames.append(setlist.name)
                result.setIDs.append(setlist.id)
            }
            result.showSongID = plan.firstSongID.map { landed[$0] ?? $0 }
            result.landedSongIDs = landed
            return result
        }
    }
}
