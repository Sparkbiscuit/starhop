/// The notes parser's regexes (`web/src/lib/notes-parser.ts`), each matched by hand on Unicode scalars
/// with JavaScript's semantics (see `JSText`). Every function quotes the regex it stands for. Where a regex
/// could backtrack, the comment says why the greedy choice is the only one that can succeed, or the code
/// backtracks the way the regex engine would.
enum NotePatterns {
    typealias Scalars = JSText.Scalars

    static let fire: Unicode.Scalar = "\u{1F525}"
    static let placeholderOpen: Unicode.Scalar = "\u{27E6}"  // ⟦
    static let placeholderClose: Unicode.Scalar = "\u{27E7}"  // ⟧

    static func isDash(_ scalar: Unicode.Scalar) -> Bool {
        scalar == "-" || scalar == "\u{2013}" || scalar == "\u{2014}"
    }

    // MARK: - Arrows

    /// `(?:->|=>|→|»|>)` at `index`: its length, or nil.
    static func arrowLength(_ text: Scalars, at index: Int) -> Int? {
        guard index < text.count else { return nil }
        let next = index + 1 < text.count ? text[index + 1] : nil
        switch text[index] {
        case "-", "=": return next == ">" ? 2 : nil
        case "\u{2192}", "\u{00BB}", ">": return 1  // → » >
        default: return nil
        }
    }

    /// `ARROWS = /\s*(?:->|=>|→|»|>)\s*/` starting exactly at `q`: where it ends. Whitespace can't be an
    /// arrow, so the greedy `\s*` is the only way the arrow can follow.
    static func arrowSeparatorEnd(_ text: Scalars, at q: Int) -> Int? {
        let r = JSText.skipWhitespace(text, from: q)
        guard let length = arrowLength(text, at: r) else { return nil }
        return JSText.skipWhitespace(text, from: r + length)
    }

    /// `/^\s*(?:->|=>|→|»|>)/`: a line that carries on from the line before.
    static func startsWithArrow(_ text: Scalars) -> Bool {
        arrowLength(text, at: JSText.skipWhitespace(text, from: 0)) != nil
    }

    /// `ARROWS.test(text)`.
    static func containsArrow(_ text: Scalars) -> Bool {
        JSText.test(text) { arrowSeparatorEnd(text, at: $0) }
    }

    // MARK: - Mashups

    /// Ends of `(?:x|vs\.?|versus|×)` at `r`, case-insensitively, in the order the regex tries them. Only
    /// one alternative can start at a given place; `vs\.?` offers "vs." before "vs".
    private static func mashupWordEnds(_ text: Scalars, at r: Int) -> [Int] {
        guard r < text.count else { return [] }
        if JSText.foldedASCII(text[r]) == "x" || text[r] == "\u{00D7}" {
            return [r + 1]
        }
        if JSText.hasToken("vs", in: text, at: r) {
            return r + 2 < text.count && text[r + 2] == "." ? [r + 3, r + 2] : [r + 2]
        }
        if JSText.hasToken("versus", in: text, at: r) {
            return [r + 6]
        }
        return []
    }

    /// `MASHUP = /\s+(?:x|vs\.?|versus|×)\s+|\s*\/\s*|\s+\+\s+/i` starting exactly at `q`: where it ends.
    static func mashupSeparatorEnd(_ text: Scalars, at q: Int) -> Int? {
        let r = JSText.skipWhitespace(text, from: q)
        if r > q {
            for wordEnd in mashupWordEnds(text, at: r) {
                let end = JSText.skipWhitespace(text, from: wordEnd)
                if end > wordEnd {
                    return end
                }
            }
        }
        if r < text.count, text[r] == "/" {
            return JSText.skipWhitespace(text, from: r + 1)
        }
        if r > q, r < text.count, text[r] == "+" {
            let end = JSText.skipWhitespace(text, from: r + 1)
            if end > r + 1 {
                return end
            }
        }
        return nil
    }

    /// `text` up to the first mashup separator ("x", "vs", "+", " / "): what comes after one is another song's.
    /// A slash inside a word ("AC/DC") isn't one.
    static func stoppingAtMashupSeparator(_ text: Scalars) -> Scalars {
        for i in text.indices {
            guard let end = mashupSeparatorEnd(text, at: i) else { continue }
            let r = JSText.skipWhitespace(text, from: i)
            let bareSlash = r < text.count && text[r] == "/" && r == i && i > 0 && !JSText.isWhitespace(text[i - 1]) && end == i + 1
            if bareSlash { continue }
            return Array(text[..<i])
        }
        return text
    }

