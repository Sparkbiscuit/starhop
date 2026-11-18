/// What the mix check says about one pair (docs/spec/mix-check.md), as values: the app writes the words.
public struct MixCheckResult: Sendable, Hashable {
    /// Proven, one of the four predicted bands, or unknown.
    public let band: MixBand
    /// The predicted score, 0 to 1. Nil for a proven pair (a saved transition is never scored) and for an
    /// unknown one.
    public let score: Double?
    /// For "Needs a trick", which one: pitch, a key shift or a cut. Always set for that band (a pair in its
    /// range with no trick to name is "Worth a try"), nil for every other.
    public let trick: MixTrick?
    /// The facts behind the band, for the one plain line of reasons.
    public let reasons: MixReasons
    /// The saved transition, when the pair is proven.
    public let transition: Transition?
    /// What set the band, for "Needs a trick" and "Worth a try": the line says it first, so when it's cut
    /// off the part still showing explains the band. Nil for the other bands, whose line keeps the spec's
    /// order (tempo, key, energy).
    public let lead: Lead?

    /// The fact a line leads with.
    public enum Lead: String, Sendable, Hashable, CaseIterable {
        /// The tempo: a pitch ride, or past the maximum pitch.
        case tempo
        /// The keys: a clash that wants a cut, a key played in another key, or a key not known for sure.
        case key
        /// The shift the check suggests: "works if you pitch it down a semitone".
        case keyShift
        /// The energy step.
        case energy
        /// Genre and era.
        case genre
    }

    public init(
        band: MixBand, score: Double?, trick: MixTrick?, reasons: MixReasons, transition: Transition? = nil,
        lead: Lead? = nil
    ) {
        self.band = band
        self.score = score
        self.trick = trick
        self.reasons = reasons
        self.transition = transition
        self.lead = lead
    }

    /// True for the Library's Fits filter, the tight list: proven, Should work, and Needs a trick within the
    /// maximum pitch (6% by default). Pitch rides past it, Worth a try, Hard and Unlikely stay out of Fits;
    /// the rides still show in Try Next and Booth's Could Work.
    public var isTightFit: Bool {
        switch band {
        case .proven: true
        case .shouldWork, .needsTrick: !(reasons.tempo?.isOverMaxPitch ?? false)
        case .worthATry, .hard, .unlikely, .unknown: false
        }
    }
}

/// The mix check's verdict on a pair, best first.
public enum MixBand: String, Sendable, Hashable, CaseIterable, Comparable {
    /// A saved transition: show its rating and notes, never a score.
    case proven
    /// 0.75 and up.
    case shouldWork
    /// 0.5 to 0.75 with a trick to name (`MixCheckResult.trick`), and every pair that only works with a key
    /// shift, past the maximum pitch, or with a pitch ride of up to 13% (whose score can be lower: the band
    /// is then the rest of the pair's).
    case needsTrick
    /// 0.5 to 0.75 with no trick to name: it's genre and era, or a key the analyzer isn't sure of, that hold
    /// the pair back, and no trick fixes those. "Worth a try", in the same colour as Needs a trick.
    case worthATry
    /// 0.3 to 0.5.
    case hard
    /// Under 0.3: hidden from suggestions, so it has no colour.
    case unlikely
    /// Neither the tempo nor the key is known for both songs, so there's nothing worth saying.
    case unknown

    /// The band for a predicted score, before any cap.
    public init(score: Double) {
        switch score {
        case MixCheck.shouldWorkFrom...: self = .shouldWork
        case MixCheck.needsTrickFrom...: self = .needsTrick
        case MixCheck.hardFrom...: self = .hard
        default: self = .unlikely
        }
    }

    private var order: Int {
        switch self {
        case .proven: 0
        case .shouldWork: 1
        case .needsTrick: 2
        case .worthATry: 3
        case .hard: 4
        case .unlikely: 5
        case .unknown: 6
        }
    }

    /// Better bands sort first: proven < shouldWork < needsTrick < worthATry < hard < unlikely < unknown.
    public static func < (lhs: MixBand, rhs: MixBand) -> Bool {
        lhs.order < rhs.order
    }

    /// True for the bands a suggestion list shows: everything but unlikely and unknown.
    public var isSuggestible: Bool {
        self != .unlikely && self != .unknown
    }

    /// True for the predicted bands that fit: Should work, Needs a trick and Worth a try (not Hard). What
    /// Try Next, What Fits Next and the Library's Fits filter show.
    public var isFit: Bool {
        self == .shouldWork || self == .needsTrick || self == .worthATry
    }
}

/// What a pair in "Needs a trick" needs.
public enum MixTrick: String, Sendable, Hashable, CaseIterable {
    /// Ride the pitch: the tempo is a stretch, or past the maximum pitch.
    case pitch
    /// Play a song in another key: the shift the check found, or the played key the transition already
    /// names (`Transition.fromKey`, `toKey`).
    case keyShift
    /// Cut, drop or spin back rather than blend, which hides a key that doesn't fit.
    case cut
}

