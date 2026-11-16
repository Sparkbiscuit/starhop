/// The settings that sync between devices (docs/spec/data-model.md, Ideas, settings, local-only data).
/// Local-only state (bookmarks, caches, StoreKit) never goes here.
public struct SyncedSettings: Codable, Sendable, Hashable {
    /// The web's analyzer folds tempo into 78 to 156 BPM, the house and pop convention.
    public static let defaultTempoFoldRange: Range<Double> = 78..<156
    public static let defaultMaxPitchPercent = 6.0

    public var keyNotation: KeyNotation
    /// Tempos are folded by doubling or halving into this half-open range.
    public var tempoFoldRange: Range<Double>
    /// The most pitch change the mix check allows, in percent.
    public var maxPitchPercent: Double
    /// Whether the DJ mixes with key lock on, so a tempo change doesn't move the key.
    public var assumesKeyLock: Bool
    /// The mix check's learned weights by feature name (1.1). Nil until there are any.
    public var learnedMixCheckWeights: [String: Double]?
    /// Whether BPM and key may be estimated from Apple previews, the last-resort source (docs/spec/legal.md).
    public var allowsPreviewEstimates: Bool

    public init(
        keyNotation: KeyNotation = .camelot,
        tempoFoldRange: Range<Double> = SyncedSettings.defaultTempoFoldRange,
        maxPitchPercent: Double = SyncedSettings.defaultMaxPitchPercent,
        assumesKeyLock: Bool = true,
        learnedMixCheckWeights: [String: Double]? = nil,
        allowsPreviewEstimates: Bool = true
    ) {
        self.keyNotation = keyNotation
        self.tempoFoldRange = tempoFoldRange
        self.maxPitchPercent = maxPitchPercent
        self.assumesKeyLock = assumesKeyLock
        self.learnedMixCheckWeights = learnedMixCheckWeights
        self.allowsPreviewEstimates = allowsPreviewEstimates
    }

    /// Every setting is optional in storage, so settings saved by an older build keep the new defaults.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            keyNotation: try c.decode(.keyNotation, default: .camelot),
            tempoFoldRange: try c.decode(.tempoFoldRange, default: Self.defaultTempoFoldRange),
            maxPitchPercent: try c.decode(.maxPitchPercent, default: Self.defaultMaxPitchPercent),
            assumesKeyLock: try c.decode(.assumesKeyLock, default: true),
            learnedMixCheckWeights: try c.decodeIfPresent([String: Double].self, forKey: .learnedMixCheckWeights),
            allowsPreviewEstimates: try c.decode(.allowsPreviewEstimates, default: true)
        )
    }
}
