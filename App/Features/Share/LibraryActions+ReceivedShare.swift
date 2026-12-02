import Foundation
import StarhopCore
import StarhopStore

extension LibraryActions {
    /// The shared sheet's Add (docs/design/share-links.md, Adding): the new songs, the links as ideas, and the
    /// set when there's one, in one write and one undo step, "Undo Add Shared Songs".
    /// - Parameters:
    ///   - setName: the set to make, or nil for a path, or a set the free plan has no room for.
    ///   - transitionLimit: the most transitions to add (the free plan's room), or nil for all of them.
    /// - Returns: what went in, or nil when it couldn't be saved.
    func addShared(
        _ plan: ReceivedShareModel.Plan, links: [SharedSelection.Link], setName: String?, transitionLimit: Int?
    ) -> LibraryEditor.SharedAddition? {
        attempt("add a shared set") { editor in
            let written = try editor.addShared(
                songs: plan.songs, order: plan.order, links: links, setName: setName, transitionLimit: transitionLimit
            )
            if !written.undo.isEmpty {
                undoManager?.beginUndoGrouping()
                for step in written.undo { register(step, named: .undoAddShared) }
                undoManager?.endUndoGrouping()
                undoManager?.setActionName(String(localized: .undoAddShared))
            }
            return written
        }
    }
}
