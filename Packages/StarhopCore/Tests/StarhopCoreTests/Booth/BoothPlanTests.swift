import Foundation
import Testing
@testable import StarhopCore

@Suite("BoothPlan: In the Set, Proven, and Could Work's pool")
struct BoothPlanTests {
    static let t0 = BoothNightTests.t0

    static func songs(_ ids: [String]) -> [Song] {
        ids.map { RouteFixtures.song($0, key: "8A", bpm: 124, energy: 5) }
    }

    static func link(
        _ from: String, _ to: String, flames: Int = 0, starred: Bool = false, status: TransitionStatus = .idea,
        kind: TransitionKind = .transition, created: TimeInterval = 0, fromKey: String? = nil, toKey: String? = nil,
        outAt: Double? = nil, inAt: Double? = nil, notes: String = ""
    ) -> Transition {
        Transition(
            from: from, to: to, kind: kind, rating: Rating(flames), outAt: outAt, inAt: inAt, notes: notes,
            fromKey: fromKey.flatMap(Camelot.parseKey), toKey: toKey.flatMap(Camelot.parseKey), status: status,
            starred: starred, createdAt: t0.addingTimeInterval(created)
        )
    }

    static func plan(_ night: BoothNight, set: Setlist? = nil, songs: [String], links: [Transition]) -> BoothPlan {
        BoothPlan(night: night, setlist: set, songs: Self.songs(songs), graph: TransitionGraph(links))
    }

    @Test("Proven is rating first, then the star, then status, then the oldest")
    func order() {
        let links = [
            Self.link("now", "idea2", flames: 2, status: .idea, created: 1),
            Self.link("now", "played2", flames: 2, status: .played, created: 2),
            Self.link("now", "starred2", flames: 2, starred: true, status: .idea, created: 3),
            Self.link("now", "tested2old", flames: 2, status: .tested, created: 0),
            Self.link("now", "tested2new", flames: 2, status: .tested, created: 9),
            Self.link("now", "five", flames: 5, status: .idea, created: 4),
            Self.link("now", "zero", flames: 0, status: .played, created: 5),
        ]
        let ids = ["now"] + links.map(\.to)
        let plan = Self.plan(.song("now", at: Self.t0), songs: ids, links: links)
        #expect(plan.proven.map(\.songID) == ["five", "starred2", "played2", "tested2old", "tested2new", "idea2", "zero"])
    }

    @Test("A song played tonight goes after the rest")
    func playedLast() {
        let links = [Self.link("a", "b", flames: 1), Self.link("b", "a", flames: 5), Self.link("b", "c", flames: 1)]
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        night.mixIn(at: Self.t0, in: nil)
        let plan = Self.plan(night, songs: ["a", "b", "c"], links: links)
        #expect(plan.proven.map(\.songID) == ["c", "a"])
        #expect(plan.proven.last?.wasPlayed == true)
    }

    @Test("Each link carries its notes, cues and played keys, the cues the way it's crossed")
    func linkFacts() {
        let links = [
            Self.link("now", "b", flames: 4, fromKey: "11B", toKey: "2B", outAt: 192, inAt: 32, notes: "drop the vocal"),
            Self.link("c", "now", kind: .mashup, outAt: 40, inAt: 10),
        ]
        let plan = Self.plan(.song("now", at: Self.t0), songs: ["now", "b", "c"], links: links)
        let b = plan.proven.first { $0.songID == "b" }
        #expect(b?.notes == "drop the vocal")
        #expect(b?.cueOut == 192)
        #expect(b?.cueIn == 32)
        #expect(b?.nowKey == Camelot.parseKey("11B"))
        #expect(b?.nextKey == Camelot.parseKey("2B"))
        let c = plan.proven.first { $0.songID == "c" }
        #expect(c?.reversed == true)
        #expect(c?.cueOut == 10)
        #expect(c?.cueIn == 40)
        #expect(c?.id.hasSuffix(":back") == true)
    }

    @Test("A song reached by a transition and a mashup is offered once, the better link")
    func oneLinkPerSong() {
        let links = [Self.link("now", "b", flames: 1), Self.link("now", "b", flames: 4, kind: .mashup)]
        let plan = Self.plan(.song("now", at: Self.t0), songs: ["now", "b"], links: links)
        #expect(plan.proven.count == 1)
        #expect(plan.proven.first?.kind == .mashup)
    }

    @Test("Deleted songs, missing songs and tombstoned links are never offered")
    func liveOnly() {
        var gone = Self.link("now", "c", flames: 5)
        gone.deletedAt = Self.t0
        var songs = Self.songs(["now", "a", "c"])
        songs.append(RouteFixtures.song("d", deleted: true))
        let links = [Self.link("now", "a"), Self.link("now", "missing"), Self.link("now", "d"), gone]
        let plan = BoothPlan(night: .song("now", at: Self.t0), setlist: nil, songs: songs, graph: TransitionGraph(links))
        #expect(plan.proven.map(\.songID) == ["a"])
    }

