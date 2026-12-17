import CoreGraphics
import Foundation
import StarhopCore

/// One song row read off one screenshot.
public struct ScreenshotRow: Sendable, Hashable {
    /// The title, or for a one-line row ("Artist - Title" as often as "Title - Artist") the side before
    /// the dash.
    public var title: String
    /// The artist, or the side after the dash. Nil when the screen showed no artist for the row (a row cut
    /// off by the mini player, a list of titles).
    public var artist: String?
    /// A BPM column's value, when the screen has one.
    public var bpm: Double?
    /// A key column's value as shown ("8A", "F#m"), when the screen has one and it reads as a key.
    public var key: String?
    /// The row was one line with a dash, so title and artist may be the other way round.
    public var mayBeReversed: Bool
    /// The title ended in "…": the screen cut it.
    public var isTruncated: Bool
    /// The lowest confidence Vision gave the text the row is made of, 0 to 1.
    public var textConfidence: Double
    /// How sure the row is, 0 to 1 (`ScreenshotRows.confidence`).
    public var confidence: Double
    /// Where the row's key should be, in pixels, when the screen has a key column and nothing was read in
    /// it: Vision passes over a key of one letter on its own ("A"), so the reader looks there again.
    var unreadKey: PixelRect?
    /// The row's line shows it's a track: a list number before the title, a length (3:41) after it, or a BPM
    /// or key on it (`ScreenshotRows.showsTrack`).
    var showsTrack = false
    /// A Notes line Paste Notes reads links from (`ScreenshotText.noteLink`). Its title carries the entire line for
    /// Paste Notes.
    var isNoteLink = false
    /// The line's links are only a mashup's (" x ", " vs ", " + ", " / " with no dash), no arrow. A menu's "Help /
    /// Support" is shaped the same, so like a title alone it's a song only when its line shows a track.
    var isMashupLink = false

    /// Whether the row is a song: it has an artist (a title over its artist, "Title - Artist" or "Artist -
    /// Title", "Title, Artist"), or its line shows it's a track. A title alone with neither is words on a
    /// screen: a settings row ("Support", "Privacy Policy"), a menu item or a line of a chat, which Apple Music
    /// would match to some song. A transition (an arrow) is a song on its own; a mashup with no dash needs its
    /// line to show a track, as a title alone does.
    var isSong: Bool {
        (isNoteLink && !isMashupLink) || artist != nil || showsTrack || bpm != nil || key != nil
            || ScreenshotText.dashSplit(title) != nil || ScreenshotText.isTitleCommaArtist(title)
    }

    init(noteLink: String, confidence: Double, showsTrack: Bool) {
        self.init(title: noteLink, artist: nil, textConfidence: confidence)
        isNoteLink = true
        isMashupLink = !ScreenshotText.isTransition(noteLink)
        self.showsTrack = showsTrack
    }

    public init(
        title: String, artist: String?, bpm: Double? = nil, key: String? = nil, mayBeReversed: Bool = false,
        isTruncated: Bool = false, textConfidence: Double = 1
    ) {
        self.title = title
        self.artist = artist
        self.bpm = bpm
        self.key = key
        self.mayBeReversed = mayBeReversed
        self.isTruncated = isTruncated
        self.textConfidence = textConfidence
        confidence = ScreenshotRows.confidence(
            textConfidence: textConfidence, hasArtist: artist != nil, isTruncated: isTruncated, titleLength: title.count
        )
    }
}

