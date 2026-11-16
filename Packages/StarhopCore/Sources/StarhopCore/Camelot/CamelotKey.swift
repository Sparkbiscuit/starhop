/// A position on Mixed In Key's Camelot wheel: a number from 1 to 12 and a letter, A for minor and B for
/// major (the web's `Camelot`, `web/src/lib/camelot.ts`).
public struct CamelotKey: Sendable, Hashable, Codable {
    public enum Letter: String, Sendable, Hashable, Codable, CaseIterable {
        /// The minor ring.
        case a = "A"
        /// The major ring.
        case b = "B"

        /// The other ring: the relative key's letter.
        public var other: Letter {
            self == .a ? .b : .a
        }

        public var mode: MusicalKey.Mode {
            self == .a ? .minor : .major
        }

        public init(_ mode: MusicalKey.Mode) {
            self = mode == .minor ? .a : .b
        }
    }

    /// The hour on the wheel, 1 through 12.
    public let number: Int
    public let letter: Letter

    public static let numberRange = 1...12

    /// Wraps `number` onto the wheel, so 13 is 1 and 0 is 12. (The web leaves an out-of-range number alone
    /// and `fromCamelot` then returns a tonic of -1; wrapping keeps every value a real key.) It takes the
    /// remainder first, so `Int.min` wraps too instead of overflowing.
    public init(number: Int, letter: Letter) {
        self.number = ((number % 12 - 1) % 12 + 12) % 12 + 1
        self.letter = letter
    }

    private enum CodingKeys: String, CodingKey {
        case number
        case letter
    }

    /// Decoding is strict, as `MusicalKey`'s is: a stored number outside 1...12 is corrupt data. The
    /// synthesized decoder would skip `init(number:letter:)` and leave a key off the wheel, which
    /// `fromCamelot` would quietly read as C.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let number = try container.decode(Int.self, forKey: .number)
        guard Self.numberRange.contains(number) else {
            throw DecodingError.dataCorruptedError(
                forKey: .number, in: container, debugDescription: "A Camelot number runs from 1 to 12, not \(number)."
            )
        }
        self.init(number: number, letter: try container.decode(Letter.self, forKey: .letter))
    }

    /// "8A": the code Mixed In Key and the wheel show (the web's `camelotString`). A notation, not prose:
    /// it reads the same in every language.
    public var code: String {
        "\(number)\(letter.rawValue)"
    }

    /// Traktor's Open Key code, "1m" or "1d" (the web's `openKeyString`). 8A is 1m and 8B is 1d.
    public var openKeyCode: String {
        "\((number - 8 + 12) % 12 + 1)\(letter == .b ? "d" : "m")"
    }

    /// All 24 keys in the web's `ALL_CAMELOT` order: 1A through 12A, then 1B through 12B.
    public static let all: [CamelotKey] = (0..<24).map { i in
        CamelotKey(number: i % 12 + 1, letter: i < 12 ? .a : .b)
    }
}

/// How a key is spelled in musical notation, as the web's name tables spell it: flats except F sharp
/// everywhere, and C sharp and G sharp in minor. The app turns this into "B♭ minor" from its string
/// catalog; the package never writes the words "major" or "minor".
public struct KeySpelling: Sendable, Hashable {
    public enum Letter: String, Sendable, Hashable, CaseIterable {
        case c = "C", d = "D", e = "E", f = "F", g = "G", a = "A", b = "B"
    }

    public enum Accidental: String, Sendable, Hashable, CaseIterable {
        case natural = ""
        case flat = "♭"
        case sharp = "♯"
    }

    public let letter: Letter
    public let accidental: Accidental
    public let mode: MusicalKey.Mode

    /// The note name alone, "B♭" or "F♯": a notation symbol, the same in every language.
    public var noteName: String {
        letter.rawValue + accidental.rawValue
    }
}
