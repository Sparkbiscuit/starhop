/// Key math on the Camelot wheel, ported from the web's `web/src/lib/camelot.ts` with its tests.
///
/// Function names follow the web's so the two read side by side. Everything returns values: the codes
/// ("8A", "1m") and note names ("B♭m") are notation, the same in every language, and anything with words
/// in it (relation names, "major", tempo labels) is the app's to write from its string catalog.
public enum Camelot {
    /// Tonic pitch class to Camelot number, major and minor (the web's `MAJOR_N` and `MINOR_N`).
    static let majorNumbers = [8, 3, 10, 5, 12, 7, 2, 9, 4, 11, 6, 1]
    static let minorNumbers = [5, 12, 7, 2, 9, 4, 11, 6, 1, 8, 3, 10]

    public static func toCamelot(_ key: MusicalKey) -> CamelotKey {
        key.mode == .major
            ? CamelotKey(number: majorNumbers[key.tonic], letter: .b)
            : CamelotKey(number: minorNumbers[key.tonic], letter: .a)
    }

    public static func fromCamelot(_ camelot: CamelotKey) -> MusicalKey {
        let table = camelot.letter == .b ? majorNumbers : minorNumbers
        // CamelotKey keeps its number in 1...12, and each table holds every number once.
        let tonic = table.firstIndex(of: camelot.number) ?? 0
        return MusicalKey(tonic: tonic, mode: camelot.letter.mode)
    }

    // MARK: - Names

    private static let majorSpellings: [(KeySpelling.Letter, KeySpelling.Accidental)] = [
        (.c, .natural), (.d, .flat), (.d, .natural), (.e, .flat), (.e, .natural), (.f, .natural),
        (.f, .sharp), (.g, .natural), (.a, .flat), (.a, .natural), (.b, .flat), (.b, .natural),
    ]
    private static let minorSpellings: [(KeySpelling.Letter, KeySpelling.Accidental)] = [
        (.c, .natural), (.c, .sharp), (.d, .natural), (.e, .flat), (.e, .natural), (.f, .natural),
        (.f, .sharp), (.g, .natural), (.g, .sharp), (.a, .natural), (.b, .flat), (.b, .natural),
    ]

    /// The web's `MAJOR_NAMES` / `MINOR_NAMES` (and `musicalLong`) as values.
    public static func spelling(_ key: MusicalKey) -> KeySpelling {
        let (letter, accidental) = (key.mode == .major ? majorSpellings : minorSpellings)[key.tonic]
        return KeySpelling(letter: letter, accidental: accidental, mode: key.mode)
    }

    /// The short musical name, "C" or "B♭m" (the web's `musicalName`). The long form ("B♭ minor", the
    /// web's `musicalLong`) has words in it, so the app builds it from `spelling(_:)`.
    public static func musicalName(_ key: MusicalKey) -> String {
        spelling(key).noteName + (key.mode == .minor ? "m" : "")
    }

    /// The key in the chosen notation (the web's `formatKey`). The web shows "—" for a missing key; that's
    /// a placeholder for the app to draw, so this takes a key that exists.
    public static func formatKey(_ key: MusicalKey, notation: KeyNotation = .camelot) -> String {
        let camelot = toCamelot(key)
        switch notation {
        case .openKey: return camelot.openKeyCode
        case .musical: return musicalName(key)
        case .camelot: return camelot.code
        }
    }

    /// True only when both keys exist and are equal (the web's `sameKey`): two missing keys aren't the same.
    public static func sameKey(_ a: MusicalKey?, _ b: MusicalKey?) -> Bool {
        guard let a, let b else { return false }
        return a == b
    }

    // MARK: - Moving around the wheel

    /// Keys that mix cleanly out of `key`, best first: the same key, one step either way, the relative,
    /// two steps up, the diagonal, then seven steps (up a semitone).
    public static func compatibleKeys(_ key: MusicalKey) -> [CompatibleKey] {
        let c = toCamelot(key)
        let n = c.number
        let targets: [CamelotKey] = [
            c,
            CamelotKey(number: n % 12 + 1, letter: c.letter),
            CamelotKey(number: (n + 10) % 12 + 1, letter: c.letter),
            CamelotKey(number: n, letter: c.letter.other),
            CamelotKey(number: (n + 1) % 12 + 1, letter: c.letter),
            c.letter == .a
                ? CamelotKey(number: n % 12 + 1, letter: .b)
                : CamelotKey(number: (n + 10) % 12 + 1, letter: .a),
            CamelotKey(number: (n + 6) % 12 + 1, letter: c.letter),
        ]
        return targets.map { target in
            let other = fromCamelot(target)
            return CompatibleKey(key: other, relation: keyRelation(key, other))
        }
    }

    /// Transposes by semitones, as a tempo change without key lock does (the web's `transpose`).
    ///
    /// It rounds the way JavaScript's `Math.round` does, halves toward positive infinity (-1.5 rounds to
    /// -1, where Swift's `rounded()` gives -2), and wraps with JavaScript's remainder, so huge values land
    /// where the web's do. A NaN or infinite shift leaves the key alone; the web would produce a broken key.
    public static func transpose(_ key: MusicalKey, semitones: Double) -> MusicalKey {
        guard semitones.isFinite else { return key }
        let shifted = Double(key.tonic) + JSMath.round(semitones)
        let wrapped = (shifted.truncatingRemainder(dividingBy: 12) + 12).truncatingRemainder(dividingBy: 12)
        return MusicalKey(tonic: Int(wrapped), mode: key.mode)
    }

    /// The wheel's hue for a Camelot number, in degrees: harmonic neighbours look alike (1 teal, 6 red,
    /// 10 blue). The web's `camelotHue`, formula and all, in Doubles as JavaScript computes it, so a number
    /// off the wheel gives the same (possibly negative) angle the web would. Integer arithmetic would trap
    /// past about 3e17 and part from the web's rounding past about 3e14.
    public static func camelotHue(_ number: Int) -> Double {
        (175 - (Double(number) - 1) * 30 + 360).truncatingRemainder(dividingBy: 360)
    }
}

/// A key that mixes out of another, with how it relates (the web's `{ key, rel }`).
public struct CompatibleKey: Sendable, Hashable {
    public let key: MusicalKey
    public let relation: KeyRelation
}
