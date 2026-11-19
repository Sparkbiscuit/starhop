import Foundation
import Testing
@testable import StarhopCore

@Suite("BoothNight: Now, Up Next, Mixed In and Back")
struct BoothNightTests {
    static let t0 = Date(timeIntervalSince1970: 1_000_000)

    static func set(_ songs: [String], id: String = "set") -> Setlist {
        Setlist(id: id, name: "Friday", items: songs.enumerated().map { SetItem(itemID: "slot-\($0.offset)", songID: $0.element) },
                createdAt: t0)
    }

    static func link(_ from: String, _ to: String, flames: Int = 3, outAt: Double? = nil, inAt: Double? = nil,
                     kind: TransitionKind = .transition) -> Transition {
        Transition(from: from, to: to, kind: kind, rating: Rating(flames), outAt: outAt, inAt: inAt, status: .tested, createdAt: t0)
    }

    // MARK: - Starting

    @Test("A night on a song has it on, with no set and nothing to go back to")
    func startOnSong() {
        let night = BoothNight.song("a", at: Self.t0)
        #expect(night.nowID == "a")
        #expect(night.setID == nil)
        #expect(!night.canGoBack)
        #expect(night.upNext == nil)
        #expect(night.startedAt == Self.t0)
    }

    @Test("A night on a set starts at its first slot, or the slot asked for")
    func startOnSet() {
        let set = Self.set(["a", "b", "c"])
        #expect(BoothNight.set(set, date: Self.t0).now?.slotID == "slot-0")
        let mid = BoothNight.set(set, at: "slot-1", date: Self.t0)
        #expect(mid.nowID == "b")
        #expect(mid.setNext(in: set)?.item.songID == "c")
    }

    @Test("An empty set starts with nothing on, and the first pick begins the night")
    func emptyThenBegin() {
        var night = BoothNight.set(Self.set([]), date: Self.t0)
        #expect(night.nowID == nil)
        let r1 = night.choose("x", source: .proven)
        #expect(!r1, "nothing to pick a next song for")
        let r2 = night.begin(with: "x", in: nil, at: Self.t0)
        #expect(r2)
        #expect(night.nowID == "x")
        let r3 = night.begin(with: "y", in: nil, at: Self.t0)
        #expect(!r3, "only once")
    }

    // MARK: - Up Next and Mixed In

    @Test("Picking an option makes it Up Next; Mixed In makes it Now and clears Up Next")
    func pickAndMixIn() {
        var night = BoothNight.song("a", at: Self.t0)
        let r4 = night.choose("b", source: .proven)
        #expect(r4)
        #expect(night.upNext?.songID == "b")
        let r5 = night.choose("b", source: .proven)
        #expect(!r5, "the same pick again changes nothing")
        let r6 = night.choose("a", source: .proven)
        #expect(!r6, "Now can't be next")
        let mixed = night.mixIn(at: Self.t0.addingTimeInterval(200), in: nil)
        #expect(mixed?.songID == "b")
        #expect(mixed?.source == .proven)
        #expect(night.nowID == "b")
        #expect(night.upNext == nil)
        #expect(night.played.map(\.songID) == ["a", "b"])
    }

    @Test("Mixed In with no Up Next does nothing")
    func mixInWithoutUpNext() {
        var night = BoothNight.song("a", at: Self.t0)
        let r7 = night.mixIn(at: Self.t0, in: nil)
        #expect(r7 == nil)
        #expect(night.played.count == 1)
    }

    @Test("A stray pick only changes the plan: Now stays until Mixed In")
    func strayPick() {
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        night.choose("c", source: .predicted)
        #expect(night.nowID == "a")
        #expect(night.upNext?.songID == "c")
        night.clearUpNext()
        #expect(night.upNext == nil)
    }

    // MARK: - Back

