import Foundation

/// One night in Booth (docs/design/booth.md): the songs played so far (the last is Now), the song picked to
/// mix into next (Up Next), and a request being routed to. Advanced only by hand: picking an option makes it
/// Up Next, and Mixed In moves Up Next into Now. Back takes the last Mixed In back. Nothing listens to the
/// decks.
///
/// It holds IDs only, and it's Codable, so the night survives a crash or a swipe away until End. The set
/// itself is read fresh from the library each time it's needed, so editing the set while Booth is open
/// moves what comes next; each played song remembers the set's slot it was played as (`SetItem.itemID`),
/// which survives a reorder.
///
/// The set's next song is the slot after the last slot played. Playing a song off the set (a request, a
/// detour along a proven link) leaves that alone, so the set picks up where it left off; playing a song
/// that's further down the set skips ahead to it.
public struct BoothNight: Codable, Sendable, Hashable, Identifiable {
    /// Where a song picked for Up Next came from.
    public enum Source: String, Codable, Sendable, Hashable {
        /// The set's next song (In the Set).
        case set
        /// A saved transition from Now (Proven).
        case proven
        /// Mix check's prediction (Could Work).
        case predicted
        /// The next song on a request's route.
        case route
        /// A requested song with no route to it: Up Next on its own, untried.
        case request
        /// Picked by search: the night's first song, or one put back from the night's list.
        case picked
    }

    /// One song played.
    public struct Played: Codable, Sendable, Hashable {
        public let songID: String
        /// The set's slot it was played as; nil off the set.
        public let slotID: String?
        /// When it was mixed in (for the first song, when the night began).
        public let mixedInAt: Date
        /// How it came up next; nil for the night's first song.
        public let source: Source?
        /// The request open when it was mixed in, so Back brings the route back with it.
        public let requestBefore: Request?
        /// It was the song requested, arrived at: the route mark in the constellation.
        public let wasRequest: Bool

        public init(
            songID: String, slotID: String? = nil, mixedInAt: Date, source: Source? = nil,
            requestBefore: Request? = nil, wasRequest: Bool = false
        ) {
            self.songID = songID
            self.slotID = slotID
            self.mixedInAt = mixedInAt
            self.source = source
            self.requestBefore = requestBefore
            self.wasRequest = wasRequest
        }
    }

    /// The song picked to mix into next.
    public struct UpNext: Codable, Sendable, Hashable {
        public let songID: String
        /// The set's slot, when it's played as one.
        public let slotID: String?
        public let source: Source

        public init(songID: String, slotID: String? = nil, source: Source) {
            self.songID = songID
            self.slotID = slotID
            self.source = source
        }
    }

    /// A request being routed to.
    public struct Request: Codable, Sendable, Hashable {
        /// The song asked for.
        public let songID: String
        /// The route there, Now first and the request last; nil while it's being found (after a pick, or a
        /// Mixed In off the route).
        public var path: [String]?

        public init(songID: String, path: [String]? = nil) {
            self.songID = songID
            self.path = path
        }

        /// This request with its song and route followed by `live` (`followSongs`); nil when the song, or a
        /// song on the route, is gone.
        func following(_ live: (String) -> String?) -> Request? {
            guard let songID = live(songID) else { return nil }
            guard let path else { return Request(songID: songID) }
            let followed = path.compactMap(live)
            return followed.count == path.count ? Request(songID: songID, path: followed) : nil
        }

        /// Hops left to the request.
        public var hops: Int? {
            path.map { $0.count - 1 }
        }
    }

    /// A UUID string.
    public let id: String
    /// The set or chain Booth plays from, if any.
    public let setID: String?
    /// Every song played, in order; the last is Now. Empty until the night's first song is picked.
    public private(set) var played: [Played]
    public private(set) var upNext: UpNext?
    public private(set) var request: Request?

    public init(id: String = UUID().uuidString, setID: String? = nil, played: [Played] = [],
                upNext: UpNext? = nil, request: Request? = nil) {
        self.id = id
        self.setID = setID
        self.played = played
        self.upNext = upNext
        self.request = request
    }

    /// A night on a song, with no set.
    public static func song(_ songID: String, at date: Date) -> BoothNight {
        BoothNight(played: [Played(songID: songID, mixedInAt: date)])
    }