    /// `MASHUP.test(text)`.
    static func containsMashup(_ text: Scalars) -> Bool {
        JSText.test(text) { mashupSeparatorEnd(text, at: $0) }
    }

    /// `/\s(?:x|vs\.?|versus|×)\s|\s\+\s/i.test(text)`: a mashup word with single spaces around it.
    static func containsSpacedMashupWord(_ text: Scalars) -> Bool {
        for q in text.indices where JSText.isWhitespace(text[q]) {
            for wordEnd in mashupWordEnds(text, at: q + 1) where wordEnd < text.count && JSText.isWhitespace(text[wordEnd]) {
                return true
            }
            if q + 2 < text.count, text[q + 1] == "+", JSText.isWhitespace(text[q + 2]) {
                return true
            }
        }
        return false
    }

    /// `/\S\/\S/.test(text)`: a slash with no space on either side, as in "AC/DC".
    static func containsBareSlash(_ text: Scalars) -> Bool {
        text.indices.contains { i in
            text[i] == "/" && i > 0 && i + 1 < text.count
                && !JSText.isWhitespace(text[i - 1]) && !JSText.isWhitespace(text[i + 1])
        }
    }

    // MARK: - Lines

    /// `text.split(/\r?\n/)`, on scalars: Swift's `String` treats "\r\n" as one character, so splitting
    /// characters on "\n" would miss Windows line endings.
    static func splitLines(_ text: Scalars) -> [Scalars] {
        var lines: [Scalars] = []
        var current: Scalars = []
        for scalar in text {
            if scalar == "\n" {
                if current.last == "\r" {
                    current.removeLast()
                }
                lines.append(current)
                current = []
            } else {
                current.append(scalar)
            }
        }
        lines.append(current)
        return lines
    }

    /// `BULLET = /^\s*(?:[-*•–—]|\d+[.)])\s+/`: where a list marker ends, or nil. Digits can't be a `.` or
    /// `)`, so the greedy `\d+` is the only way through.
    static func bulletEnd(_ text: Scalars) -> Int? {
        let i = JSText.skipWhitespace(text, from: 0)
        guard i < text.count else { return nil }
        var j: Int
        switch text[i] {
        case "-", "*", "\u{2022}", "\u{2013}", "\u{2014}":
            j = i + 1
        case "0"..."9":
            j = i
            while j < text.count, JSText.isASCIIDigit(text[j]) {
                j += 1
            }
            guard j < text.count, text[j] == "." || text[j] == ")" else { return nil }
            j += 1
        default:
            return nil
        }
        let end = JSText.skipWhitespace(text, from: j)
        return end > j ? end : nil
    }

    // MARK: - Pieces of a segment

    /// `line.replace(/\(([^)]*)\)?/g, ...)`: each "(...)" (closed or running to the end of the line)
    /// becomes " ⟦n⟧ ", with its inner text stored at `parens[n]`. `[^)]*` takes "(" too, so "(a (b) c)"
    /// stores "a (b" and leaves " c)".
    static func protectParentheses(_ line: Scalars, into parens: inout [Scalars]) -> Scalars {
        var out: Scalars = []
        var i = 0
        while i < line.count {
            guard line[i] == "(" else {
                out.append(line[i])
                i += 1
                continue
            }
            var j = i + 1
            while j < line.count, line[j] != ")" {
                j += 1
            }
            parens.append(Array(line[(i + 1)..<j]))
            if j < line.count {
                j += 1
            }
            out.append(contentsOf: " \u{27E6}\(parens.count - 1)\u{27E7} ".unicodeScalars)
            i = j
        }
        return out
    }

