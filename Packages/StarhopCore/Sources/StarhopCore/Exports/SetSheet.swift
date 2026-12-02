import Foundation

/// The set sheet: a set or chain as plain text to read, print or paste into a message (the web's
/// `exportText`, `web/src/lib/export.ts`).
///
/// ```
/// Friday · 2026-11-20
///
/// 01  Glass Harbor – Night Drive  [8A · 124 BPM]
///     ↳ Blend · In G♭ 🔥🔥🔥
/// 02  Glass Harbor – Low Tide  [10B · 126 BPM]
/// ```
///
/// The title line is the name, and the day after a dot when the set has a date. Each song is a numbered line
/// with its key and BPM in brackets. A saved transition into the next song gets a line of its own under the
/// song: its technique, its notes after a dot, then one flame for each rating star. A song's values are its
/// effective ones (the DJ's own, then the resolved value), and a missing one is left out, never written as
/// zero. An optional footer follows a blank line. The file ends with a line break.
public enum SetSheet {
    public struct Options: Sendable, Hashable {
        /// A song's key in brackets after its title.
        public var includesKeys = true
        public var includesBPM = true
        /// The line under a song for its saved transition.
        public var includesTransitions = true
        /// A start time ("12:40") after each song's number.
        public var includesTimes = false
        public var notation: KeyNotation = .camelot
        /// The zone the set's date is written in. GMT by default: a date a web backup carries has no time, and
        /// reads as midnight GMT (`WebDateText`), so GMT shows the day the web showed.
        public var timeZone: TimeZone = .gmt
        /// How each technique reads on the sheet. The words are the app's to give; this is the web's English,
        /// and a technique missing here reads as that.
        public var techniqueLabels: [Technique: String] = SetSheet.englishTechniqueLabels

        public init() {}
    }

    /// The web's labels (`TECHNIQUES` in `web/src/lib/model.ts`).
    public static let englishTechniqueLabels: [Technique: String] = [
        .blend: "Blend",
        .cut: "Cut",
        .echo: "Echo out",
        .filter: "Filter",
        .loop: "Loop",
        .drop: "Drop swap",
        .acapella: "Acapella",
        .spinback: "Spinback",
    ]

    /// Between the artist and the title: a spaced hyphen, where the web had an en dash (Nick's copy has no
    /// em or en dashes).
    static let titleSeparator = " - "

    public static func text(_ set: ExportedSet, options: Options = Options(), footer: String? = nil) -> String {
        var lines = [header(set, options)]
        if !set.rows.isEmpty { lines.append("") }
        for row in set.rows {
            lines.append(songLine(row, options))
            if options.includesTransitions, let transition = row.transition, let line = transitionLine(transition, options) {
                lines.append(line)
            }
        }
        if let footer {
            lines.append("")
            lines.append(footer)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func header(_ set: ExportedSet, _ options: Options) -> String {
        let name = ExportText.singleLine(set.name)
        guard let date = set.date else { return name }
        return name + " · " + ExportText.day(date, in: options.timeZone)
    }

    private static func songLine(_ row: ExportedSet.Row, _ options: Options) -> String {
        let song = row.song
        var details: [String] = []
        if options.includesKeys, let key = song.effectiveKey {
            details.append(Camelot.formatKey(key, notation: options.notation))
        }
        if options.includesBPM, let bpm = ExportText.bpm(song) {
            details.append("\(Int(JSMath.round(min(bpm, 1e6)))) BPM")
        }

        let number = row.position < 10 ? "0\(row.position)" : "\(row.position)"
        var line = number + "  "
        if options.includesTimes { line += ExportText.clock(row.startSeconds) + "  " }
        line += ExportText.artistAndTitle(song, separator: titleSeparator)
        if !details.isEmpty { line += "  [" + details.joined(separator: " · ") + "]" }
        return line
    }

    /// "    ↳ Blend · In G♭ 🔥🔥🔥", or nil when the transition has no technique, notes or flames to say.
    private static func transitionLine(_ transition: Transition, _ options: Options) -> String? {
        var said: [String] = []
        if let technique = transition.technique {
            said.append(options.techniqueLabels[technique] ?? englishTechniqueLabels[technique] ?? technique.rawValue)
        }
        let notes = ExportText.singleLine(transition.notes)
        if !notes.isEmpty { said.append(notes) }

        var parts: [String] = []
        if !said.isEmpty { parts.append(said.joined(separator: " · ")) }
        if transition.rating.value > 0 { parts.append(String(repeating: "🔥", count: transition.rating.value)) }
        guard !parts.isEmpty else { return nil }
        return "    ↳ " + parts.joined(separator: " ")
    }
}