    /// A night on a set, at `slotID` (by default its first slot). An empty set, or a slot it doesn't have,
    /// starts with nothing on: Booth asks what's playing.
    public static func set(_ setlist: Setlist, at slotID: String? = nil, date: Date) -> BoothNight {
        let item = slotID.map { id in setlist.items.first { $0.itemID == id } } ?? setlist.items.first
        return BoothNight(
            setID: setlist.id,
            played: item.map { [Played(songID: $0.songID, slotID: $0.itemID, mixedInAt: date)] } ?? []
        )
    }

    // MARK: - Reading

    public var now: Played? {
        played.last
    }

    /// What's on, or nil before the first song is picked.
    public var nowID: String? {
        played.last?.songID
    }

    /// Something was mixed in after the night's first song, so the night has a transition in it. A night that
    /// was only opened (one song picked, nothing after it) isn't one worth keeping: it doesn't go to Recent
    /// Nights, and a new night replaces it without asking.
    public var hasMixedIn: Bool {
        played.count > 1
    }

    /// Back has a Mixed In to take back. The first song stays: once something's on, something's on.
    public var canGoBack: Bool {
        played.count > 1
    }

    /// The song Back would return to.
    public var previousID: String? {
        played.count > 1 ? played[played.count - 2].songID : nil
    }

    /// Every song played tonight, Now included.
    public var playedIDs: Set<String> {
        Set(played.map(\.songID))
    }

    /// When the night began: its first song.
    public var startedAt: Date? {
        played.first?.mixedInAt
    }

    /// How long the night has run at `date`.
    public func duration(at date: Date) -> TimeInterval {
        startedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0
    }

    /// The last of the set's slots played: Now's, or the one before a detour off the set.
    public var lastSlotID: String? {
        played.last { $0.slotID != nil }?.slotID
    }

    /// The set's next song: the slot after the last slot played, with where it sits (0 based). Nil without
    /// a set (or for another set than this night's), and past the end of it. Before any slot is played, or
    /// once the last one played has been taken out of the set, it's the first slot whose song hasn't been
    /// played tonight.
    public func setNext(in setlist: Setlist?) -> (index: Int, item: SetItem)? {
        guard let setlist, setlist.id == setID else { return nil }
        let items = setlist.items
        if let lastSlotID, let index = items.firstIndex(where: { $0.itemID == lastSlotID }) {
            let next = index + 1
            return next < items.count ? (next, items[next]) : nil
        }
        let played = playedIDs
        guard let index = items.firstIndex(where: { !played.contains($0.songID) }) else { return nil }
        return (index, items[index])
    }

    // MARK: - Moving on

    /// The night's first song, picked from the empty state. Nothing happens once a song is on.
    @discardableResult
    public mutating func begin(with songID: String, in setlist: Setlist?, at date: Date) -> Bool {
        guard played.isEmpty else { return false }
        played = [Played(songID: songID, slotID: slot(for: songID, in: setlist), mixedInAt: date, source: nil)]
        return true
    }

    /// Makes a song Up Next. The set's slot comes with an In the Set pick; any other song further down the
    /// set is played as its slot when it's mixed in. A request's route stays: it's found again from the new
    /// Now after Mixed In. Picking Now does nothing. Returns whether Up Next changed.
    @discardableResult
    public mutating func choose(_ songID: String, slotID: String? = nil, source: Source) -> Bool {
        guard songID != nowID, !played.isEmpty else { return false }
        let next = UpNext(songID: songID, slotID: slotID, source: source)
        guard next != upNext else { return false }
        upNext = next
        return true
    }

    /// Clears Up Next.
    public mutating func clearUpNext() {
        upNext = nil
    }

    /// Mixed In: Up Next becomes Now. Along a request's route, the route moves on a song and its next song
    /// is Up Next; arriving at the request ends it. Off the route, the route waits to be found again from
    /// the new Now (`setRoute`). Returns the song mixed in, or nil with no Up Next.
    @discardableResult
    public mutating func mixIn(at date: Date, in setlist: Setlist?) -> Played? {
        guard let next = upNext, !played.isEmpty else { return nil }
        let arrived = request?.songID == next.songID
        let mixed = Played(
            songID: next.songID, slotID: next.slotID ?? slot(for: next.songID, in: setlist), mixedInAt: date,
            source: next.source, requestBefore: request, wasRequest: arrived
        )
        played.append(mixed)
        upNext = nil
        if arrived {
            request = nil
        } else if var open = request {
            if let path = open.path, path.count >= 3, path[1] == next.songID {
                let rest = Array(path.dropFirst())
                open.path = rest
                upNext = UpNext(songID: rest[1], source: .route)
            } else {
                open.path = nil
            }
            request = open
        }
        return mixed
    }