    @Test("Back takes Mixed In back: Now returns, and the song mixed in is Up Next again")
    func back() {
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        night.mixIn(at: Self.t0, in: nil)
        night.choose("c", source: .proven)
        #expect(night.previousID == "a")
        let taken = night.back()
        #expect(taken?.songID == "b")
        #expect(night.nowID == "a")
        #expect(night.upNext == BoothNight.UpNext(songID: "b", source: .proven))
        let r8 = night.back()
        #expect(r8 == nil, "the first song stays")
    }

    @Test("Back goes one step at a time; the night's list goes further")
    func backFurther() {
        var night = BoothNight.song("a", at: Self.t0)
        for id in ["b", "c", "d"] {
            night.choose(id, source: .proven)
            night.mixIn(at: Self.t0, in: nil)
        }
        let r9 = night.back(to: 1)
        #expect(r9)
        #expect(night.nowID == "b")
        #expect(night.upNext?.songID == "c")
        let r10 = night.back(to: 1)
        #expect(!r10, "already there")
        let r11 = night.back(to: 5)
        #expect(!r11)
    }

    // MARK: - The set

    @Test("Playing the set in order walks its slots")
    func walkSet() {
        let set = Self.set(["a", "b", "c"])
        var night = BoothNight.set(set, date: Self.t0)
        #expect(night.setNext(in: set)?.item.itemID == "slot-1")
        night.choose("b", slotID: "slot-1", source: .set)
        night.mixIn(at: Self.t0, in: set)
        #expect(night.now?.slotID == "slot-1")
        #expect(night.setNext(in: set)?.item.songID == "c")
        night.choose("c", slotID: "slot-2", source: .set)
        night.mixIn(at: Self.t0, in: set)
        #expect(night.setNext(in: set) == nil, "past the end")
    }

    @Test("A detour off the set leaves the set's next song where it was")
    func detour() {
        let set = Self.set(["a", "b", "c"])
        var night = BoothNight.set(set, date: Self.t0)
        night.choose("x", source: .proven)
        night.mixIn(at: Self.t0, in: set)
        #expect(night.now?.slotID == nil)
        #expect(night.setNext(in: set)?.item.songID == "b")
    }

    @Test("A song further down the set, picked any way, skips ahead to its slot")
    func skipAhead() {
        let set = Self.set(["a", "b", "c", "d"])
        var night = BoothNight.set(set, date: Self.t0)
        night.choose("c", source: .proven)
        night.mixIn(at: Self.t0, in: set)
        #expect(night.now?.slotID == "slot-2")
        #expect(night.setNext(in: set)?.item.songID == "d")
    }

    @Test("A song only earlier in the set is off it")
    func earlierIsOff() {
        let set = Self.set(["a", "b", "c"])
        var night = BoothNight.set(set, at: "slot-1", date: Self.t0)
        night.choose("a", source: .proven)
        night.mixIn(at: Self.t0, in: set)
        #expect(night.now?.slotID == nil)
        #expect(night.setNext(in: set)?.item.songID == "c")
    }

    @Test("Reordering the set moves what's next; the slot played keeps its place by ID")
    func reorder() {
        let set = Self.set(["a", "b", "c"])
        let night = BoothNight.set(set, date: Self.t0)
        var reordered = set
        reordered.items = [set.items[0], set.items[2], set.items[1]]
        #expect(night.setNext(in: reordered)?.item.songID == "c")
    }

    @Test("When the slot played leaves the set, next is the first song not played tonight")
    func slotRemoved() {
        let set = Self.set(["a", "b", "c"])
        var night = BoothNight.set(set, date: Self.t0)
        night.choose("b", slotID: "slot-1", source: .set)
        night.mixIn(at: Self.t0, in: set)
        var edited = set
        edited.items.remove(at: 1)
        #expect(night.setNext(in: edited)?.item.songID == "c")
    }

    @Test("Another set than the night's has no next song")
    func otherSet() {
        let night = BoothNight.set(Self.set(["a", "b"]), date: Self.t0)
        #expect(night.setNext(in: Self.set(["a", "b"], id: "other")) == nil)
        #expect(night.setNext(in: nil) == nil)
    }

