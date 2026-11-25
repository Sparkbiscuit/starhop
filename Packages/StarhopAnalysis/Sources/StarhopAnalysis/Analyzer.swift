import Foundation
import StarhopCore

/// One tempo hypothesis: a BPM and its pulse score.
public struct TempoCandidate: Sendable, Hashable, Codable {
    public var bpm: Double
    public var score: Double

    public init(bpm: Double, score: Double) {
        self.bpm = bpm
        self.score = score
    }
}

/// One key hypothesis: a key and its profile correlation.
public struct KeyCandidate: Sendable, Hashable, Codable {
    public var key: MusicalKey
    public var score: Double

    public init(key: MusicalKey, score: Double) {
        self.key = key
        self.score = score
    }
}

/// What the analyzer heard in a clip. Values only; the app words them.
public struct AnalysisResult: Sendable, Hashable {
    /// `Analyzer.version` when this was made.
    public var analyzerVersion: Int
    /// Seconds of audio analyzed.
    public var duration: Double
    /// Folded into the tempo range; 0 when there's no tempo (silence, or under about 2.5 seconds).
    public var bpm: Double
    /// 0 to 0.95. A ranking signal, not a probability.
    public var bpmConfidence: Double
    /// The best first (always `bpm`), then the double or half and the strongest rival.
    public var bpmCandidates: [TempoCandidate]
    /// Seconds from the start to the first beat of the grid.
    public var beatOffset: Double
    public var key: MusicalKey
    /// About 0.45 to 0.75 when there's music. A ranking signal, not a probability.
    public var keyConfidence: Double
    /// The top three, best first.
    public var keyCandidates: [KeyCandidate]
    /// The recording's tuning against A 440, in cents.
    public var tuningCents: Double
    /// 1 to 10, perceived energy (`Energy`).
    public var energy: Int
    /// The web analyzer's energy (version 1), kept for comparison.
    public var webEnergy: Int
    /// Integrated loudness in LUFS, to a tenth.
    public var loudness: Double
    /// The raw measures behind the energy.
    public var features: AnalysisFeatures

    /// True when the clip is silent (-69 LUFS or quieter): no tempo or key worth keeping.
    public var isSilent: Bool {
        loudness <= -69
    }

    /// True when there's a tempo to keep.
    public var hasTempo: Bool {
        bpm > 0 && !isSilent
    }

    /// True when a preview's tempo is sure enough to store (`Analyzer.keepsPreviewTempo`). A 30-second clip
    /// from a drumless build or breakdown has no beat to find, and its "tempo" is the strongest of many weak
    /// periodicities: Opus's preview read 89 against about 126, at confidence 0.24
    /// (docs/research/2026-11-24-preview-tempo.md).
    public var hasPreviewTempo: Bool {
        hasTempo && Analyzer.keepsPreviewTempo(bpm: bpm, confidence: bpmConfidence)
    }
}

extension AnalysisResult {
    /// The result as values for a song (`Song.applyingEstimates`): the BPM with its octave and rival
    /// candidates, the key with its top three, and the energy, each stamped with `source` (a preview's by
    /// default), `date` and this analyzer's version. Nothing from a silent clip, no BPM when no tempo was
    /// found, and no key without a confidence. Energy carries no confidence, as the web's didn't.
    ///
    /// A preview keeps its BPM only when the beat is sure (`hasPreviewTempo`); otherwise the estimates say a
    /// preview was read and heard no tempo (`AnalyzerEstimates.noTempo`), so an older preview tempo gives way
    /// and the preview isn't fetched again for it. A whole file's tempo is kept as read: its windows already
    /// drop the beatless stretches, and the file's own table records a file with no tempo.
    public func estimates(source: ValueSource = .previewEstimate, at date: Date) -> AnalyzerEstimates {
        guard !isSilent else { return AnalyzerEstimates() }
        var estimates = AnalyzerEstimates()
        let keepsTempo = source == .previewEstimate ? hasPreviewTempo : hasTempo
        if keepsTempo {
            estimates.bpm = ResolvedValue(
                value: bpm, source: source, confidence: bpmConfidence, candidates: bpmCandidates.map(\.bpm),
                date: date, analyzerVersion: analyzerVersion
            )
        } else if source == .previewEstimate {
            estimates.noTempo = source
        }
        if keyConfidence > 0 {
            estimates.key = ResolvedValue(
                value: key, source: source, confidence: keyConfidence, candidates: keyCandidates.map(\.key),
                date: date, analyzerVersion: analyzerVersion
            )
        }
        estimates.energy = ResolvedValue(value: energy, source: source, confidence: 0, date: date, analyzerVersion: analyzerVersion)
        return estimates
    }
}

