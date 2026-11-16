/// How the key of one song relates to the next on the Camelot wheel (the web's `KeyRelation`).
///
/// The web's `label` and `detail` strings ("+1", "One step clockwise", "Relative major", "−3 on the wheel")
/// are words, so they're the app's to write; this carries what they're built from.
public struct KeyRelation: Sendable, Hashable {
    /// Raw values match the web's `RelationKind`.
    public enum Kind: String, Sendable, Hashable, CaseIterable {
        case same
        /// One step clockwise.
        case up1
        /// One step anticlockwise.
        case down1
        /// Same number, other ring.
        case relative
        /// Two steps clockwise: up a whole step, an energy boost.
        case boost2
        /// Two steps anticlockwise: down a whole step.
        case drop2
        /// Seven steps clockwise: up a semitone.
        case lift7
        /// Seven steps anticlockwise (five clockwise): down a semitone.
        case drop7
        /// One step clockwise from minor to major, or anticlockwise from major to minor.
        case diagonal
        case clash
        /// One of the keys is missing.
        case unknown
    }

    public let kind: Kind
    /// How well the keys mix, 0 to 1, with the web's weights: same 1, a step 0.92, relative 0.88, boost or
    /// diagonal 0.62, drop or lift 0.55, drop7 0.45, a clash on one ring 0.12, across rings 0.1, unknown 0.5.
    public let score: Double
    /// Steps clockwise from the first key's number to the second's, from -5 to 6 (the web's
    /// `d > 6 ? d - 12 : d`, which a same-ring clash prints as "−3 on the wheel"). Nil when a key is missing.
    public let wheelSteps: Int?
    /// True when the keys sit on different rings (minor to major or back). With `clash`, that's the web's
    /// "Distant key"; with `relative`, the second key's mode says "Relative major" or "Relative minor".
    public let changesRing: Bool

    public init(kind: Kind, score: Double, wheelSteps: Int?, changesRing: Bool) {
        self.kind = kind
        self.score = score
        self.wheelSteps = wheelSteps
        self.changesRing = changesRing
    }
}

extension Camelot {
    /// The web's `keyRelation`, case for case.
    public static func keyRelation(_ a: MusicalKey?, _ b: MusicalKey?) -> KeyRelation {
        guard let a, let b else {
            return KeyRelation(kind: .unknown, score: 0.5, wheelSteps: nil, changesRing: false)
        }
        let ca = toCamelot(a)
        let cb = toCamelot(b)
        let d = (cb.number - ca.number + 12) % 12
        let steps = d > 6 ? d - 12 : d
        func relation(_ kind: KeyRelation.Kind, _ score: Double) -> KeyRelation {
            KeyRelation(kind: kind, score: score, wheelSteps: steps, changesRing: ca.letter != cb.letter)
        }
        if ca.letter == cb.letter {
            switch d {
            case 0: return relation(.same, 1)
            case 1: return relation(.up1, 0.92)
            case 11: return relation(.down1, 0.92)
            case 2: return relation(.boost2, 0.62)
            case 10: return relation(.drop2, 0.55)
            case 7: return relation(.lift7, 0.55)
            case 5: return relation(.drop7, 0.45)
            default: return relation(.clash, 0.12)
            }
        }
        if d == 0 {
            return relation(.relative, 0.88)
        }
        if (ca.letter == .a && d == 1) || (ca.letter == .b && d == 11) {
            return relation(.diagonal, 0.62)
        }
        return relation(.clash, 0.1)
    }
}
