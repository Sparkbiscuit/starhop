import StarhopCore

/// StarhopAnalysis: BPM, key and energy from audio. The web analyzer (`web/src/lib/audio/analyze.ts`,
/// `dsp/`, `fft.ts`) ported to Accelerate with a parity test, then the key reranker (docs/spec/bpm-key.md).
///
/// An empty stub until M1. It states the one rule its results must keep from the start.
public enum StarhopAnalysis {
    /// The source every analyzer value carries: a whole local file is tier 2, a 30-second Apple preview is
    /// the last-resort estimate (tier 4).
    public static func valueSource(fullTrack: Bool) -> ValueSource {
        fullTrack ? .fullTrackAnalysis : .previewEstimate
    }
}
