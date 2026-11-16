import Foundation

/// A library as plain native values: what a backup file converts to, what the store imports and exports.
public struct LibrarySnapshot: Sendable, Hashable {
    public var songs: [Song]
    public var transitions: [Transition]
    public var setlists: [Setlist]
    public var ideas: [Idea]
    public var aliases: [SongAlias]

    public init(
        songs: [Song] = [],
        transitions: [Transition] = [],
        setlists: [Setlist] = [],
        ideas: [Idea] = [],
        aliases: [SongAlias] = []
    ) {
        self.songs = songs
        self.transitions = transitions
        self.setlists = setlists
        self.ideas = ideas
        self.aliases = aliases
    }

    public func song(id: String) -> Song? {
        songs.first { $0.id == id }
    }

    public func transition(id: String) -> Transition? {
        transitions.first { $0.id == id }
    }

    public func setlist(id: String) -> Setlist? {
        setlists.first { $0.id == id }
    }
}

// MARK: - Re-keying a song (the web's replaceTrack)

extension LibrarySnapshot {
    /// Re-keys the song `oldID` as `incoming` (see `SongRekey`), in place. Returns what changed, or nil when
    /// there's no song `oldID` or the ID wouldn't change.
    @discardableResult
    public mutating func replaceSong(_ oldID: String, with incoming: Song, at date: Date) -> SongReplacement? {
        guard let old = song(id: oldID),
              let replacement = SongRekey.replace(
                  old, with: incoming, target: song(id: incoming.id),
                  transitions: transitions, setlists: setlists, at: date
              )
        else { return nil }
        apply(replacement)
        return replacement
    }

    /// Applies a re-key: the old song and its old transitions leave, the saved records replace theirs, and
    /// the alias joins. Earlier aliases that pointed at the old ID now point at the new one, and an alias away
    /// from the new ID goes, since that ID is a live song again (the store's alias repository retires it the
    /// same way).
    public mutating func apply(_ replacement: SongReplacement) {
        let removed = Set(replacement.removedTransitionIDs)
        let savedTransitions = Dictionary(replacement.transitions.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let savedSets = Dictionary(replacement.setlists.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })

        songs.removeAll { $0.id == replacement.removedSongID || $0.id == replacement.song.id }
        songs.append(replacement.song)

        transitions.removeAll { removed.contains($0.id) || savedTransitions[$0.id] != nil }
        transitions.append(contentsOf: replacement.transitions)

        setlists = setlists.map { savedSets[$0.id] ?? $0 }

        let alias = replacement.alias
        aliases = aliases.compactMap { existing in
            if existing.oldID == alias.oldID || existing.oldID == alias.newID { return nil }
            guard existing.newID == alias.oldID else { return existing }
            var moved = existing
            moved.newID = alias.newID
            return moved.oldID == moved.newID ? nil : moved
        }
        aliases.append(alias)
    }
}