    /// `seg.replace(/⟦(\d+)⟧/g, ...)`: calls `body` with each placeholder's number (nil if it doesn't fit an
    /// Int), the text before it and the text after it, in order, and puts a space in its place, unless `body`
    /// answers true: the placeholder then stays, for `restorePlaceholders` to write back once the segment is
    /// split. (The web has no such answer: every parenthetical is a note there.)
    static func replacePlaceholders(_ text: Scalars, _ body: (Int?, Scalars, Scalars) -> Bool) -> Scalars {
        var out: Scalars = []
        var q = 0
        while q < text.count {
            if text[q] == placeholderOpen {
                var j = q + 1
                while j < text.count, JSText.isASCIIDigit(text[j]) {
                    j += 1
                }
                if j > q + 1, j < text.count, text[j] == placeholderClose {
                    if body(Int(Array(text[(q + 1)..<j]).string), Array(text[..<q]), Array(text[(j + 1)...])) {
                        out.append(contentsOf: text[q...j])
                    } else {
                        out.append(" ")
                    }
                    q = j + 1
                    continue
                }
            }
            out.append(text[q])
            q += 1
        }
        return out
    }

    /// Writes each placeholder back as "(inner)", for a parenthetical that is part of a title. A placeholder
    /// with no stored text stays as it is.
    static func restorePlaceholders(_ text: Scalars, from parens: [Scalars]) -> Scalars {
        var out: Scalars = []
        var q = 0
        while q < text.count {
            if text[q] == placeholderOpen {
                var j = q + 1
                while j < text.count, JSText.isASCIIDigit(text[j]) {
                    j += 1
                }
                if j > q + 1, j < text.count, text[j] == placeholderClose,
                   let index = Int(Array(text[(q + 1)..<j]).string), parens.indices.contains(index) {
                    out.append("(")
                    out.append(contentsOf: parens[index])
                    out.append(")")
                    q = j + 1
                    continue
                }
            }
            out.append(text[q])
            q += 1
        }
        return out
    }

    // MARK: - Version parentheticals

    /// The words of a song's version: "Remix", "Extended Mix", "Radio Edit", "Dub", "VIP", "Live", and the like.
    private static let versionWords: Set<String> = [
        "remix", "mix", "extended", "edit", "radio", "club", "dub", "vip", "rework", "re-work", "bootleg", "original",
        "instrumental", "acapella", "version", "live", "remaster", "remastered", "reprise", "megamix", "mashup", "mash-up",
        "flip", "refix", "re-edit", "reedit", "cover",
    ]
    /// The version words that credit someone's work, so a name may come before them: "Mira Vale Remix".
    private static let creditWords: Set<String> = [
        "remix", "edit", "mix", "rework", "re-work", "bootleg", "dub", "flip", "refix", "vip", "re-edit", "reedit",
    ]
    private static let featuringWords: Set<String> = ["feat", "ft", "featuring"]
    /// The most words of a remixer's name taken before "Remix".
    private static let longestCreditedName = 5

    /// Whether the text inside a parenthetical names the song's version rather than noting how it was mixed:
    /// only version words ("Remix", "Extended Mix", "Radio Edit", "Dub", "VIP", "Original Mix", "Instrumental",
    /// "A Cappella", "Version", "Live", "2011 Remaster"), any case; with a remixer's name before the words
    /// that credit a remix ("Mira Vale Remix", "Odd Harbour Edit"); and "feat." or "ft." with names after it,
    /// alone or after those words ("Radio Edit feat. Mira Vale"). Anything else is a note. The web has no
    /// such distinction: every parenthetical is a note there.
    static func isVersionParenthetical(_ inner: Scalars) -> Bool {
        // A release credit is written in Title Case; a lowercase parenthetical is a DJ's note ("smooth mix",
        // "long mix", "live", "cover"). The check is on the words as typed, before they're lowercased below.
        guard readsLikeCredit(inner) else { return false }
        // Each word without the punctuation around it ("feat." and "Mira," are words); a "?" stays, so a
        // question isn't a version.
        let edge: Set<Character> = [".", ",", ";", ":", "!", "&", "+", "/"]
        var words = inner.string.lowercased().split(whereSeparator: { $0.isWhitespace }).map { word -> String in
            var characters = Substring(word)
            while let first = characters.first, edge.contains(first) { characters = characters.dropFirst() }
            while let last = characters.last, edge.contains(last) { characters = characters.dropLast() }
            return String(characters)
        }.filter { !$0.isEmpty }
        // "a cappella" is one word.
        if let a = words.firstIndex(of: "a"), a + 1 < words.count, words[a + 1] == "cappella" {
            words.replaceSubrange(a...(a + 1), with: ["acappella"])
        }
        words = words.map { $0 == "cappella" ? "acappella" : $0 }
        // feat. and the names after it.
        if let feat = words.firstIndex(where: featuringWords.contains) {
            guard feat + 1 < words.count else { return false }
            return feat == 0 || isVersionPhrase(Array(words[..<feat]))
        }
        return isVersionPhrase(words)
    }

