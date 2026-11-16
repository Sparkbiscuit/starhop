import Foundation

/// What re-keying a song changes: the records to save, the ones to remove, and the alias to record.
public struct SongReplacement: Sendable, Hashable {
    /// The song under its new ID.
    public var song: Song
    /// The old ID, whose song leaves the library.
    public var removedSongID: String
    /// The transitions that moved to the new ID, merged with any already there. In ID order.
    public var transitions: [Transition]
    /// The old IDs of every transition that touched the old song. Their IDs derive from the old song ID,
    /// so moving them means removing these and saving `transitions`.
    public var removedTransitionIDs: [String]
    /// The sets whose slots moved to the new ID.
    public var setlists: [Setlist]
    public var alias: SongAlias
}

/// The web's `replaceTrack` (web/src/lib/state.ts): swap a song for a different identity, such as a
/// placeholder that got matched or a song changed to another catalog match, keeping its transitions, set
/// slots and the DJ's own details.
///
/// As in the web:
/// - When the new ID is already in the library, that song stays and takes the old one's notes if it has
///   none, the union of the tags, the old rating if it's unrated, and the old cue points where it has none.
/// - Otherwise the incoming song takes the old one's notes, tags, rating, cues and `addedAt`, and the old
///   origin marked as an exact match.
/// - Transitions and set slots move to the new ID; a transition from the song to itself is dropped.
///
/// Native additions: the user's BPM, key and energy overrides carry over where the new song has none (they
/// were typed for the song the DJ meant); a moved transition that lands on an existing one merges into it
/// (`Transition.merged(with:)`), since there's one transition per pair and kind; and an alias records the
/// move for sync and later imports. Everything saved is stamped with `date`.
public enum SongRekey {
    /// - Parameters:
    ///   - old: the song being re-keyed.
    ///   - incoming: the song under its new ID, such as a fresh catalog match (`Song(candidate:)`).
    ///   - target: the library's song with `incoming.id`, if it has one.
    ///   - transitions: the library's transitions; those touching `old` move, the rest only matter when a
    ///     moved one lands on their ID.
    ///   - setlists: the library's sets; only those holding `old` change.
    /// - Returns: nil when `incoming` has `old`'s ID, so there's nothing to re-key.
    public static func replace(
        _ old: Song,
        with incoming: Song,
        target: Song?,
        transitions: [Transition],
        setlists: [Setlist],
        at date: Date
    ) -> SongReplacement? {
        let oldID = old.id
        let newID = incoming.id
        guard newID != oldID else { return nil }

        var song: Song
        if let target, !target.isDeleted, target.id == newID {
            song = target.fillingGaps(from: incoming)
            if song.notes.isEmpty { song.notes = old.notes }
            song.tags = union(song.tags, old.tags)
            song.rating = Rating.filling(song.rating, from: old.rating)
            song.cues = SongCues(mixIn: song.cues.mixIn ?? old.cues.mixIn, mixOut: song.cues.mixOut ?? old.cues.mixOut)
        } else {
            song = incoming
            if !old.notes.isEmpty { song.notes = old.notes }
            song.tags = union(old.tags, incoming.tags)
            song.rating = old.rating ?? incoming.rating
            song.cues = old.cues
            song.addedAt = old.addedAt
            if var origin = old.origin {
                origin.confidence = .exact
                song.origin = origin
            }
        }
        song.bpmOverride = song.bpmOverride ?? old.bpmOverride
        song.keyOverride = song.keyOverride ?? old.keyOverride
        song.energyOverride = song.energyOverride ?? old.energyOverride
        song.updatedAt = date
        song.deletedAt = nil

        let live = transitions.filter { !$0.isDeleted }
        var untouched: [String: Transition] = [:]
        for transition in live where transition.from != oldID && transition.to != oldID {
            untouched[transition.id] = transition
        }
        var moved: [String: Transition] = [:]
        var removedTransitionIDs: [String] = []
        for transition in live where transition.from == oldID || transition.to == oldID {
            removedTransitionIDs.append(transition.id)
            let from = transition.from == oldID ? newID : transition.from
            let to = transition.to == oldID ? newID : transition.to
            guard from != to else { continue }
            var next = transition.moved(from: from, to: to)
            if let existing = moved[next.id] ?? untouched[next.id] {
                next = existing.merged(with: next)
            }
            next.updatedAt = date
            moved[next.id] = next
        }

        let changedSets = setlists.compactMap { setlist -> Setlist? in
            guard !setlist.isDeleted, setlist.items.contains(where: { $0.songID == oldID }) else { return nil }
            var changed = setlist
            changed.items = setlist.items.map { item in
                var item = item
                if item.songID == oldID { item.songID = newID }
                return item
            }
            changed.updatedAt = date
            return changed
        }

        return SongReplacement(
            song: song,
            removedSongID: oldID,
            transitions: moved.values.sorted { $0.id < $1.id },
            removedTransitionIDs: removedTransitionIDs.sorted(),
            setlists: changedSets,
            alias: SongAlias(oldID: oldID, newID: newID, createdAt: date)
        )
    }

    /// `first`, then whatever `second` adds, each tag once, in order.
    static func union(_ first: [String], _ second: [String]) -> [String] {
        var seen: Set<String> = []
        return (first + second).filter { seen.insert($0).inserted }
    }
}

extension Song {
    /// A new song from a catalog match (the web's `candidateToTrack`), under its `am:` ID. A candidate is an
    /// Apple Music search result, so its length is Apple's.
    public init(candidate: CatalogCandidate, origin: SongOrigin? = nil, addedAt: Date) {
        self.init(
            id: SongID.appleMusic(candidate.appleMusicId),
            title: candidate.title,
            artist: candidate.artist,
            album: candidate.album ?? "",
            durationMs: candidate.durationMs,
            durationSource: .appleMusic,
            isrc: candidate.isrc,
            appleMusicId: candidate.appleMusicId,
            artworkURL: candidate.artworkURL,
            previewURL: candidate.previewURL,
            url: candidate.url,
            genres: candidate.genres,
            releaseDate: candidate.releaseDate,
            explicit: candidate.explicit,
            origin: origin,
            addedAt: addedAt
        )
    }
}