/// The facts behind a result. Each factor is nil when it was left out (its data is missing, or, for the
/// graph, it has nothing to say about the pair).
public struct MixReasons: Sendable, Hashable {
    /// "126 to 128 BPM (+1.6%)".
    public struct Tempo: Sendable, Hashable {
        public let fromBPM: Double
        public let toBPM: Double
        /// The multiple the second song is played at.
        public let multiplier: TempoRelation.Multiplier
        /// `(toBPM × multiplier / fromBPM − 1) × 100`, signed.
        public let percent: Double
        public let score: Double
        /// True past the user's maximum pitch: the band is "Needs a trick" at best.
        public let isOverMaxPitch: Bool

        public init(fromBPM: Double, toBPM: Double, multiplier: TempoRelation.Multiplier, percent: Double, score: Double, isOverMaxPitch: Bool) {
            self.fromBPM = fromBPM
            self.toBPM = toBPM
            self.multiplier = multiplier
            self.percent = percent
            self.score = score
            self.isOverMaxPitch = isOverMaxPitch
        }

        /// The size of the pitch change, in percent.
        public var pitch: Double { abs(percent) }
    }

    /// "8A to 9A", and "works if you pitch B down a semitone".
    public struct Key: Sendable, Hashable {
        /// The first song's key as it's played.
        public let from: MusicalKey
        /// The second song's key as it's played (its played key, or its own, moved by the tempo change
        /// without key lock), before any shift the check suggests.
        public let to: MusicalKey
        /// How `from` relates to `to`.
        public let relation: KeyRelation.Kind
        /// Semitones the check suggests moving the second song (−2 to 2, negative is down), 0 for none.
        public let shift: Int
        /// True when a transition plays one of the songs in another key than its own.
        public let isPlayedKey: Bool
        /// Semitones the tempo change moves the second song's key without key lock, 0 with it.
        public let drift: Int
        /// The lower of the two songs' key confidences, 0 to 1. From `MixCheck.fullKeyConfidence` (0.5) up it
        /// counts in full; under it the score is pulled toward the middle.
        public let confidence: Double
        /// After the shift, the confidence weighting and nothing else.
        public let score: Double
        /// True when either song's key is a preview estimate (not set by the user, not a played key): the line
        /// says "keys estimated" rather than the band dropping for it.
        public let isEstimated: Bool

        public init(
            from: MusicalKey, to: MusicalKey, relation: KeyRelation.Kind, shift: Int, isPlayedKey: Bool, drift: Int,
            confidence: Double, score: Double, isEstimated: Bool = false
        ) {
            self.from = from
            self.to = to
            self.relation = relation
            self.shift = shift
            self.isPlayedKey = isPlayedKey
            self.drift = drift
            self.confidence = confidence
            self.score = score
            self.isEstimated = isEstimated
        }

        /// True when the pair relies on a key shift: one the check suggests, or a played key.
        public var isShifted: Bool { shift != 0 || isPlayedKey }
    }

    /// "energy up one".
    public struct Energy: Sendable, Hashable {
        public let from: Int
        public let to: Int
        /// The intended change at this spot: 0 for a standalone pair.
        public let slope: Double
        public let score: Double

        public init(from: Int, to: Int, slope: Double, score: Double) {
            self.from = from
            self.to = to
            self.slope = slope
            self.score = score
        }

        public var step: Int { to - from }
    }

    /// What Nick's own transitions say about the pair.
    public struct Graph: Sendable, Hashable {
        /// Songs joined by a saved transition to both.
        public let sharedNeighbours: Int
        /// A saved A → x → B.
        public let hasBridge: Bool
        /// A saved B → A.
        public let hasReverse: Bool
        public let score: Double

        public init(sharedNeighbours: Int, hasBridge: Bool, hasReverse: Bool, score: Double) {
            self.sharedNeighbours = sharedNeighbours
            self.hasBridge = hasBridge
            self.hasReverse = hasReverse
            self.score = score
        }
    }

    /// Genre overlap and the gap between release years.
    public struct Genre: Sendable, Hashable {
        /// Jaccard over genres and tags, nil when either song has none.
        public let overlap: Double?
        /// Whole years between the releases, nil when either date is missing.
        public let yearGap: Int?
        public let score: Double

        public init(overlap: Double?, yearGap: Int?, score: Double) {
            self.overlap = overlap
            self.yearGap = yearGap
            self.score = score
        }
    }

    public var tempo: Tempo?
    public var key: Key?
    public var energy: Energy?
    public var graph: Graph?
    public var genre: Genre?

    public init(tempo: Tempo? = nil, key: Key? = nil, energy: Energy? = nil, graph: Graph? = nil, genre: Genre? = nil) {
        self.tempo = tempo
        self.key = key
        self.energy = energy
        self.graph = graph
        self.genre = genre
    }

    /// True when the tempo, the key or the energy is missing, so the line says what it was based on
    /// ("based on tempo and key only").
    public var isPartial: Bool {
        tempo == nil || key == nil || energy == nil
    }
}

/// A song a suggestion list offers next, with what the mix check says about it.
public struct MixSuggestion: Sendable, Hashable, Identifiable {
    public let song: Song
    public let result: MixCheckResult

    public init(song: Song, result: MixCheckResult) {
        self.song = song
        self.result = result
    }

    public var id: String { song.id }
}
