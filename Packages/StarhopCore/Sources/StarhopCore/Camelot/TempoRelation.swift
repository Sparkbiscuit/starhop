/// How far one song's tempo is from another's, allowing double and half time (the web's `TempoRelation`).
public struct TempoRelation: Sendable, Hashable {
    /// The tempo multiple that brings the second song closest to the first.
    public enum Multiplier: Double, Sendable, Hashable, CaseIterable {
        case single = 1
        /// The second song played at double time (the web's "×2").
        case double = 2
        /// The second song played at half time (the web's "½").
        case half = 0.5
    }

    /// Which way the tempo moves, by the web's ±0.05% dead band.
    public enum Direction: Sendable, Hashable {
        /// Faster by more than 0.05% (the web's "+").
        case up
        /// Slower by more than 0.05% (the web's "−").
        case down
        /// Within 0.05% either way, or not a number (the web's "±").
        case level
    }

    /// `b × multiplier / a`.
    public let ratio: Double
    /// `(ratio - 1) × 100`: the pitch change, in percent.
    public let pct: Double
    public let multiplier: Multiplier
    /// 1 at the same tempo, falling to 0 at 8% away; double or half time scores 0.8 of that.
    public let score: Double

    public init(ratio: Double, pct: Double, multiplier: Multiplier, score: Double) {
        self.ratio = ratio
        self.pct = pct
        self.multiplier = multiplier
        self.score = score
    }

    /// The sign of the web's label.
    public var direction: Direction {
        pct > 0.05 ? .up : pct < -0.05 ? .down : .level
    }

    /// How many decimals the web's label shows: one under 10%, none from 10% up ("+1.6%", "+12%").
    public var labelFractionDigits: Int {
        abs(pct) < 10 ? 1 : 0
    }
}

extension Camelot {
    /// The web's `tempoRelation`. Nil when either tempo is missing, zero or NaN, which is every value
    /// JavaScript treats as false. Ties between multiples go to the first tried: single, double, half.
    public static func tempoRelation(_ a: Double?, _ b: Double?) -> TempoRelation? {
        guard let a, let b, a != 0, b != 0, !a.isNaN, !b.isNaN else { return nil }
        var best: TempoRelation?
        for multiplier in [TempoRelation.Multiplier.single, .double, .half] {
            let ratio = (b * multiplier.rawValue) / a
            let pct = (ratio - 1) * 100
            if best == nil || abs(pct) < abs(best!.pct) {
                let score = JSMath.max(0, 1 - abs(pct) / 8) * (multiplier == .single ? 1 : 0.8)
                best = TempoRelation(ratio: ratio, pct: pct, multiplier: multiplier, score: score)
            }
        }
        return best
    }

    /// How well two songs mix, 0 to 1: tempo first (within about 8%, allowing double and half time), then
    /// key. The web's `compatScore`.
    public static func compatScore(_ keyA: MusicalKey?, _ keyB: MusicalKey?, _ bpmA: Double?, _ bpmB: Double?) -> Double {
        let k = keyA != nil && keyB != nil ? keyRelation(keyA, keyB).score : 0.25
        guard let tempo = tempoRelation(bpmA, bpmB) else { return 0.45 * k }
        if abs(tempo.pct) > 8 {
            return 0.25 * k * JSMath.max(0.2, 1 - (abs(tempo.pct) - 8) / 20)
        }
        return 0.62 * k + 0.38 * tempo.score
    }
}