/// The raw measures behind the energy rating, for diagnostics and calibration.
public struct AnalysisFeatures: Sendable, Hashable {
    /// Integrated loudness, LUFS.
    public var lufs = -70.0
    /// The loudest stretch: the 90th percentile of 3-second loudness, LUFS.
    public var peakLoudness = -70.0
    /// The bass and kick where they're loudest: the 90th percentile of the level below 200 Hz over
    /// one-second stretches, dBFS.
    public var lowLevel = -100.0
    /// The spectral centroid above 100 Hz, in Hz (up to about 5.5 kHz).
    public var brightness = 0.0
    /// Detected onsets per second.
    public var onsetRate = 0.0
    /// Mean log-compressed spectral flux per frame and band: how hard the onsets are.
    public var fluxMean = 0.0
    /// Mean autocorrelation of the onsets at multiples of the beat: how steady and machine-like the pulse is.
    public var pulseClarity = 0.0
    /// How strong the double-time level is against the beat.
    public var doubleRatio = 0.0
    /// Off-beat over on-beat onset strength, full band and low band.
    public var offbeatRatio = 0.0
    public var lowOffbeatRatio = 0.0
    /// How much of the bar's kick pattern sits on one sixteenth (`TempoResult.kickConcentration`).
    public var kickConcentration = 0.0
    /// Shares of band power below 200 Hz, 200 Hz to 2 kHz, and above 2 kHz.
    public var lowShare = 0.0
    public var midShare = 0.0
    public var highShare = 0.0
    /// Peak over RMS in dB.
    public var crestDB = 0.0
    /// How tightly the spectral peaks agree on a tuning.
    public var tuningStrength = 0.0
    /// The detected BPM, 0 when none.
    public var bpm = 0.0

    public init() {}
}

/// BPM, key and energy from a short clip: the web analyzer (`web/src/lib/audio/analyze.ts`, `dsp/`,
/// `fft.ts`) on Accelerate, with the same numbers for BPM and key, and energy v2 (`Energy`).
///
/// Pure math on samples: no files, no network, no state. Safe to call from any thread.
public enum Analyzer {
    /// Bumped whenever the results change, and stamped on every value, preview or whole file. 1 is the web's
    /// analyzer (every value from before versions were recorded); 2 is this port with energy v2; 3 is the
    /// first whole-file pipeline (`FullTrackAnalyzer`), which left previews as they were; 4 stores no preview
    /// tempo when the beat is weak (`keepsPreviewTempo`), which left whole files as they were; 5 reorders a
    /// whole file's top five keys with the key reranker (`KeyReranker`), which left previews as they were.
    public static let version = 5

    /// Previews: the version stamped on estimates, and per measure the oldest one still current. When a
    /// change moves one measure of previews, bump `version` and set that measure's floor to it, so only that
    /// measure is estimated again. Version 2 changed energy; BPM and key are the web's code, so the web's
    /// values stay. Version 3 changed only whole files, so no floor here moved. Version 4 changed which
    /// preview tempos are kept, not how any is read, and a stored preview tempo carries its reading's
    /// confidence, so the store clears the weak ones in place (`SongRepository.clearWeakPreviewTempos`)
    /// and no floor moved: no preview is fetched again for it. Version 5 changed only whole files.
    public static let versions = AnalyzerVersions(current: version, bpm: 1, key: 1, energy: 2)

    /// Whole files: the same counter, with floors of their own (docs/plans/analyzer.md, 3.3). A change to the
    /// whole-file windows or the model raises these and never re-reads a preview; a change to previews
    /// raises `versions` and never re-reads a file. Version 3 is the first whole-file pipeline. Version 5's key
    /// reranker raises only the key floor: each imported file is read once more, quietly, at the queue's own
    /// pace (one at a time on iPhone, at utility priority, paused in Low Power Mode, when hot and in the
    /// background), and its BPM and energy come back the same.
    public static let fullTrackVersions = AnalyzerVersions(current: version, bpm: 3, key: 5, energy: 3)

