import Foundation
import Testing
@testable import StarhopCore

/// JavaScript's number text ("1.5", "1e+300", "Infinity", "NaN") as a Double.
func jsNumber(_ text: String) -> Double {
    switch text {
    case "Infinity": .infinity
    case "-Infinity": -.infinity
    case "NaN": .nan
    default: Double(text)!
    }
}

/// Bit-for-bit equality, except that NaN equals NaN.
func sameNumber(_ a: Double, _ b: Double) -> Bool {
    a.isNaN ? b.isNaN : a == b
}

/// The web test's `K`: parseKey, which must succeed.
private func key(_ text: String) throws -> MusicalKey {
    try #require(Camelot.parseKey(text), "parseKey(\(text.debugDescription))")
}

private func keyText(_ key: MusicalKey?) -> String {
    key.map { "\($0.tonic):\($0.mode.rawValue)" } ?? "nil"
}

/// camelot.test.ts, case for case.
@Suite("Camelot: the web's cases")
struct CamelotWebTests {
    @Test("Maps the wheel")
    func mapsTheWheel() throws {
        #expect(Camelot.toCamelot(try key("Am")).code == "8A")
        #expect(Camelot.toCamelot(try key("C")).code == "8B")
        #expect(Camelot.toCamelot(try key("F#m")).code == "11A")
        #expect(Camelot.toCamelot(try key("Gb")).code == "2B")
        #expect(Camelot.toCamelot(try key("G flat")).code == "2B")
        #expect(Camelot.toCamelot(try key("Ebm")).code == "2A")
        #expect(Camelot.toCamelot(try key("B")).code == "1B")
        #expect(Camelot.toCamelot(try key("C")).openKeyCode == "1d")
        #expect(Camelot.toCamelot(try key("Am")).openKeyCode == "1m")
        #expect(Camelot.formatKey(try key("8A"), notation: .musical) == "Am")
        #expect(Camelot.formatKey(try key("1m"), notation: .camelot) == "8A")
        #expect(Camelot.formatKey(try key("6d"), notation: .camelot) == "1B")
    }

    @Test("Round-trips every key")
    func roundTripsEveryKey() {
        for tonic in 0..<12 {
            for mode in [MusicalKey.Mode.major, .minor] {
                let k = MusicalKey(tonic: tonic, mode: mode)
                #expect(Camelot.fromCamelot(Camelot.toCamelot(k)) == k)
            }
        }
    }

    @Test("Names relations")
    func namesRelations() throws {
        #expect(Camelot.keyRelation(try key("8A"), try key("8A")).kind == .same)
        #expect(Camelot.keyRelation(try key("8A"), try key("9A")).kind == .up1)
        #expect(Camelot.keyRelation(try key("12A"), try key("1A")).kind == .up1)
        #expect(Camelot.keyRelation(try key("1A"), try key("12A")).kind == .down1)
        #expect(Camelot.keyRelation(try key("8A"), try key("8B")).kind == .relative)
        #expect(Camelot.keyRelation(try key("8A"), try key("10A")).kind == .boost2)
        #expect(Camelot.keyRelation(try key("8A"), try key("3A")).kind == .lift7)
        #expect(Camelot.keyRelation(try key("8A"), try key("9B")).kind == .diagonal)
        #expect(Camelot.keyRelation(try key("8B"), try key("7A")).kind == .diagonal)
        #expect(Camelot.keyRelation(try key("8A"), try key("2B")).kind == .clash)
    }

    @Test("Lists compatible keys")
    func listsCompatibleKeys() throws {
        let codes = Camelot.compatibleKeys(try key("8A")).map { Camelot.toCamelot($0.key).code }
        #expect(codes == ["8A", "9A", "7A", "8B", "10A", "9B", "3A"])
    }

