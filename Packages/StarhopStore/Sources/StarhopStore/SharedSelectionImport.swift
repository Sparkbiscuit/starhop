import Foundation
import GRDB
import StarhopCore

extension LibraryEditor {
    /// What `addShared` wrote.
    public struct SharedAddition: Sendable, Hashable {
        /// Each shared song's live library ID, in the link's order; nil for one that didn't land (a song that
        /// matched only one the user deleted, with nothing to bring it back).
        public var songIDs: [String?]
        /// Songs new to the library.
        public var newSongs: Int
        /// Transitions saved, every one an idea.
        public var transitions: Int
        /// The set made, when one was asked for.
        public var setlist: Setlist?
        /// The steps that take it all back, in the order to register them.
        public var undo: [EditStep]
    }

    /// Adds a shared set or path (docs/design/share-links.md, Adding) in ONE transaction: it all goes in or
    /// none of it does.
    ///
    /// - `songs` are the shared songs the library doesn't have, by their own IDs; they merge with it as Add
    ///   from Apple Music's do (a match fills only its gaps, and one the user deleted comes back).
    /// - `order` is every shared song's ID in the link's order: a library song's, or one of `songs`'.
    /// - `links` are the link's transitions, by index into `order`. Each pair the library hasn't saved comes in
    ///   as an idea (dashed on the map until tried), unrated, with the link's technique and nothing else; one
    ///   already saved is left as it is. At most `transitionLimit` come in (the free plan's room), in order.
    /// - `setName`, when given, makes a set of the songs in order, named as `SetNames.unique` names it among
    ///   the live sets ("Friday at Kiln 2" when there's a Friday at Kiln).
    public func addShared(
        songs: [Song], order: [String], links: [SharedSelection.Link], setName: String?, transitionLimit: Int? = nil,
        at: Date = Date()
    ) throws -> SharedAddition {
        let date = EpochMilliseconds.normalized(at)
        return try writer.write { db in
            var undo: [EditStep] = []
            var newSongs = 0
            var landed: [String: String] = [:]
            if !songs.isEmpty {
                let added = try Self.addSongs(db, songs, reviving: true, date: date)
                landed = added.songIDs
                if case let .deleteSongs(ids)? = added.undo { newSongs = ids.count }
                if let step = added.undo { undo.append(step) }
            }
            let mapped = order.map { landed[$0] ?? $0 }
            let live = try Self.liveSongIDs(db, among: mapped)
            let ids: [String?] = mapped.map { live.contains($0) ? $0 : nil }

            var saved = 0
            var seen: Set<String> = []
            for link in links where ids.indices.contains(link.from) && ids.indices.contains(link.to) {
                if let transitionLimit, saved >= transitionLimit { break }
                guard let from = ids[link.from], let to = ids[link.to], from != to else { continue }
                let id = TransitionID.make(from: from, to: to, kind: .transition)
                guard seen.insert(id).inserted, try TransitionRepository.transition(db, id: id) == nil else { continue }
                let idea = Transition(from: from, to: to, technique: link.technique, status: .idea, source: .manual, createdAt: date)
                let step = try Self.saveTransition(db, from: from, to: to, kind: .transition, filling: idea, date: date)
                if let stepUndo = step.undo { undo.append(stepUndo) }
                saved += 1
            }

            var setlist: Setlist?
            if let setName {
                let names = try SetlistRepository.all(db).map(\.name)
                let made = Setlist(kind: .set, name: SetNames.unique(setName, among: names), createdAt: date)
                    .inserting(songIDs: ids.compactMap { $0 })
                try SetlistRecord(made).insert(db)
                undo.append(.deleteSetlist(id: made.id))
                setlist = made
            }
            return SharedAddition(songIDs: ids, newSongs: newSongs, transitions: saved, setlist: setlist, undo: undo)
        }
    }
}
