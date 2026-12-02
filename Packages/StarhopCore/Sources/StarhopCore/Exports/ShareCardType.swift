/// The share card's own type, set whole (docs/design/share-card.md, The title and The list; whole-names.md): never "…".
/// Pure line-breaking and list maths: the app passes a `measure` for the type as drawn and the card's measurements.
public enum ShareCardType {
    /// The most lines a path's title takes before the card says "Find a Path" instead.
    public static let pathTitleLimit = 3
    /// The most lines a list row's title takes, wrapped under itself.
    public static let rowLineLimit = 3
    /// The least the map band keeps when the list grows up into it.
    public static let bandFloor = 160.0
    /// The least a long name leaves the map band (a set's or a chain's, which takes the lines it needs): a long set's
    /// band under a two-line name, which the card-names gate passed (2026-12-02).
    public static let nameBandFloor = 139.0

    /// `text` broken at its spaces into lines no wider than `width`, as many words to a line as fit (`measure` is a
    /// string's drawn width). A word wider than a line starts a line of its own and breaks between its characters,
    /// each piece as long as fits, so nothing is ever cut.
    public static func wrap(_ text: String, width: Double, measure: (String) -> Double) -> [String] {
        var lines: [String] = []
        var line = ""
        for word in text.split(whereSeparator: { $0 == " " }).map(String.init) {
            if !line.isEmpty {
                if measure(line + " " + word) <= width {
                    line += " " + word
                    continue
                }
                lines.append(line)
                line = ""
            }
            if measure(word) <= width {
                line = word
                continue
            }
            var rest = Substring(word)
            while !rest.isEmpty {
                var end = rest.startIndex
                while end < rest.endIndex, measure(String(rest[rest.startIndex...end])) <= width {
                    end = rest.index(after: end)
                }
                // One character wider than the line still goes, on a line of its own.
                if end == rest.startIndex { end = rest.index(after: end) }
                let piece = String(rest[..<end])
                rest = rest[end...]
                if rest.isEmpty { line = piece } else { lines.append(piece) }
            }
        }
        if !line.isEmpty { lines.append(line) }
        return lines.isEmpty ? [text] : lines
    }

    /// A card's title in lines no wider than `width`. Whole on one line when it fits. A path (`destination` its last
    /// song, the localized title ending in it) breaks after " to ", so the song it ends on starts a line, when the
    /// head and the destination each wrap whole within the limit; otherwise it wraps at words. A path's title takes
    /// up to `limit` lines, and nil means it needs more: the card says "Find a Path" instead. With no limit (a set's
    /// name) it takes the lines it needs.
    public static func title(
        _ title: String, destination: String?, width: Double, limit: Int?, measure: (String) -> Double
    ) -> [String]? {
        let words = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if measure(words) <= width { return [words] }
        func within(_ lines: [String]) -> Bool { limit.map { lines.count <= $0 } ?? true }
        if let destination, title.hasSuffix(destination) {
            let head = String(title.dropLast(destination.count)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if !head.isEmpty {
                let lines = wrap(head, width: width, measure: measure) + wrap(destination, width: width, measure: measure)
                if within(lines) { return lines }
            }
        }
        let lines = wrap(words, width: width, measure: measure)
        return within(lines) ? lines : nil
    }

    /// How a card's list sits above its footer, its rows growing up into the map band
    /// (docs/design/share-card.md, The list).
    public struct List: Sendable, Hashable {
        /// How many rows are listed; the rest go into "and N more".
        public let listed: Int
        /// The songs left out of the list.
        public let remaining: Int
        /// Each listed row's first baseline.
        public let baselines: [Double]
        /// "And N more"'s baseline, when it shows.
        public let moreBaseline: Double?
        /// The map band's bottom: 24 pt above the first row's capitals.
        public let bandBottom: Double
        /// Whether the band keeps its floor. Not when even one row leaves it less: a name too long for the card
        /// (`ShareCardLayout` then leaves the name out), or one row's own title.
        public let keepsFloor: Bool
    }

    /// The list for rows that take `rowLines` lines each (in order), `pitch` apart, a row's own lines `linePitch` apart
    /// (the type's leading, so a wrapped title reads as one row: 22 pt on a path's 17 pt rows; `pitch` when nil), the
    /// last line of the list on `lastBaseline`, under a band from `bandTop`. Its rows' capitals are `capHeight` tall. At most `limit` rows
    /// are listed (a long set's 11 of 12 and more), and fewer when the band would go under `bandFloor`: the list
    /// ends after the last whole row that leaves the band its floor, with "and N more" on a line of its own. At
    /// least one row is always listed.
    ///
    /// The floor is for the room wrapped rows take: a band already under it with every row on one line (a long set
    /// under a two-line name) keeps the list it had, and wrapping takes nothing more from it.
    ///
    /// `nameFloor` is the least a long title leaves the band (`nameBandFloor` for a set's or a chain's name; nil, no
    /// such floor). Under it the title takes its room from the list, not the band, and the list gives up rows. Without
    /// it a set's name of seven lines took the band to nothing (the 1.1 code review), and the camera can't frame stars
    /// into no room.
    public static func list(
        rowLines: [Int], limit: Int, pitch: Double, linePitch: Double? = nil, lastBaseline: Double, bandTop: Double,
        nameFloor: Double? = nil, capHeight: Double, bandFloor: Double = bandFloor
    ) -> List {
        let lines = rowLines.map { max(1, $0) }
        let leading = linePitch ?? pitch
        let most = min(max(1, limit), lines.count)
        func layout(_ listed: Int, lines: [Int], floor: Double) -> List {
            let remaining = lines.count - listed
            // From the first baseline to the last: each row's own lines, then a pitch to the next row (or "and N more").
            let rows = listed + (remaining > 0 ? 1 : 0)
            let wrapped = lines.prefix(listed).reduce(0) { $0 + $1 - 1 }
            let first = lastBaseline - Double(max(0, rows - 1)) * pitch - Double(wrapped) * leading
            var baselines: [Double] = []
            var y = first
            for count in lines.prefix(listed) {
                baselines.append(y)
                y += Double(count - 1) * leading + pitch
            }
            let bandBottom = first - capHeight - 24
            return List(
                listed: listed, remaining: remaining, baselines: baselines, moreBaseline: remaining > 0 ? y : nil,
                bandBottom: bandBottom, keepsFloor: bandBottom - bandTop >= floor - 1e-9
            )
        }
        let oneLine = layout(most, lines: lines.map { _ in 1 }, floor: 0)
        let floor = max(min(bandFloor, oneLine.bandBottom - bandTop), min(nameFloor ?? 0, bandFloor))
        var listed = most
        var list = layout(listed, lines: lines, floor: floor)
        while listed > 1, !list.keepsFloor {
            listed -= 1
            list = layout(listed, lines: lines, floor: floor)
        }
        return list
    }
}