    /// The least `bpmConfidence` a preview's tempo is stored at. Below it the clip's beat is too weak to
    /// trust: on the tuning splits (previews-71 and GiantSteps' first 30 seconds), readings under 0.40 were 7
    /// wrong to 3 right, every wrong one a clip with almost no pulse (0.14 or less) read as a tempo no octave explains;
    /// from 0.40 up, right outnumbers wrong (docs/research/2026-11-24-preview-tempo.md). Whole files don't use it.
    public static let minPreviewTempoConfidence = 0.40

    /// Whether a preview's tempo is sure enough to store: a tempo, at `minPreviewTempoConfidence` or more.
    /// The one rule the app and the harness both use.
    public static func keepsPreviewTempo(bpm: Double, confidence: Double) -> Bool {
        bpm > 0 && confidence >= minPreviewTempoConfidence
    }

    /// The web's tempo fold, the house and pop convention: 160 and up only when it's clearly fast.
    public static let defaultTempoRange: Range<Double> = 78..<156

    /// Analyzes a mono clip.
    public static func analyze(samples: [Float], sampleRate: Double, tempoRange: Range<Double> = defaultTempoRange) -> AnalysisResult {
        analyze(channels: [samples], sampleRate: sampleRate, tempoRange: tempoRange)
    }

    /// Analyzes one or two channels (more are ignored), -1 to 1. Loudness counts every channel, as BS.1770
    /// does, so pass a stereo clip as two channels rather than a mono mix.
    public static func analyze(channels allChannels: [[Float]], sampleRate fs: Double, tempoRange: Range<Double> = defaultTempoRange) -> AnalysisResult {
        let channels = Array(allChannels.filter { !$0.isEmpty }.prefix(2))
        let mono = Resample.mixToMono(channels)
        let duration = fs > 0 ? Double(mono.count) / fs : 0

        let bands = Loudness.bands(channels, mono: mono, fs)
        let loudness = Loudness.measure(channels, fs)
        let lufs = loudness.integrated

        let factor = fs > 0 ? max(1, Int(jsRound(fs / Params.targetRate))) : 1
        let x = Resample.decimate(mono, factor: factor)
        let fs2 = fs / Double(factor)

        let onset = OnsetEnvelope.compute(x, fs: fs2)
        let tempo = Tempo.estimate(onset, bpmMin: tempoRange.lowerBound, bpmMax: tempoRange.upperBound)
        let chroma = Key.chroma(x, fs: fs2)
        let key = Key.estimate(chroma.chroma)

        var features = AnalysisFeatures()
        features.lufs = lufs
        features.peakLoudness = loudness.peakShortTerm
        features.lowLevel = bands.lowLevel
        features.brightness = onset.brightness
        features.onsetRate = onset.onsetRate
        features.fluxMean = onset.fluxMean
        features.pulseClarity = tempo.pulseClarity
        features.doubleRatio = tempo.doubleRatio
        features.offbeatRatio = tempo.offbeatRatio
        features.lowOffbeatRatio = tempo.lowOffbeatRatio
        features.kickConcentration = tempo.kickConcentration
        features.lowShare = bands.lowShare
        features.midShare = bands.midShare
        features.highShare = bands.highShare
        features.crestDB = bands.crestDB
        features.tuningStrength = chroma.tuningStrength
        features.bpm = tempo.bpm

        let silent = lufs <= -69
        return AnalysisResult(
            analyzerVersion: version,
            duration: duration,
            bpm: tempo.bpm,
            bpmConfidence: silent ? 0 : round3(tempo.confidence),
            bpmCandidates: tempo.candidates,
            beatOffset: round4(tempo.beatOffset),
            key: silent ? MusicalKey(tonic: 0, mode: .major) : key.key,
            keyConfidence: silent ? 0 : round3(key.confidence),
            keyCandidates: key.candidates,
            tuningCents: jsRound(chroma.tuningCents * 10) / 10,
            energy: silent ? 1 : Energy.rating(features),
            webEnergy: silent ? 1 : Energy.webRating(features),
            loudness: jsRound(lufs * 10) / 10,
            features: features
        )
    }

    /// The source every analyzer value carries: a whole local file is tier 2, a 30-second Apple preview is
    /// the last-resort estimate (tier 4).
    public static func valueSource(fullTrack: Bool) -> ValueSource {
        fullTrack ? .fullTrackAnalysis : .previewEstimate
    }
}
