import Foundation
import StarhopCore

/// Why a CSV file didn't read as a playlist.
public enum PlaylistCSVError: Error, Sendable, Hashable {
    /// No column a song's title could be in.
    case noTitleColumn
    /// A header and nothing under it, or nothing at all.
    case noRows
}

/// A playlist exported as CSV (docs/spec/sources.md, CSV): Exportify's and TuneMyMusic's layouts, and a
/// forgiving one for anything else that has a title column, found by its header. Headers are compared
/// without regard to case, spaces or punctuation ("Track Name", "track_name" and "TRACK NAME" meet).
///
/// - **Exportify** (exportify.app): `Track URI` (or `Spotify ID`), `Track Name`, `Album Name`,
///   `Artist Name(s)` (joined with commas), `Duration (ms)`, and sometimes `ISRC`, and Spotify's `Tempo`,
///   `Key` (pitch class 0 to 11, -1 for none) and `Mode` (1 major, 0 minor), which come in as a tier 3
///   source, `playlistExport`. One playlist per file, named for the file.
/// - **TuneMyMusic**: `Track name`, `Artist name`, `Album`, `Playlist name`, `Type`, `ISRC`, and a service's
///   ID. One file can hold several playlists, one per `Playlist name`.
/// - **Generic**: the title from Title, Track, Track Name, Song, Name or Song Title; the artist from Artist,
///   Artists, Artist Name or Performer; an album, ISRC, length, BPM and key (any notation) and playlist
///   name where the headers say so. Its BPM and key are tier 3 too.
///
/// A row with no title is skipped. A song listed twice is one song, listed twice in its playlist.
public enum PlaylistCSV {
    public enum Layout: String, Sendable, Hashable, CaseIterable {
        case exportify
        case tuneMyMusic
        case generic
    }

    /// The layout `header` says the file is in.
    public static func layout(of header: [String]) -> Layout {
        let names = Set(header.map(normalize))
        if names.contains("artistnames") && names.contains("trackname") { return .exportify }
        if names.contains("trackname") && names.contains("artistname") && (names.contains("playlistname") || names.contains("type")) {
            return .tuneMyMusic
        }
        return .generic
    }

    /// Reads `data` as a playlist export. `name` names a playlist the file doesn't name itself: the file's
    /// name, without its extension.
    public static func read(_ data: Data, name: String, at date: Date = Date()) throws(PlaylistCSVError) -> ImportBatch {
        try read(CSVTable(data: data), name: name, at: date)
    }

    public static func read(_ table: CSVTable, name: String, at date: Date = Date()) throws(PlaylistCSVError) -> ImportBatch {
        guard let header = table.rows.first else { throw .noRows }
        let layout = layout(of: header)
        let columns = Columns(header: header)
        guard let titleColumn = columns.title else { throw .noTitleColumn }
        let body = table.rows.dropFirst()
        guard !body.isEmpty else { throw .noRows }

        var tracks: [ImportedTrack] = []
        var trackIDByIdentity: [String: String] = [:]
        var playlistOrder: [String] = []
        var playlistTracks: [String: [String]] = [:]
        var skipped = 0

        for (index, row) in body.enumerated() {
            func field(_ column: Int?) -> String? {
                guard let column, column < row.count else { return nil }
                let value = row[column].trimmingCharacters(in: .whitespacesAndNewlines)
                return value.isEmpty ? nil : value
            }
            guard let title = field(titleColumn) else {
                skipped += 1
                continue
            }
            var artist = field(columns.artist) ?? ""
            if layout == .exportify { artist = Self.spacedArtists(artist) }
            let isrc = field(columns.isrc).flatMap(ImportedTrack.wellFormedISRC)
            let spotifyURI = field(columns.spotifyID).flatMap(Self.spotifyURI)
            let identity = isrc.map { "isrc|" + $0 }
                ?? spotifyURI.map { "spotify|" + $0 }
                ?? "csv|" + TextNormalizer.normalize(title) + "|" + TextNormalizer.normalize(artist)

            let trackID: String
            if let existing = trackIDByIdentity[identity] {
                trackID = existing
            } else {
                trackID = "r\(index + 1)"
                trackIDByIdentity[identity] = trackID
                // Capped as djay's and rekordbox's lengths are: "inf", "1e400" or a run of nines would trap in Int().
                let durationMs = field(columns.durationMs).flatMap { Double($0) }
                    .flatMap { $0 > 0 && $0 <= Double(Int32.max) ? Int($0.rounded()) : nil }
                    ?? field(columns.duration).flatMap(Self.milliseconds)
                tracks.append(ImportedTrack(
                    id: trackID,
                    title: title,
                    artist: artist,
                    album: field(columns.album) ?? "",
                    isrc: isrc,
                    durationMs: durationMs,
                    durationSource: .playlistExport,
                    bpm: Self.bpm(field(columns.bpm), at: date),
                    key: layout == .exportify || columns.mode != nil
                        ? Self.spotifyKey(field(columns.key), mode: field(columns.mode), at: date)
                        : Self.key(field(columns.key), at: date),
                    refs: SongRefs(spotifyURI: spotifyURI),
                    fallbackSongID: isrc.map(SongID.isrc) ?? ImportedTrack.stableLocalID(identity)
                ))
            }
            let playlist = field(columns.playlist) ?? name
            if playlistTracks[playlist] == nil { playlistOrder.append(playlist) }
            playlistTracks[playlist, default: []].append(trackID)
        }
        guard !tracks.isEmpty else { throw .noRows }
        let playlists = playlistOrder.enumerated().map { index, name in
            ImportedPlaylist(id: "p\(index)", name: name, trackIDs: playlistTracks[name] ?? [])
        }
        return ImportBatch(source: .csv(layout), tracks: tracks, playlists: playlists, skipped: skipped)
    }

