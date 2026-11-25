import Foundation

/// A song's BPM, key and energy as Starhop's own analyzer heard them, each nil when it heard nothing worth
/// keeping. Written over the song by `Song.applyingEstimates(_:versions:refresh:)`, which keeps the source
/// ladder.
public struct AnalyzerEstimates: Sendable, Hashable {
    public var bpm: ResolvedValue<Double>?
    public var key: ResolvedValue<MusicalKey>?
    public var energy: ResolvedValue<Int>?
    /// The source of a reading that heard no tempo worth keeping (no beat, or one too weak to trust), with
    /// `bpm` nil. `Song.applyingEstimates` then lets that source's out-of-date tempo go, and the reading's key
    /// and energy carry its version, so `Song.wantsPreviewAnalysis` knows the BPM was looked for.
    public var noTempo: ValueSource?

    public init(
        bpm: ResolvedValue<Double>? = nil, key: ResolvedValue<MusicalKey>? = nil, energy: ResolvedValue<Int>? = nil,
        noTempo: ValueSource? = nil
    ) {
        self.bpm = bpm
        self.key = key
        self.energy = energy
        self.noTempo = noTempo
    }

    public var isEmpty: Bool {
        bpm == nil && key == nil && energy == nil
    }
}

/// Which analyzer versions are current, value by value. A new analyzer version can change one measure and
/// leave the others alone (version 2 changed only energy), so an estimate is made again only when the
/// measure it holds has moved on: re-estimating an unchanged one would only swap in noise.
public struct AnalyzerVersions: Sendable, Hashable {
    /// The version stamped on new estimates.
    public var current: Int
    /// The oldest versions whose BPM, key and energy are still current.
    public var bpm: Int
    public var key: Int
    public var energy: Int

    public init(current: Int, bpm: Int, key: Int, energy: Int) {
        self.current = current
        self.bpm = bpm
        self.key = key
        self.energy = energy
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
    /// - the same source's earlier reading: the estimate when the existing one is from before `oldestCurrent`
    ///   (or, with `refresh`, whenever it reads differently), but never one from an older analyzer than the
    ///   existing one's;
    /// - anything else of the same tier (another tier 4 source): the existing value.
    public static func keeping(_ existing: Self?, orEstimate estimate: Self?, oldestCurrent: Int, refresh: Bool = false) -> Self? {
        guard let estimate else { return existing }
        guard let existing else { return estimate }
        if estimate.source.tier < existing.source.tier { return estimate }
        guard estimate.source == existing.source else { return existing }
        let ownVersion = existing.effectiveAnalyzerVersion ?? 0
        let newVersion = estimate.effectiveAnalyzerVersion ?? 0
        if newVersion < ownVersion { return existing }
        if ownVersion < oldestCurrent { return estimate }
        guard refresh else { return existing }
        let sameReading = estimate.value == existing.value && estimate.candidates == existing.candidates
            && estimate.confidence == existing.confidence && newVersion == ownVersion
        return sameReading ? existing : estimate
    }
}

extension Song {
    /// Whether the preview analyzer has something to add: the song has a preview, and its BPM, key or
    /// energy is missing or is a preview estimate from before that measure's current version, with no
    /// override of the user's over it.
    ///
    /// Only preview estimates go stale against the preview floors (`versions`). A whole-file reading has
    /// floors of its own (`Analyzer.fullTrackVersions`), and a preview could never replace it anyway (the
    /// ladder keeps tier 2 over tier 4), so counting it would fetch a preview on every launch for nothing
    /// (docs/plans/analyzer.md, 3.3). A song whose three measures are all tier 2 or better, an override
    /// counting as tier 0, has nothing a preview could add.
    public func wantsPreviewAnalysis(_ versions: AnalyzerVersions) -> Bool {
        guard !isDeleted, let preview = previewURL, !preview.isEmpty else { return false }
        func settled<V>(_ value: ResolvedValue<V>?, overridden: Bool) -> Bool {
            overridden || (value.map { $0.source.tier <= ValueSource.fullTrackAnalysis.tier } ?? false)
        }
        if settled(bpm, overridden: bpmOverride != nil), settled(key, overridden: keyOverride != nil),
           settled(energy, overridden: energyOverride != nil) {
            return false
        }
        func wants<V>(_ value: ResolvedValue<V>?, overridden: Bool, current: Int) -> Bool {
            guard !overridden else { return false }
            guard let value else { return true }
            return value.source == .previewEstimate && value.isEstimate(olderThan: current)
        }
        // A missing BPM is worth a preview unless a preview read at or above the BPM floor already looked for
        // one and heard no beat: that reading's key or energy carries its version (`applyingEstimates`).
        let tempoLookedFor = bpm == nil && bpmOverride == nil && previewReadWithoutTempo(since: versions.bpm)
        return (!tempoLookedFor && wants(bpm, overridden: bpmOverride != nil, current: versions.bpm))
            || wants(key, overridden: keyOverride != nil, current: versions.key)
            || wants(energy, overridden: energyOverride != nil, current: versions.energy)
    }

