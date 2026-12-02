import Foundation
import StarhopCore

/// A song read off one or more screenshots, as a line for Paste Notes.
public struct ScreenshotSong: Sendable, Hashable {
    public var title: String
    public var artist: String?
    public var bpm: Double?
    public var key: String?
    /// How sure the reading is, 0 to 1 (`ScreenshotRows.confidence`).
    public var confidence: Double
    /// Which screenshot it was read from, counting from 0 (the first, when two showed it).
    public var screenshot: Int
    /// The row was one line, "A - B", which a DJ writes either way round.
    public var mayBeReversed: Bool

    /// The review should flag it: Vision wasn't sure, or the row is missing something.
    public var isDoubtful: Bool { confidence < ScreenshotRows.doubtfulBelow }

    /// "Title - Artist", or the title alone: what Paste Notes reads as one song, with nothing in it that
    /// Paste Notes reads as a link or a mashup (`PasteLine`).
    public var line: String { PasteLine.song(title: title, artist: artist) }

    /// `line` with the BPM and key after it in parentheses, "Title - Artist (124 BPM, 8A)": Paste Notes keeps
    /// a parenthetical after a song as a note, as it keeps "(in Gflat)".
    public var noteLine: String {
        guard let note else { return line }
        return "\(line) (\(note))"
    }