    @Test("Compares tempos with double and half time")
    func comparesTempos() throws {
        // vitest's toBeCloseTo(1.61, 1) passes within 0.05.
        #expect(abs(try #require(Camelot.tempoRelation(124, 126)).pct - 1.61) < 0.05)
        #expect(try #require(Camelot.tempoRelation(128, 64)).multiplier == .double)
        #expect(try #require(Camelot.tempoRelation(87, 174)).multiplier == .half)
    }

    @Test("Transposes")
    func transposes() throws {
        #expect(Camelot.formatKey(Camelot.transpose(try key("Am"), semitones: 1), notation: .musical) == "B♭m")
    }
}

/// The TypeScript's own outputs (CamelotParityData, generated under Node) against the port.
@Suite("Camelot: parity with the web's TypeScript")
struct CamelotParityTests {
    @Test("parseKey reads and refuses exactly what the web does, whitespace and Unicode included")
    func parseKey() {
        for (input, expected) in CamelotParityData.parseKey {
            #expect(keyText(Camelot.parseKey(input)) == expected, "parseKey(\(input.debugDescription))")
        }
    }

    @Test("Every key formats in all three notations and spells the web's long names")
    func formats() throws {
        #expect(CamelotParityData.formats.count == 24)
        for (text, camelot, open, musical, long) in CamelotParityData.formats {
            let parts = text.split(separator: ":")
            let k = MusicalKey(tonic: Int(parts[0])!, mode: MusicalKey.Mode(rawValue: String(parts[1]))!)
            #expect(Camelot.formatKey(k) == camelot)
            #expect(Camelot.formatKey(k, notation: .openKey) == open)
            #expect(Camelot.formatKey(k, notation: .musical) == musical)
            #expect(Camelot.musicalName(k) == musical)
            // The app writes musicalLong from the spelling; the words are the catalog's, the notes are these.
            let spelling = Camelot.spelling(k)
            #expect("\(spelling.noteName) \(spelling.mode.rawValue)" == long)
        }
    }

    @Test("ALL_CAMELOT runs 1A to 12A, then 1B to 12B")
    func allOrder() {
        #expect(CamelotKey.all.map(\.code) == CamelotParityData.allOrder)
    }

    @Test("keyRelation matches on all 576 pairs, and carries what the web's detail text says")
    func relations() {
        let keys = CamelotKey.all.map(Camelot.fromCamelot)
        #expect(CamelotParityData.relations.count == 24)
        for (i, row) in CamelotParityData.relations.enumerated() {
            let cells = row.split(separator: " ")
            #expect(cells.count == 24)
            for (j, cell) in cells.enumerated() {
                let parts = cell.split(separator: ":", maxSplits: 2).map(String.init)
                let relation = Camelot.keyRelation(keys[i], keys[j])
                let pair = "\(CamelotKey.all[i].code) to \(CamelotKey.all[j].code)"
                #expect(relation.kind.rawValue == parts[0], "\(pair)")
                #expect(relation.score == jsNumber(parts[1]), "\(pair)")
                #expect(webDetail(relation, to: keys[j]) == parts[2].replacingOccurrences(of: "_", with: " "), "\(pair)")
            }
        }
    }

    @Test("compatibleKeys matches for every key")
    func compatibleKeys() throws {
        for (code, expected) in CamelotParityData.compatible {
            let k = try key(code)
            let actual = Camelot.compatibleKeys(k).map { "\(Camelot.toCamelot($0.key).code):\($0.relation.kind.rawValue)" }
            #expect(actual.joined(separator: " ") == expected, "\(code)")
        }
    }