    /// Whether reading this song's music file again could change it, when the file was last tried with
    /// analyzer version `triedVersion` (nil: never) and the whole-file floors are `versions`
    /// (docs/plans/analyzer.md, 3.4). Only a measure whose floor is above the version tried can read
    /// differently, and that measure has to be able to take a whole-file value:
    /// - it's missing;
    /// - it's from a weaker tier (tags, a web backup, a preview estimate);
    /// - it's a whole-file reading from before its floor.
    ///
    /// Never through an override, a tier 1 value (the user's DJ software) or the community's (the same tier,
    /// another source: whichever is there stays), and never over a whole-file reading at or above the floor,
    /// which another device may have made from its own copy of the file and synced here.
    public func wantsWholeFileReading(triedVersion: Int?, versions: AnalyzerVersions) -> Bool {
        guard !isDeleted else { return false }
        let tried = triedVersion ?? 0
        func wants<V>(_ value: ResolvedValue<V>?, overridden: Bool, floor: Int) -> Bool {
            guard floor > tried, !overridden else { return false }
            guard let value else { return true }
            if value.source == .fullTrackAnalysis { return value.isEstimate(olderThan: floor) }
            return value.source.tier > ValueSource.fullTrackAnalysis.tier
        }
        return wants(bpm, overridden: bpmOverride != nil, floor: versions.bpm)
            || wants(key, overridden: keyOverride != nil, floor: versions.key)
            || wants(energy, overridden: energyOverride != nil, floor: versions.energy)
    }

    /// Whether a preview reading from `version` or later is on the song: its key or energy is a preview
    /// estimate that new. With no BPM, that reading heard no tempo worth keeping.
    public func previewReadWithoutTempo(since version: Int) -> Bool {
        func fromPreview<V>(_ value: ResolvedValue<V>?) -> Bool {
            guard let value, value.source == .previewEstimate else { return false }
            return (value.effectiveAnalyzerVersion ?? 0) >= version
        }
        return fromPreview(key) || fromPreview(energy)
    }

    /// This song with the analyzer's estimates written in where the ladder allows
    /// (`ResolvedValue.keeping(_:orEstimate:oldestCurrent:refresh:)`). The user's overrides are separate
    /// fields and never change; `updatedAt` is the caller's to stamp. `refresh` lets the same version's new
    /// reading replace the old (the debug harness's re-analysis).
    ///
    /// A reading that heard no tempo (`estimates.noTempo`) removes its own source's tempo when that tempo is
    /// out of date (from before the BPM floor, or any with `refresh`), never one from a newer analyzer, another
    /// source or the user. Its key and energy are then written as current, so the song shows the BPM was
    /// looked for at this version (`wantsPreviewAnalysis`): the same preview through the same key and energy
    /// code reads the same, so this swaps in no noise.
    public func applyingEstimates(_ estimates: AnalyzerEstimates, versions: AnalyzerVersions, refresh: Bool = false) -> Song {
        var song = self
        song.bpm = .keeping(bpm, orEstimate: estimates.bpm, oldestCurrent: versions.bpm, refresh: refresh)
        let noTempo = estimates.bpm == nil ? estimates.noTempo : nil
        if let noTempo, let existing = song.bpm, existing.source == noTempo,
           let own = existing.effectiveAnalyzerVersion, own < versions.bpm || (refresh && own <= versions.current) {
            song.bpm = nil
        }
        let keyFloor = noTempo == nil ? versions.key : versions.current
        let energyFloor = noTempo == nil ? versions.energy : versions.current
        song.key = .keeping(key, orEstimate: estimates.key, oldestCurrent: keyFloor, refresh: refresh)
        song.energy = .keeping(energy, orEstimate: estimates.energy, oldestCurrent: energyFloor, refresh: refresh)
        return song
    }
}
