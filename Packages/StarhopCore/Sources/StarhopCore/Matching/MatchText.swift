import Foundation

/// The text tools catalog matching is built on, ported from the web's `util.ts` (`normalize`, `tokens`,
/// `editDistance`, `tokenMatch`).
///
/// One departure, and only for text the web can't read: the web's `normalize` keeps ASCII letters and digits
/// and turns everything else into a space, so a title in Cyrillic, Greek, Japanese or Korean has no tokens
/// and never matches anything. When a text has letters the web would drop, it's read here with its letters
/// kept (`TextNormalizer.normalizeKeepingLetters`); every text the web can read gives the web's answer.
enum MatchText {
    /// `TextNormalizer.normalize`, or the same with every script's letters kept when the web's would drop
    /// some. Remembered by text (`NameMemo`): matching and adding songs normalize every library name, over
    /// and over.
    static func normalize(_ text: String) -> String {
        normalized(text)
    }

    private static let normalized = NameMemo<String, String> { text in
        guard TextNormalizer.dropsLetters(text) else { return TextNormalizer.normalize(text) }
        return TextNormalizer.normalizeKeepingLetters(text)
    }

    /// How many texts `normalize` remembers now, for the timing harness.
    static var rememberedCount: Int { normalized.count }

    /// The normalized text's words.
    static func tokens(_ text: String) -> [String] {
        normalize(text).split(separator: " ").map(String.init)
    }

    /// Levenshtein distance with an early exit above `max`: `max + 1` once every cell of a row is over it.
    static func editDistance(_ a: String, _ b: String, max limit: Int = 3) -> Int {
        let a = Array(a), b = Array(b)
        if abs(a.count - b.count) > limit { return limit + 1 }
        var previous = Array(0...b.count)
        if a.isEmpty { return previous[b.count] }
        for i in 1...a.count {
            var current = [i]
            var rowMinimum = i
            for j in stride(from: 1, through: b.count, by: 1) {
                let value = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                current.append(value)
                if value < rowMinimum { rowMinimum = value }
            }
            if rowMinimum > limit { return limit + 1 }
            previous = current
        }
        return previous[b.count]
    }

    /// Loose word equality: exact, a prefix of four or more letters, or a small typo in longer words
    /// ("kuduuro" for "kuduro").
    static func tokenMatch(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let aCount = a.count, bCount = b.count
        if aCount >= 4, bCount >= 4, a.hasPrefix(b) || b.hasPrefix(a) { return true }
        if aCount >= 5, bCount >= 5 {
            return editDistance(a, b, max: 2) <= (max(aCount, bCount) >= 8 ? 2 : 1)
        }
        return false
    }

    /// `text` with every `(…)` and `[…]` replaced by a space, as the web's `/[([].*?[)\]]/g`: from an opening
    /// bracket of either kind to the first closing bracket of either kind after it, with no line break
    /// between. An opening bracket with no closing one is left in place.
    static func removingBrackets(_ text: String) -> String {
        let characters = Array(text)
        var out = ""
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == "(" || character == "[", let close = closingBracket(after: index, in: characters) {
                out.append(" ")
                index = close + 1
            } else {
                out.append(character)
                index += 1
            }
        }
        return out
    }

    private static func closingBracket(after open: Int, in characters: [Character]) -> Int? {
        var index = open + 1
        while index < characters.count {
            let character = characters[index]
            if character == ")" || character == "]" { return index }
            if isLineBreak(character) { return nil }
            index += 1
        }
        return nil
    }

    /// `text` up to the first " - " (a space, a hyphen and a space): the web's `/\s-\s.*$/` removal, which
    /// takes the rest of the line with it ("Song - Radio Edit" is "Song").
    static func removingDashSuffix(_ text: String) -> String {
        let characters = Array(text)
        guard characters.count >= 3 else { return text }
        for index in 0..<(characters.count - 2)
        where characters[index].isWhitespace && characters[index + 1] == "-" && characters[index + 2].isWhitespace {
            // The rest has to reach the end of the text without a line break, as `.*$` does.
            if !characters[(index + 3)...].contains(where: isLineBreak) {
                return String(characters[..<index])
            }
        }
        return text
    }

    /// What JavaScript's `.` doesn't match.
    private static func isLineBreak(_ character: Character) -> Bool {
        character.unicodeScalars.contains { $0 == "\n" || $0 == "\r" || $0 == "\u{2028}" || $0 == "\u{2029}" }
    }

    /// The words `text` splits into at spaces and " and ", as the web's `split(/ and | /).join(' ')`: a
    /// normalized artist with its "and"s taken out between names, so "Dom Dolla and Sophie" reads as
    /// "dom dolla sophie".
    static func removingAnd(from normalized: String) -> String {
        normalized.replacingOccurrences(of: " and ", with: " ")
    }

    /// True when `haystack` holds `needle`; JavaScript's `includes`, which finds an empty needle everywhere.
    static func contains(_ haystack: String, _ needle: String) -> Bool {
        needle.isEmpty || haystack.range(of: needle) != nil
    }
}

extension TextNormalizer {
    /// True when `normalize` would drop letters or digits it doesn't know (Japanese, Cyrillic, Greek…):
    /// any non-ASCII letter or digit other than the ones it maps (ł, ø, ß) and accents it strips.
    static func dropsLetters(_ text: String) -> Bool {
        let handled: Set<UInt32> = [0x00DF, 0x00D8, 0x00F8, 0x0141, 0x0142]
        return text.decomposedStringWithCompatibilityMapping.unicodeScalars.contains { scalar in
            !scalar.isASCII
                && (scalar.properties.isAlphabetic || scalar.properties.numericType != nil)
                && !(0x0300...0x036F).contains(scalar.value)
                && !handled.contains(scalar.value)
        }
    }

    /// `normalize`, except that letters and digits of every script stay (lowercased), so text in another
    /// script gets words of its own. The steps are `normalize`'s: decompose, drop accents, ł to l, ø to o,
    /// ß to ss, "&" to " and ", drop apostrophes; every other run of characters is one space.
    static func normalizeKeepingLetters(_ text: String) -> String {
        var out = ""
        var pendingSpace = false

        func emit(_ scalar: Unicode.Scalar) {
            if pendingSpace, !out.isEmpty { out.append(" ") }
            pendingSpace = false
            out.unicodeScalars.append(scalar)
        }

        func classify(_ scalar: Unicode.Scalar) {
            switch scalar {
            case "&":
                pendingSpace = true
                for letter: Unicode.Scalar in ["a", "n", "d"] { emit(letter) }
                pendingSpace = true
            case "'", "\u{2018}", "\u{2019}":
                break
            default:
                if keepsInWord(scalar) { emit(scalar) } else { pendingSpace = true }
            }
        }

        for scalar in text.decomposedStringWithCompatibilityMapping.unicodeScalars {
            switch scalar.value {
            case 0x0300...0x036F:
                continue
            case 0x0141, 0x0142:
                classify("l")
            case 0x00D8, 0x00F8:
                classify("o")
            case 0x00DF:
                classify("s")
                classify("s")
            default:
                for lowered in scalar.properties.lowercaseMapping.unicodeScalars { classify(lowered) }
            }
        }
        return out
    }

    /// A letter, a digit, or a mark that belongs to the letter before it (a vowel sign).
    private static func keepsInWord(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.properties.isAlphabetic || scalar.properties.numericType != nil { return true }
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: return true
        default: return false
        }
    }
}