    // MARK: - Columns

    /// Where each field is, by header.
    struct Columns {
        var title: Int?
        var artist: Int?
        var album: Int?
        var isrc: Int?
        var durationMs: Int?
        var duration: Int?
        var bpm: Int?
        var key: Int?
        var mode: Int?
        var playlist: Int?
        var spotifyID: Int?

        init(header: [String]) {
            let names = header.map(PlaylistCSV.normalize)
            func first(_ candidates: [String]) -> Int? {
                for candidate in candidates {
                    if let index = names.firstIndex(of: candidate) { return index }
                }
                return nil
            }
            title = first(["trackname", "title", "songtitle", "tracktitle", "songname", "song", "track", "name"])
            artist = first(["artistnames", "artistname", "artist", "artists", "performer", "performers", "albumartist"])
            album = first(["albumname", "album", "albumtitle"])
            isrc = first(["isrc"])
            durationMs = first(["durationms", "lengthms", "timems"])
            duration = first(["duration", "length", "time", "tracklength"])
            bpm = first(["tempo", "bpm"])
            key = first(["key", "initialkey", "musicalkey", "camelot", "tonality"])
            mode = first(["mode"])
            playlist = first(["playlistname", "playlist"])
            spotifyID = first(["trackuri", "spotifyuri", "spotifyid", "spotify"])
        }
    }

    /// "Artist Name(s)" to "artistnames": lowercase letters and digits only.
    static func normalize(_ header: String) -> String {
        String(header.lowercased().unicodeScalars.filter { $0.isASCII && CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    // MARK: - Values

    /// Exportify joins artists with a bare comma (or, in some versions, a semicolon): "Dom Dolla,Tiësto"
    /// reads "Dom Dolla, Tiësto".
    static func spacedArtists(_ text: String) -> String {
        text.split(whereSeparator: { $0 == "," || $0 == ";" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: ", ")
    }

    /// `spotify:track:<id>` from a URI, an open.spotify.com link or a bare ID.
    static func spotifyURI(_ text: String) -> String? {
        if text.hasPrefix("spotify:") { return text }
        if let url = URL(string: text), url.host?.hasSuffix("spotify.com") == true {
            let parts = url.pathComponents.filter { $0 != "/" }
            if let index = parts.firstIndex(of: "track"), index + 1 < parts.count { return "spotify:track:" + parts[index + 1] }
            return nil
        }
        let isID = text.count == 22 && text.unicodeScalars.allSatisfy { $0.isASCII && CharacterSet.alphanumerics.contains($0) }
        return isID ? "spotify:track:" + text : nil
    }

    /// "3:45", "1:02:03", or a number of seconds (or milliseconds, when it's that big).
    static func milliseconds(_ text: String) -> Int? {
        let parts = text.split(separator: ":").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
        let values = parts.compactMap { $0 }
        let seconds: Double
        if values.count == 1 {
            seconds = values[0] > 36_000 ? values[0] / 1000 : values[0]
        } else {
            seconds = values.reduce(0) { $0 * 60 + $1 }
        }
        guard seconds > 0, seconds < 36_000 else { return nil }
        return Int((seconds * 1000).rounded())
    }

    /// A tier 3 BPM, as Spotify or a spreadsheet wrote it.
    static func bpm(_ text: String?, at date: Date) -> ResolvedValue<Double>? {
        guard let text, let value = Double(text.replacingOccurrences(of: ",", with: ".")), value >= 40, value < 400 else { return nil }
        return ResolvedValue(value: (value * 100).rounded() / 100, source: .playlistExport, confidence: confidence, date: date)
    }

    /// Spotify's key: a pitch class 0 to 11 (-1 for none) and a mode, 1 major and 0 minor.
    static func spotifyKey(_ key: String?, mode: String?, at date: Date) -> ResolvedValue<MusicalKey>? {
        guard let key, let pitch = Int(key), MusicalKey.tonicRange.contains(pitch),
              let mode, let modeValue = Int(mode), modeValue == 0 || modeValue == 1
        else {
            // Not Spotify's numbers after all: maybe a key in letters.
            return Self.key(key, at: date)
        }
        return ResolvedValue(
            value: MusicalKey(tonic: pitch, mode: modeValue == 1 ? .major : .minor), source: .playlistExport,
            confidence: confidence, date: date
        )
    }

    /// A key in any notation ("8A", "Am", "1m").
    static func key(_ text: String?, at date: Date) -> ResolvedValue<MusicalKey>? {
        guard let text, Int(text) == nil, let key = Camelot.parseKey(text) else { return nil }
        return ResolvedValue(value: key, source: .playlistExport, confidence: confidence, date: date)
    }

    /// Tier 3: the file doesn't say what measured it.
    static let confidence = 0.5
}