    /// The words that may stay lowercase in a credit: "feat." and its forms, and "and".
    private static let lowercaseCreditWords: Set<String> = ["feat", "ft", "featuring", "and"]

    /// Whether every word starts with a capital or a digit (a year, "VIP"), apart from "feat." and "and".
    private static func readsLikeCredit(_ inner: Scalars) -> Bool {
        let edge: Set<Character> = [".", ",", ";", ":", "!", "&", "+", "/", "-"]
        for word in inner.string.split(whereSeparator: { $0.isWhitespace }) {
            let trimmed = word.drop(while: { edge.contains($0) })
            guard let first = trimmed.first else { continue }
            var bare = Substring(trimmed.lowercased())
            while let last = bare.last, edge.contains(last) { bare = bare.dropLast() }
            if lowercaseCreditWords.contains(String(bare)) { continue }
            if first.isLowercase { return false }
        }
        return true
    }

    /// The small words a Title Case title keeps lowercase.
    private static let titleConnectors: Set<String> = [
        "x", "vs", "vs.", "and", "of", "the", "a", "an", "in", "on", "to", "for", "with", "at", "or", "feat", "feat.", "ft", "ft.",
    ]

    /// Whether the text inside a parenthetical reads like a song's own name: it starts with a capital or a
    /// digit and every other word is capitalised or a small connector ("Hear Me Tonight", "Night Bus x
    /// Odd Harbour / Edit"). "so good" and "long blend" don't; they're notes.
    static func readsLikeTitle(_ inner: Scalars) -> Bool {
        let words = inner.string.split(whereSeparator: { $0.isWhitespace })
        guard let first = words.first?.first, !first.isLowercase else { return false }
        for word in words.dropFirst() {
            guard let c = word.first, c.isLowercase else { continue }
            if !titleConnectors.contains(word.lowercased()) { return false }
        }
        return true
    }

    private static func isVersionPhrase(_ words: [String]) -> Bool {
        func isYear(_ word: String) -> Bool {
            word.count == 4 && word.allSatisfy(\.isASCII) && word.allSatisfy(\.isNumber)
        }
        let isVersion: (String) -> Bool = { versionWords.contains($0) || $0 == "acappella" }
        guard let first = words.firstIndex(where: isVersion) else { return false }
        let run = words[first...]
        guard run.allSatisfy({ isVersion($0) || isYear($0) }) else { return false }
        let before = words[..<first]
        // Nothing before the words, or a year ("2011 Remaster"), or a name before a credit.
        if before.allSatisfy(isYear) { return true }
        return before.count <= longestCreditedName && run.contains(where: creditWords.contains)
    }

    // MARK: - The mashup marker

    /// Where a trailing "mashup" (or "mash-up") starts in `text`, when it's the last word, it's all lowercase and
    /// another word comes before it: "Lantern Road mashup" is the song "Lantern Road", played as a mashup. Nil
    /// otherwise, so a song called just "Mashup", "Lantern Roadmashup" or "The Mashup" (a capital means the
    /// word is part of a title) is a name. The web has no marker.
    static func trailingMashupMarker(_ text: Scalars) -> Int? {
        var end = text.count
        while end > 0, JSText.isWhitespace(text[end - 1]) {
            end -= 1
        }
        for word in ["mashup", "mash-up"] {
            let start = end - word.unicodeScalars.count
            guard start > 0, JSText.hasToken(word, in: text, at: start, ignoringCase: false), JSText.isWhitespace(text[start - 1]),
                  !JSText.trim(Array(text[..<start])).isEmpty else { continue }
            return start
        }
        return nil
    }

    /// Whether `text` is just the lowercase marker word, with nothing else.
    static func isBareMashupMarker(_ text: Scalars) -> Bool {
        let s = JSText.trim(text).string
        return s == "mashup" || s == "mash-up"
    }

