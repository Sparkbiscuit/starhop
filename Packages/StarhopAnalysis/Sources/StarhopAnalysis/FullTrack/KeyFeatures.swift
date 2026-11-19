import Foundation

/// What the key reranker sees of a whole file (docs/plans/analyzer.md, 3.5): the numbers behind the key the
/// analyzer picked, so a small model can learn which of its top candidates is right.
///
/// **They are the analyzer's own.** `chroma` and `templateScores` are the pooled chroma and the 24 profile
/// scores that choose `AnalysisResult.key`, taken from the same computation (`Windows.pool`), never rebuilt:
/// what the model trains on is what it later sees in the app. Anything that changes how they are made is a
/// DSP change and needs `Analyzer.version` raised and the cached features refreshed from audio.
///
/// Every array starts at C. The JSON names are the property names (Tools/analysis-eval's `keyFeatures`).
public struct KeyFeatures: Sendable, Hashable, Codable {
    /// The kept windows' chroma pooled, louder windows counting more, tuning-corrected, scaled to sum 1
    /// (12). All zero when no window had a pitch.
    public var chroma: [Double]
    /// The same pooling over each window's bass chroma (50 to 250 Hz), scaled to sum 1 (12).
    public var bassChroma: [Double]
    /// How far the chroma moves across the kept windows (12): the level-weighted standard deviation, per
    /// pitch class, of each window's own chroma scaled to sum 1. A drone or a loop is near 0; a song that
    /// modulates or has a breakdown in another key is not. 0 for a file read as one window.
    public var chromaSpread: [Double]
    /// The 24 profile scores of the pooled chroma: the 12 major keys from C, then the 12 minor keys from C
    /// (Pearson correlation with the Krumhansl-Kessler profiles, -1 to 1).
    public var templateScores: [Double]
    /// How tightly the kept windows' peaks agree on one tuning, 0 to 1, level-weighted.
    public var tuningStrength: Double

    public init(chroma: [Double], bassChroma: [Double], chromaSpread: [Double], templateScores: [Double], tuningStrength: Double) {
        self.chroma = chroma
        self.bassChroma = bassChroma
        self.chromaSpread = chromaSpread
        self.templateScores = templateScores
        self.tuningStrength = tuningStrength
    }
}
