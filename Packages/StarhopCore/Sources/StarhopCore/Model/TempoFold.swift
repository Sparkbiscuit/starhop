import Foundation

/// The tempo range Starhop's analyzer reads into (`SyncedSettings.tempoFoldRange`), and what a change of range
/// does to the tempos it has already stored.
///
/// **What the analyzer reads.** Every tempo it hears is doubled or halved into the range, with one exception
/// it makes on purpose: when the off-beat is clearly stronger than the beat, it reports the doubled tempo
/// above the range's top, up to 190 BPM (`fastCeiling`; StarhopAnalysis's `Params.fastMaxBPM`, the octave
/// rule in `Tempo.estimate`), and only when the range's top is 190 or under. That's how drum and bass at 174
/// reads 174 in the default 78 to 156, not 87. So under 78 to 156 the analyzer's tempos run from 78 to 190
/// (`analyzerReads`), and nothing here ever moves one of those while the range stays put: a library on the
/// default range sees no tempo change at launch or when a reading is written.
///
/// **A change of range** (`refold(_:from:to:)`) moves the analyzer's stored tempos by ×2 and ÷2 arithmetic, with
/// no re-read. A doubled reading above the old range (156 to 190 in 78 to 156) stays while the new range can
/// read it too, since the analyzer read it that way on purpose; every other tempo outside the new range folds
/// into it. Doubling and halving are exact in floating point, so a range and back puts those tempos back
/// exactly, and refolding is idempotent.
public enum TempoFold {
    /// The ranges Settings offers, slowest first: 78 to 156 is the default, the house and techno
    /// convention, and 100 to 200 suits drum and bass.
    public static let presets: [Range<Double>] = [70..<140, 78..<156, 85..<170, 100..<200]

    /// The highest doubled tempo the analyzer reports above a range's top: StarhopAnalysis's
    /// `Params.fastMaxBPM` (its tests check the two agree).
    public static let fastCeiling = 190.0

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

    /// Whether `bpm` is a doubled reading above `range`: from its top up to 190, which the analyzer reports
    /// only when the range's top is 190 or under.
    public static func isFastReading(_ bpm: Double, under range: Range<Double>) -> Bool {
        range.upperBound <= fastCeiling && bpm >= range.upperBound && bpm <= fastCeiling
    }

    /// Whether the analyzer can report `bpm` under `range`: in it, or a doubled reading above it.
    public static func analyzerReads(_ bpm: Double, under range: Range<Double>) -> Bool {
        range.contains(bpm) || isFastReading(bpm, under: range)
    }

    /// Where a stored analyzer tempo goes when the range is `new`, or nil when it stays.
    ///
    /// - `old` is the range it was read or last moved into, when that's known: Settings' own change, which
    ///   saves the new range and moves the tempos in one transaction. A doubled reading above `old` stays
    ///   while `new` can read it too; anything else outside `new` folds into it, so a range and back is exact.
    /// - With no `old` (the launch pass, a range that came by sync, a reading being written), only a tempo the
    ///   analyzer couldn't have read under `new` moves: one it could have stays, whatever range it came from.
    public static func refold(_ bpm: Double, from old: Range<Double>? = nil, to new: Range<Double>) -> Double? {
        if new.contains(bpm) { return nil }
        let keptAsFast = isFastReading(bpm, under: new) && (old.map { isFastReading(bpm, under: $0) } ?? true)
        if keptAsFast { return nil }
        guard let folded = fold(bpm, into: new), folded != bpm else { return nil }
        return folded
    }
}

extension ResolvedValue where Value == Double {
    /// Whether this is a tempo from Starhop's own analyzer, a preview's or a whole file's: the only tempos
    /// a change of range moves. The user's DJ software, tags, the web's and the user's own stay as they are.
    public var isAnalyzerTempo: Bool {
        source == .previewEstimate || source == .fullTrackAnalysis
    }

    /// This tempo where `TempoFold.refold(_:from:to:)` puts it, with its source, confidence, candidates, date
    /// and analyzer version as they were. Itself when it isn't the analyzer's, or stays.
    public func refolded(from old: Range<Double>? = nil, to new: Range<Double>) -> Self {
        guard isAnalyzerTempo, let folded = TempoFold.refold(value, from: old, to: new) else { return self }
        return ResolvedValue(
            value: folded, source: source, confidence: confidence, candidates: candidates, date: date,
            analyzerVersion: analyzerVersion
        )
    }
}

extension AnalyzerEstimates {
    /// These estimates as they're written under `range`: a tempo the analyzer couldn't have read under it (the
    /// range changed while the reading ran) folds into it; any it could have, a doubled 174 in 78 to 156
    /// included, is written as read.
    public func refolded(to range: Range<Double>) -> AnalyzerEstimates {
        var estimates = self
        estimates.bpm = bpm?.refolded(to: range)
        return estimates
    }
}

extension Song {
    /// This song with its analyzer tempo where `TempoFold.refold(_:from:to:)` puts it, or nil when there's
    /// nothing to move: no BPM, a BPM from anywhere but Starhop's analyzer, or one that stays. The user's
    /// override is a separate field and never changes; `updatedAt` is the caller's to stamp.
    public func refoldingAnalyzerTempo(from old: Range<Double>? = nil, to new: Range<Double>) -> Song? {
        guard let bpm, bpm.isAnalyzerTempo else { return nil }
        let folded = bpm.refolded(from: old, to: new)
        guard folded != bpm else { return nil }
        var song = self
        song.bpm = folded
        return song
    }
}
