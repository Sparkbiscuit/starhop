import Foundation

/// The formats a set or chain exports to, with each one's file extension. The backup is the whole library,
/// not a set, so it has its own name (`ExportFileName.backup`).
public enum ExportFormat: String, Sendable, Hashable, CaseIterable {
    /// `SetSheet`: plain text.
    case setSheet
    /// `SetCSV`.
    case csv
    /// `SetM3U8`.
    case m3u8
    /// `RekordboxXML`.
    case rekordboxXML

    public var fileExtension: String {
        switch self {
        case .setSheet: "txt"
        case .csv: "csv"
        case .m3u8: "m3u8"
        case .rekordboxXML: "xml"
        }
    }
}

/// Names for exported files: a set's name made safe to be one.
public enum ExportFileName {
    /// The longest a name is kept before its extension, in UTF-8 bytes. APFS allows 255 for the whole name;
    /// this leaves room for an extension and a number if the name is taken.
    public static let maxStemBytes = 120

    /// The file name for a set in a format: its name made safe, then the extension, such as `Friday.csv`.
    public static func name(for set: ExportedSet, as format: ExportFormat) -> String {
        make(set.name, extension: format.fileExtension, fallback: set.untitledName)
    }

    /// The file name for a backup: `stem` made safe, a space, the day in `timeZone`, then `.starhop.json`
    /// (`StarhopBackup.fileExtension`), such as `Starhop backup 2026-11-17.starhop.json`. The extension is
    /// the app's own, so a backup sent to another device opens there as one. `stem` is the app's words.
    public static func backup(stem: String, on date: Date, in timeZone: TimeZone = .current) -> String {
        let day = ExportText.day(date, in: timeZone)
        return make(stem + " " + day, extension: StarhopBackup.fileExtension, fallback: day)
    }

    /// `name` made safe as a file name, then `.` and `extension`.
    ///
    /// - A slash, backslash or colon, which a file name can't hold on one system or another (the Finder shows
    ///   a colon as a slash), becomes a hyphen: "AC/DC" is "AC-DC", and "Friday: late" is "Friday - late",
    ///   since it had a space beside it.
    /// - Characters Windows and some apps refuse (`* ? " < > |`) and control characters are dropped.
    /// - Runs of spaces and line breaks become one space. Spaces, dots and hyphens at the ends go, so the
    ///   name never starts with a dot (hidden in the Finder) or ends with one (refused on Windows).
    /// - A long name is cut at `maxStemBytes` bytes, never inside a character.
    /// - A name with nothing left becomes `fallback`, made safe the same way, or "Export" if that has
    ///   nothing left too.
    public static func make(_ name: String, extension fileExtension: String, fallback: String) -> String {
        var stem = safeStem(name)
        if stem.isEmpty { stem = safeStem(fallback) }
        if stem.isEmpty { stem = "Export" }
        return stem + "." + fileExtension
    }

    private static func safeStem(_ name: String) -> String {
        // By scalar, as the loop below: by Character, a separator with a combining mark after it ("/\u{301}")
        // is one character that isn't "/", and it would stay in the name as a path separator.
        let separated = name.replacing(/(\s*)[\/\\:]+(\s*)/.matchingSemantics(.unicodeScalar)) { match in
            match.1.isEmpty && match.2.isEmpty ? "-" : " - "
        }
        var kept = String.UnicodeScalarView()
        for scalar in separated.unicodeScalars {
            if "*?\"<>|".unicodeScalars.contains(scalar) { continue }
            if scalar.properties.generalCategory == .control {
                // A line break or tab reads as a space; other controls go.
                if scalar == "\n" || scalar == "\r" || scalar == "\t" { kept.append(" ") }
                continue
            }
            kept.append(scalar)
        }
        let collapsed = String(kept).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let ends = CharacterSet(charactersIn: " .-")
        return cut(collapsed.trimmingCharacters(in: ends), toBytes: maxStemBytes).trimmingCharacters(in: ends)
    }

    private static func cut(_ text: String, toBytes limit: Int) -> String {
        guard text.utf8.count > limit else { return text }
        var out = ""
        var bytes = 0
        for character in text {
            let size = String(character).utf8.count
            if bytes + size > limit { break }
            out.append(character)
            bytes += size
        }
        return out
    }
}
