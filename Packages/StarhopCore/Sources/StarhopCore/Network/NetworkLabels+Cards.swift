import Foundation

// A name on a card's still sky (docs/design/pair-card.md, When a name won't fit; whole-names.md, rule 2): the pair
// card, the share card's paths and the week card. A card names only a few stars, and it's a picture for other
// people with no nameplate to finish a name, so a name there may take three lines where the live map keeps two, and
// one long word no longer drops it.

extension NetworkLabels {
    /// The most lines a name takes on a card's still sky, about 60 characters at 120 pt a line. The live Star Map
    /// keeps two (`lines(_:width:measure:)`).
    public static let cardLineLimit = 3
    /// How small a name's type goes on a card when one of its words is wider than a line, before that word breaks
    /// between its characters.
    public static let cardWordScale = 0.85

    /// A name as a card's still sky sets it.
    public struct CardName: Sendable, Hashable {
        /// Its lines, top to bottom.
        public let lines: [String]
        /// The widest line, as measured at `scale`.
        public let width: Double
        /// The type's size against the name's usual size: 1, or `cardWordScale` for a word wider than a line.
        public let scale: Double

        public init(lines: [String], width: Double, scale: Double) {
            self.lines = lines
            self.width = width
            self.scale = scale
        }
    }

    /// `title` set for a card's still sky in lines no wider than `width`, as `measure` (a string's drawn width with
    /// the type at the given scale) has them, never cut and never with an ellipsis:
    /// - whole on one line, or in two broken between words as the live map breaks them (`lines(_:width:measure:)`);
    /// - else in more lines, broken between words so they run as even as they can;
    /// - with a word wider than a line, the whole name at `cardWordScale`, and a word wider than a line even so
    ///   broken between its characters, starting a line of its own.
    ///
    /// Nil when it takes more than `limit` lines, and the star goes unnamed (the path and week cards, whose list and
    /// best-mix line name those songs in type). With no limit it takes as many lines as it needs: the pair card's
    /// two stars always carry their names.
    public static func cardLines(
        _ title: String, width: Double, limit: Int? = cardLineLimit, measure: (String, Double) -> Double
    ) -> CardName? {
        let words = title.split(whereSeparator: isCardBreakingSpace).map(String.init)
        let fullSize = words.allSatisfy { measure($0, 1) <= width }
        if fullSize, let two = lines(title, width: width, measure: { measure($0, 1) }) {
            return CardName(lines: two.lines, width: two.width, scale: 1)
        }
        let scale = fullSize ? 1 : cardWordScale
        guard !words.isEmpty, let set = balanced(words, width: width, measure: { measure($0, scale) }),
              limit.map({ set.count <= $0 }) ?? true
        else { return nil }
        return CardName(lines: set, width: set.map { measure($0, scale) }.max() ?? 0, scale: scale)
    }

    /// `words` in as few lines no wider than `width` as greedy filling makes, then the narrowest measure that still
    /// takes that many and breaks no word that fits a line, so the lines run even under a centred name. Nil when a
    /// single character is wider than `width`.
    private static func balanced(_ words: [String], width: Double, measure: (String) -> Double) -> [String]? {
        guard let greedy = filled(words, width: width, measure: measure) else { return nil }
        guard greedy.count > 1 else { return greedy }
        // The narrowest measure that keeps the same count: past it every line fits, and short of it one more line.
        // Never narrower than a word that fits the line, which would break where it needn't.
        var low = words.map(measure).filter { $0 <= width }.max() ?? 0, high = width
        for _ in 0..<24 where high - low > 0.25 {
            let middle = (low + high) / 2
            if let set = filled(words, width: middle, measure: measure), set.count <= greedy.count {
                high = middle
            } else {
                low = middle
            }
        }
        return filled(words, width: high, measure: measure) ?? greedy
    }

    /// `words` filled into lines no wider than `width`, as many words to a line as fit. A word wider than a line
    /// starts a line of its own and breaks between its characters, each piece as long as fits. Nil when a single
    /// character is wider than `width`.
    private static func filled(_ words: [String], width: Double, measure: (String) -> Double) -> [String]? {
        var lines: [String] = []
        var line = ""
        for word in words {
            if line.isEmpty {
                // Nothing on the line yet.
            } else if measure(line + " " + word) <= width {
                line += " " + word
                continue
            } else {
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
                guard end > rest.startIndex else { return nil }
                let piece = String(rest[..<end])
                rest = rest[end...]
                if rest.isEmpty {
                    line = piece
                } else {
                    lines.append(piece)
                }
            }
        }
        if !line.isEmpty { lines.append(line) }
        return lines
    }

    private static func isCardBreakingSpace(_ c: Character) -> Bool {
        c.isWhitespace && c != "\u{00A0}" && c != "\u{202F}" && c != "\u{2007}"
    }
}