    /// "124 BPM, 8A", or whichever the screen showed.
    public var note: String? {
        let parts = [bpm.map { "\($0.rounded() == $0 ? String(Int($0)) : String(format: "%.1f", $0)) BPM" }, key].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

/// What a set of screenshots read as: the songs in order, with the rows two consecutive screenshots both
/// showed (a long list screenshotted as it scrolls) read once.
public struct ScreenshotSongs: Sendable, Hashable {
    public var songs: [ScreenshotSong]
    /// How many rows each screenshot gave, in order: 0 for one that showed no songs.
    public var rowsPerScreenshot: [Int]

    public init(songs: [ScreenshotSong], rowsPerScreenshot: [Int]) {
        self.songs = songs
        self.rowsPerScreenshot = rowsPerScreenshot
    }

    /// Joins the rows of each screenshot, in order. Where the first rows of a screenshot repeat the last
    /// rows of the one before (the overlap of two screenshots of one list), they're read once: the longest
    /// run that matches, row for row, where a row matches when its title and artist are the same letters
    /// (case, accents and punctuation aside) or nearly so, or when one of the two has no artist (it was cut
    /// off) and the titles match. The fuller and surer of the two readings is kept.
    public init(pages: [[ScreenshotRow]]) {
        var songs: [ScreenshotSong] = []
        for (index, rows) in pages.enumerated() {
            let incoming = rows.map { row in
                ScreenshotSong(
                    title: row.title, artist: row.artist, bpm: row.bpm, key: row.key, confidence: row.confidence,
                    screenshot: index, mayBeReversed: row.mayBeReversed
                )
            }
            let overlap = Self.overlap(songs, incoming)
            for k in 0..<overlap {
                let at = songs.count - overlap + k
                songs[at] = Self.fuller(songs[at], incoming[k])
            }
            songs.append(contentsOf: incoming.dropFirst(overlap))
        }
        self.init(songs: songs, rowsPerScreenshot: pages.map(\.count))
    }

    /// The longest k such that the last k of `earlier` match the first k of `later`.
    static func overlap(_ earlier: [ScreenshotSong], _ later: [ScreenshotSong]) -> Int {
        var best = 0
        for k in stride(from: min(earlier.count, later.count), through: 1, by: -1) {
            let tail = earlier.suffix(k)
            if zip(tail, later.prefix(k)).allSatisfy({ same($0, $1) }) {
                best = k
                break
            }
        }
        return best
    }

    static func same(_ a: ScreenshotSong, _ b: ScreenshotSong) -> Bool {
        let titleA = ScreenshotText.folded(a.title), titleB = ScreenshotText.folded(b.title)
        guard similar(titleA, titleB) || (titleA.count >= 6 && titleB.count >= 6 && (titleA.hasPrefix(titleB) || titleB.hasPrefix(titleA)))
        else { return false }
        guard let artistA = a.artist, let artistB = b.artist else { return true }
        return similar(ScreenshotText.folded(artistA), ScreenshotText.folded(artistB))
    }

    /// The same letters, or within one edit in eight.
    static func similar(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let longest = max(a.count, b.count)
        guard longest >= 4 else { return false }
        return editDistance(a, b) * 8 <= longest
    }

    static func fuller(_ a: ScreenshotSong, _ b: ScreenshotSong) -> ScreenshotSong {
        if (a.artist == nil) != (b.artist == nil) { return a.artist == nil ? b : a }
        if a.title.count != b.title.count, a.confidence == b.confidence { return a.title.count > b.title.count ? a : b }
        return b.confidence > a.confidence ? b : a
    }

    /// The lines for Paste Notes' text, one song a line, each with its BPM and key note when it has one.
    public var text: String {
        songs.map(\.noteLine).joined(separator: "\n")
    }

    /// The songs as Paste Notes' parse: one reference a song, in order, each line read by `NotesParser`
    /// on its own (so a list's first song isn't taken for a note's title, and "Night Bus" and "Night Bus
    /// Home" stay two songs). With `linkInOrder`, each song links to the next as an idea (a tentative
    /// transition), carrying the BPM and key note of the song it goes into.
    public func parsedNotes(linkInOrder: Bool) -> ParsedNotes {
        var refs: [ParsedNotes.Reference] = []
        var notes: [String?] = []
        var seen: [String: Int] = [:]
        for song in songs {
            guard let parsed = NotesParser.parse(notes: [song.line]).refs.first else { continue }
            // The same song twice in a list is one song, as in a paste.
            let key = TextNormalizer.normalize(parsed.query)
            if seen[key] != nil { continue }
            seen[key] = refs.count
            refs.append(ParsedNotes.Reference(
                id: "r\(refs.count)", raw: parsed.raw, query: parsed.query, titleHint: parsed.titleHint,
                artistHint: parsed.artistHint, note: 0, line: refs.count, hintsMayBeReversed: parsed.hintsMayBeReversed
            ))
            notes.append(song.note)
        }
        var links: [ParsedNotes.Link] = []
        if linkInOrder {
            for i in refs.indices.dropFirst() {
                links.append(ParsedNotes.Link(
                    id: "l\(links.count)", from: refs[i - 1].id, to: refs[i].id, kind: .transition, rating: 0, fires: 0,
                    notes: notes[i].map { [.text($0)] } ?? [], tentative: true
                ))
            }
        }
        return ParsedNotes(refs: refs, links: links, skipped: [])
    }
}

/// Writing a song as a line Paste Notes reads as exactly one song.
public enum PasteLine {
    /// "Title - Artist", with anything Paste Notes would read as a link or a mashup made plain: arrows go,
    /// and " x ", " vs ", " + " and " / " between names become " & " ("Mira Vale x Odd Harbour" is a
    /// collaboration on a screen, not a mashup). 🔥 and a trailing "?" go too.
    public static func song(title: String, artist: String?) -> String {
        let title = plain(title)
        guard let artist = artist.map(plain), !artist.isEmpty else { return title }
        return "\(title) - \(artist)"
    }

    static func plain(_ text: String) -> String {
        var text = text
        for arrow in ["->", "=>", "\u{2192}", "\u{00BB}", ">"] {
            text = text.replacingOccurrences(of: arrow, with: " ")
        }
        text = text.replacingOccurrences(of: "\u{1F525}", with: " ")
        text = text.replacing(/(?i)\s+(x|vs\.?|versus|×|\+)\s+/, with: " & ")
        text = text.replacing(/\s+\/\s*|\s*\/\s+/, with: " & ")
        // "AC/DC" stays; a slash between two longer words is a pair, as Paste Notes would read it.
        text = text.replacing(/(\S+)\/(\S+)/) { match in
            match.output.1.count >= 4 && match.output.2.count >= 4 ? "\(match.output.1) & \(match.output.2)" : String(match.output.0)
        }
        if let range = text.range(of: #"\?+\s*$"#, options: .regularExpression) {
            text.removeSubrange(range)
        }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

/// Levenshtein distance, on characters.
func editDistance(_ a: String, _ b: String) -> Int {
    let a = Array(a), b = Array(b)
    if a.isEmpty { return b.count }
    if b.isEmpty { return a.count }
    var previous = Array(0...b.count)
    var current = [Int](repeating: 0, count: b.count + 1)
    for i in 1...a.count {
        current[0] = i
        for j in 1...b.count {
            current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
        }
        swap(&previous, &current)
    }
    return previous[b.count]
}