    @Test("tempoRelation matches to the bit, including zero, NaN, negative and infinite tempos")
    func tempo() throws {
        for (a, b, expected) in CamelotParityData.tempo {
            let relation = Camelot.tempoRelation(a, b)
            let label = "tempoRelation(\(String(describing: a)), \(String(describing: b)))"
            if expected == "nil" {
                #expect(relation == nil, "\(label)")
                continue
            }
            let parts = expected.split(separator: "|").map(String.init)
            let r = try #require(relation, "\(label)")
            #expect(sameNumber(r.ratio, jsNumber(parts[0])), "\(label) ratio")
            #expect(sameNumber(r.pct, jsNumber(parts[1])), "\(label) pct")
            #expect(r.multiplier.rawValue == jsNumber(parts[2]), "\(label) multiplier")
            #expect(sameNumber(r.score, jsNumber(parts[3])), "\(label) score")
            #expect(webLabel(r) == parts[4], "\(label) label")
        }
    }

    @Test("compatScore matches to the bit")
    func compatScore() throws {
        #expect(CamelotParityData.compatScore.count == 192)
        for (keyA, keyB, bpmA, bpmB, expected) in CamelotParityData.compatScore {
            let a = try keyA.map(key), b = try keyB.map(key)
            #expect(
                sameNumber(Camelot.compatScore(a, b, bpmA, bpmB), jsNumber(expected)),
                "compatScore(\(String(describing: keyA)), \(String(describing: keyB)), \(String(describing: bpmA)), \(String(describing: bpmB)))"
            )
        }
    }

    @Test("keyColor gives the numbers in the web's CSS, and nil where it uses the tertiary text colour")
    func keyColor() throws {
        for (code, alpha, css) in CamelotParityData.keyColor {
            let camelot = try code.map { Camelot.toCamelot(try key($0)) }
            let color = Camelot.keyColor(camelot: camelot, alpha: alpha)
            if css == "var(--text-3)" {
                #expect(color == nil)
                continue
            }
            // "oklch(74% 0.15 175 / 1)"
            let numbers = css.dropFirst("oklch(".count).dropLast().split(whereSeparator: { " %/".contains($0) }).map { jsNumber(String($0)) }
            let c = try #require(color, "\(css)")
            #expect(numbers.count == 4)
            #expect(c.lightness == numbers[0] / 100, "\(css)")
            #expect(c.chroma == numbers[1], "\(css)")
            #expect(c.hue == numbers[2], "\(css)")
            #expect(c.alpha == numbers[3], "\(css)")
        }
    }

    @Test("camelotHue matches, numbers off the wheel included")
    func hue() {
        for (number, expected) in CamelotParityData.hue {
            #expect(Camelot.camelotHue(number) == jsNumber(expected), "camelotHue(\(number))")
        }
    }

    @Test("transpose rounds halves up and wraps huge shifts as JavaScript does")
    func transpose() throws {
        for (start, semitones, expected) in CamelotParityData.transpose {
            #expect(keyText(Camelot.transpose(try key(start), semitones: semitones)) == expected, "transpose(\(start), \(semitones))")
        }
    }

    /// The web's `detail` text, rebuilt from the relation's values the way the app will from its catalog.
    private func webDetail(_ relation: KeyRelation, to b: MusicalKey) -> String {
        switch relation.kind {
        case .same: "Same key"
        case .up1: "One step clockwise"
        case .down1: "One step anticlockwise"
        case .boost2: "Energy boost, up a whole step"
        case .drop2: "Down a whole step"
        case .lift7: "Up a semitone"
        case .drop7: "Down a semitone"
        case .relative: b.mode == .major ? "Relative major" : "Relative minor"
        case .diagonal: "Diagonal move"
        case .clash: relation.changesRing ? "Distant key" : "\(relation.wheelSteps!) on the wheel"
        case .unknown: "Key not analyzed"
        }
    }

    /// The web's `label`, rebuilt from the relation's values. printf rounds the same as toFixed here: no
    /// value in the data sits exactly on a half.
    private func webLabel(_ relation: TempoRelation) -> String {
        let sign = switch relation.direction {
        case .up: "+"
        case .down: "\u{2212}"
        case .level: "±"
        }
        let magnitude = abs(relation.pct)
        let digits = magnitude.isNaN ? "NaN" : magnitude.isInfinite ? "Infinity"
            : String(format: "%.\(relation.labelFractionDigits)f", magnitude)
        let suffix = switch relation.multiplier {
        case .single: ""
        case .double: " ×2"
        case .half: " ½"
        }
        return sign + digits + "%" + suffix
    }
}

