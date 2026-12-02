import Foundation

/// The sample sky's rules (docs/design/sample-sky.md): when it shows, when it goes, what comes after it, and
/// what the free plan says inside it. Plain values, so the app's `SampleSky` only asks and the rules are tested
/// here (StarhopStoreTests, `SampleSkyTests`).
///
/// - **Shows** when asked from an empty library (onboarding's page 4, the empty Star Map's welcome), and again at
///   the next launch while it was showing (`SampleSkyMemory`).
/// - **Goes** when left (Leave the Sample), or by itself the moment the person's own library holds a song, by any
///   way in. Their library then takes its place, and the map shows their first song (`firstSong`).
public struct SampleSkyState: Sendable, Hashable {
    /// What changed, for the windows to follow.
    public enum Change: Sendable, Hashable {
        /// The sample came in.
        case explored
        /// Leave the Sample: back to the empty Star Map's welcome.
        case left
        /// Their own songs arrived: their library takes the sample's place, the map on `firstSongID`.
        case replaced(firstSongID: String?)
    }

    public private(set) var isShowing: Bool

    /// - Parameter remembered: whether it was showing when the app last ran (`SampleSkyMemory`).
    public init(remembered: Bool = false) {
        isShowing = remembered
    }

    /// Explore a Sample Sky. Only over an empty library: the ways in to it are only offered there.
    public mutating func explore(homeIsEmpty: Bool) -> Change? {
        guard !isShowing, homeIsEmpty else { return nil }
        isShowing = true
        return .explored
    }

    /// Leave the Sample, at once and with no question: nothing of theirs is in it.
    public mutating func leave() -> Change? {
        guard isShowing else { return nil }
        isShowing = false
        return .left
    }

    /// The person's own library changed. The moment it holds a song (Apple Music, Paste Notes, Read Screenshots,
    /// a file, djay, a Jot, or iCloud bringing one in), the sample goes and theirs takes its place.
    /// - Parameters:
    ///   - songs: their library's live songs.
    ///   - graph: their library's transitions.
    public mutating func homeChanged(songs: [Song], graph: TransitionGraph) -> Change? {
        guard isShowing, !songs.isEmpty else { return nil }
        isShowing = false
        return .replaced(firstSongID: Self.firstSong(songs: songs, graph: graph))
    }

    /// Their first song, where the map lands once their library takes the sample's place: the start of the
    /// longest chain among the songs in the order they came in (`LibraryModel.chainStartID`), so a jot's From,
    /// or the first of an import with no transitions.
    public static func firstSong(songs: [Song], graph: TransitionGraph) -> String? {
        let inOrder = songs.sorted { ($0.addedAt, $0.id) < ($1.addedAt, $1.id) }.map(\.id)
        return graph.chainStart(among: inOrder) ?? inOrder.first
    }
}

/// Whether the sample sky was showing, kept in the app's defaults so it comes back at the next launch, until it's
/// left or replaced (docs/design/sample-sky.md, It survives a relaunch). The flag is all it keeps: the sample is
/// restored fresh from the app's bundle each launch.
public struct SampleSkyMemory {
    public static let key = "sampleSky.showing"

    private let defaults: UserDefaults

    public init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isShowing: Bool {
        get { defaults.bool(forKey: Self.key) }
        nonmutating set {
            if newValue {
                defaults.set(true, forKey: Self.key)
            } else {
                defaults.removeObject(forKey: Self.key)
            }
        }
    }
}

/// What the free plan says in the sample sky (docs/design/sample-sky.md, Pro in the sample).
public enum SampleSkyGate: Sendable, Hashable {
    /// Go ahead, with no plans sheet.
    case allowed
    /// Not in the sample, and no plans sheet either: a sample is never sent anywhere as someone's own, and it
    /// never syncs.
    case notInSample
    /// As the free plan says for a library with nothing in it (the person's plan, Pro or not).
    case freePlan

    /// - Parameters:
    ///   - use: what the person is about to do in the sample.
    ///   - unlocksProFeatures: Booth and Find a Path (and the set's flow chart) work on the sample for everyone
    ///     (the art director's call, `SampleSky.unlocksProFeatures` in the app).
    public static func of(_ use: PlanUse, unlocksProFeatures: Bool) -> SampleSkyGate {
        switch use {
        // The sample has no limits of its own: its 53 transitions and its set are never theirs, so they count
        // against nothing, and nothing added to it does either.
        case .newTransitions, .newSet, .pastedNotes:
            return .allowed
        case let .feature(feature):
            switch feature {
            case .paths, .booth, .setFlowChart:
                return unlocksProFeatures ? .allowed : .freePlan
            case .exports, .sync:
                return .notInSample
            }
        }
    }
}
