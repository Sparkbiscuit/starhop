import Foundation
import StarhopCore

/// What a file brings to the library, whatever its kind: a rekordbox collection, a CSV playlist or music
/// files (docs/spec/sources.md). Readers make one; the app's review screen shows it, matches each track to
/// the library and Apple Music, and `ImportPlan` turns the user's choices into songs, transitions and sets.
/// Values only: the app words everything.
public struct ImportBatch: Sendable, Hashable {
    public enum Source: Sendable, Hashable {
        /// A rekordbox collection exported as XML.
        case rekordbox
        /// A CSV playlist, in the layout its headers say.
        case csv(PlaylistCSV.Layout)
        /// Music files and their tags.
        case audioFiles
    }

    public var source: Source
    /// Every track that read, in the file's order, once each.
    public var tracks: [ImportedTrack]
    /// The file's playlists, which the review offers as sets. History playlists aren't among them: their
    /// running order is `suggestions`.
    public var playlists: [ImportedPlaylist]
    /// Pairs played one into the next, best first: suggestions to confirm, never saved on their own.
    public var suggestions: [ImportSuggestion]
    /// Rows or records left out because they didn't read (no title, a broken file).
    public var skipped: Int

    public init(
        source: Source,
        tracks: [ImportedTrack],
        playlists: [ImportedPlaylist] = [],
        suggestions: [ImportSuggestion] = [],
        skipped: Int = 0
    ) {
        self.source = source
        self.tracks = tracks
        self.playlists = playlists
        self.suggestions = suggestions
        self.skipped = skipped
    }

    public func track(_ id: String) -> ImportedTrack? {
        tracks.first { $0.id == id }
    }

    /// The import kind the songs' origin records.
    public var originKind: SongOrigin.Kind {
        switch source {
        case .rekordbox: .rekordbox
        case .csv: .csv
        case .audioFiles: .file
        }
    }
}

/// One song a file brings: what it says about the song, with the BPM and key at their place on the source
/// ladder (docs/spec/bpm-key.md).
public struct ImportedTrack: Sendable, Hashable, Identifiable {
    /// Unique within its batch: a rekordbox TrackID, a CSV row's number, a file's name.
    public var id: String
    public var title: String
    public var artist: String
    public var album: String
    public var genre: String?
    /// Uppercased letters and digits only; only a well-formed 12-character code is kept.
    public var isrc: String?
    public var durationMs: Int?
    public var durationSource: DurationSource?
    public var bpm: ResolvedValue<Double>?
    public var key: ResolvedValue<MusicalKey>?
    /// Mix in and out, where the source has them (rekordbox's cues).
    public var cues: SongCues
    public var refs: SongRefs
    /// The ID the song takes when it's new and isn't matched to Apple Music: `isrc:`, `file:`, or a `local:`
    /// ID made from something stable in the source (a file's location, a Spotify URI), so importing the
    /// same file again lands on the same song.
    public var fallbackSongID: String

    public init(
        id: String,
        title: String,
        artist: String,
        album: String = "",
        genre: String? = nil,
        isrc: String? = nil,
        durationMs: Int? = nil,
        durationSource: DurationSource? = nil,
        bpm: ResolvedValue<Double>? = nil,
        key: ResolvedValue<MusicalKey>? = nil,
        cues: SongCues = SongCues(),
        refs: SongRefs = SongRefs(),
        fallbackSongID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.genre = genre
        self.isrc = isrc.flatMap(Self.wellFormedISRC)
        self.durationMs = durationMs.flatMap { $0 > 0 ? $0 : nil }
        self.durationSource = self.durationMs == nil ? nil : durationSource
        self.bpm = bpm
        self.key = key
        self.cues = cues
        self.refs = refs
        self.fallbackSongID = fallbackSongID ?? self.isrc.map(SongID.isrc) ?? SongID.local()
    }

    /// The search text for the catalog: "Title Artist", as a line of notes reads.
    public var reference: ParsedNotes.Reference {
        let query = [title, artist].filter { !$0.isEmpty }.joined(separator: " ")
        let raw = artist.isEmpty ? title : "\(title) - \(artist)"
        return ParsedNotes.Reference(
            id: id, raw: raw, query: query, titleHint: title, artistHint: artist.isEmpty ? nil : artist, note: 0, line: 0
        )
    }

    /// The song as the file has it, for a track nothing else matched.
    public func song(at date: Date, origin: SongOrigin) -> Song {
        Song(
            id: fallbackSongID,
            title: title,
            artist: artist,
            album: album,
            durationMs: durationMs,
            durationSource: durationSource,
            isrc: isrc,
            genres: genre.map { [$0] } ?? [],
            refs: refs,
            bpm: bpm,
            key: key,
            cues: cues,
            origin: origin,
            addedAt: date
        )
    }