    @Test("Back past a slot puts the set's next song back")
    func backRestoresSlot() {
        let set = Self.set(["a", "b", "c"])
        var night = BoothNight.set(set, date: Self.t0)
        night.choose("b", slotID: "slot-1", source: .set)
        night.mixIn(at: Self.t0, in: set)
        night.back()
        #expect(night.setNext(in: set)?.item.songID == "b")
        #expect(night.upNext?.slotID == "slot-1")
    }

    // MARK: - Request

    @Test("A route's next song is Up Next, and each Mixed In along it moves it on")
    func routeAdvances() {
        var night = BoothNight.song("a", at: Self.t0)
        let r12 = night.requestSong("z")
        #expect(r12)
        #expect(night.request?.path == nil)
        let r13 = night.setRoute(["a", "m", "n", "z"], to: "z")
        #expect(r13)
        #expect(night.upNext == BoothNight.UpNext(songID: "m", source: .route))
        #expect(night.request?.hops == 3)
        night.mixIn(at: Self.t0, in: nil)
        #expect(night.request?.path == ["m", "n", "z"])
        #expect(night.upNext?.songID == "n")
        night.mixIn(at: Self.t0, in: nil)
        #expect(night.upNext?.songID == "z")
        let arrived = night.mixIn(at: Self.t0, in: nil)
        #expect(arrived?.wasRequest == true)
        #expect(night.request == nil, "the strip clears on arrival")
        #expect(night.upNext == nil)
    }

    @Test("Mixing in a song off the route keeps the request, to be routed again from the new Now")
    func offRoute() {
        var night = BoothNight.song("a", at: Self.t0)
        night.requestSong("z")
        night.setRoute(["a", "m", "z"], to: "z")
        night.choose("q", source: .proven)
        #expect(night.request?.path == ["a", "m", "z"], "picking another option keeps the route")
        night.mixIn(at: Self.t0, in: nil)
        #expect(night.request?.songID == "z")
        #expect(night.request?.path == nil)
        #expect(night.upNext == nil)
        let r14 = night.setRoute(["a", "m", "z"], to: "z")
        #expect(!r14, "a route from the old Now is stale")
        let r15 = night.setRoute(["q", "z"], to: "z")
        #expect(r15)
        #expect(night.upNext?.songID == "z")
    }

    @Test("A route found again after a pick made meanwhile keeps that pick as Up Next")
    func keepsPickWhileRefinding() {
        var night = BoothNight.song("a", at: Self.t0)
        night.requestSong("z")
        night.setRoute(["a", "m", "z"], to: "z")
        night.choose("q", source: .proven)
        night.mixIn(at: Self.t0, in: nil)
        night.choose("p", source: .proven)
        let changed = night.setRoute(["q", "n", "z"], to: "z", keepingUpNext: true)
        #expect(changed)
        #expect(night.request?.path == ["q", "n", "z"])
        #expect(night.upNext?.songID == "p")
        night.clearUpNext()
        night.dropRequest()
        night.requestSong("z")
        night.setRoute(["q", "n", "z"], to: "z", keepingUpNext: true)
        #expect(night.upNext?.songID == "n", "with nothing picked, the route fills Up Next")
    }

    @Test("No route at all: the request is Up Next on its own, untried, and the request ends")
    func noRoute() {
        var night = BoothNight.song("a", at: Self.t0)
        night.requestSong("z")
        let r16 = night.setRoute(nil, to: "z")
        #expect(r16)
        #expect(night.upNext == BoothNight.UpNext(songID: "z", source: .request))
        #expect(night.request == nil)
    }

    @Test("A route for an older request is ignored; asking for Now does nothing")
    func staleRequest() {
        var night = BoothNight.song("a", at: Self.t0)
        let r17 = night.requestSong("a")
        #expect(!r17)
        night.requestSong("y")
        night.requestSong("z")
        let r18 = night.setRoute(["a", "y"], to: "y")
        #expect(!r18)
        #expect(night.upNext == nil)
    }

