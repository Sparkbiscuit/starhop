import Foundation

/// Energy, 1 to 10: how hard a song pushes a room, the way a DJ hears it.
///
/// ## Version 2 (analyzer version 2)
///
/// The web's energy (version 1, `webRaw`) leaned on loudness, onset count and pulse clarity. Modern
/// masters are all loud, so it called nearly every club track a 7 or 8 and never reached 10. Nick's ears,
/// 2026-11-17: "Friends Now" by Former Hero is about a 5 (we said 8), and "Spring" by Mr. Polska, Ski Aggu
/// and Natte Visstick, German hard techno, is a 10 (we said 8). Both are mastered around -6 LUFS, and to
/// version 1 they look alike: Friends Now even has more onsets and a steadier pulse. What does tell them
/// apart, measured on the two previews:
///
/// - **The loudest stretch.** Spring's drop runs about 1.6 LU louder than anything in Friends Now; its
///   build-up drags its integrated loudness down. So loudness is read at its 90th percentile over 3-second
///   windows (`peakLoudness`), not integrated.
/// - **Low-end weight.** Spring's band below 200 Hz sits around -6 dBFS for whole seconds, the heaviest of
///   the 103 previews checked; Friends Now's is 2.6 dB lighter. Only real weight earns points: the term
///   starts at -9 dBFS, so a lighter low end costs nothing.
/// - **Brightness.** Friends Now is dark (a centroid near 400 Hz: pads and sub), Spring's distorted kick
///   and rumble push it near 700 Hz. Dark mixes feel calmer at the same level.
/// - **Felt tempo, with half time in mind.** Both detect at a fast tempo (145 and 155 BPM), but Friends
///   Now's kick lands once a bar: its sixteen-step low-band pattern peaks on one step at over 5 times the
///   mean, where four-on-the-floor sits at 2 to 3.5. From 4.6 up that halves the felt tempo, fully at 5.2,
///   so Friends Now counts as 72.5 BPM and Spring as 155. The other way, a clip read below 90 BPM whose
///   kicks also land on the off-beats (low-band off-beat ratio 0.8 or more, with a strong double-time
///   level) is felt at double: drum and bass and hard techno folded in half. Half time only applies from
///   120 BPM, where a halved tempo is still a tempo.
/// - **Activity, pulse and air** stay from version 1 at lower weights: onsets per second discounted when
///   they're soft, how machine-steady the pulse is, and the share above 2 kHz.
///
/// The formula, before rounding to a whole number and clamping to 1...10 (silence is 1):
///
///     5.15
///     + 0.35 * clamp(peakLoudness + 8, -10, 4)               loudest stretch, LUFS
///     + 0.6  * clamp(lowLevel + 9, 0, 4)                     low end, dBFS, bonus only
///     + 1.2  * clamp(log2(brightness / 650), -1, 1)          brightness, octaves from 650 Hz
///     + 0.45 * clamp(activity - 5, -4, 5)                    activity = onsets/s * clamp((flux - 0.07) / 0.07, 0, 1)
///     + 3    * clamp(highShare - 0.08, -0.08, 0.25)          share above 2 kHz
///     + 1.8  * (clamp(pulseClarity, 0, 1) - 0.3)             steady pulse
///     + 0.035 * clamp(feltBPM - 120, -40, 40)                felt tempo (when there's a tempo)
///
/// Calibration: Friends Now comes to 5.2 and Spring to 10.4, each with some room before the rounding
/// would flip it. Nick's other 30 songs keep their energy on 16 and move one point on 14: up for Batman
/// Theme, Danza 2014, What the Hell, Language and GIMME LOVE; down for Get Lucky, Make You Mine, San
/// Frandisco, Messy, January, Danza Kuduro, Open Hearts, Cops & Robbers and In Your Eyes. On the 71
/// evaluation previews (web/tools/analyzer-eval) it stays within one point of version 1 on 64, keeps its
/// order (ballads low, pop in the middle, club tracks high) and uses the whole scale: Scary Monsters and
/// Baddadan 10, Dreams and Billie Jean's quiet intro 1. Two songs set two anchors, so treat the weights as
/// a first fit; a rating Nick sets on the song page always wins.
///
/// It rates the clip it's given, so a preview that's all intro or breakdown scores low.
public enum Energy {
    /// Whole energy, 1 to 10.
    public static func rating(_ f: AnalysisFeatures) -> Int {
        if f.lufs <= -69 { return 1 }
        return Int(clamp(jsRound(raw(f)), 1, 10))
    }

    /// Energy v2 before rounding.
    public static func raw(_ f: AnalysisFeatures) -> Double {
        if f.lufs <= -69 { return 1 }
        let activity = f.onsetRate * clamp((f.fluxMean - 0.07) / 0.07, 0, 1)
        var e = 5.15
        e += 0.35 * clamp(f.peakLoudness + 8, -10, 4)
        e += 0.6 * clamp(f.lowLevel + 9, 0, 4)
        e += 1.2 * clamp(log2(max(f.brightness, 50) / 650), -1, 1)
        e += 0.45 * clamp(activity - 5, -4, 5)
        e += 3 * clamp(f.highShare - 0.08, -0.08, 0.25)
        e += 1.8 * (clamp(f.pulseClarity, 0, 1) - 0.3)
        if f.bpm > 0 { e += 0.035 * clamp(feltBPM(f) - 120, -40, 40) }
        return e
    }

    /// The tempo a dancer feels: halved for a half-time kick pattern, doubled for a fast track read at half.
    public static func feltBPM(_ f: AnalysisFeatures) -> Double {
        guard f.bpm > 0 else { return 0 }
        if f.bpm >= 120 {
            let halfTime = clamp((f.kickConcentration - 4.6) / 0.6, 0, 1)
            return f.bpm * (1 - 0.5 * halfTime)
        }
        if f.bpm < 90, f.lowOffbeatRatio >= 0.8, f.doubleRatio >= 0.9 {
            return f.bpm * 2
        }
        return f.bpm
    }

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
}