/// Turns the text Vision read off one screenshot into song rows, in order from the top. It works out
/// which of three shapes the screen is, from where the text sits and how it looks:
///
/// - **A table** (rekordbox, djay, Apple Music on iPad): rows of several cells in columns. With a header
///   ("Track Title", "Artist", "BPM", "Key"), the columns are the header's; without one, they're the x
///   positions most rows share, and the first two text columns are title and artist (an album column
///   after them is left out). BPM and key columns are kept. Anything left of the first column (a
///   sidebar) and above the header is chrome.
/// - **One line a song** (a tracklist in Notes): most lines have a dash ("Title - Artist", "Artist -
///   Title") or a list number ("1.", "01"). Numbers go; a line wrapped onto the next joins it (it's
///   indented, or the line before reached the margin); an unnumbered line at the margin is a header.
/// - **Two lines a song** (Apple Music and Spotify on iPhone): the title over the artist, the artist
///   dimmer, both starting at the list's left edge (the artist may start a badge's width
///   further in) and right under the title. A title with no artist under it is a row cut off at the
///   bottom, kept when its line shows it's a track; an artist with no title over it is one cut off at the
///   top, and is dropped.
///
/// Screen furniture is dropped everywhere: the status bar, times and durations (3:41), counts ("16
/// songs, 1 hour 28 minutes"), dates, "Updated …", the app's buttons and tabs ("Play", "Shuffle",
/// "Library"), the more button's dots, explicit badges, anything off the list's column (the playlist's
/// name, covers with words on them, the mini player), and everything after a "Recommended" heading.
///
/// A row with no artist is kept only when its line shows it's a track (`ScreenshotRow.isSong`): a list
/// number before it, a length after it, a BPM or key, or a Paste Notes transition (an arrow). Alone in a menu,
/// a settings page or a chat, a line is just words, so a screenshot of one reads as nothing.
public enum ScreenshotRows {
    public static func rows(in page: ScreenTextPage) -> [ScreenshotRow] {
        let cells = page.texts.compactMap { Cell($0) }
        guard !cells.isEmpty else { return [] }
        let lines = Line.group(cells)
        let tolerance = max(page.size.width * 0.012, median(cells.map(\.height)) * 0.3)
        let rows = TableReading.rows(lines: lines, tolerance: tolerance)
            ?? OneLineReading.rows(lines: lines, tolerance: tolerance)
            ?? TwoLineReading.rows(lines: lines, tolerance: tolerance)
        return rows.filter(\.isSong)
    }

    /// Whether `line` shows that `title`, a cell on it, is a track: a number before it (a track or list
    /// number), a length after it (3:41), or a BPM or key anywhere on it.
    static func showsTrack(on line: Line, title: Cell) -> Bool {
        line.cells.contains { cell in
            guard cell.frame != title.frame else { return false }
            switch cell.kind {
            case .duration: return cell.minX > title.minX
            case .bpm, .key: return true
            case .number: return cell.frame.midX < title.minX
            case .text, .chrome, .mark: return false
            }
        }
    }

    /// The confidence rule: Vision's lowest confidence for the row's text, less 20% for a row with no
    /// artist (cut off, or a list of titles), 20% for a title the screen cut with "…", and 30% for a title
    /// of one or two characters. A row under `doubtfulBelow` is one the review should flag.
    public static func confidence(textConfidence: Double, hasArtist: Bool, isTruncated: Bool, titleLength: Int) -> Double {
        var value = min(1, max(0, textConfidence))
        if !hasArtist { value *= 0.8 }
        if isTruncated { value *= 0.8 }
        if titleLength <= 2 { value *= 0.7 }
        return value
    }

    /// Rows below this confidence are doubtful: Vision wasn't sure of the words, or the row is missing
    /// something (cut off with no artist and cut with "…").
    public static let doubtfulBelow = 0.7
}

// MARK: - Cells

/// A cleaned piece of text and what it looks like it is.
struct Cell {
    enum Kind: Equatable {
        case text
        case number
        case duration
        case bpm
        case key
        case chrome
        case mark
    }

    var text: String
    var rawText: String
    var frame: CGRect
    var confidence: Double
    var contrast: Double?
    var kind: Kind
    var isTruncated: Bool

    var minX: CGFloat { frame.minX }
    var maxX: CGFloat { frame.maxX }
    var minY: CGFloat { frame.minY }
    var maxY: CGFloat { frame.maxY }
    var midY: CGFloat { frame.midY }
    var height: CGFloat { frame.height }

    /// Keep punctuation for Notes syntax even when it can't be a song cell on its own.
    init?(_ screen: ScreenText) {
        guard !screen.text.isEmpty else { return nil }
        var text = ScreenshotText.clean(screen.text)
        let truncated = ScreenshotText.removeTruncation(&text)
        self.text = text
        rawText = screen.text
        frame = screen.frame
        confidence = screen.confidence
        contrast = screen.contrast
        isTruncated = truncated
        kind = ScreenshotText.isMeaningful(text) ? ScreenshotText.kind(of: text) : .mark
    }
}

