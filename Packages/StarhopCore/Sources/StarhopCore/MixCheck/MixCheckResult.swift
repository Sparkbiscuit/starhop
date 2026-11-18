/// What the mix check says about one pair (docs/spec/mix-check.md), as values: the app writes the words.
public struct MixCheckResult: Sendable, Hashable {
    /// Proven, one of the four predicted bands, or unknown.
    public let band: MixBand
    /// The predicted score, 0 to 1. Nil for a proven pair (a saved transition is never scored) and for an
    /// unknown one.
    public let score: Double?
    /// For "Needs a trick", which one: pitch, a key shift or a cut. Nil for every other band, and for a
    /// pair that needs a trick no factor names.
    public let trick: MixTrick?
    /// The facts behind the band, for the one plain line of reasons.
    public let reasons: MixReasons
    /// The saved transition, when the pair is proven.
    public let transition: Transition?

    public init(band: MixBand, score: Double?, trick: MixTrick?, reasons: MixReasons, transition: Transition? = nil) {
        self.band = band
        self.score = score
        self.trick = trick
        self.reasons = reasons
        self.transition = transition
    }
}

/// The mix check's verdict on a pair, best first.
public enum MixBand: String, Sendable, Hashable, CaseIterable, Comparable {
    /// A saved transition: show its rating and notes, never a score.
    case proven
    /// 0.75 and up.
    case shouldWork
    /// 0.5 to 0.75, and every pair that only works with a key shift, past the maximum pitch, or with a pitch
    /// ride of up to 13% (whose score can be lower: the band is then the rest of the pair's).
    case needsTrick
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
        case .hard: 3
        case .unlikely: 4
        case .unknown: 5
        }
    }

    /// Better bands sort first: proven < shouldWork < needsTrick < hard < unlikely < unknown.
    public static func < (lhs: MixBand, rhs: MixBand) -> Bool {
        lhs.order < rhs.order
    }

    /// True for the bands a suggestion list shows: everything but unlikely and unknown.
    public var isSuggestible: Bool {
        self != .unlikely && self != .unknown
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
        /// The confidence the score was weighted by, 0 to 1: the lower of the two songs' key confidences.
        public let confidence: Double
        /// After the shift, the confidence weighting and nothing else.
        public let score: Double

        public init(
            from: MusicalKey, to: MusicalKey, relation: KeyRelation.Kind, shift: Int, isPlayedKey: Bool, drift: Int,
            confidence: Double, score: Double
        ) {
            self.from = from
            self.to = to
            self.relation = relation
            self.shift = shift
            self.isPlayedKey = isPlayedKey
            self.drift = drift
            self.confidence = confidence
            self.score = score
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
