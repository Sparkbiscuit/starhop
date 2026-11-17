/// A suggested way to hop from one song to another through songs in the library (`RouteFinder`).
///
/// It's values only. Each hop says how well it mixes as a number and why as data (`Reason`); the app turns
/// those into words from its string catalog, so nothing here is user-facing text.
public struct Route: Sendable, Hashable, Identifiable {
    /// One song into the next.
    public struct Hop: Sendable, Hashable {
        public let from: String
        public let to: String
        /// How well this hop works, 0 to 1. Harmony, tempo and energy make up to 0.7; a saved transition
        /// adds up to 0.3 more, so a hop Nick has tested and rated beats an untried one that merely fits.
        public let score: Double
        /// Why the hop scored as it did: the saved transition if there is one, then key, tempo and energy.
        public let reasons: [Reason]

        public init(from: String, to: String, score: Double, reasons: [Reason]) {
            self.from = from
            self.to = to
            self.score = score
            self.reasons = reasons
        }
    }

    /// One fact behind a hop's score.
    public enum Reason: Sendable, Hashable {
        /// The pair is already a saved transition (a mashup counts both ways round).
        case savedTransition(kind: TransitionKind, flames: Int, status: TransitionStatus, starred: Bool)
        /// How the keys relate: `kind` is same, up one, relative, and so on; `wheelSteps` and `score` come with it.
        case key(KeyRelation)
        /// How far the tempo moves, allowing half and double time: `pct` is the pitch change in percent
        /// ("+6 BPM" is the app's wording of `ratio` and `multiplier`).
        case tempo(TempoRelation)
        /// The energy moves `step` (negative is down); `towardTarget` is true when it ends closer to the
        /// last song's energy than it began.
        case energy(step: Int, towardTarget: Bool)
        /// One of the two songs has no key, so the hop scores lower.
        case missingKey
        /// One of the two songs has no tempo, so the hop scores lower.
        case missingTempo
        /// One of the two songs has no energy, so it scores as middling.
        case missingEnergy
    }

    /// Song IDs from the first song to the last, both included.
    public let songIDs: [String]
    /// One per step, so one fewer than `songIDs`.
    public let hops: [Hop]
    /// How good the whole route is, 0 to 1: mostly the average hop, pulled down by the weakest, so a route
    /// with one bad hop never looks good.
    public let score: Double

    public init(songIDs: [String], hops: [Hop], score: Double) {
        self.songIDs = songIDs
        self.hops = hops
        self.score = score
    }

    /// A route is its songs in order.
    public var id: [String] {
        songIDs
    }

    /// The number of hops: two for a route with one song in between.
    public var hopCount: Int {
        hops.count
    }

    /// The songs between the two ends, in order.
    public var intermediateIDs: [String] {
        Array(songIDs.dropFirst().dropLast())
    }
}