/// Cells on one line of the screen, left to right.
struct Line {
    var cells: [Cell]
    var rawText = ""

    var minY: CGFloat { cells.map(\.minY).min() ?? 0 }
    var maxY: CGFloat { cells.map(\.maxY).max() ?? 0 }
    var midY: CGFloat { (minY + maxY) / 2 }

    var noteLink: String? { ScreenshotText.noteLink(rawText) }

    /// Groups cells into lines: a cell joins a line when their middles are within half the smaller height,
    /// and of the lines that take it, the one whose middle is nearest. So a row's cells stay together beside a
    /// taller sidebar item whose middle is a little above them: from top to bottom the sidebar's line comes
    /// first and would take them, until the row's own line starts.
    static func group(_ cells: [Cell]) -> [Line] {
        var lines: [Line] = []
        func takes(_ line: Line, _ cell: Cell) -> Bool {
            abs(line.anchor - cell.midY) < min(line.anchorHeight, cell.height) * 0.5
        }
        for cell in cells.filter({ $0.kind != .mark }).sorted(by: { $0.midY < $1.midY }) {
            if let index = lines.indices.last(where: { takes(lines[$0], cell) }) {
                lines[index].cells.append(cell)
            } else {
                lines.append(Line(cells: [cell]))
            }
        }
        // Each cell but a line's first (its anchor) moves to the nearest line that takes it, once every line has started.
        for index in lines.indices {
            for cell in lines[index].cells.dropFirst() {
                guard let nearest = lines.indices.filter({ takes(lines[$0], cell) })
                    .min(by: { abs(lines[$0].anchor - cell.midY) < abs(lines[$1].anchor - cell.midY) }),
                    nearest != index else { continue }
                lines[index].cells.removeAll { $0.frame == cell.frame && $0.text == cell.text }
                lines[nearest].cells.append(cell)
            }
        }
        let marks = cells.filter { $0.kind == .mark }
        return lines.map { line in
            let words = line.cells.sorted { $0.minX < $1.minX }
            let inlineMarks = marks.filter { abs(line.anchor - $0.midY) < line.anchorHeight * 0.5 }
            let raw = (words + inlineMarks).sorted { $0.minX < $1.minX }.map(\.rawText).joined(separator: " ")
            return Line(cells: words, rawText: raw)
        }
    }

    /// The first cell's middle and height: where the line is, for grouping.
    private var anchor: CGFloat { cells[0].midY }
    private var anchorHeight: CGFloat { cells[0].height }
}

// MARK: - Tables

enum TableReading {
    enum Column: Equatable {
        case title, artist, bpm, key, other
    }

    static func rows(lines: [Line], tolerance: CGFloat) -> [ScreenshotRow]? {
        if let header = lines.firstIndex(where: { headerColumns($0) != nil }), let columns = headerColumns(lines[header]) {
            return rows(lines: Array(lines[(header + 1)...]), columns: columns, tolerance: tolerance)
        }
        return headerlessRows(lines: lines, tolerance: tolerance)
    }

    /// A line of column names with a title column among them: each column's left edge and what it holds.
    static func headerColumns(_ line: Line) -> [(x: CGFloat, column: Column)]? {
        var columns: [(x: CGFloat, column: Column)] = []
        var named = 0
        for cell in line.cells {
            guard let column = ScreenshotText.headerColumn(cell.text) else { continue }
            named += 1
            columns.append((cell.minX, column))
        }
        guard named >= 2, columns.contains(where: { $0.column == .title }) else { return nil }
        return columns
    }

    /// Rows under a header: each cell goes to the column whose left edge is the last at or before it.
    static func rows(lines: [Line], columns: [(x: CGFloat, column: Column)], tolerance: CGFloat) -> [ScreenshotRow] {
        let sorted = columns.sorted { $0.x < $1.x }
        var rows: [ScreenshotRow] = []
        for line in lines {
            var fields: [Column: Cell] = [:]
            for cell in line.cells {
                guard let index = sorted.lastIndex(where: { $0.x - tolerance * 1.5 <= cell.minX }) else { continue }
                let column = sorted[index].column
                guard column != .other, fields[column] == nil else { continue }
                fields[column] = cell
            }
            guard let title = fields[.title], title.kind == .text || title.kind == .number else { continue }
            if ScreenshotText.endsList(title.text) { break }
            var row = row(title: title, artist: fields[.artist], bpm: fields[.bpm], key: fields[.key])
            row.showsTrack = ScreenshotRows.showsTrack(on: line, title: title)
            if row.key == nil, let index = sorted.firstIndex(where: { $0.column == .key }) {
                let right = index + 1 < sorted.count ? sorted[index + 1].x - tolerance : sorted[index].x + tolerance * 4
                row.unreadKey = PixelRect(left: sorted[index].x - tolerance, right: right, line: line)
            }
            rows.append(row)
        }
        return rows
    }

