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

    @Test("A night picked up again after it ended keeps its length and its songs, with Now mixed in at the moment it resumes")
    func resumed() {
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        night.mixIn(at: Self.t0.addingTimeInterval(600), in: nil)
        night.choose("c", source: .proven)
        night.mixIn(at: Self.t0.addingTimeInterval(1500), in: nil)
        night.choose("d", source: .proven)

        let later = Self.t0.addingTimeInterval(3 * 86_400)
        let back = night.resumed(at: later)
        #expect(back.id == night.id)
        #expect(back.played.map(\.songID) == ["a", "b", "c"])
        #expect(back.upNext == night.upNext, "Up Next comes back with it")
        #expect(back.now?.mixedInAt == later)
        #expect(back.duration(at: later) == 1500, "the night's length stays what it was")
        #expect(back.played[1].mixedInAt == later.addingTimeInterval(-900))
        let empty = BoothNight()
        #expect(empty.resumed(at: later) == empty, "an empty night has nothing to shift")
    }

    /// A night three songs in, with Up Next and a request on its way (c, then m, to z).
    private static func busyNight() -> BoothNight {
        var night = BoothNight.song("a", at: t0)
        night.choose("b", source: .proven)
        night.mixIn(at: t0.addingTimeInterval(300), in: nil)
        night.choose("c", source: .proven)
        night.mixIn(at: t0.addingTimeInterval(600), in: nil)
        night.choose("d", source: .proven)
        night.requestSong("z")
        night.setRoute(["c", "m", "z"], to: "z")
        return night
    }

    @Test("Songs deleted elsewhere leave the night: Now is the last one still there, and Up Next and the request go with theirs")
    func removingGoneSongs() {
        let night = Self.busyNight()
        func live(without gone: Set<String>) -> (String) -> String? { { id in gone.contains(id) ? nil : id } }

        var untouched = night
        let changed1 = untouched.followSongs { id in id }
        #expect(!changed1)
        #expect(untouched == night)

        var gone = night
        let changed2 = gone.followSongs(live(without: ["c"]))
        #expect(changed2)
        #expect(gone.nowID == "b", "Now was c, which is gone")
        #expect(gone.played.map(\.songID) == ["a", "b"])
        #expect(gone.upNext?.songID == "m", "the route's next song is still Up Next")

        var upNextGone = night
        let changed3 = upNextGone.followSongs(live(without: ["m"]))
        #expect(changed3)
        #expect(upNextGone.request == nil, "a route through a deleted song is dropped")
        #expect(upNextGone.nowID == "c")

        var everything = night
        let changed4 = everything.followSongs { _ in nil }
        #expect(changed4)
        #expect(everything.played.isEmpty, "the night's empty again; Booth asks what's playing")
        #expect(everything.upNext == nil)
        #expect(everything.request == nil)
    }

    @Test("Songs re-keyed mid-night stay in the night, in order, with Now unchanged, and Up Next and the request follow them")
    func followingReKeyedSongs() {
        let night = Self.busyNight()
        // The Apple Music backfill moved a, c, d and the route's m and z to am: IDs; b stayed as it was.
        let moves = ["a": "am:1", "c": "am:3", "d": "am:4", "m": "am:5", "z": "am:6"]
        var followed = night
        let changed5 = followed.followSongs { id in moves[id] ?? id }
        #expect(changed5)
        #expect(followed.played.map(\.songID) == ["am:1", "b", "am:3"], "the same songs in the same order")
        #expect(followed.nowID == "am:3", "Now is the song it was, under its new ID")
        #expect(followed.played.map(\.mixedInAt) == night.played.map(\.mixedInAt), "the times don't move")
        #expect(followed.played.map(\.source) == night.played.map(\.source))
        #expect(followed.upNext?.songID == "am:5", "the route's next song, re-keyed")
        #expect(followed.upNext?.source == night.upNext?.source)
        #expect(followed.request?.songID == "am:6")
        #expect(followed.request?.path == ["am:3", "am:5", "am:6"])
        #expect(followed.id == night.id)
        let changed6 = followed.followSongs { id in moves[id] ?? id }
        #expect(!changed6, "following twice changes nothing")

        // A chain of moves (a, then am:1, then am:9) is followed to the end through the alias map.
        let aliases = SongAliasMap([
            SongAlias(oldID: "a", newID: "am:1", createdAt: Self.t0), SongAlias(oldID: "am:1", newID: "am:9", createdAt: Self.t0),
        ])
        var chained = BoothNight.song("a", at: Self.t0)
        let changed7 = chained.followSongs { id in aliases.resolve(id) }
        #expect(changed7)
        #expect(chained.nowID == "am:9")

        // What Back remembers is followed too: undoing the last Mixed In brings the request back with new IDs.
        var withMemory = night
        withMemory.mixIn(at: Self.t0.addingTimeInterval(900), in: nil)
        let changed8 = withMemory.followSongs { id in moves[id] ?? id }
        #expect(changed8)
        withMemory.back()
        #expect(withMemory.request?.songID == "am:6")
    }

    @Test("The transitions a night went through are the saved ones between songs played one after another, each once, and not a Mixed In taken back")
    func transitionsGoneThrough() {
        let ab = Self.link("a", "b"), bc = Self.link("b", "c"), cd = Self.link("c", "d"), ca = Self.link("c", "a")
        let graph = TransitionGraph([ab, bc, cd, ca])
        var night = BoothNight.song("a", at: Self.t0)
        for (offset, next) in ["b", "c", "x"].enumerated() {
            night.choose(next, source: .picked)
            night.mixIn(at: Self.t0.addingTimeInterval(Double(offset + 1) * 300), in: nil)
        }
        // a to b and b to c are saved; c to x is untried; c to d was never played.
        #expect(night.transitionIDsGoneThrough(in: graph) == [ab.id, bc.id])

        // Back from x, then c into a: the hop to x never happened, and c to a did.
        night.back()
        night.clearUpNext()
        night.choose("a", source: .picked)
        night.mixIn(at: Self.t0.addingTimeInterval(1500), in: nil)
        #expect(night.transitionIDsGoneThrough(in: graph) == [ab.id, bc.id, ca.id])

        // A pair played twice counts once, and a song played alone goes through nothing.
        night.choose("b", source: .picked)
        night.mixIn(at: Self.t0.addingTimeInterval(1800), in: nil)
        #expect(night.transitionIDsGoneThrough(in: graph) == [ab.id, bc.id, ca.id])
        #expect(BoothNight.song("a", at: Self.t0).transitionIDsGoneThrough(in: graph).isEmpty)

        // The songs were re-keyed after the night was written down: the transitions moved with them, and the
        // night, still holding the old IDs, finds them by following.
        let moves = ["a": "am:1", "b": "am:2", "c": "am:3"]
        let moved = TransitionGraph([Self.link("am:1", "am:2"), Self.link("am:2", "am:3")])
        var old = BoothNight.song("a", at: Self.t0)
        for (offset, next) in ["b", "c"].enumerated() {
            old.choose(next, source: .picked)
            old.mixIn(at: Self.t0.addingTimeInterval(Double(offset + 1) * 300), in: nil)
        }
        #expect(old.transitionIDsGoneThrough(in: moved).isEmpty, "by the old IDs, nothing matches")
        #expect(old.transitionIDsGoneThrough(in: moved, following: { id in moves[id] ?? id }).count == 2)
        #expect(BoothNight().transitionIDsGoneThrough(in: graph).isEmpty)
    }

    @Test("A night has something mixed in once a song follows the first; one opened and left isn't worth keeping")
    func hasMixedIn() {
        #expect(!BoothNight().hasMixedIn, "an empty night")
        var night = BoothNight.song("a", at: Self.t0)
        #expect(!night.hasMixedIn, "one song picked, nothing after it")
        night.choose("b", source: .picked)
        #expect(!night.hasMixedIn, "Up Next isn't mixed in")
        night.mixIn(at: Self.t0.addingTimeInterval(300), in: nil)
        #expect(night.hasMixedIn)
        night.back()
        #expect(!night.hasMixedIn, "Back takes the Mixed In back")
        let set = Self.set(["a", "b"])
        #expect(!BoothNight.set(set, date: Self.t0).hasMixedIn, "a night on a set starts with its first song only")
    }
}
