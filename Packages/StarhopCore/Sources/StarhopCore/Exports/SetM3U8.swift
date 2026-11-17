import Foundation

/// A set or chain as an M3U8 playlist, the UTF-8 form of M3U, for DJ software and players that read a
/// running order (the web's `exportM3u`, `web/src/lib/export.ts`).
///
/// ```
/// #EXTM3U
/// #PLAYLIST:Friday
/// #EXTINF:201,Glass Harbor - Night Drive
/// https://music.apple.com/us/song/101
/// ```
///
/// - **Each song** is an `#EXTINF` line, its length in whole seconds then "Artist - Title", and a line saying
///   where the song is. Where is the file, when the app knows one (`Options.fileLocations`, a path); else the
///   song's Apple Music link; else "Artist - Title" again, a stand-in that stays the same each time so the
///   playlist can be matched up by name. A song with no length is `-1`, M3U's "unknown" (the web writes 0).
/// - **One line each.** A name or title with a line break in it is put on one line, since a break would end
///   the entry.
/// - **Ends** with a line break. An empty set is the two header lines.
public enum SetM3U8 {
    public struct Options: Sendable, Hashable {
        /// Where a song's own file is on this device, by song ID. A song in here is written as its absolute
        /// path, which djay, rekordbox and Serato read. File locations are per device and never part of a
        /// song, so the app passes the ones it has.
        public var fileLocations: [String: URL] = [:]

        public init() {}
    }

    public static func playlist(_ set: ExportedSet, options: Options = Options()) -> String {
        var lines = ["#EXTM3U", "#PLAYLIST:" + ExportText.singleLine(set.name)]
        for row in set.rows {
            let song = row.song
            let name = ExportText.artistAndTitle(song, separator: " - ")
            let seconds = song.durationMs.flatMap { $0 > 0 ? Int(JSMath.round(Double($0) / 1000)) : nil } ?? -1
            lines.append("#EXTINF:\(seconds),\(name)")
            lines.append(location(of: song, name: name, options))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func location(of song: Song, name: String, _ options: Options) -> String {
        if let file = options.fileLocations[song.id] {
            return ExportText.withoutLineBreaks(file.path)
        }
        if let link = song.url.map(ExportText.withoutLineBreaks), !link.isEmpty {
            return link
        }
        return name
    }
}