    /// Rows in columns with no header over them: the x positions at least three quarters of the
    /// several-cell lines share are the columns; the first two text columns are title and artist, and
    /// columns of BPMs and keys are read too. Nil when the screen isn't a table.
    static func headerlessRows(lines: [Line], tolerance: CGFloat) -> [ScreenshotRow]? {
        let tableLines = lines.filter { $0.cells.filter { $0.kind != .chrome }.count >= 2 }
        guard tableLines.count >= 3 else { return nil }
        // Columns: cells' left edges, clustered.
        var clusters: [(x: CGFloat, cells: [Cell], lines: Set<Int>)] = []
        for (lineIndex, line) in tableLines.enumerated() {
            for cell in line.cells where cell.kind != .chrome {
                if let index = clusters.firstIndex(where: { abs($0.x - cell.minX) <= tolerance }) {
                    clusters[index].cells.append(cell)
                    clusters[index].lines.insert(lineIndex)
                } else {
                    clusters.append((cell.minX, [cell], [lineIndex]))
                }
            }
        }
        let needed = max(3, Int((Double(tableLines.count) * 0.75).rounded(.up)))
        let columns = clusters.filter { $0.lines.count >= needed }.sorted { $0.x < $1.x }
        func share(_ cells: [Cell], _ kind: Cell.Kind) -> Double {
            Double(cells.count { $0.kind == kind }) / Double(max(1, cells.count))
        }
        let textColumns = columns.filter { share($0.cells, .text) >= 0.6 }
        // A table has a title and an artist column side by side: two text columns.
        guard textColumns.count >= 2 else { return nil }
        var layout: [(x: CGFloat, column: Column)] = columns.map { ($0.x, .other) }
        func set(_ x: CGFloat, _ column: Column) {
            if let index = layout.firstIndex(where: { $0.x == x }) { layout[index].column = column }
        }
        set(textColumns[0].x, .title)
        set(textColumns[1].x, .artist)
        if let bpm = columns.first(where: { share($0.cells, .bpm) >= 0.6 }) { set(bpm.x, .bpm) }
        if let key = columns.first(where: { share($0.cells, .key) >= 0.6 }) { set(key.x, .key) }
        // Only the table's own lines: a cell must sit on a column, and the line must have two.
        let tableRows = lines.filter { line in
            line.cells.count { cell in columns.contains { abs($0.x - cell.minX) <= tolerance } } >= 2
        }
        var rows: [ScreenshotRow] = []
        for line in tableRows {
            var fields: [Column: Cell] = [:]
            for cell in line.cells {
                guard let slot = layout.first(where: { abs($0.x - cell.minX) <= tolerance }), slot.column != .other,
                      fields[slot.column] == nil else { continue }
                fields[slot.column] = cell
            }
            guard let title = fields[.title], title.kind == .text || title.kind == .number else { continue }
            var row = row(title: title, artist: fields[.artist], bpm: fields[.bpm], key: fields[.key])
            row.showsTrack = ScreenshotRows.showsTrack(on: line, title: title)
            if row.key == nil, let index = layout.firstIndex(where: { $0.column == .key }) {
                let right = index + 1 < layout.count ? layout[index + 1].x - tolerance : layout[index].x + tolerance * 4
                row.unreadKey = PixelRect(left: layout[index].x - tolerance, right: right, line: line)
            }
            rows.append(row)
        }
        return rows.isEmpty ? nil : rows
    }