    @Test("✕ drops the request and keeps Up Next")
    func dropRequest() {
        var night = BoothNight.song("a", at: Self.t0)
        night.requestSong("z")
        night.setRoute(["a", "m", "z"], to: "z")
        night.dropRequest()
        #expect(night.request == nil)
        #expect(night.upNext?.songID == "m")
    }

    @Test("Back after arriving brings the request and its route back")
    func backBringsRequestBack() {
        var night = BoothNight.song("a", at: Self.t0)
        night.requestSong("z")
        night.setRoute(["a", "z"], to: "z")
        night.mixIn(at: Self.t0, in: nil)
        #expect(night.request == nil)
        night.back()
        #expect(night.request == BoothNight.Request(songID: "z", path: ["a", "z"]))
        #expect(night.upNext == BoothNight.UpNext(songID: "z", source: .route))
    }

    // MARK: - The night's hops, position and length

    @Test("Hops are dashed where the pair was untried; End offers each untried pair once")
    func hopsAndUntried() {
        let graph = TransitionGraph([Self.link("a", "b"), Self.link("c", "d", kind: .mashup)])
        var night = BoothNight.song("a", at: Self.t0)
        for id in ["b", "c", "a", "b", "c", "d"] {
            night.choose(id, source: .proven)
            night.mixIn(at: Self.t0, in: nil)
        }
        let hops = night.hops(in: graph)
        #expect(hops.count == 6)
        #expect(hops.map(\.isUntried) == [false, true, true, false, true, false])
        #expect(night.untriedPairs(in: graph).map { [$0.from, $0.to] } == [["b", "c"], ["c", "a"]])
    }

    @Test("A mashup counts both ways round")
    func mashupBothWays() {
        let graph = TransitionGraph([Self.link("b", "a", kind: .mashup)])
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        night.mixIn(at: Self.t0, in: nil)
        #expect(night.untriedPairs(in: graph).isEmpty)
    }

    @Test("The position is Now's in cue plus the time since Mixed In; none for the first song")
    func position() {
        let graph = TransitionGraph([Self.link("a", "b", outAt: 192, inAt: 32), Self.link("b", "c")])
        var night = BoothNight.song("a", at: Self.t0)
        #expect(night.position(at: Self.t0.addingTimeInterval(60), in: graph) == nil)
        night.choose("b", source: .proven)
        night.mixIn(at: Self.t0.addingTimeInterval(100), in: nil)
        #expect(night.position(at: Self.t0.addingTimeInterval(250), in: graph) == 182)
        night.choose("c", source: .proven)
        night.mixIn(at: Self.t0.addingTimeInterval(300), in: nil)
        #expect(night.position(at: Self.t0.addingTimeInterval(310), in: graph) == 10, "no in cue counts from zero")
    }

    @Test("Now plays in the key the transition it came in by shifts it to")
    func nowPlayedKey() {
        var shifted = Self.link("a", "b")
        shifted.toKey = Camelot.parseKey("2B")
        let graph = TransitionGraph([shifted, Self.link("b", "c")])
        var night = BoothNight.song("a", at: Self.t0)
        #expect(night.nowPlayedKey(in: graph) == nil)
        night.choose("b", source: .proven)
        night.mixIn(at: Self.t0, in: nil)
        #expect(night.nowPlayedKey(in: graph) == Camelot.parseKey("2B"))
        night.choose("c", source: .proven)
        night.mixIn(at: Self.t0, in: nil)
        #expect(night.nowPlayedKey(in: graph) == nil, "plays as it is")
    }

    @Test("A mashup crossed backwards swaps its cues")
    func reversedCues() {
        let graph = TransitionGraph([Self.link("b", "a", outAt: 50, inAt: 20, kind: .mashup)])
        let edge = graph.bestEdge(from: "a", to: "b")
        #expect(edge?.reversed == true)
        #expect(edge?.cueOut == 20)
        #expect(edge?.cueIn == 50)
    }

