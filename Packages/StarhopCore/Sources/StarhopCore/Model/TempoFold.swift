import Foundation

/// The tempo range Starhop's analyzer reads into (`SyncedSettings.tempoFoldRange`): every tempo it hears is
/// doubled or halved until it lands there, so drum and bass at 174 reads as 87 in the default 78 to 156.
///
/// When the range changes, the analyzer's stored tempos move into the new one the same way, by ×2 and ÷2
/// arithmetic with no re-read (`Song.refoldingAnalyzerTempo(into:)`). Doubling and halving are exact in
/// floating point, so a tempo folded into one range and back is the tempo it was, and folding a tempo
/// that's already in range leaves it alone: refolding is idempotent.
public enum TempoFold {
    /// The ranges Settings offers, slowest first: 78 to 156 is the default, the house and techno
    /// convention, and 100 to 200 suits drum and bass.
    public static let presets: [Range<Double>] = [70..<140, 78..<156, 85..<170, 100..<200]

    /// `bpm` doubled or halved into `range`: `bpm` itself when it's in range already. Nil when that can't
    /// be done: a tempo that isn't a positive finite number, or a range narrower than an octave that it
    /// falls between (every preset is an octave, so every tempo has exactly one place in it).
    public static func fold(_ bpm: Double, into range: Range<Double>) -> Double? {
        guard bpm.isFinite, bpm > 0, range.lowerBound > 0, range.upperBound.isFinite else { return nil }
        var folded = bpm
        // A real tempo is a few octaves from any range at most; the cap only guards odd numbers.
        var steps = 0
        while folded < range.lowerBound, steps < 64 { folded *= 2; steps += 1 }
        while folded >= range.upperBound, steps < 128 { folded /= 2; steps += 1 }
        return range.contains(folded) ? folded : nil
    }
}

extension ResolvedValue where Value == Double {
    /// Whether this is a tempo from Starhop's own analyzer, a preview's or a whole file's: the only tempos
    /// a change of range moves. The user's DJ software, tags, the web's and the user's own stay as they are.
    public var isAnalyzerTempo: Bool {
        source == .previewEstimate || source == .fullTrackAnalysis
    }

    /// This tempo folded into `range` (`TempoFold.fold`), with its source, confidence, candidates, date and
    /// analyzer version as they were. Itself when it isn't the analyzer's, is in range already, or can't
    /// be folded.
    public func folded(into range: Range<Double>) -> Self {
        guard isAnalyzerTempo, !range.contains(value), let folded = TempoFold.fold(value, into: range) else { return self }
        return ResolvedValue(
            value: folded, source: source, confidence: confidence, candidates: candidates, date: date,
            analyzerVersion: analyzerVersion
        )
    }
}

extension AnalyzerEstimates {
    /// These estimates with the tempo folded into `range`: a reading made with another range (the range
    /// changed while it ran) lands where the range is now.
    public func folded(into range: Range<Double>) -> AnalyzerEstimates {
        var estimates = self
        estimates.bpm = bpm?.folded(into: range)
        return estimates
    }
}

extension Song {
    /// This song with its analyzer tempo folded into `range`, or nil when there's nothing to move: no BPM,
    /// a BPM from anywhere but Starhop's analyzer, or one that's in range already. The user's override is a
    /// separate field and never changes; `updatedAt` is the caller's to stamp.
    public func refoldingAnalyzerTempo(into range: Range<Double>) -> Song? {
        guard let bpm, bpm.isAnalyzerTempo else { return nil }
        let folded = bpm.folded(into: range)
        guard folded != bpm else { return nil }
        var song = self
        song.bpm = folded
        return song
    }
}