    static func row(title: Cell, artist: Cell?, bpm: Cell?, key: Cell?) -> ScreenshotRow {
        let artistText = artist.flatMap { $0.kind == .text ? ScreenshotText.artistOnly($0.text) : nil }
        return ScreenshotRow(
            title: title.text,
            artist: artistText.flatMap { $0.isEmpty ? nil : $0 },
            bpm: bpm.flatMap { ScreenshotText.bpm($0.text) },
            key: key.flatMap { ScreenshotText.key($0.text) },
            isTruncated: title.isTruncated,
            textConfidence: [title, artist].compactMap { $0?.confidence }.min() ?? title.confidence
        )
    }
}

// MARK: - One line a song

enum OneLineReading {
    struct Entry {
        var text: String
        var cell: Cell
        var number: Int?
        var confidence: Double
        var isTruncated: Bool
        var maxX: CGFloat
        var maxY: CGFloat
        /// The line has a length, a BPM or a key on it besides its words (`ScreenshotRows.showsTrack`).
        var showsTrack: Bool
        /// The title's left edge on a numbered row with a duration at the right.
        var artistEdge: CGFloat?
        var artist: Cell?
        var noteLink: String?
    }

    /// One line of the list: its words as one cell, and what else the line shows.
    struct Candidate {
        var cell: Cell
        var line: Line
        /// The line has a length, a BPM or a key on it besides its words (`ScreenshotRows.showsTrack`).
        var showsTrack: Bool
        /// A length (3:41) sits right of the words.
        var hasLength: Bool
        /// Vision read the list number as a cell of its own: "1", then "Kalimba Rain".
        var separatedNumber: Bool
        /// A number read as its own cell, or one with "." or ")" after it.
        var explicitNumber: Bool
        /// Where the title starts: after a number read as its own cell, else where the words do.
        var titleEdge: CGFloat
    }

    static func rows(lines: [Line], tolerance: CGFloat) -> [ScreenshotRow]? {
        // Each line's text: its cells that are words, joined; and whether the rest of the line shows a track.
        let candidates: [Candidate] = lines.compactMap { line in
            let words = line.cells.filter { $0.kind == .text || $0.kind == .number }
            guard let first = words.first else { return nil }
            var cell = first
            cell.text = ScreenshotText.withoutTimestamp(cell.text)
            if words.count > 1 {
                cell.text = words.map(\.text).joined(separator: " ")
                cell.frame = words.dropFirst().reduce(first.frame) { $0.union($1.frame) }
                cell.confidence = words.map(\.confidence).min() ?? first.confidence
                cell.isTruncated = words.last?.isTruncated ?? false
            }
            // A number at the left and a length past the words are tracklist columns. The text under
            // this title can be an artist, even when Vision read the title and number as one cell.
            let separatedNumber = first.kind == .number && words.count > 1
            return Candidate(
                cell: cell, line: line, showsTrack: ScreenshotRows.showsTrack(on: line, title: first),
                hasLength: line.cells.contains { $0.kind == .duration && $0.minX >= cell.maxX },
                separatedNumber: separatedNumber,
                explicitNumber: separatedNumber || first.text.firstMatch(of: /^\d{1,3}[.)]/) != nil,
                titleEdge: separatedNumber ? words[1].minX : first.minX
            )
        }
        let bodyHeight = median(candidates.map(\.cell.height))
        // Titles of the page (a note's title) are taller than its lines.
        let body = candidates.filter { $0.cell.height <= bodyHeight * 1.5 }
        // Where titles start on rows whose number Vision read as a cell of its own.
        let separatedTitles = body.filter(\.separatedNumber).map(\.titleEdge)
        let titleColumn = separatedTitles.isEmpty ? nil : median(separatedTitles)
        // A line's list number. A line that starts on the titles' column, right of the numbers, has none: Vision
        // missed it, and the digits the line starts with are its title's ("7 Rings", not 7 and "Rings").
        func number(_ candidate: Candidate) -> (number: Int, rest: String)? {
            if !candidate.separatedNumber, let titleColumn, abs(candidate.cell.minX - titleColumn) <= tolerance { return nil }
            return ScreenshotText.listNumber(candidate.cell.text)
        }
        // A row's length sits at its right on the title's line, or on the artist's: one centred on the row is about
        // half a line from each, and `Line.group` joins a cell within half a line's height. So a line with no length
        // of its own takes the one on the unnumbered line right under it, where its artist would start.
        let lengthBelow: [Bool] = body.indices.map { index in
            guard index + 1 < body.count else { return false }
            let line = body[index], next = body[index + 1]
            let gap = next.cell.minY - line.cell.maxY
            return !line.hasLength && next.hasLength && number(next) == nil && next.cell.kind == .text
                && gap > -line.cell.height * 0.3 && gap < line.cell.height * 0.75
                && next.cell.minX >= line.titleEdge - tolerance && next.cell.minX <= line.titleEdge + line.cell.height * 2.6
                && ScreenshotText.dashSplit(line.cell.text) == nil && ScreenshotText.dashSplit(next.cell.text) == nil
                && line.line.noteLink == nil
        }
        // A numbered row with a length is a title over its artist; the artist starts about where the title does.
        let candidateEdges: [CGFloat?] = body.indices.map { index in
            (body[index].hasLength || lengthBelow[index]) && number(body[index]) != nil ? body[index].titleEdge : nil
        }
        let numbered = body.filter { number($0) != nil }.map(\.cell)
        let dashed = body.map(\.cell).filter { ScreenshotText.dashSplit(ScreenshotText.listNumber($0.text)?.rest ?? $0.text) != nil }
        let isNumbered = body.indices.contains { body[$0].explicitNumber && candidateEdges[$0] != nil }
            || (Double(numbered.count) >= Double(body.count) * 0.5 && numbered.count >= 3
                && increasingShare(numbered.compactMap { ScreenshotText.listNumber($0.text)?.number }) >= 0.6)
            || body.contains { ScreenshotText.listNumber($0.line.rawText) != nil && $0.line.noteLink != nil }
        let isDashed = Double(dashed.count) >= Double(body.count) * 0.5 && dashed.count >= 3
        guard isNumbered || isDashed else { return nil }