    @Test("Mixed in over a pair with a transition and a mashup, Now follows the link Up Next showed")
    func nowFollowsUpNextLink() {
        let t0 = Self.t0
        // Older and untried: lands 60s in, plays as it is. Newer and played: lands at 0:00, in 2B. Same flames.
        let idea = Transition(from: "a", to: "b", kind: .transition, inAt: 60, status: .idea, createdAt: t0)
        let mashup = Transition(
            from: "a", to: "b", kind: .mashup, inAt: 0, toKey: Camelot.parseKey("2B"), status: .played,
            createdAt: t0.addingTimeInterval(10)
        )
        let graph = TransitionGraph([idea, mashup])
        let songs = BoothPlanTests.songs(["a", "b"])
        var night = BoothNight.song("a", at: t0)
        night.choose("b", source: .proven)
        let plan = BoothPlan(night: night, setlist: nil, songs: songs, graph: graph)
        #expect(plan.upNextLink?.kind == .mashup)
        #expect(plan.upNextLink?.nextKey == Camelot.parseKey("2B"))

        let mixedAt = t0.addingTimeInterval(100)
        night.mixIn(at: mixedAt, in: nil)
        #expect(graph.bestEdge(from: "a", to: "b")?.transition.kind == .mashup)
        #expect(night.nowPlayedKey(in: graph) == Camelot.parseKey("2B"))
        #expect(night.position(at: mixedAt.addingTimeInterval(5), in: graph) == 5)
        let after = BoothPlan(night: night, setlist: nil, songs: songs, graph: graph)
        let glance = BoothGlance(night: night, plan: after, song: { id in songs.first { $0.id == id } }, graph: graph)
        #expect(glance?.now.key == Camelot.parseKey("2B"))
        #expect(glance?.now.positionStart == mixedAt)
    }

    @Test("Between two links on one pair, a higher rating beats status, and a full tie keeps the oldest, as in Up Next")
    func bestEdgeOrder() {
        let t0 = Self.t0
        let better = Transition(from: "a", to: "b", kind: .transition, rating: Rating(3), inAt: 60, status: .idea, createdAt: t0.addingTimeInterval(10))
        let played = Transition(from: "a", to: "b", kind: .mashup, rating: Rating(1), inAt: 0, status: .played, createdAt: t0)
        let byRating = TransitionGraph([better, played])
        var night = BoothNight.song("a", at: t0)
        night.choose("b", source: .proven)
        let songs = BoothPlanTests.songs(["a", "b"])
        #expect(BoothPlan(night: night, setlist: nil, songs: songs, graph: byRating).upNextLink?.kind == .transition)
        #expect(byRating.bestEdge(from: "a", to: "b")?.transition.kind == .transition)

        let older = Transition(from: "a", to: "b", kind: .mashup, inAt: 5, status: .tested, createdAt: t0)
        let newer = Transition(from: "a", to: "b", kind: .transition, inAt: 9, status: .tested, createdAt: t0.addingTimeInterval(10))
        let tied = TransitionGraph([newer, older])
        #expect(BoothPlan(night: night, setlist: nil, songs: songs, graph: tied).upNextLink?.kind == .mashup)
        #expect(tied.bestEdge(from: "a", to: "b")?.transition.kind == .mashup)
    }

    @Test("The night runs from its first song")
    func duration() {
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        night.mixIn(at: Self.t0.addingTimeInterval(600), in: nil)
        #expect(night.duration(at: Self.t0.addingTimeInterval(7800)) == 7800)
        #expect(BoothNight().duration(at: Self.t0) == 0)
    }

    // MARK: - Resume

    @Test("A night survives being written down and read back, request and all")
    func codable() throws {
        let set = Self.set(["a", "b", "c"])
        var night = BoothNight.set(set, date: Self.t0)
        night.choose("b", slotID: "slot-1", source: .set)
        night.mixIn(at: Self.t0.addingTimeInterval(180), in: set)
        night.requestSong("z")
        night.setRoute(["b", "m", "z"], to: "z")
        let data = try JSONEncoder().encode(night)
        let back = try JSONDecoder().decode(BoothNight.self, from: data)
        #expect(back == night)
    }
}
