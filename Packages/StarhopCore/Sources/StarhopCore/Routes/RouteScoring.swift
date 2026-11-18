import Foundation

/// What a hop and a route are worth. The numbers every other part of route finding leans on, in one place.
///
/// A hop is `0.7 × musical + 0.3 × link`:
/// - **Musical** is the key relation (0.45, `Camelot.keyRelation`), the tempo (0.25, `Camelot.tempoRelation`,
///   so half and double time count) and the energy step (0.3).
/// - **Link** is 0 for a pair Nick hasn't saved, and 0.55 to 1 for one he has, rising with its flames and
///   with tested or played status.
///
/// So a perfect untried hop scores 0.7, and a saved, rated, played one 1. A tested link with decent harmony
/// beats an untried hop that fits perfectly.
///
/// It isn't the mix check (`MixCheck`), on purpose: on Nick's library the mix check's own order lost to the
/// web's weights on hit@10 (Tools/mixcheck-eval, 2026-11-17, before and after its pitch ride), its score
/// falls steeply past 4% where his real links jump 11 to 13%, and the routes here are pinned by golden tests.
/// Join the two only when the eval says so.
enum RouteScoring {
    static let musicalWeight = 0.7
    static let linkWeight = 0.3
    static let keyShare = 0.45
    static let tempoShare = 0.25
    static let energyShare = 0.30

    /// What a missing key or tempo scores: better than a known clash, worse than any key that mixes. A
    /// missing energy is middling, since it says nothing against the song.
    static let missingKey = 0.3
    static let missingTempo = 0.3
    static let missingEnergy = 0.6

    /// "Good": no hop under `goodHop`, the route at `goodRoute` or better. A hop that clashes (0.42 at the
    /// most), has no key (0.48) or leaps five or more in energy (0.49) isn't good, however well the rest
    /// fits; one that steps, relates, boosts or drops a semitone with a tempo that fits is.
    static let goodHop = 0.5
    static let goodRoute = 0.55

    /// A route's score: the average hop, 0.7, and the weakest, 0.3.
    static func routeScore(sum: Double, weakest: Double, hops: Int) -> Double {
        0.7 * (sum / Double(hops)) + 0.3 * weakest
    }

    static func isGood(score: Double, weakest: Double) -> Bool {
        score >= goodRoute && weakest >= goodHop
    }

    static func hop(musical: Double, link: Double) -> Double {
        musicalWeight * musical + linkWeight * link
    }

    static func musical(key: Double, tempo: Double, energy: Double) -> Double {
        keyShare * key + tempoShare * tempo + energyShare * energy
    }

    static func keyScore(_ relation: KeyRelation) -> Double {
        relation.kind == .unknown ? missingKey : relation.score
    }

    /// 1 at the same tempo, 0 at 8% away, 0.8 of that at half or double time (the web's tempo score).
    static func tempoScore(_ relation: TempoRelation?) -> Double {
        relation?.score ?? missingTempo
    }

    /// `Camelot.tempoRelation(a, b)?.score` for two tempos that exist (above zero, not NaN), by the same
    /// arithmetic and the same order of tries, without building the relation: the search scores a hop
    /// millions of times, and in a debug build the relation's array and struct cost more than all the rest.
    /// A test holds the two equal.
    @inline(__always)
    static func tempoScore(_ a: Double, _ b: Double) -> Double {
        var best = abs((b / a - 1) * 100)
        var factor = 1.0
        let double = abs(((b * 2) / a - 1) * 100)
        if double < best {
            best = double
            factor = 0.8
        }
        let half = abs(((b * 0.5) / a - 1) * 100)
        if half < best {
            best = half
            factor = 0.8
        }
        return max(0, 1 - best / 8) * factor
    }

    /// The energy step, 0 to 1. Smooth: a step of one or none is full marks and each step past one costs a
    /// quarter. Toward the last song's energy: ending further from it than the hop began costs a fifth a
    /// step, and standing still while it's far off costs a little. Energies are 1 to 10; 0 is missing.
    static func energyScore(from: Int, to: Int, target: Int) -> Double {
        guard from > 0, to > 0 else { return missingEnergy }
        let smooth = max(0, 1 - 0.25 * Double(max(0, abs(to - from) - 1)))
        guard target > 0 else { return smooth }
        let before = abs(target - from)
        let progress = before - abs(target - to)
        if progress > 0 { return smooth }
        if progress == 0 { return before == 0 ? smooth : smooth * 0.85 }
        return smooth * max(0.4, 1 + 0.2 * Double(progress))
    }

    /// What a saved transition is worth as a link, 0.55 to 1: flames add up to 0.3, and tested or played
    /// status adds a little more, as a star does. (A mashup is judged the same way.)
    static func linkStrength(_ transition: Transition) -> Double {
        var strength = 0.55 + 0.06 * Double(transition.rating.value)
        switch transition.status {
        case .idea: break
        case .heard: strength += 0.03
        case .tested: strength += 0.08
        case .played: strength += 0.12
        }
        if transition.starred { strength += 0.03 }
        return min(1, strength)
    }

    // MARK: - Looking ahead (for the search only; never in a reported score)

    /// The key score to expect per hop when `units` of wheel have to be covered in each remaining hop: one
    /// step is about 0.9, two about 0.62 (a boost), and it falls away from there.
    static func keyPotential(units u: Double) -> Double {
        switch u {
        case ..<1: 1 - 0.1 * max(0, u)
        case ..<2: 0.9 - 0.28 * (u - 1)
        case ..<3: 0.62 - 0.32 * (u - 2)
        case ..<4: 0.3 - 0.2 * (u - 3)
        default: 0.1
        }
    }

    /// The energy score to expect per hop when `units` of energy have to be covered in each remaining hop.
    static func energyPotential(units u: Double) -> Double {
        max(0, 1 - 0.25 * max(0, u - 1))
    }

    /// A saved hop's average worth to the search when it looks ahead along saved transitions.
    static let expectedLinkStrength = 0.65
    /// How much of a saved link out of a song the search counts on for the next hop.
    static let linkHope = 0.6
}

/// Deterministic noise from a seed. It's computed from the seed and the songs' IDs, never from the order
/// songs arrive in or from `Hasher` (which differs on every launch), so one seed gives one answer on every
/// device and for every ordering of the library.
enum RouteNoise {
    /// The splitmix64 finalizer: every input bit reaches every output bit.
    static func mix(_ x: UInt64) -> UInt64 {
        var z = x &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// FNV-1a over the UTF-8 bytes: a stable 64-bit name for a song ID.
    static func hash(_ id: String) -> UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in id.utf8 {
            h = (h ^ UInt64(byte)) &* 0x100_0000_01B3
        }
        return h
    }

    /// -1 up to (not including) 1, the same for the same inputs.
    static func unit(_ bits: UInt64) -> Double {
        Double(bits >> 11) / Double(1 << 52) - 1
    }

    /// Standard Gumbel noise, the same for the same bits: what turns "the highest score" into "a draw in
    /// proportion to e^(score / temperature)".
    static func gumbel(_ bits: UInt64) -> Double {
        let u = min(max((unit(bits) + 1) / 2, 1e-12), 1 - 1e-12)
        return -log(-log(u))
    }

    /// Noise for the ordered pair (a, b). It's asymmetric, so a to b and b to a differ.
    static func pair(seed: UInt64, _ a: UInt64, _ b: UInt64) -> Double {
        unit(mix(mix(seed &+ a) ^ b))
    }
}