        let numberedX = median(numbered.map(\.minX))
        // The titles' left edge on numbered rows with a length at the right (title over artist).
        let edges = candidateEdges.compactMap { $0 }
        let titleX = edges.isEmpty ? nil : median(edges)
        let widest = body.map(\.cell.maxX).max() ?? 0
        var entries: [Entry] = []
        var previous: Cell?
        for (index, candidate) in body.enumerated() {
            let cell = candidate.cell, line = candidate.line
            defer { previous = cell }
            if cell.kind == .chrome { continue }
            let parts = number(candidate)
            let noteLink = line.noteLink
            let gap = previous.map { cell.minY - $0.maxY } ?? .infinity
            let follows = gap < bodyHeight * 0.6
            // The entry right above, when it's a title still waiting for its artist: this line is that artist.
            let waiting = entries.last.flatMap { last in
                last.artistEdge != nil && last.artist == nil && previous?.frame == last.cell.frame
                    && gap > -last.cell.height * 0.3 && gap < last.cell.height * 0.75 ? last : nil
            }
            // A row whose number Vision missed (a lone "4" it didn't read): no number, but its words start on
            // the titles' column and its length sits at its right (or on its artist's line), like the numbered
            // rows around it. Never the line under a title waiting for its artist: that's the artist, with the
            // row's length grouped onto it.
            let onTitles = [titleX, titleColumn].contains { $0.map { abs(cell.minX - $0) <= tolerance } == true }
            let missedNumber = isNumbered && parts == nil && noteLink == nil && waiting == nil && onTitles
                && (candidate.hasLength || lengthBelow[index])
            let artistEdge = missedNumber ? cell.minX : candidateEdges[index]
            if isNumbered, let last = waiting, let edge = last.artistEdge, artistEdge == nil,
               cell.minX >= edge - tolerance, cell.minX <= edge + last.cell.height * 2.6, cell.kind == .text,
               !ScreenshotText.isSentence(cell.text), !ScreenshotText.endsList(cell.text) {
                entries[entries.count - 1].artist = cell
                entries[entries.count - 1].maxY = cell.maxY
                continue
            }
            if isNumbered, parts == nil, noteLink == nil, !missedNumber {
                // Unnumbered in a numbered list: a wrapped line (indented past the numbers, right under its
                // line) carries on the entry; anything else is a header.
                if follows, cell.minX > numberedX + tolerance, let last = entries.last, last.artist == nil, last.noteLink == nil {
                    entries[entries.count - 1].append(cell)
                }
                continue
            }
            if !isNumbered, noteLink == nil, ScreenshotText.dashSplit(cell.text) == nil, follows, let last = entries.last,
               last.noteLink == nil,
               last.maxX >= widest - tolerance * 3 || ScreenshotText.continues(last.text) {
                // A dashless line right under one that reached the margin, or ended mid-phrase: wrapped.
                entries[entries.count - 1].append(cell)
                continue
            }
            entries.append(Entry(
                text: parts?.rest ?? cell.text, cell: cell, number: parts?.number, confidence: cell.confidence,
                isTruncated: cell.isTruncated, maxX: cell.maxX, maxY: cell.maxY,
                showsTrack: candidate.showsTrack || lengthBelow[index], artistEdge: artistEdge, noteLink: noteLink
            ))
        }
        var rows: [ScreenshotRow] = []
        for (index, entry) in entries.enumerated() {
            if ScreenshotText.endsList(entry.text) { break }
            if let artist = entry.artist {
                rows.append(ScreenshotRow(
                    title: entry.text, artist: ScreenshotText.artistOnly(artist.text), isTruncated: entry.isTruncated,
                    textConfidence: min(entry.confidence, artist.confidence)
                ))
            } else if let noteLink = entry.noteLink {
                rows.append(ScreenshotRow(
                    noteLink: noteLink, confidence: entry.confidence, showsTrack: entry.number != nil || entry.showsTrack
                ))
            } else if let split = ScreenshotText.dashSplit(entry.text) {
                rows.append(ScreenshotRow(
                    title: split.0, artist: split.1, mayBeReversed: true, isTruncated: entry.isTruncated,
                    textConfidence: entry.confidence
                ))
            } else {
                // A line with no dash: a song written as its title, unless it's a header (space above it,
                // and in an unnumbered list). It counts only with its list number, or a length, BPM or key
                // on its line (`ScreenshotRow.isSong`).
                let gapAbove = index > 0 ? entry.cell.minY - entries[index - 1].maxY : 0
                if !isNumbered, gapAbove > bodyHeight * 0.9 { continue }
                if ScreenshotText.isChromeWords(entry.text) { continue }
                var row = ScreenshotRow(title: entry.text, artist: nil, isTruncated: entry.isTruncated, textConfidence: entry.confidence)
                row.showsTrack = entry.number != nil || entry.showsTrack
                rows.append(row)
            }
        }
        return rows
    }

    /// The share of steps between consecutive list numbers that go up by one.
    static func increasingShare(_ numbers: [Int]) -> Double {
        guard numbers.count > 1 else { return 0 }
        let steps = zip(numbers, numbers.dropFirst()).count { $1 == $0 + 1 }
        return Double(steps) / Double(numbers.count - 1)
    }
}