    /// Back: takes the last Mixed In back. The song before is Now again, the song mixed in is Up Next again,
    /// and the request open at the time comes back with its route. Returns the song taken back.
    @discardableResult
    public mutating func back() -> Played? {
        guard canGoBack else { return nil }
        let last = played.removeLast()
        upNext = UpNext(songID: last.songID, slotID: last.slotID, source: last.source ?? .picked)
        request = last.requestBefore
        return last
    }

    /// Back, again and again, until the song at `index` (0 based) is Now: the night's list going further.
    @discardableResult
    public mutating func back(to index: Int) -> Bool {
        guard index >= 0, index < played.count - 1 else { return false }
        while played.count > index + 1 { back() }
        return true
    }

    // MARK: - Coming back

    /// This night picked up again after it ended (Recent Nights' Resume): every time shifts so Now was mixed
    /// in at `date`, which keeps the night's length and each song's place in it, and Now's position estimate
    /// starts from its in cue again instead of counting the days since.
    public func resumed(at date: Date) -> BoothNight {
        guard let now else { return self }
        let shift = date.timeIntervalSince(now.mixedInAt)
        var night = self
        night.played = played.map { step in
            Played(
                songID: step.songID, slotID: step.slotID, mixedInAt: step.mixedInAt.addingTimeInterval(shift),
                source: step.source, requestBefore: step.requestBefore, wasRequest: step.wasRequest
            )
        }
        return night
    }

    /// Follows every song the night holds to where the library has it now, and drops the ones it no longer
    /// has. `live` gives a song's current ID: the same one while the song is there, the ID a re-key moved it
    /// to (the Apple Music backfill re-keys a song to its `am:` ID, here or on another device, and the old ID
    /// goes), or nil once it's deleted. It maps the songs played, Up Next, and the request and its route
    /// (and the request each played song remembers for Back). A song that comes back nil leaves the night's
    /// list, so Now is the last song still there; Up Next goes with its song, and so does a request whose
    /// song or route runs through one. The order, the times and Now stay as they were. Returns whether
    /// anything changed.
    @discardableResult
    public mutating func followSongs(_ live: (String) -> String?) -> Bool {
        var changed = false
        var followed: [Played] = []
        for step in played {
            guard let songID = live(step.songID) else {
                changed = true
                continue
            }
            let remembered = step.requestBefore.flatMap { $0.following(live) }
            let next = Played(
                songID: songID, slotID: step.slotID, mixedInAt: step.mixedInAt, source: step.source,
                requestBefore: remembered, wasRequest: step.wasRequest
            )
            if next != step { changed = true }
            followed.append(next)
        }
        if changed { played = followed }
        if let next = upNext {
            let songID = live(next.songID)
            if songID != next.songID {
                upNext = songID.map { UpNext(songID: $0, slotID: next.slotID, source: next.source) }
                changed = true
            }
        }
        if let open = request {
            let followedRequest = open.following(live)
            if followedRequest != open {
                request = followedRequest
                changed = true
            }
        }
        return changed
    }

    // MARK: - Request

    /// Asks for a route to `songID`. The route comes in with `setRoute`; until then Up Next stays as it
    /// was. Asking for Now does nothing.
    @discardableResult
    public mutating func requestSong(_ songID: String) -> Bool {
        guard songID != nowID, !played.isEmpty else { return false }
        request = Request(songID: songID)
        return true
    }

    /// The route to the request, found from Now: its next song becomes Up Next. With no route at all, the
    /// request becomes Up Next on its own (untried) and the request ends. A route for another request, or
    /// from another song than Now, is ignored (it was found before something changed). With
    /// `keepingUpNext`, a song picked while the route was being found again stays Up Next. Returns whether
    /// anything changed.
    @discardableResult
    public mutating func setRoute(_ path: [String]?, to songID: String, keepingUpNext: Bool = false) -> Bool {
        guard var open = request, open.songID == songID, let nowID else { return false }
        let keeps = keepingUpNext && upNext != nil
        guard let path else {
            request = nil
            if !keeps { upNext = UpNext(songID: songID, source: .request) }
            return true
        }
        guard path.count >= 2, path.first == nowID, path.last == songID else { return false }
        open.path = path
        request = open
        if !keeps { upNext = UpNext(songID: path[1], source: .route) }
        return true
    }