    @Test("In the Set leads, with its link, and isn't offered again in Proven")
    func inTheSet() {
        let set = BoothNightTests.set(["now", "b", "c"])
        let links = [Self.link("now", "b", flames: 3), Self.link("now", "x", flames: 1)]
        let plan = Self.plan(.set(set, date: Self.t0), set: set, songs: ["now", "b", "c", "x"], links: links)
        #expect(plan.setNext?.songID == "b")
        #expect(plan.setNext?.index == 1)
        #expect(plan.setNext?.count == 3)
        #expect(plan.setNext?.link?.rating == 3)
        #expect(plan.proven.map(\.songID) == ["x"])
    }

    @Test("Up Next leaves the options, and its link gives Up Next its cues")
    func upNextLeavesOptions() {
        let set = BoothNightTests.set(["now", "b", "c"])
        let links = [Self.link("now", "b", flames: 3, outAt: 100), Self.link("now", "x", flames: 1, outAt: 200)]
        var night = BoothNight.set(set, date: Self.t0)
        night.choose("x", source: .proven)
        var plan = Self.plan(night, set: set, songs: ["now", "b", "c", "x"], links: links)
        #expect(plan.upNextLink?.cueOut == 200)
        #expect(plan.proven.isEmpty)
        #expect(plan.setNext?.songID == "b")
        night.choose("b", slotID: "slot-1", source: .set)
        plan = Self.plan(night, set: set, songs: ["now", "b", "c", "x"], links: links)
        #expect(plan.setNext == nil)
        #expect(plan.proven.map(\.songID) == ["x"])
        #expect(plan.upNextLink?.songID == "b")
    }

    @Test("Up Next with no saved transition from Now has no link")
    func untriedUpNext() {
        var night = BoothNight.song("now", at: Self.t0)
        night.choose("b", source: .predicted)
        let plan = Self.plan(night, songs: ["now", "b"], links: [])
        #expect(plan.upNextLink == nil)
    }

    @Test("Could Work's pool leaves out Now, Up Next, the set's next, Proven and every song played")
    func predictionPool() {
        let set = BoothNightTests.set(["a", "b", "c"])
        var night = BoothNight.set(set, date: Self.t0)
        night.choose("p", source: .proven)
        night.mixIn(at: Self.t0, in: set)
        night.choose("u", source: .predicted)
        let ids = ["a", "b", "c", "p", "u", "q", "r", "s"]
        let plan = Self.plan(night, set: set, songs: ids, links: [Self.link("p", "q")])
        #expect(plan.setNext?.songID == "b")
        let pool = plan.predictionCandidates(from: Self.songs(ids)).map(\.id)
        #expect(pool == ["c", "r", "s"])
    }

    @Test("Could Work from the Mix check never offers Now, Up Next, the set's next, Proven or a song played")
    func couldWorkPool() {
        let set = BoothNightTests.set(["a", "b"])
        var night = BoothNight.set(set, date: Self.t0)
        night.choose("p", source: .proven)
        night.mixIn(at: Self.t0, in: set)
        night.choose("u", source: .predicted)
        let ids = ["a", "b", "p", "u", "q", "r", "s", "t", "v", "w"]
        let songs = Self.songs(ids)
        let links = [Self.link("p", "q", flames: 4)]
        let graph = TransitionGraph(links)
        let plan = BoothPlan(night: night, setlist: set, songs: songs, graph: graph)
        let suggested = MixCheck.suggestions(
            after: songs[2], among: plan.predictionCandidates(from: songs), limit: BoothPlan.couldWorkLimit,
            context: MixCheck.Context(graph: graph)
        )
        #expect(!suggested.isEmpty)
        #expect(suggested.count <= BoothPlan.couldWorkLimit)
        #expect(Set(suggested.map(\.song.id)).isDisjoint(with: ["a", "b", "p", "u", "q"]))
        #expect(suggested.allSatisfy { $0.result.band != .proven && $0.result.band.isSuggestible })
    }

    @Test("Now's place in the set, when it was played as a slot; none off the set")
    func nowIndex() {
        let set = BoothNightTests.set(["a", "b", "c"])
        var night = BoothNight.set(set, at: "slot-1", date: Self.t0)
        #expect(Self.plan(night, set: set, songs: ["a", "b", "c", "x"], links: []).nowIndex == 1)
        night.choose("x", source: .proven)
        night.mixIn(at: Self.t0, in: set)
        #expect(Self.plan(night, set: set, songs: ["a", "b", "c", "x"], links: []).nowIndex == nil)
    }

    @Test("With nothing on there are no options")
    func emptyNight() {
        let set = BoothNightTests.set([])
        let plan = Self.plan(.set(set, date: Self.t0), set: set, songs: ["a"], links: [])
        #expect(plan.nowID == nil)
        #expect(plan.proven.isEmpty)
        #expect(plan.setNext == nil)
        #expect(plan.predictionCandidates(from: Self.songs(["a"])).isEmpty)
    }
}