    /// `KEY_HINT = /\bin\s+([a-g](?:\s?(?:flat|sharp|b|#|♭|♯))?(?:\s?(?:m|min|minor|maj|major))?)\s*$/i`:
    /// the first place it matches, as the start of "in" and the range of the captured key.
    ///
    /// The accidentals start with different characters, the qualities all start with "m", and none is
    /// whitespace, so at most one parse fits; the qualities are tried in the regex's order against the end.
    static func keyHint(_ text: Scalars) -> (start: Int, key: Range<Int>)? {
        let accidentals = ["flat", "sharp", "b", "#", "\u{266D}", "\u{266F}"]
        let qualities = ["m", "min", "minor", "maj", "major"]
        let n = text.count
        func onlyWhitespace(from i: Int) -> Bool {
            JSText.skipWhitespace(text, from: i) == n
        }
        for i in text.indices {
            guard JSText.hasToken("in", in: text, at: i) else { continue }
            if i > 0, JSText.isWordCharacter(text[i - 1]) { continue }
            let afterIn = i + 2
            guard afterIn < n, JSText.isWhitespace(text[afterIn]) else { continue }
            let letter = JSText.skipWhitespace(text, from: afterIn)
            guard letter < n, ("a"..."g").contains(JSText.foldedASCII(text[letter])) else { continue }
            var k = letter + 1
            // (?:\s?(?:flat|sharp|b|#|♭|♯))? with the greedy \s? tried first.
            let spaced = k < n && JSText.isWhitespace(text[k]) ? [k + 1, k] : [k]
            accidental: for start in spaced {
                for token in accidentals where JSText.hasToken(token, in: text, at: start) {
                    k = start + token.unicodeScalars.count
                    break accidental
                }
            }
            // (?:\s?(?:m|min|minor|maj|major))? then \s*$.
            var end: Int?
            let qualityStarts = k < n && JSText.isWhitespace(text[k]) ? [k + 1, k] : [k]
            quality: for start in qualityStarts {
                for token in qualities where JSText.hasToken(token, in: text, at: start) {
                    let tokenEnd = start + token.unicodeScalars.count
                    if onlyWhitespace(from: tokenEnd) {
                        end = tokenEnd
                        break quality
                    }
                }
            }
            if end == nil, onlyWhitespace(from: k) {
                end = k
            }
            if let end {
                return (i, letter..<end)
            }
        }
        return nil
    }

    /// The web's `prettyKeyText`: "Gflat" becomes "G♭" and "f#m" "F♯m", keeping the spelling the DJ chose.
    /// `/^([a-g])\s*(flat|sharp|b|#|♭|♯)?\s*(m|min|minor|maj|major)?$/i` on the trimmed text, which falls
    /// back to the trimmed text when it doesn't match. A major quality writes nothing.
    static func prettyKeyText(_ text: Scalars) -> String {
        let s = JSText.trim(text)
        guard let first = s.first, ("a"..."g").contains(JSText.foldedASCII(first)) else { return s.string }
        var i = JSText.skipWhitespace(s, from: 1)
        var accidental = ""
        for token in ["flat", "sharp", "b", "#", "\u{266D}", "\u{266F}"] where JSText.hasToken(token, in: s, at: i) {
            accidental = ["flat", "b", "\u{266D}"].contains(token) ? "\u{266D}" : "\u{266F}"
            i += token.unicodeScalars.count
            break
        }
        i = JSText.skipWhitespace(s, from: i)
        var quality = ""
        if i < s.count {
            let rest = s[i...].map(JSText.foldedASCII).string
            guard ["m", "min", "minor", "maj", "major"].contains(rest) else {
                return s.string
            }
            quality = ["m", "min", "minor"].contains(rest) ? "m" : ""
        }
        let letter = Unicode.Scalar(JSText.foldedASCII(first).value - 32)!
        return String(Character(letter)) + accidental + quality
    }

    // MARK: - References

    /// `/^(.+?)\s+[-–—]\s*(.+)$|^(.+?)\s*[-–—]\s+(.+)$/` on a trimmed reference: the title and artist on
    /// either side of the first dash that has a space on at least one side, untrimmed. The title is lazy,
    /// so the earliest such dash wins, and the first alternative (space before the dash) is tried in full
    /// before the second. `.` refuses line terminators, as JavaScript's does.
    static func dashHints(_ raw: Scalars) -> (title: Scalars, artist: Scalars)? {
        // Trailing version parentheses ("Title - Artist (Extended Mix)") belong to neither side: they're set
        // aside before the split so the artist hint is just the artist.
        let base = settingAsideTrailingVersions(raw)
        return base.count == raw.count ? splitAtDash(raw) : splitAtDash(base)
    }

