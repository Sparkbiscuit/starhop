import Foundation
import Testing
@testable import StarhopCore

@Suite("BoothRoute: Request's route from Now")
struct BoothRouteTests {
    typealias F = RouteFixtures

    @Test("A saved transition into the request goes straight there, even when the keys clash")
    func savedDirect() {
        var songs = F.choices()
        songs.append(F.song("clash", key: "2B", bpm: 124, energy: 5))
        let route = BoothRoute.route(from: "start", to: "clash", songs: songs, transitions: [F.link("start", "clash")])
        #expect(route?.songIDs == ["start", "clash"])
        #expect(route?.untriedCount == 0)
    }

    @Test("A pair that mixes on its own goes straight there, untried")
    func goodDirect() {
        let route = BoothRoute.route(from: "start", to: "end", songs: F.choices(), transitions: [])
        #expect(route?.songIDs == ["start", "end"])
        #expect(route?.untriedCount == 1)
    }

    @Test("A request that clashes with Now routes through the library")
    func throughLibrary() throws {
        let songs = F.wheel()
        let route = try #require(BoothRoute.route(from: "1A-x", to: "7B-x", songs: songs, transitions: []))
        #expect(route.songIDs.first == "1A-x")
        #expect(route.songIDs.last == "7B-x")
        #expect(route.hopCount >= 2)
    }

    @Test("The route doesn't pass through songs played tonight while there's another way")
    func avoidsPlayed() throws {
        let songs = F.wheel()
        let first = try #require(BoothRoute.route(from: "1A-x", to: "7B-x", songs: songs, transitions: []))
        let played = Set(first.intermediateIDs)
        let second = try #require(BoothRoute.route(from: "1A-x", to: "7B-x", songs: songs, transitions: [], played: played))
        #expect(played.isDisjoint(with: second.intermediateIDs))
    }

    @Test("A library with only played songs between still finds a route")
    func fallsBackToPlayed() throws {
        let songs = [F.song("a", key: "1A", bpm: 124, energy: 5), F.song("m", key: "4A", bpm: 124, energy: 5),
                     F.song("z", key: "7A", bpm: 124, energy: 5)]
        let route = try #require(BoothRoute.route(from: "a", to: "z", songs: songs, transitions: [], played: ["m"]))
        #expect(route.songIDs.last == "z")
    }

    @Test("Saved hops count as tried; the rest are untried")
    func untriedCount() {
        let route = Route(
            songIDs: ["a", "b", "c"],
            hops: [
                Route.Hop(from: "a", to: "b", score: 1, reasons: [.savedTransition(kind: .transition, flames: 3, status: .tested, starred: false)]),
                Route.Hop(from: "b", to: "c", score: 0.6, reasons: [.missingKey]),
            ],
            score: 0.8
        )
        #expect(route.untriedCount == 1)
    }

    @Test("No route to Now itself, or to a song that isn't in the library")
    func noRoute() {
        #expect(BoothRoute.route(from: "start", to: "start", songs: F.choices(), transitions: []) == nil)
        #expect(BoothRoute.route(from: "start", to: "nowhere", songs: F.choices(), transitions: []) == nil)
    }
}
