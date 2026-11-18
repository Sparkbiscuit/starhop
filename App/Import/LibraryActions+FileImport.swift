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
        /// The song to show first on the Star Map, as it's stored.
        var showSongID: String?
        /// Where each of the plan's songs landed, by its incoming ID, when that's another song's ID.
        var landedSongIDs: [String: String] = [:]

        var isNothingNew: Bool {
            newSongs == 0 && transitions == 0 && setNames.isEmpty
        }
    }

    /// Imports a reviewed rekordbox collection, CSV playlist or music files (`ImportPlan`): adds its songs
    /// (merging each with the library song it matches, gaps only, a BPM or key only from a better tier), saves
    /// the transitions the user kept between them, and makes the sets, as one undo step, "Undo Import File".
    /// A transition whose ends turn out to be one song is skipped.
    /// - Returns: what went in, or nil when it couldn't be saved.
    @discardableResult
    func importFile(_ plan: ImportPlan) -> FileImportResult? {
        undoManager?.beginUndoGrouping()
        defer {
            undoManager?.endUndoGrouping()
            undoManager?.setActionName(String(localized: .undoImportFile))
        }
        return attempt("import a file") { editor in
            var result = FileImportResult()
            var landed: [String: String] = [:]
            if !plan.songs.isEmpty {
                let added = try editor.addSongs(plan.songs)
                register(added.undo, named: .undoImportFile)
                landed = added.songIDs
                if case let .deleteSongs(ids)? = added.undo { result.newSongs = ids.count }
                result.songsAlreadyHere = Set(landed.values).count - result.newSongs
            }
            for planned in plan.transitions {
                let from = landed[planned.from] ?? planned.from
                let to = landed[planned.to] ?? planned.to
                guard let saved = try? editor.saveTransition(from: from, to: to, kind: planned.kind, filling: planned) else { continue }
                register(saved.undo, named: .undoImportFile)
                if saved.undo != nil { result.transitions += 1 }
            }
            for planned in plan.sets {
                var seen: Set<String> = []
                let ids = planned.songIDs.map { landed[$0] ?? $0 }.filter { seen.insert($0).inserted }
                let name = planned.name.isEmpty ? String(localized: .setDefaultName) : planned.name
                let setlist = try editor.createSetlist(name: name, kind: .set, songIDs: ids)
                register(.deleteSetlist(id: setlist.id), named: .undoImportFile)
                result.setNames.append(name)
            }
            result.showSongID = plan.firstSongID.map { landed[$0] ?? $0 }
            result.landedSongIDs = landed
            return result
        }
    }
}
