import Foundation

/// A song's BPM, key and energy as Starhop's own analyzer heard them, each nil when it heard nothing worth
/// keeping. Written over the song by `Song.applyingEstimates(_:)`, which keeps the source ladder.
public struct AnalyzerEstimates: Sendable, Hashable {
    public var bpm: ResolvedValue<Double>?
    public var key: ResolvedValue<MusicalKey>?
    public var energy: ResolvedValue<Int>?

    public init(bpm: ResolvedValue<Double>? = nil, key: ResolvedValue<MusicalKey>? = nil, energy: ResolvedValue<Int>? = nil) {
        self.bpm = bpm
        self.key = key
        self.energy = energy
    }

    public var isEmpty: Bool {
        bpm == nil && key == nil && energy == nil
    }
}

extension ResolvedValue {
    /// The analyzer version this value counts as: its own, or 1 for an estimate from before versions were
    /// recorded (the web's analyzer). Nil for a value that isn't the analyzer's.
    public var effectiveAnalyzerVersion: Int? {
        switch source {
        case .previewEstimate, .fullTrackAnalysis: analyzerVersion ?? 1
        default: nil
        }
    }

    /// True for an analyzer estimate from a version older than `version`.
    public func isEstimate(olderThan version: Int) -> Bool {
        guard let own = effectiveAnalyzerVersion else { return false }
        return own < version
    }

    /// What to keep when the analyzer offers `estimate` over `existing` (docs/spec/bpm-key.md, the ladder):
    /// - nothing yet: the estimate;
    /// - a value from a strictly better tier than the estimate's (the user's DJ software, tags, the web):
    ///   that value, always;
    /// - the same source's earlier reading: the estimate, unless the existing one came from a newer analyzer
    ///   or reads the same (then nothing changes, not even the date);
    /// - anything else of the same or a better tier (another tier 4 source): the existing value.
    public static func keeping(_ existing: Self?, orEstimate estimate: Self?) -> Self? {
        guard let estimate else { return existing }
        guard let existing else { return estimate }
        if estimate.source.tier < existing.source.tier { return estimate }
        guard estimate.source == existing.source else { return existing }
        let ownVersion = existing.effectiveAnalyzerVersion ?? 0
        let newVersion = estimate.effectiveAnalyzerVersion ?? 0
        if newVersion < ownVersion { return existing }
        let sameReading = estimate.value == existing.value && estimate.candidates == existing.candidates
            && estimate.confidence == existing.confidence && newVersion == ownVersion
        return sameReading ? existing : estimate
    }
}

extension Song {
    /// Whether the preview analyzer has something to add: the song has a preview, and its BPM, key or
    /// energy is missing or is an older analyzer's estimate, with no override of the user's over it.
    public func wantsPreviewAnalysis(analyzerVersion version: Int) -> Bool {
        guard !isDeleted, let preview = previewURL, !preview.isEmpty else { return false }
        func wants<V>(_ value: ResolvedValue<V>?, overridden: Bool) -> Bool {
            guard !overridden else { return false }
            guard let value else { return true }
            return value.isEstimate(olderThan: version)
        }
        return wants(bpm, overridden: bpmOverride != nil)
            || wants(key, overridden: keyOverride != nil)
            || wants(energy, overridden: energyOverride != nil)
    }

    /// This song with the analyzer's estimates written in where the ladder allows
    /// (`ResolvedValue.keeping(_:orEstimate:)`). The user's overrides are separate fields and never change;
    /// `updatedAt` is the caller's to stamp.
    public func applyingEstimates(_ estimates: AnalyzerEstimates) -> Song {
        var song = self
        song.bpm = .keeping(bpm, orEstimate: estimates.bpm)
        song.key = .keeping(key, orEstimate: estimates.key)
        song.energy = .keeping(energy, orEstimate: estimates.energy)
        return song
    }
}
