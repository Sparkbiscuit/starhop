import Foundation

/// Where a song's length (`Song.durationMs`) came from (docs/spec/data-model.md, Songs).
///
/// Recorded when the length comes in, never worked out later from other fields, so the Song page credits a
/// source only when it's known (`LengthCredit`). Raw values are stored and synced: add cases, never rename
/// one. A raw value this build doesn't know, as a newer build might write, reads as no source.
public enum DurationSource: String, Codable, Sendable, Hashable, CaseIterable {
    /// Apple's catalog: the iTunes Search API's `trackTimeMillis` or MusicKit's `durationInMillis`.
    case appleMusic
    /// The user's djay library (Mac), read by the djay importer (StarhopSources).
    case djay
    /// A rekordbox collection's `TotalTime` (StarhopSources, rekordbox XML).
    case rekordbox
    /// A music file the user imported, read from the file itself.
    case file
    /// A playlist exported as CSV (Exportify's or TuneMyMusic's duration column).
    case playlistExport

    /// The source of a length in a web (Segue) backup, which doesn't record one, from what the web app does:
    /// - A catalog song's length only ever came from Apple: `trackTimeMillis` (`web/src/lib/itunes.ts`,
    ///   `tools/make-seed.mjs`) or `durationInMillis` (`musickit.ts`), through `candidateToTrack` and
    ///   `addCandidates` (`model.ts`, `state.ts`). Changing a match takes the new catalog song's length,
    ///   and a shared link re-carries the sharer's (`export.ts`, `readShare`).
    /// - Its one other length is rekordbox's `TotalTime` (`ImportView.tsx`), on a song added from rekordbox
    ///   XML: a `local:` song with no Apple Music ID, and it never gains one (a match replaces it).
    ///
    /// So a length on a song with an Apple Music ID is Apple's, and any other length's source is unknown.
    public static func ofWebLength(durationMs: Int?, appleMusicId: String?) -> DurationSource? {
        guard durationMs != nil, let appleMusicId, !appleMusicId.isEmpty else { return nil }
        return .appleMusic
    }
}

/// What the Song page's stat strip says under a song's length: "Apple Music" when the length is recorded
/// as Apple's, "From your DJ app" when it came from djay or rekordbox, "From your files" for a music file or
/// a playlist export, "From your backup" for any other (every other length came in a backup that didn't
/// say where it came from).
public enum LengthCredit: Sendable, Hashable, CaseIterable {
    case appleMusic
    case djApp
    case files
    case backup

    /// The credit for a length, or nil when there's no length to show: none, or none above zero.
    public init?(durationMs: Int?, source: DurationSource?) {
        guard let durationMs, durationMs > 0 else { return nil }
        switch source {
        case .appleMusic: self = .appleMusic
        case .djay, .rekordbox: self = .djApp
        case .file, .playlistExport: self = .files
        case nil: self = .backup
        }
    }

    /// The credit for `song`'s length.
    public init?(_ song: Song) {
        self.init(durationMs: song.durationMs, source: song.durationSource)
    }
}
