import Foundation
import StarhopCore

/// A rekordbox collection exported as XML (File > Export Collection in xml format), as plain values:
/// docs/spec/sources.md, "rekordbox collection XML". `RekordboxXMLReader` makes one.
public struct RekordboxCollection: Sendable, Hashable {
    public var tracks: [RekordboxTrack]
    /// Every playlist, folders flattened (each keeps its folder path), in the file's order.
    public var playlists: [RekordboxPlaylist]
    /// `TRACK` elements in the collection left out: no TrackID, or no name.
    public var skippedTracks: Int

    public init(tracks: [RekordboxTrack], playlists: [RekordboxPlaylist] = [], skippedTracks: Int = 0) {
        self.tracks = tracks
        self.playlists = playlists
        self.skippedTracks = skippedTracks
    }
}

/// One `COLLECTION/TRACK`.
public struct RekordboxTrack: Sendable, Hashable, Identifiable {
    /// `TrackID`, unique in the collection (not across collections).
    public var trackID: String
    public var title: String
    public var artist: String
    public var album: String
    public var genre: String
    /// `TotalTime`, in seconds.
    public var duration: TimeInterval?
    /// `AverageBpm`; nil when it's missing or 0 (not analyzed).
    public var bpm: Double?
    /// `Tonality` as written: Camelot ("8A") or musical ("Am"), whichever the user's rekordbox shows.
    public var tonality: String?
    /// `Tonality` read (`Camelot.parseKey`).
    public var key: MusicalKey?
    /// An `ISRC` attribute, which rekordbox itself doesn't write but other tools do.
    public var isrc: String?
    /// `Location`: a `file://localhost/...` URL to the file on the DJ's computer.
    public var location: String?
    public var dateAdded: String?
    public var playCount: Int?
    /// `POSITION_MARK`s: memory cues, hot cues and loops.
    public var cues: [RekordboxCue]

    public var id: String {
        trackID
    }

    public init(
        trackID: String, title: String, artist: String = "", album: String = "", genre: String = "",
        duration: TimeInterval? = nil, bpm: Double? = nil, tonality: String? = nil, key: MusicalKey? = nil,
        isrc: String? = nil, location: String? = nil, dateAdded: String? = nil, playCount: Int? = nil,
        cues: [RekordboxCue] = []
    ) {
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.album = album
        self.genre = genre
        self.duration = duration
        self.bpm = bpm
        self.tonality = tonality
        self.key = key
        self.isrc = isrc
        self.location = location
        self.dateAdded = dateAdded
        self.playCount = playCount
        self.cues = cues
    }
}

/// One `POSITION_MARK`.
public struct RekordboxCue: Sendable, Hashable {
    /// `Type`.
    public enum Kind: Int, Sendable, Hashable {
        case cue = 0
        case fadeIn = 1
        case fadeOut = 2
        case load = 3
        case loop = 4
    }

    public var name: String
    public var kind: Kind
    /// `Start`, in seconds.
    public var start: Double
    /// `End`, in seconds, for a loop.
    public var end: Double?
    /// `Num`: -1 for a memory cue, 0 to 7 for hot cues A to H.
    public var number: Int

    public var isMemoryCue: Bool {
        number < 0
    }

    public init(name: String = "", kind: Kind = .cue, start: Double, end: Double? = nil, number: Int = -1) {
        self.name = name
        self.kind = kind
        self.start = start
        self.end = end
        self.number = number
    }
}

/// One playlist (`NODE Type="1"`).
public struct RekordboxPlaylist: Sendable, Hashable {
    public var name: String
    /// The folders it sits in, outermost first, without the root.
    public var folders: [String]
    /// Its tracks' `TrackID`s, in order. Entries keyed by location (`KeyType="1"`) are looked up by it.
    public var trackIDs: [String]

    public init(name: String, folders: [String] = [], trackIDs: [String]) {
        self.name = name
        self.folders = folders
        self.trackIDs = trackIDs
    }

