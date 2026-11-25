/// The web's tunable constants (`dsp/params.ts`), at the values it ships. Options the web's sweeps tried
/// and left off (background subtraction, overtone suppression, segment voting, a bass bonus, chroma
/// compression, frame normalization) aren't ported; web/tools/analyzer-eval/RESULTS.md says why.
enum Params {
    // Resampling.
    static let targetRate = 11025.0

    // Onset envelope.
    static let onsetWin = 256
    static let onsetHop = 64
    static let onsetBands = 24
    static let onsetGamma = 200.0
    static let onsetLag = 2
    static let onsetLowHz = 160.0

    // Tempo.
    static let tempoStep = 0.1
    static let combSeconds = 8.0
    static let combBinaryWeight = 0.5
    static let twoBeatWeight = 0.9
    static let priorCenter = 120.0
    static let priorSigma = 2.0
    static let phaseLowWeight = 1.0
    static let snapTolerance = 0.15
    /// Above bpmMax a doubled tempo is reported only up to this BPM...
    static let fastMaxBPM = 190.0
    /// ...and only when the off-beat is this much stronger than the beat in the full or the low band.
    static let fastOffbeatRatio = 1.25
    static let inRangeOffbeatRatio = 0.95
    static let fastCombRatio = 0.75

    // Key.
    static let keyWin = 4096
    static let keyHop = 1024
    static let keyMinHz = 50.0
    static let keyMaxHz = 3000.0
    static let keyPeakRel = 0.01
    static let keyHarmonics = 4
    static let keyHarmonicDecay = 0.6
    static let keyHiRolloffHz = 750.0
    static let keyMedianFrames = 2

    // Bass chroma, for the key reranker's features (not for the key itself).
    static let bassWin = 8192
    static let bassHop = 4096
    static let bassMinHz = 50.0
    static let bassMaxHz = 250.0
    /// A bass peak counts when it's at least this share of its frame's strongest.
    static let bassPeakRel = 0.3
    /// A frame is skipped when its low band is this share (40 dB) of its strongest bin or less.
    static let bassFloor = 0.01
}