extension OneLineReading.Entry {
    mutating func append(_ cell: Cell) {
        text += " " + cell.text
        confidence = min(confidence, cell.confidence)
        isTruncated = cell.isTruncated
        maxX = cell.maxX
        maxY = cell.maxY
    }
}

// MARK: - Two lines a song

enum TwoLineReading {
    static func rows(lines: [Line], tolerance: CGFloat) -> [ScreenshotRow] {
        // One cell a line: the line's first words (a badge or button after them is a cell of its own).
        let firsts: [(cell: Cell, line: Line)] = lines.compactMap { line in
            line.cells.first { $0.kind == .text || $0.kind == .number }.map { ($0, line) }
        }
        let cells = firsts.map(\.cell)
        guard !cells.isEmpty else { return [] }
        // The list's left edge: where the most lines start.
        var clusters: [(x: CGFloat, count: Int)] = []
        for cell in cells {
            if let index = clusters.firstIndex(where: { abs($0.x - cell.minX) <= tolerance }) {
                clusters[index].count += 1
            } else {
                clusters.append((cell.minX, 1))
            }
        }
        guard let edge = clusters.max(by: { $0.count < $1.count })?.x else { return [] }
        let onEdge = cells.filter { abs($0.minX - edge) <= tolerance }
        let style = Style(onEdge)
        // An artist sits right under its title: less than three quarters of a title's height below it (the
        // titles' median, as Vision's boxes vary from line to line; Spotify's, the furthest, are about 0.6).
        // A settings group's footer is further down, about one.
        let artistGap = median(onEdge.filter(style.isPrimary).map(\.height)) * 0.75

        var rows: [ScreenshotRow] = []
        var index = 0
        while index < cells.count {
            let (cell, line) = firsts[index]
            index += 1
            if ScreenshotText.endsList(cell.text) { break }
            guard abs(cell.minX - edge) <= tolerance, cell.kind == .text || cell.kind == .number else { continue }
            guard style.isPrimary(cell) else { continue }  // An artist with no title over it: cut off at the top.
            var artist: Cell?
            if index < cells.count {
                let next = cells[index]
                let below = next.minY - cell.maxY
                // A sentence under a line ("Nothing to restore on this Apple Account.") is a footer, not an artist.
                if !style.isPrimary(next), below < artistGap, below > -cell.height * 0.3,
                   next.minX >= edge - tolerance, next.minX <= edge + cell.height * 2.6, next.kind == .text,
                   !ScreenshotText.isSentence(next.text) {
                    artist = next
                    index += 1
                }
            }
            if artist == nil, ScreenshotText.isChromeWords(cell.text) { continue }
            if artist == nil, let noteLink = line.noteLink {
                rows.append(ScreenshotRow(
                    noteLink: noteLink, confidence: cell.confidence, showsTrack: ScreenshotRows.showsTrack(on: line, title: cell)
                ))
                continue
            }
            let artistText = artist.map { ScreenshotText.artistOnly($0.text) }
            var row = ScreenshotRow(
                title: cell.text, artist: artistText.flatMap { $0.isEmpty ? nil : $0 }, isTruncated: cell.isTruncated,
                textConfidence: min(cell.confidence, artist?.confidence ?? 1)
            )
            row.showsTrack = ScreenshotRows.showsTrack(on: line, title: cell)
            rows.append(row)
        }
        return rows
    }