    /// A history playlist: rekordbox's histories export as playlists named "HISTORY" and a date or number
    /// ("HISTORY 2024-03-01", "History 001"), kept in a top-level folder named HISTORY, where a dated or
    /// numbered name is enough ("2024-03-01"). Their running order is what was played, one into the next.
    ///
    /// A DJ's own playlist that only starts with the word ("History of House") or sits in a folder that does
    /// is a set, not a history. Unverified against a real rekordbox 6 or 7 export, as the spec says: the
    /// shape comes from rekordbox's own naming, and from the fixtures.
    public var isHistory: Bool {
        if Self.isHistoryName(name) { return true }
        guard let top = folders.first, Self.trimmed(top).lowercased() == "history" else { return false }
        return Self.isSessionLabel(name)
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "HISTORY 2024-03-01", "history 001": the word, a space, then a session label.
    private static func isHistoryName(_ name: String) -> Bool {
        let text = trimmed(name)
        guard text.lowercased().hasPrefix("history") else { return false }
        let rest = text.dropFirst("history".count)
        guard rest.first?.isWhitespace == true else { return false }
        return isSessionLabel(String(rest))
    }

    /// A date or a running number: digits, first, and only the separators dates and times use after.
    private static func isSessionLabel(_ text: String) -> Bool {
        let label = trimmed(text)
        guard label.first?.isASCII == true, label.first?.isNumber == true else { return false }
        return label.allSatisfy { ($0.isASCII && $0.isNumber) || "-/.: ".contains($0) }
    }
}

// MARK: - Into the library

extension RekordboxCollection {
    /// The collection as an import: every track with its BPM and key from rekordbox (tier 1), its cues as
    /// mix in and out where they say so (`RekordboxTrack.mixPoints`), the playlists that aren't histories
    /// (as sets to pick), and the histories' consecutive tracks as suggested transitions, best first.
    public func batch(at date: Date) -> ImportBatch {
        let known = Set(tracks.map(\.trackID))
        let histories = playlists.filter(\.isHistory)
        let others = playlists.filter { !$0.isHistory }
        return ImportBatch(
            source: .rekordbox,
            tracks: tracks.map { $0.imported(at: date) },
            playlists: others.enumerated().map { index, playlist in
                ImportedPlaylist(
                    id: "p\(index)", name: playlist.name, folders: playlist.folders,
                    trackIDs: playlist.trackIDs.filter(known.contains)
                )
            },
            suggestions: ImportSuggestion.consecutive(in: histories.map { $0.trackIDs.filter(known.contains) }),
            skipped: skippedTracks
        )
    }
}

extension RekordboxTrack {
    /// How sure a rekordbox value is: it's what the decks show, as djay's is.
    static let confidence = 1.0

    public func imported(at date: Date) -> ImportedTrack {
        // The file's place on the DJ's computer is the steadiest thing about it; failing that, its name.
        let identity = location.map { "rekordbox|" + $0 } ?? "rekordbox|\(title)|\(artist)|\(duration ?? 0)"
        let isrc = isrc.flatMap(ImportedTrack.wellFormedISRC)
        return ImportedTrack(
            id: trackID,
            title: title,
            artist: artist,
            album: album,
            genre: genre.isEmpty ? nil : genre,
            isrc: isrc,
            durationMs: duration.flatMap { Self.milliseconds($0) },
            durationSource: .rekordbox,
            bpm: bpm.map { ResolvedValue(value: $0, source: .rekordbox, confidence: Self.confidence, date: date) },
            key: key.map { ResolvedValue(value: $0, source: .rekordbox, confidence: Self.confidence, date: date) },
            cues: mixPoints,
            refs: SongRefs(rekordboxTrackID: trackID),
            fallbackSongID: isrc.map(SongID.isrc) ?? ImportedTrack.stableLocalID(identity)
        )
    }

    /// The song's mix in and out from its cues. A song keeps only those two points (`SongCues`), not its hot
    /// cues or loops, so only cues that say what they are count:
    /// - rekordbox's fade-in and fade-out marks;
    /// - a cue named for it: "Mix In", "In", "Mix Out", "Out" (any case, with or without the space).
    ///
    /// Failing those, with two or more memory cues, the first is the mix in and the last the mix out: the
    /// usual way DJs set them. One memory cue says nothing (rekordbox sets one on the first beat), and hot
    /// cues are left alone.
    public var mixPoints: SongCues {
        func named(_ names: Set<String>) -> RekordboxCue? {
            cues.first { names.contains($0.name.lowercased().filter { !$0.isWhitespace && $0 != "-" }) }
        }
        var mixIn = cues.first { $0.kind == .fadeIn }?.start ?? named(["mixin", "in"])?.start
        var mixOut = cues.first { $0.kind == .fadeOut }?.start ?? named(["mixout", "out"])?.start
        let memory = cues.filter { $0.isMemoryCue && $0.kind == .cue }.sorted { $0.start < $1.start }
        if memory.count >= 2 {
            mixIn = mixIn ?? memory.first?.start
            mixOut = mixOut ?? memory.last?.start
        }
        if let a = mixIn, let b = mixOut, b <= a { mixOut = nil }
        return SongCues(mixIn: mixIn, mixOut: mixOut)
    }

    static func milliseconds(_ seconds: TimeInterval) -> Int? {
        ImportedDuration.fromSeconds(seconds)
    }
}