    /// `raw` without the run of version parentheticals at its end, when something else is left.
    private static func settingAsideTrailingVersions(_ raw: Scalars) -> Scalars {
        var end = JSText.trim(raw).count
        var trimmed = JSText.trim(raw)
        while end > 0, trimmed[end - 1] == ")" {
            guard let open = trimmed[..<(end - 1)].lastIndex(of: "("),
                  !trimmed[open..<(end - 1)].contains(")"),
                  isVersionParenthetical(JSText.trim(Array(trimmed[(open + 1)..<(end - 1)]))) else { break }
            trimmed = JSText.trim(Array(trimmed[..<open]))
            end = trimmed.count
        }
        return end > 0 && trimmed.count < JSText.trim(raw).count ? trimmed : raw
    }

    private static func splitAtDash(_ raw: Scalars) -> (title: Scalars, artist: Scalars)? {
        let n = raw.count
        guard n >= 3 else { return nil }
        /// `(.+)$` from `x`.
        func restMatches(from x: Int) -> Bool {
            x < n && !raw[x...].contains(where: JSText.isLineTerminator)
        }
        /// The greedy run of whitespace from `start` gives back one scalar at a time until `(.+)$` fits.
        func artistStart(afterDash dash: Int, minimumSpace: Int) -> Int? {
            var x = JSText.skipWhitespace(raw, from: dash + 1)
            guard x - (dash + 1) >= minimumSpace else { return nil }
            while true {
                if restMatches(from: x) { return x }
                if x - (dash + 1) <= minimumSpace { return nil }
                x -= 1
            }
        }
        for spaceBeforeDash in [true, false] {
            for k in 1..<n {
                if JSText.isLineTerminator(raw[k - 1]) { break }
                let dash = JSText.skipWhitespace(raw, from: k)
                if spaceBeforeDash, dash == k { continue }
                guard dash < n, isDash(raw[dash]) else { continue }
                if let x = artistStart(afterDash: dash, minimumSpace: spaceBeforeDash ? 0 : 1) {
                    return (Array(raw[0..<k]), Array(raw[x..<n]))
                }
            }
        }
        return nil
    }

    /// `raw.replace(/\s*[-–—]\s*/g, ' ').replace(/\s+/g, ' ').trim()`: the search text.
    static func query(_ raw: Scalars) -> Scalars {
        var out: Scalars = []
        var q = 0
        while q < raw.count {
            let r = JSText.skipWhitespace(raw, from: q)
            if r < raw.count, isDash(raw[r]) {
                out.append(" ")
                q = JSText.skipWhitespace(raw, from: r + 1)
            } else {
                out.append(raw[q])
                q += 1
            }
        }
        return JSText.trim(JSText.collapseWhitespace(out))
    }

    // MARK: - Splitting a paste into notes

    /// `/\n\s*(?:={3,}|-{3,})[^\n]*\n|\n\s*\n\s*\n+/` starting exactly at `q`: a line of === or --- (to
    /// its newline), or two or more blank lines. In the second alternative the greedy `\s*`s leave the match
    /// ending at the last newline of the whitespace run, so the next note's indentation isn't eaten.
    static func noteSeparatorEnd(_ text: Scalars, at q: Int) -> Int? {
        guard q < text.count, text[q] == "\n" else { return nil }
        let n = text.count
        let r = JSText.skipWhitespace(text, from: q + 1)
        if r < n, text[r] == "=" || text[r] == "-" {
            let rule = text[r]
            var e = r
            while e < n, text[e] == rule {
                e += 1
            }
            if e - r >= 3 {
                var f = e
                while f < n, text[f] != "\n" {
                    f += 1
                }
                if f < n {
                    return f + 1
                }
            }
        }
        let newlines = ((q + 1)..<r).filter { text[$0] == "\n" }
        if newlines.count >= 2, let last = newlines.last {
            return last + 1
        }
        return nil
    }
}
