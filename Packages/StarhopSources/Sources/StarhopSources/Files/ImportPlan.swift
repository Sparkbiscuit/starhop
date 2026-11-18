import Foundation
import StarhopCore

/// What importing a reviewed file writes: its songs as each track was matched, the transitions the user
/// confirmed, and the sets made from the playlists the user picked. The app writes it as one undo step.
public struct ImportPlan: Sendable, Hashable {
    /// A set to make from a playlist.
    public struct PlannedSet: Sendable, Hashable {
        public var name: String
        /// Incoming song IDs, in the playlist's order, each once.
        public var songIDs: [String]
    }

    /// Songs to add or merge, once each, under their incoming IDs (the import says where each lands).
    public var songs: [Song] = []
    /// Between incoming song IDs.
    public var transitions: [Transition] = []
    public var sets: [PlannedSet] = []
    /// The song to show first: where the first transition starts, else the first song.
    public var firstSongID: String?

    public var isEmpty: Bool {
        songs.isEmpty && transitions.isEmpty && sets.isEmpty
    }

    /// The choices a review can make for a track (`NoteChoice`): the library's song, an Apple Music song, the
    /// track as the file has it, or nothing. An idea is the file's own song here, since a file's track is a
    /// song whatever the catalog says.
    ///
    /// - Parameters:
    ///   - rows: each track's match, by track ID. A track with no row (not matched yet, or a source that
    ///     isn't matched to the catalog) comes in as the file has it.
    ///   - playlists: the IDs of the playlists to make sets from.
    ///   - suggestions: the IDs of the suggested transitions the user confirmed.
    ///   - runningOrder: also save each playlist's running order as transitions (CSV, "Save the running
    ///     order as transitions"), as ideas.
    ///   - label: where the songs came from (the file's name), for their origin.
    public static func make(
        batch: ImportBatch,
        rows: [String: NoteRow],
        playlists: Set<String> = [],
        suggestions: Set<String> = [],
        runningOrder: Bool = false,
        label: String? = nil,
        at date: Date = Date()
    ) -> ImportPlan {
        var plan = ImportPlan()
        var songIDs: [String: String] = [:]
        var added: Set<String> = []

        for track in batch.tracks {
            guard let song = song(for: track, row: rows[track.id], kind: batch.originKind, label: label, at: date) else { continue }
            songIDs[track.id] = song.id
            if added.insert(song.id).inserted { plan.songs.append(song) }
        }

        var linked: Set<String> = []
        func link(_ from: String, _ to: String, status: TransitionStatus, source: TransitionSource) {
            guard let a = songIDs[from], let b = songIDs[to], a != b, linked.insert(a + "→" + b).inserted else { return }
            plan.transitions.append(Transition(from: a, to: b, status: status, source: source, createdAt: date))
        }
        for suggestion in batch.suggestions where suggestions.contains(suggestion.id) {
            // Mixed in the DJ's own software: tested, as djay's history is. A status never moves back.
            link(suggestion.fromTrackID, suggestion.toTrackID, status: .tested, source: .rekordboxHistory)
        }

        for playlist in batch.playlists where playlists.contains(playlist.id) {
            var seen: Set<String> = []
            let ids = playlist.trackIDs.compactMap { songIDs[$0] }.filter { seen.insert($0).inserted }
            guard !ids.isEmpty else { continue }
            let name = playlist.name.trimmingCharacters(in: .whitespacesAndNewlines)
            plan.sets.append(PlannedSet(name: name, songIDs: ids))
        }
        if runningOrder {
            for playlist in batch.playlists {
                for (from, to) in zip(playlist.trackIDs, playlist.trackIDs.dropFirst()) {
                    link(from, to, status: .idea, source: .playlistOrder)
                }
            }
        }
        plan.firstSongID = plan.transitions.first?.from ?? plan.songs.first?.id
        return plan
    }

    /// The song a track comes in as, or nil when it's skipped.
    static func song(for track: ImportedTrack, row: NoteRow?, kind: SongOrigin.Kind, label: String?, at date: Date) -> Song? {
        guard let row else {
            return track.song(at: date, origin: SongOrigin(kind: kind, label: label))
        }
        switch row.choice {
        case let .library(song):
            return track.applied(to: song)
        case let .catalog(candidate):
            let origin = SongOrigin(
                kind: kind, label: label, raw: track.reference.raw, confidence: row.confidence == .exact ? .exact : .check,
                alternatives: row.alternatives.compactMap { if case let .catalog(candidate) = $0 { candidate } else { nil } }
            )
            return track.applied(to: Song(candidate: candidate, origin: origin, at: date))
        case .typed, .idea:
            // Asked of the catalog and not found: the Song page offers what it did find.
            let alternatives = row.alternatives.compactMap { choice -> CatalogCandidate? in
                if case let .catalog(candidate) = choice { candidate } else { nil }
            }
            let origin = SongOrigin(kind: kind, label: label, raw: track.reference.raw, confidence: .check, alternatives: alternatives)
            return track.song(at: date, origin: origin)
        case .skip:
            return nil
        }
    }
}
