import Foundation

/// A set or chain as CSV for a spreadsheet (the web's `exportCsv`, `web/src/lib/export.ts`).
///
/// - **Format.** RFC 4180: a header row, then a row per song; fields separated by commas and records by CRLF,
///   the last one included. A field with a comma, a quote or a line break in it is wrapped in quotes, with each
///   quote inside doubled. Written as UTF-8 with no byte order mark, so "Łaszewo" and "Tiësto" stay as they
///   are.
/// - **Columns**, the web's: `#`, `Start`, `Title`, `Artist`, `Album`, `BPM`, `Camelot`, `Key`, `Energy`,
///   `Length`, `Transition`, `Rating`, `Transition notes`, `Apple Music`, `ISRC`. The header words are file
///   content, the same in every language, like the key codes.
/// - **Values.** The BPM has one decimal. `Camelot` is the code ("8A") and `Key` the musical name ("Am"),
///   whatever the app's key notation is. `Start` is when the song starts in the set and `Length` its own
///   ("3:21"). `Transition`, `Rating` and `Transition notes` describe the saved transition into the next song:
///   the technique's own name ("echo"), the flames 0 to 5 (written whenever there is a transition) and its
///   notes. A value a song or transition doesn't have is an empty field, never a zero.
public enum SetCSV {
    public static let header = [
        "#", "Start", "Title", "Artist", "Album", "BPM", "Camelot", "Key", "Energy", "Length",
        "Transition", "Rating", "Transition notes", "Apple Music", "ISRC",
    ]

    public static func csv(_ set: ExportedSet) -> String {
        var records = [header]
        for row in set.rows {
            let song = row.song
            let key = song.effectiveKey
            let length = song.durationMs.flatMap { $0 > 0 ? ExportText.clock(Double($0) / 1000) : nil }
            records.append([
                String(row.position),
                ExportText.clock(row.startSeconds),
                song.title,
                song.artist,
                song.album,
                ExportText.bpm(song).map { ExportText.fixed($0, decimals: 1) } ?? "",
                key.map { Camelot.toCamelot($0).code } ?? "",
                key.map { Camelot.musicalName($0) } ?? "",
                ExportText.energy(song).map(String.init) ?? "",
                length ?? "",
                row.transition?.technique?.rawValue ?? "",
                row.transition.map { String($0.rating.value) } ?? "",
                row.transition?.notes ?? "",
                song.url ?? "",
                song.isrc ?? "",
            ])
        }
        return records.map { $0.map(quoted).joined(separator: ",") + "\r\n" }.joined()
    }

    /// One field, quoted when it has to be (RFC 4180, section 2). Checked and doubled by scalar: Swift reads CR LF
    /// as one character that is neither "\r" nor "\n", and a quote with a combining mark after it as one
    /// character that isn't a quote, so a search by character would leave that quote single.
    static func quoted(_ field: String) -> String {
        guard field.unicodeScalars.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return field }
        var doubled = String.UnicodeScalarView()
        for scalar in field.unicodeScalars {
            if scalar == "\"" { doubled.append("\"") }
            doubled.append(scalar)
        }
        return "\"" + String(doubled) + "\""
    }
}