    /// `song` (an Apple Music song, or the library's own) carrying what this track knows that it may not:
    /// the BPM and key with their sources, the cues and the references, and the ISRC and length where it
    /// has none. The import merges it as any source's song: gaps filled, a value replaced only from a better
    /// tier (`Song.fillingGaps(from:)`).
    public func applied(to song: Song) -> Song {
        var song = song
        song.bpm = bpm ?? song.bpm
        song.key = key ?? song.key
        song.cues = SongCues(mixIn: cues.mixIn ?? song.cues.mixIn, mixOut: cues.mixOut ?? song.cues.mixOut)
        song.refs = SongRefs(
            spotifyURI: refs.spotifyURI ?? song.refs.spotifyURI,
            soundcloudURL: song.refs.soundcloudURL,
            rekordboxTrackID: refs.rekordboxTrackID ?? song.refs.rekordboxTrackID,
            djayTitleID: song.refs.djayTitleID,
            fileFingerprint: refs.fileFingerprint ?? song.refs.fileFingerprint
        )
        if song.isrc == nil { song.isrc = isrc }
        if song.durationMs == nil, let durationMs {
            song.durationMs = durationMs
            song.durationSource = durationSource
        }
        if song.album.isEmpty { song.album = album }
        return song
    }

    /// A `local:` song ID that's always the same for the same text: the first 128 bits of its SHA-256 as a
    /// UUID.
    public static func stableLocalID(_ text: String) -> String {
        let hex = Array(SHA256.hexDigest(text).prefix(32))
        let groups = [0..<8, 8..<12, 12..<16, 16..<20, 20..<32].map { String(hex[$0]) }
        let uuid = UUID(uuidString: groups.joined(separator: "-")) ?? UUID()
        return SongID.local(uuid)
    }

    /// An ISRC in its 12-character form, or nil for anything else.
    static func wellFormedISRC(_ text: String) -> String? {
        let code = SongID.normalizedISRC(text)
        return code.count == 12 ? code : nil
    }
}

/// A playlist in a file: a rekordbox playlist, or the songs of a CSV export.
public struct ImportedPlaylist: Sendable, Hashable, Identifiable {
    /// Unique within its batch.
    public var id: String
    public var name: String
    /// The folders it sits in, outermost first (rekordbox).
    public var folders: [String]
    /// Its tracks' IDs in the batch, in order; a track can be listed more than once.
    public var trackIDs: [String]

    public init(id: String, name: String, folders: [String] = [], trackIDs: [String]) {
        self.id = id
        self.name = name
        self.folders = folders
        self.trackIDs = trackIDs
    }
}

/// A pair a file's history says was played one into the next: "You played A then B. Keep it?"
public struct ImportSuggestion: Sendable, Hashable, Identifiable {
    public var fromTrackID: String
    public var toTrackID: String
    /// How many histories it happened in: the ranking.
    public var sessionCount: Int
    /// How many times it happened in all.
    public var playCount: Int

    public var id: String {
        fromTrackID + "→" + toTrackID
    }

    public init(fromTrackID: String, toTrackID: String, sessionCount: Int, playCount: Int) {
        self.fromTrackID = fromTrackID
        self.toTrackID = toTrackID
        self.sessionCount = sessionCount
        self.playCount = playCount
    }

    /// Consecutive tracks in each of `sessions`, as suggestions, best first: a pair in more sessions first,
    /// then the one played more often, then the file's order. The same track twice in a row isn't a
    /// transition. With no times to go by (rekordbox's histories keep only the order), every consecutive
    /// pair counts.
    public static func consecutive(in sessions: [[String]]) -> [ImportSuggestion] {
        struct Pair: Hashable {
            var from: String
            var to: String
        }
        var order: [Pair] = []
        var sessionsByPair: [Pair: Set<Int>] = [:]
        var plays: [Pair: Int] = [:]
        for (index, session) in sessions.enumerated() {
            for (from, to) in zip(session, session.dropFirst()) where from != to {
                let pair = Pair(from: from, to: to)
                if plays[pair] == nil { order.append(pair) }
                plays[pair, default: 0] += 1
                sessionsByPair[pair, default: []].insert(index)
            }
        }
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return order
            .map { ImportSuggestion(fromTrackID: $0.from, toTrackID: $0.to, sessionCount: sessionsByPair[$0]?.count ?? 0, playCount: plays[$0] ?? 0) }
            .sorted { a, b in
                if a.sessionCount != b.sessionCount { return a.sessionCount > b.sessionCount }
                if a.playCount != b.playCount { return a.playCount > b.playCount }
                return rank[Pair(from: a.fromTrackID, to: a.toTrackID)] ?? 0 < rank[Pair(from: b.fromTrackID, to: b.toTrackID)] ?? 0
            }
    }
}
