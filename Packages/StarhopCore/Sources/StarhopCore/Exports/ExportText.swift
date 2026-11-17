import Foundation

/// The small pieces every export format builds its text from.
enum ExportText {
    /// The text on one line: any run of whitespace, line breaks included, becomes a single space, and the
    /// ends are trimmed. For formats where a line break would end the line (the set sheet, M3U8).
    static func singleLine(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The text with each line break turned into a space and nothing else touched, for a path or a link, where
    /// two spaces in a row are part of the name.
    static func withoutLineBreaks(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { $0 == "\n" || $0 == "\r" ? " " : $0 }))
    }

    /// "Artist - Title", or just the title when there's no artist. The text the M3U8 shows and uses as the
    /// stand-in where a song has no link or file.
    static func artistAndTitle(_ song: Song, separator: String) -> String {
        let artist = singleLine(song.artist)
        let title = singleLine(song.title)
        return artist.isEmpty ? title : artist + separator + title
    }

    /// Minutes and seconds, "3:21", or "1:02:03" from an hour (the web's `fmtTime`). Rounds like JavaScript
    /// and never goes below zero.
    static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let total = Int(min(max(JSMath.round(seconds), 0), 1e9))
        let hours = total / 3600, minutes = total % 3600 / 60, rest = total % 60
        let pad = { (value: Int) in value < 10 ? "0\(value)" : "\(value)" }
        return hours > 0 ? "\(hours):\(pad(minutes)):\(pad(rest))" : "\(minutes):\(pad(rest))"
    }

    /// A number with a fixed count of decimals and a point for a separator, whatever the locale.
    static func fixed(_ value: Double, decimals: Int) -> String {
        String(format: "%.\(decimals)f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    /// The BPM to show, or nil when the song has none: zero, negative and non-numbers aren't tempos.
    static func bpm(_ song: Song) -> Double? {
        song.effectiveBPM.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
    }

    /// The energy to show (1 to 10), or nil: zero means not set.
    static func energy(_ song: Song) -> Int? {
        song.effectiveEnergy.flatMap { $0 > 0 ? $0 : nil }
    }

    /// "2026-11-20", the day `date` falls on in `timeZone`.
    static func day(_ date: Date, in timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The year `date` falls in, in GMT, which is how a release date without a time is read.
    static func year(_ date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.component(.year, from: date)
    }
}
