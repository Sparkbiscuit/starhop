import Foundation

/// What Booth offers after Now (docs/design/booth.md, The three things on screen): the link into Up Next,
/// then the options in their order. In the Set (the set's next song, with a set), Proven (your saved
/// transitions out of Now, best rating first), and Could Work, Mix check's predictions, which take
/// `predictionCandidates` and go below the proven ones.
///
/// An option that's Up Next leaves the list (its card lifts into Up Next's slot), and a song is offered
/// once: the set's next song isn't in Proven again. Values only: the app draws them and says them in words.
public struct BoothPlan: Sendable, Hashable {
    /// A saved transition out of Now.
    public struct Link: Sendable, Hashable, Identifiable {
        public let transition: Transition
        /// Where it goes.
        public let songID: String
        /// True for a mashup crossed from its second song to its first.
        public let reversed: Bool
        /// Seconds into Now where the mix leaves it.
        public let cueOut: Double?
        /// Seconds into the next song where the mix lands.
        public let cueIn: Double?
        /// The key Now is played in for this link, when it isn't its own (`Transition.fromKey`).
        public let nowKey: MusicalKey?
        /// The key the next song is played in for this link, when it isn't its own (`Transition.toKey`).
        public let nextKey: MusicalKey?
        /// The song has been played tonight already.
        public let wasPlayed: Bool

        /// The transition's ID, and which way it's crossed (a mashup's two ways are two links).
        public var id: String {
            reversed ? transition.id + ":back" : transition.id
        }

        public var kind: TransitionKind { transition.kind }
        public var rating: Rating { transition.rating }
        public var starred: Bool { transition.starred }
        public var status: TransitionStatus { transition.status }
        public var notes: String { transition.notes }
        public var technique: Technique? { transition.technique }
        public var bars: Int? { transition.bars }

        public init(edge: TransitionGraph.Edge, wasPlayed: Bool = false) {
            transition = edge.transition
            songID = edge.to
            reversed = edge.reversed
            cueOut = edge.cueOut
            cueIn = edge.cueIn
            nowKey = edge.fromPlayedKey
            nextKey = edge.toPlayedKey
            self.wasPlayed = wasPlayed
        }
    }

    /// The set's next song.
    public struct SetNext: Sendable, Hashable {
        /// Its slot in the set.
        public let item: SetItem
        /// Where the slot sits, 0 based.
        public let index: Int
        /// How many slots the set has.
        public let count: Int
        /// The saved transition from Now into it, when there is one.
        public let link: Link?

        public var songID: String { item.songID }
    }

    /// What's on; nil until the first song is picked.
    public let nowID: String?
    /// The saved transition from Now into Up Next, when there is one: its cues, notes and played key.
    public let upNextLink: Link?
    /// In the Set: nil without a set, past its end, when its song is Up Next or Now, or no longer in the
    /// library.
    public let setNext: SetNext?
    /// Proven: one per song, rating first, then the star, then status (played, tested, heard, idea), then
    /// the oldest; songs played tonight after all the rest. Without the set's next song and Up Next.
    public let proven: [Link]
    /// Songs Mix check mustn't offer: Now, Up Next, the set's next song, the proven ones, and every song
    /// played tonight.
    public let excludedFromPredictions: Set<String>
    /// Where Now sits in the set (0 based), when it was played as one of its slots: the Mix check's energy
    /// slope at that spot.
    public let nowIndex: Int?

    /// - Parameters:
    ///   - night: Now, Up Next, the set and the songs played.
    ///   - setlist: The night's set as it stands in the library, or nil.
    ///   - songs: The library. A song that isn't in it (or is deleted) is never offered.
    ///   - graph: The saved transitions.
    public init(night: BoothNight, setlist: Setlist?, songs: [Song], graph: TransitionGraph) {
        let live = Set(songs.lazy.filter { !$0.isDeleted }.map(\.id))
        let played = night.playedIDs
        let upNextID = night.upNext?.songID
        nowIndex = setlist?.id == night.setID
            ? night.now?.slotID.flatMap { slot in setlist?.items.firstIndex { $0.itemID == slot } }
            : nil
        guard let nowID = night.nowID, live.contains(nowID) else {
            self.nowID = nil
            upNextLink = nil
            setNext = nil
            proven = []
            excludedFromPredictions = played
            return
        }
        self.nowID = nowID

        // Sorted stably on top of the graph's own order (rating, star, oldest); a song reached by two links
        // keeps the better.
        var all: [(link: Link, order: Int)] = []
        for (order, edge) in graph.outEdges(nowID).enumerated() where live.contains(edge.to) && edge.to != nowID {
            all.append((Link(edge: edge, wasPlayed: played.contains(edge.to)), order))
        }
        all.sort { a, b in
            if a.link.wasPlayed != b.link.wasPlayed { return !a.link.wasPlayed }
            if a.link.rating != b.link.rating { return a.link.rating > b.link.rating }
            if a.link.starred != b.link.starred { return a.link.starred }
            if a.link.status != b.link.status { return a.link.status > b.link.status }
            return a.order < b.order
        }
        var seen: Set<String> = []
        let links = all.map(\.link).filter { seen.insert($0.songID).inserted }

        upNextLink = upNextID.flatMap { id in links.first { $0.songID == id } }
        let next = night.setNext(in: setlist).flatMap { next -> SetNext? in
            guard live.contains(next.item.songID), next.item.songID != upNextID, next.item.songID != nowID else { return nil }
            return SetNext(
                item: next.item, index: next.index, count: setlist?.items.count ?? 0,
                link: links.first { $0.songID == next.item.songID }
            )
        }
        setNext = next
        proven = links.filter { $0.songID != upNextID && $0.songID != next?.songID }

        var excluded = played.union(links.map(\.songID))
        if let upNextID { excluded.insert(upNextID) }
        if let next { excluded.insert(next.songID) }
        excludedFromPredictions = excluded
    }

    /// Could Work's pool (docs/spec/mix-check.md, Where it shows: "Booth mode: proven first, then
    /// predicted"): every live song but those `excludedFromPredictions` names, in the order given. Mix check
    /// scores each from Now, hides "Unlikely" and keeps the best five (`couldWorkLimit`). Empty with nothing
    /// on.
    public func predictionCandidates(from songs: [Song]) -> [Song] {
        guard nowID != nil else { return [] }
        return songs.filter { !$0.isDeleted && !excludedFromPredictions.contains($0.id) }
    }

    /// Could Work shows at most this many.
    public static let couldWorkLimit = 5
}