/// Where Swift has to choose how to behave, and what the native model adds.
@Suite("Camelot: Swift semantics")
struct CamelotSwiftTests {
    @Test("A missing key is an unknown relation, scored 0.5, with no wheel steps")
    func unknownRelation() throws {
        for (a, b) in [(nil, try key("8A")), (try key("8A"), nil), (nil, nil)] as [(MusicalKey?, MusicalKey?)] {
            let relation = Camelot.keyRelation(a, b)
            #expect(relation.kind == .unknown)
            #expect(relation.score == 0.5)
            #expect(relation.wheelSteps == nil)
        }
    }

    @Test("Wheel steps run from -5 to 6, clockwise positive")
    func wheelSteps() throws {
        #expect(Camelot.keyRelation(try key("8A"), try key("9A")).wheelSteps == 1)
        #expect(Camelot.keyRelation(try key("8A"), try key("7A")).wheelSteps == -1)
        #expect(Camelot.keyRelation(try key("8A"), try key("2A")).wheelSteps == 6)
        #expect(Camelot.keyRelation(try key("8A"), try key("3A")).wheelSteps == -5)
        #expect(Camelot.keyRelation(try key("12A"), try key("1B")).wheelSteps == 1)
    }

    @Test("sameKey needs two keys: two missing keys aren't the same")
    func sameKey() throws {
        #expect(Camelot.sameKey(try key("Am"), try key("8A")))
        #expect(!Camelot.sameKey(try key("Am"), try key("C")))
        #expect(!Camelot.sameKey(nil, nil))
        #expect(!Camelot.sameKey(try key("Am"), nil))
    }

    @Test("A Camelot number off the wheel wraps onto it (the web would return tonic -1)")
    func camelotWraps() {
        #expect(CamelotKey(number: 13, letter: .a) == CamelotKey(number: 1, letter: .a))
        #expect(CamelotKey(number: 0, letter: .b).number == 12)
        #expect(CamelotKey(number: -11, letter: .b).number == 1)
        #expect(CamelotKey(number: 25, letter: .a).code == "1A")
        #expect(Camelot.fromCamelot(CamelotKey(number: 20, letter: .a)) == Camelot.fromCamelot(CamelotKey(number: 8, letter: .a)))
    }

    @Test("Int.min and Int.max wrap onto the wheel instead of overflowing")
    func camelotWrapsExtremes() {
        // Int.min is 4 more than a multiple of 12, Int.max 7 more.
        #expect(CamelotKey(number: .min, letter: .a).number == 4)
        #expect(CamelotKey(number: .max, letter: .b).number == 7)
        #expect(CamelotKey(number: -12, letter: .a).number == 12)
    }

    @Test("camelotHue matches the web on numbers far off the wheel and never traps")
    func hueExtremes() {
        // The web's own outputs (Node 26): its Doubles lose the low digits of these numbers.
        #expect(Camelot.camelotHue(.max) == -240)
        #expect(Camelot.camelotHue(.min) == 240)
        #expect(Camelot.camelotHue(3_623_285_761_769_472) == -144)
        #expect(Camelot.camelotHue(-3_104_820_160_364_544) == 216)
        #expect(Camelot.camelotHue(307_445_734_561_825_860) == -8)
    }

