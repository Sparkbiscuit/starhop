import Foundation

/// Energy, 1 to 10.
public enum Energy {
    /// The web analyzer's energy (version 1), rounded and clamped.
    public static func webRating(_ f: AnalysisFeatures) -> Int {
        Int(clamp(jsRound(webRaw(f)), 1, 10))
    }

    /// The web's hand-set heuristic before rounding (`energyRaw` in analyze.ts).
    public static func webRaw(_ f: AnalysisFeatures) -> Double {
        if f.lufs <= -69 { return 1 }
        let activity = f.onsetRate * clamp((f.fluxMean - 0.07) / 0.07, 0, 1)
        var e = 5.6
        e += 0.25 * clamp(f.lufs + 9, -8, 4)
        e += 0.5 * clamp(activity - 5, -4, 5)
        e += 5 * clamp(f.highShare - 0.08, -0.08, 0.25)
        e += 2.5 * (clamp(f.pulseClarity, 0, 1) - 0.3)
        if f.bpm > 0 { e += 0.02 * clamp(f.bpm - 120, -30, 30) }
        return e
    }

    public static func rating(_ f: AnalysisFeatures) -> Int {
        webRating(f)
    }
}
