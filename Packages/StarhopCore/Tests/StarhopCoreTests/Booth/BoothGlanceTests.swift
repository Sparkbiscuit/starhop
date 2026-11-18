import Foundation
import Testing
@testable import StarhopCore

@Suite("BoothGlance: what the Live Activity shows of a night")
struct BoothGlanceTests {
    static let t0 = BoothNightTests.t0

    static func songs(_ ids: [String], key: String = "8A", bpm: Double = 124, durationMs: Int? = nil) -> [String: Song] {
        Dictionary(uniqueKeysWithValues: ids.map { id in
            var song = RouteFixtures.song(id, key: key, bpm: bpm, energy: 5)
            song.durationMs = durationMs
            return (id, song)
        })
    }

    static func glance(_ night: BoothNight, songs: [String: Song], links: [Transition]) -> BoothGlance? {
        let graph = TransitionGraph(links)
        let plan = BoothPlan(night: night, setlist: nil, songs: Array(songs.values), graph: graph)
        return BoothGlance(night: night, plan: plan, song: { songs[$0] }, graph: graph)
    }

    @Test("No Now, no glance: Booth opened empty starts nothing")
    func emptyNight() {
        #expect(Self.glance(BoothNight(), songs: Self.songs(["a"]), links: []) == nil)
    }

    @Test("The night's first song has no position, and nothing picked means no Up Next")
    func firstSong() throws {
        let night = BoothNight.song("a", at: Self.t0)
        let glance = try #require(Self.glance(night, songs: Self.songs(["a"], durationMs: 221_000), links: []))
        #expect(glance.nightID == night.id)
        #expect(glance.now.songID == "a")
        #expect(glance.now.title == "a")
        #expect(glance.now.key == Camelot.parseKey("8A"))
        #expect(!glance.now.isKeyShifted)
        #expect(glance.now.bpm == 124)
        #expect(glance.now.positionStart == nil)
        #expect(glance.now.length == 221)
        #expect(glance.next == nil)
    }

    @Test("After Mixed In the position starts at Mixed In's time minus Now's in cue")
    func positionStart() throws {
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        night.mixIn(at: Self.t0.addingTimeInterval(200), in: nil)
        let links = [BoothNightTests.link("a", "b", outAt: 190, inAt: 32)]
        let glance = try #require(Self.glance(night, songs: Self.songs(["a", "b"]), links: links))
        #expect(glance.now.songID == "b")
        #expect(glance.now.positionStart == Self.t0.addingTimeInterval(200 - 32))
        // The estimate the timer shows agrees with Booth's own, at any moment.
        let later = Self.t0.addingTimeInterval(260)
        let estimate = try #require(night.position(at: later, in: TransitionGraph(links)))
        #expect(later.timeIntervalSince(try #require(glance.now.positionStart)) == estimate)
    }

    @Test("A pick with no saved transition from Now is untried, with no cues")
    func untried() throws {
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("c", source: .predicted)
        let glance = try #require(Self.glance(night, songs: Self.songs(["a", "c"]), links: []))
        let next = try #require(glance.next)
        #expect(next.songID == "c")
        #expect(next.isUntried)
        #expect(next.cueOut == nil && next.cueIn == nil && next.technique == nil)
        #expect(next.key == Camelot.parseKey("8A"))
        #expect(!next.isKeyShifted)
    }

    @Test("A proven Up Next carries the link's cues, technique and played key")
    func proven() throws {
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        let link = Transition(
            from: "a", to: "b", rating: Rating(4), technique: .echo, outAt: 192, inAt: 32,
            toKey: Camelot.parseKey("2B"), status: .played, createdAt: Self.t0
        )
        let glance = try #require(Self.glance(night, songs: Self.songs(["a", "b"]), links: [link]))
        let next = try #require(glance.next)
        #expect(!next.isUntried)
        #expect(next.cueOut == 192)
        #expect(next.cueIn == 32)
        #expect(next.technique == .echo)
        #expect(next.key == Camelot.parseKey("2B"))
        #expect(next.isKeyShifted)
    }

    @Test("Mixed In by a shifting transition, Now shows the played key")
    func nowShifted() throws {
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        night.mixIn(at: Self.t0.addingTimeInterval(60), in: nil)
        let link = Transition(from: "a", to: "b", rating: Rating(3), toKey: Camelot.parseKey("2B"), status: .tested, createdAt: Self.t0)
        let glance = try #require(Self.glance(night, songs: Self.songs(["a", "b"]), links: [link]))
        #expect(glance.now.key == Camelot.parseKey("2B"))
        #expect(glance.now.isKeyShifted)
        // No in cue: the position starts at Mixed In.
        #expect(glance.now.positionStart == Self.t0.addingTimeInterval(60))
    }

    @Test("Back brings the old Now and Up Next back, and the glance with them")
    func back() throws {
        let songs = Self.songs(["a", "b"])
        let links = [BoothNightTests.link("a", "b", outAt: 190, inAt: 32)]
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        let before = try #require(Self.glance(night, songs: songs, links: links))
        night.mixIn(at: Self.t0.addingTimeInterval(200), in: nil)
        #expect(Self.glance(night, songs: songs, links: links) != before)
        night.back()
        #expect(Self.glance(night, songs: songs, links: links) == before)
    }

    @Test("The glance doesn't change while a song plays, so nothing is pushed until something moves")
    func stable() {
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        night.mixIn(at: Self.t0.addingTimeInterval(30), in: nil)
        let songs = Self.songs(["a", "b"])
        #expect(Self.glance(night, songs: songs, links: []) == Self.glance(night, songs: songs, links: []))
    }

    @Test("A deleted Now or Up Next isn't shown")
    func deleted() throws {
        var songs = Self.songs(["a", "b"])
        var night = BoothNight.song("a", at: Self.t0)
        night.choose("b", source: .proven)
        songs["b"]?.deletedAt = Self.t0
        #expect(try #require(Self.glance(night, songs: songs, links: [])).next == nil)
        songs["a"]?.deletedAt = Self.t0
        #expect(Self.glance(night, songs: songs, links: []) == nil)
    }
}