    @Test("Decoding a Camelot key refuses a number off the wheel, as MusicalKey refuses a bad tonic")
    func camelotDecodingIsStrict() throws {
        let decoder = JSONDecoder()
        let eightA = try decoder.decode(CamelotKey.self, from: Data(#"{"number":8,"letter":"A"}"#.utf8))
        #expect(eightA == CamelotKey(number: 8, letter: .a))
        #expect(try decoder.decode(CamelotKey.self, from: JSONEncoder().encode(eightA)) == eightA)
        for number in [0, 13, -4] {
            #expect(throws: DecodingError.self) {
                try decoder.decode(CamelotKey.self, from: Data(#"{"number":\#(number),"letter":"B"}"#.utf8))
            }
        }
    }

    @Test("Transposing by NaN or infinity leaves the key alone (the web would make a broken key)")
    func transposeNonFinite() throws {
        let am = try key("Am")
        #expect(Camelot.transpose(am, semitones: .nan) == am)
        #expect(Camelot.transpose(am, semitones: .infinity) == am)
        #expect(Camelot.transpose(am, semitones: -.infinity) == am)
    }

    @Test("Math.round sends halves toward positive infinity, unlike Swift's rounded()")
    func jsRound() {
        #expect(JSMath.round(-1.5) == -1)
        #expect((-1.5).rounded() == -2)
        #expect(JSMath.round(2.5) == 3)
        #expect(JSMath.round(-0.5) == 0)
        #expect(JSMath.round(-0.5).sign == .minus)
        #expect(JSMath.round(0.49999999999999994) == 0)
        #expect(JSMath.round(-2.5000000000000004) == -3)
        #expect(JSMath.round(4503599627370495.5) == 4503599627370496)
    }

    @Test("Math.max propagates NaN, where Swift's max returns the other value")
    func jsMax() {
        #expect(JSMath.max(0, .nan).isNaN)
        #expect(JSMath.max(.nan, 0).isNaN)
        #expect(Swift.max(0, Double.nan) == 0)
        #expect(JSMath.max(-0.0, 0).sign == .plus)
        #expect(JSMath.max(0.2, -.infinity) == 0.2)
    }

    @Test("Key colours: minor deeper, major paler, the hue from the wheel, alpha passed through")
    func keyColors() throws {
        let am = try #require(Camelot.keyColor(try key("8A")))
        #expect(am == OKLCHColor(lightness: 0.74, chroma: 0.15, hue: 325, alpha: 1))
        let c = try #require(Camelot.keyColor(try key("8B"), alpha: 0.5))
        #expect(c == OKLCHColor(lightness: 0.85, chroma: 0.115, hue: 325, alpha: 0.5))
        #expect(Camelot.keyColor(nil) == nil)
        #expect(Camelot.keyColor(nil, alpha: 0.3) == OKLCHColor(lightness: 0.6, chroma: 0, hue: 0, alpha: 0.3))
        #expect(Camelot.camelotHue(1) == 175)
        #expect(Camelot.camelotHue(6) == 25)
        #expect(Camelot.camelotHue(10) == 265)
    }

    @Test("The tempo label's parts: direction by a 0.05% dead band, one decimal under 10%")
    func tempoLabelParts() throws {
        #expect(try #require(Camelot.tempoRelation(124, 126)).direction == .up)
        #expect(try #require(Camelot.tempoRelation(126, 124)).direction == .down)
        #expect(try #require(Camelot.tempoRelation(120, 120.05)).direction == .level)
        #expect(try #require(Camelot.tempoRelation(124, 126)).labelFractionDigits == 1)
        #expect(try #require(Camelot.tempoRelation(100, 112)).labelFractionDigits == 0)
        #expect(Camelot.tempoRelation(-0.0, 120) == nil)
    }

    @Test("Spellings follow the web's tables: flats, F sharp, and C sharp and G sharp in minor")
    func spellings() {
        let major = (0..<12).map { Camelot.spelling(MusicalKey(tonic: $0, mode: .major)).noteName }
        let minor = (0..<12).map { Camelot.spelling(MusicalKey(tonic: $0, mode: .minor)).noteName }
        #expect(major == ["C", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"])
        #expect(minor == ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "G♯", "A", "B♭", "B"])
    }
}
