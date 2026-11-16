/// JavaScript's text rules, for the code ported from the web's regex-based TypeScript.
///
/// The web prototype leans on JavaScript regexes, and Swift's `Regex` differs from them in ways that change
/// results: it matches grapheme clusters by default, its `\s` and `\w` are Unicode-wide, `.` excludes more
/// newline characters, and it has no `\p{Extended_Pictographic}`. So the ports work on arrays of Unicode
/// scalars with small hand-written matchers, and this file pins down the JavaScript definitions they use.
/// Indices are scalar offsets; JavaScript counts UTF-16 units, which only differs for characters outside
/// the Basic Multilingual Plane, and none of the patterns can split one of those.
enum JSText {
    typealias Scalars = [Unicode.Scalar]

    /// JavaScript's `\s`, which `String.prototype.trim` also strips. Generated from V8 (Node 26):
    /// it includes U+FEFF but, unlike Swift's `Character.isWhitespace`, not U+0085.
    static func isWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            true
        default:
            false
        }
    }

    /// What `.` refuses without the `s` flag.
    static func isLineTerminator(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0A, 0x0D, 0x2028, 0x2029: true
        default: false
        }
    }

    /// `\w` (and so `\b`) without the `u` flag: ASCII letters, digits and underscore only.
    static func isWordCharacter(_ scalar: Unicode.Scalar) -> Bool {
        isASCIIDigit(scalar) || isASCIILetter(scalar) || scalar == "_"
    }

    /// `\d`, which is ASCII-only in JavaScript even with the `u` flag.
    static func isASCIIDigit(_ scalar: Unicode.Scalar) -> Bool {
        ("0"..."9").contains(scalar)
    }

    static func isASCIILetter(_ scalar: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar)
    }

    /// Case folding as the `i` flag does it without `u`: ASCII letters only (a non-ASCII character never
    /// matches an ASCII one, so the Kelvin sign is not a "k").
    static func foldedASCII(_ scalar: Unicode.Scalar) -> Unicode.Scalar {
        ("A"..."Z").contains(scalar) ? Unicode.Scalar(scalar.value + 32)! : scalar
    }

    /// True when `token` (ASCII-case-insensitively, or exactly for non-ASCII) starts at `index`.
    static func hasToken(_ token: String, in text: Scalars, at index: Int, ignoringCase: Bool = true) -> Bool {
        var i = index
        for expected in token.unicodeScalars {
            guard i < text.count else { return false }
            let actual = text[i]
            let same = ignoringCase ? foldedASCII(actual) == foldedASCII(expected) : actual == expected
            guard same else { return false }
            i += 1
        }
        return true
    }

    /// The index after the run of whitespace starting at `index`.
    static func skipWhitespace(_ text: Scalars, from index: Int) -> Int {
        var i = index
        while i < text.count, isWhitespace(text[i]) {
            i += 1
        }
        return i
    }

    /// `String.prototype.trim`.
    static func trim(_ text: Scalars) -> Scalars {
        var start = 0
        var end = text.count
        while start < end, isWhitespace(text[start]) {
            start += 1
        }
        while end > start, isWhitespace(text[end - 1]) {
            end -= 1
        }
        return Array(text[start..<end])
    }

    /// `.replace(/\s+/g, ' ')`.
    static func collapseWhitespace(_ text: Scalars) -> Scalars {
        var out: Scalars = []
        out.reserveCapacity(text.count)
        var inRun = false
        for scalar in text {
            if isWhitespace(scalar) {
                if !inRun {
                    out.append(" ")
                }
                inRun = true
            } else {
                out.append(scalar)
                inRun = false
            }
        }
        return out
    }

    static func containsWhitespace(_ text: Scalars) -> Bool {
        text.contains(where: isWhitespace)
    }

    /// JavaScript's `length`: UTF-16 code units, so an emoji outside the BMP counts as 2.
    static func utf16Length(_ text: Scalars) -> Int {
        text.reduce(0) { $0 + UTF16.width($1) }
    }

    /// `String.prototype.split` with a regex that can't match the empty string. `matchEnd(q)` returns where
    /// a separator starting exactly at `q` ends, or nil. Like JavaScript, a leading or trailing separator
    /// leaves an empty piece, and the scan never tries a match at the very end of the text.
    static func split(_ text: Scalars, matchEnd: (Int) -> Int?) -> [Scalars] {
        var pieces: [Scalars] = []
        var pieceStart = 0
        var q = 0
        while q < text.count {
            if let end = matchEnd(q), end > q {
                pieces.append(Array(text[pieceStart..<q]))
                pieceStart = end
                q = end
            } else {
                q += 1
            }
        }
        pieces.append(Array(text[pieceStart..<text.count]))
        return pieces
    }

    /// True when a match starts at any index (`RegExp.prototype.test` without the `g` flag).
    static func test(_ text: Scalars, matchEnd: (Int) -> Int?) -> Bool {
        text.indices.contains { matchEnd($0) != nil }
    }

    /// `\p{Extended_Pictographic}` as V8 has it (Unicode 17, ICU 78.3), which Swift's `Regex` doesn't support.
    static func isExtendedPictographic(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        var low = 0
        var high = extendedPictographic.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let range = extendedPictographic[mid]
            if value < range.lowerBound {
                high = mid - 1
            } else if value > range.upperBound {
                low = mid + 1
            } else {
                return true
            }
        }
        return false
    }

    /// Generated from V8 by testing every code point against `/^\p{Extended_Pictographic}$/u`.
    private static let extendedPictographic: [ClosedRange<UInt32>] = [
        0x00A9...0x00A9, 0x00AE...0x00AE, 0x203C...0x203C, 0x2049...0x2049, 0x2122...0x2122, 0x2139...0x2139,
        0x2194...0x2199, 0x21A9...0x21AA, 0x231A...0x231B, 0x2328...0x2328, 0x23CF...0x23CF, 0x23E9...0x23F3,
        0x23F8...0x23FA, 0x24C2...0x24C2, 0x25AA...0x25AB, 0x25B6...0x25B6, 0x25C0...0x25C0, 0x25FB...0x25FE,
        0x2600...0x2604, 0x260E...0x260E, 0x2611...0x2611, 0x2614...0x2615, 0x2618...0x2618, 0x261D...0x261D,
        0x2620...0x2620, 0x2622...0x2623, 0x2626...0x2626, 0x262A...0x262A, 0x262E...0x262F, 0x2638...0x263A,
        0x2640...0x2640, 0x2642...0x2642, 0x2648...0x2653, 0x265F...0x2660, 0x2663...0x2663, 0x2665...0x2666,
        0x2668...0x2668, 0x267B...0x267B, 0x267E...0x267F, 0x2692...0x2697, 0x2699...0x2699, 0x269B...0x269C,
        0x26A0...0x26A1, 0x26A7...0x26A7, 0x26AA...0x26AB, 0x26B0...0x26B1, 0x26BD...0x26BE, 0x26C4...0x26C5,
        0x26C8...0x26C8, 0x26CE...0x26CF, 0x26D1...0x26D1, 0x26D3...0x26D4, 0x26E9...0x26EA, 0x26F0...0x26F5,
        0x26F7...0x26FA, 0x26FD...0x26FD, 0x2702...0x2702, 0x2705...0x2705, 0x2708...0x270D, 0x270F...0x270F,
        0x2712...0x2712, 0x2714...0x2714, 0x2716...0x2716, 0x271D...0x271D, 0x2721...0x2721, 0x2728...0x2728,
        0x2733...0x2734, 0x2744...0x2744, 0x2747...0x2747, 0x274C...0x274C, 0x274E...0x274E, 0x2753...0x2755,
        0x2757...0x2757, 0x2763...0x2764, 0x2795...0x2797, 0x27A1...0x27A1, 0x27B0...0x27B0, 0x27BF...0x27BF,
        0x2934...0x2935, 0x2B05...0x2B07, 0x2B1B...0x2B1C, 0x2B50...0x2B50, 0x2B55...0x2B55, 0x3030...0x3030,
        0x303D...0x303D, 0x3297...0x3297, 0x3299...0x3299, 0x1F004...0x1F004, 0x1F02C...0x1F02F,
        0x1F094...0x1F09F, 0x1F0AF...0x1F0B0, 0x1F0C0...0x1F0C0, 0x1F0CF...0x1F0D0, 0x1F0F6...0x1F0FF,
        0x1F170...0x1F171, 0x1F17E...0x1F17F, 0x1F18E...0x1F18E, 0x1F191...0x1F19A, 0x1F1AE...0x1F1E5,
        0x1F201...0x1F20F, 0x1F21A...0x1F21A, 0x1F22F...0x1F22F, 0x1F232...0x1F23A, 0x1F23C...0x1F23F,
        0x1F249...0x1F25F, 0x1F266...0x1F321, 0x1F324...0x1F393, 0x1F396...0x1F397, 0x1F399...0x1F39B,
        0x1F39E...0x1F3F0, 0x1F3F3...0x1F3F5, 0x1F3F7...0x1F3FA, 0x1F400...0x1F4FD, 0x1F4FF...0x1F53D,
        0x1F549...0x1F54E, 0x1F550...0x1F567, 0x1F56F...0x1F570, 0x1F573...0x1F57A, 0x1F587...0x1F587,
        0x1F58A...0x1F58D, 0x1F590...0x1F590, 0x1F595...0x1F596, 0x1F5A4...0x1F5A5, 0x1F5A8...0x1F5A8,
        0x1F5B1...0x1F5B2, 0x1F5BC...0x1F5BC, 0x1F5C2...0x1F5C4, 0x1F5D1...0x1F5D3, 0x1F5DC...0x1F5DE,
        0x1F5E1...0x1F5E1, 0x1F5E3...0x1F5E3, 0x1F5E8...0x1F5E8, 0x1F5EF...0x1F5EF, 0x1F5F3...0x1F5F3,
        0x1F5FA...0x1F64F, 0x1F680...0x1F6C5, 0x1F6CB...0x1F6D2, 0x1F6D5...0x1F6E5, 0x1F6E9...0x1F6E9,
        0x1F6EB...0x1F6F0, 0x1F6F3...0x1F6FF, 0x1F7DA...0x1F7FF, 0x1F80C...0x1F80F, 0x1F848...0x1F84F,
        0x1F85A...0x1F85F, 0x1F888...0x1F88F, 0x1F8AE...0x1F8AF, 0x1F8BC...0x1F8BF, 0x1F8C2...0x1F8CF,
        0x1F8D9...0x1F8FF, 0x1F90C...0x1F93A, 0x1F93C...0x1F945, 0x1F947...0x1F9FF, 0x1FA58...0x1FA5F,
        0x1FA6E...0x1FAFF, 0x1FC00...0x1FFFD,
    ]
}

extension Array where Element == Unicode.Scalar {
    /// The scalars as a String, without any normalization.
    var string: String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: self)
        return String(view)
    }
}

extension String {
    /// The string's Unicode scalars, the unit the JavaScript ports work in.
    var scalars: [Unicode.Scalar] {
        Array(unicodeScalars)
    }
}