    /// ✕ on the route strip: the request ends. Up Next stays, since it's still a fine pick.
    public mutating func dropRequest() {
        request = nil
    }

    // MARK: - Slots

    /// The slot a song is played as: the first slot holding it after the last slot played (from the top,
    /// before any). A song only earlier in the set is off it.
    private func slot(for songID: String, in setlist: Setlist?) -> String? {
        guard let setlist, setlist.id == setID else { return nil }
        let items = setlist.items
        var start = 0
        if let lastSlotID, let index = items.firstIndex(where: { $0.itemID == lastSlotID }) {
            start = index + 1
        }
        guard start < items.count else { return nil }
        return items[start...].first { $0.songID == songID }?.itemID
    }
}

// MARK: - The night's hops

extension BoothNight {
    /// One hop of the night, from a played song into the next: the saved transition that runs that way, or
    /// nil when the pair was untried.
    public struct Hop: Sendable, Hashable {
        public let from: String
        public let to: String
        public let edge: TransitionGraph.Edge?

        public var isUntried: Bool { edge == nil }
    }

    /// The hops between the songs played, in order: one fewer than the songs.
    public func hops(in graph: TransitionGraph) -> [Hop] {
        guard played.count > 1 else { return [] }
        return (1..<played.count).map { i in
            let from = played[i - 1].songID, to = played[i].songID
            return Hop(from: from, to: to, edge: graph.bestEdge(from: from, to: to))
        }
    }

    /// The saved transitions the night actually went through, each once, in the order played: every hop from
    /// one played song into the next that is a saved transition (a mashup counts either way). What End Night
    /// marks Played. It reads the night as it ended, so a Mixed In taken back by Back isn't in it.
    ///
    /// With `live` (`followSongs`) the songs are read where the library has them now: a night kept by IDs that
    /// were re-keyed since still finds its transitions, which moved to the new IDs with the songs.
    public func transitionIDsGoneThrough(in graph: TransitionGraph, following live: (String) -> String? = { $0 }) -> [String] {
        var night = self
        night.followSongs(live)
        var seen: Set<String> = []
        return night.hops(in: graph).compactMap { $0.edge?.transition.id }.filter { seen.insert($0).inserted }
    }

    /// The pairs played tonight that aren't saved transitions, each once, in the order played: what End
    /// offers to save.
    public func untriedPairs(in graph: TransitionGraph) -> [(from: String, to: String)] {
        var seen: Set<[String]> = []
        return hops(in: graph).filter { $0.isUntried && $0.from != $0.to && seen.insert([$0.from, $0.to]).inserted }
            .map { ($0.from, $0.to) }
    }

    /// The key Now is played in, when the transition it was mixed in by shifts it (`Transition.toKey`, or a
    /// mashup's other end crossed backwards); nil when it plays as it is, or for the night's first song.
    public func nowPlayedKey(in graph: TransitionGraph) -> MusicalKey? {
        guard played.count > 1, let now else { return nil }
        return graph.bestEdge(from: played[played.count - 2].songID, to: now.songID)?.toPlayedKey
    }

    /// Where Now is at `date`, in seconds: Now's in cue (from the transition it was mixed in by, zero
    /// without one) plus the time since Mixed In. Nil for the night's first song, which nothing mixed in.
    public func position(at date: Date, in graph: TransitionGraph) -> TimeInterval? {
        guard played.count > 1, let now else { return nil }
        let previous = played[played.count - 2].songID
        let inCue = graph.bestEdge(from: previous, to: now.songID)?.cueIn ?? 0
        return inCue + max(0, date.timeIntervalSince(now.mixedInAt))
    }
}

extension TransitionGraph {
    /// The best saved transition that runs from `from` into `to` (a mashup counts either way), or nil.
    public func bestEdge(from: String, to: String) -> Edge? {
        outEdges(from).first { $0.to == to }
    }
}

extension TransitionGraph.Edge {
    /// Seconds into this edge's `from` song where the mix leaves it (a mashup's way back swaps the cues).
    public var cueOut: Double? {
        reversed ? transition.inAt : transition.outAt
    }

    /// Seconds into this edge's `to` song where the mix lands.
    public var cueIn: Double? {
        reversed ? transition.outAt : transition.inAt
    }
}
