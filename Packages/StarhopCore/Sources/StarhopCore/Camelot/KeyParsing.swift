extension Camelot {
    private static let letterPitchClasses: [Unicode.Scalar: Int] = ["c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11]

    /// Reads a key typed in any common notation (the web's `parseKey`): "8A", "08B", "1m", "1d", "Am",
    /// "A minor", "F#m", "Gb", "G flat", "Ebmaj", "B♭m", and German suffixes like "cis moll" or "fis dur".
    /// Like the web, it doesn't read the German "Es" or "As", or "H" for B.
    ///
    /// A port of the web's three regexes, matched by hand on Unicode scalars with JavaScript's whitespace,
    /// in the same order: Camelot (one leading zero allowed), then Open Key, then a note name.
    public static func parseKey(_ input: String) -> MusicalKey? {
        // input.trim().toLowerCase().replace(/♯/g, '#').replace(/♭/g, 'b')
        let s: JSText.Scalars = JSText.trim(input.scalars).flatMap { scalar -> [Unicode.Scalar] in
            scalar.properties.lowercaseMapping.unicodeScalars.map { lowered in
                switch lowered {
                case "♯": "#"
                case "♭": "b"
                default: lowered
                }
            }
        }

        // /^0?(1[0-2]|[1-9])\s*([ab])$/
        for start in (s.first == "0" ? [1, 0] : [0]) {
            if let (number, letter) = numberThenLetter(s, from: start, letters: ["a", "b"]) {
                return fromCamelot(CamelotKey(number: number, letter: letter == "b" ? .b : .a))
            }
        }

        // /^(1[0-2]|[1-9])\s*([dm])$/
        if let (openKey, letter) = numberThenLetter(s, from: 0, letters: ["d", "m"]) {
            return fromCamelot(CamelotKey(number: (openKey + 6) % 12 + 1, letter: letter == "d" ? .b : .a))
        }

        // /^([a-g])\s*(#|b|sharp|flat|is|es)?\s*(m|min|minor|maj|major|dur|moll)?$/ on s.replace(/\s+/g, ' ')
        let t = JSText.collapseWhitespace(s)
        guard let first = t.first, var pitchClass = letterPitchClasses[first] else { return nil }
        var i = JSText.skipWhitespace(t, from: 1)
        // The accidentals start with different characters, and none with a quality's "m" or "d", so the
        // first one that fits is the only parse the regex could find.
        for accidental in ["#", "b", "sharp", "flat", "is", "es"] where JSText.hasToken(accidental, in: t, at: i, ignoringCase: false) {
            pitchClass += ["#", "sharp", "is"].contains(accidental) ? 1 : -1
            i += accidental.unicodeScalars.count
            break
        }
        i = JSText.skipWhitespace(t, from: i)
        var minor = false
        if i < t.count {
            let rest = Array(t[i...]).string
            guard ["m", "min", "minor", "maj", "major", "dur", "moll"].contains(rest) else { return nil }
            minor = ["m", "min", "minor", "moll"].contains(rest)
        }
        return MusicalKey(tonic: pitchClass, mode: minor ? .minor : .major)
    }

    /// `(1[0-2]|[1-9])\s*([letters])$` from `start`, trying the two-digit alternative first as the regex does.
    private static func numberThenLetter(
        _ s: JSText.Scalars, from start: Int, letters: Set<Unicode.Scalar>
    ) -> (Int, Unicode.Scalar)? {
        var candidates: [(value: Int, end: Int)] = []
        if start + 1 < s.count, s[start] == "1", ("0"..."2").contains(s[start + 1]) {
            candidates.append((10 + Int(s[start + 1].value - 48), start + 2))
        }
        if start < s.count, ("1"..."9").contains(s[start]) {
            candidates.append((Int(s[start].value - 48), start + 1))
        }
        for candidate in candidates {
            let i = JSText.skipWhitespace(s, from: candidate.end)
            if i == s.count - 1, letters.contains(s[i]) {
                return (candidate.value, s[i])
            }
        }
        return nil
    }
}