    /// Which lines are titles: brighter than the artists (their ink is further from the background). When the
    /// inks don't tell them apart, every line is a title, so nothing pairs as an artist.
    ///
    /// Height is no guide. Vision's boxes for one font vary as much as two sizes do: on macOS 27.3 a chat's
    /// 17 pt lines ran 46 to 63 px tall and split in two ×1.16 apart, while a 16 pt title over its 13 pt
    /// artist split ×1.21 (docs/lessons.md, Dec 16).
    struct Style {
        var contrastSplit: Double?

        init(_ cells: [Cell]) {
            let contrasts = cells.compactMap(\.contrast)
            if contrasts.count == cells.count, let split = twoGroups(contrasts, minimumGap: 0.12) {
                contrastSplit = split
            }
        }

        func isPrimary(_ cell: Cell) -> Bool {
            guard let contrastSplit, let contrast = cell.contrast else { return true }
            return contrast >= contrastSplit
        }
    }

    /// The midpoint between two groups of values (two-means), or nil when they're one group: the groups'
    /// means are closer than `minimumGap`, or one group is tiny.
    static func twoGroups(_ values: [Double], minimumGap: Double) -> Double? {
        guard values.count >= 4, let low = values.min(), let high = values.max(), high > low else { return nil }
        var split = (low + high) / 2
        for _ in 0..<10 {
            let a = values.filter { $0 < split }, b = values.filter { $0 >= split }
            guard !a.isEmpty, !b.isEmpty else { return nil }
            split = (a.reduce(0, +) / Double(a.count) + b.reduce(0, +) / Double(b.count)) / 2
        }
        let a = values.filter { $0 < split }, b = values.filter { $0 >= split }
        guard a.count * 5 >= values.count, b.count * 5 >= values.count else { return nil }
        let meanA = a.reduce(0, +) / Double(a.count), meanB = b.reduce(0, +) / Double(b.count)
        guard meanB - meanA >= minimumGap else { return nil }
        return split
    }
}

/// A rectangle in a screenshot's pixels.
struct PixelRect: Hashable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    /// From `left` to `right`, around `line` with half its height again above and below.
    init(left: CGFloat, right: CGFloat, line: Line) {
        let height = line.maxY - line.minY
        x = Double(left)
        y = Double(line.minY - height * 0.5)
        width = Double(max(right - left, height))
        self.height = Double(height * 2)
    }

    var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

func median(_ values: [CGFloat]) -> CGFloat {
    guard !values.isEmpty else { return 0 }
    let sorted = values.sorted()
    return sorted[sorted.count / 2]
}
