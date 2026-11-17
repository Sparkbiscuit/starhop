import Foundation
import Testing
@testable import StarhopCore

@Suite("RouteFinder: a way to hop between two songs")
struct RouteFinderTests {
    private func routes(
        _ songs: [Song], _ transitions: [Transition] = [], from: String = "start", to: String = "end",
        hops: ClosedRange<Int>? = nil, seed: UInt64 = 1, count: Int = 3
    ) -> [Route] {
        RouteFinder.routes(from: from, to: to, songs: songs, transitions: transitions, hops: hops, seed: seed, count: count)
    }

    // MARK: - Seeds

    @Test("The same seed gives the same routes, whatever order the library arrives in")
    func sameSeedSameRoutes() {
        let songs = RouteFixtures.choices()
        let links = [RouteFixtures.link("start", "mid-3"), RouteFixtures.link("mid-3", "end")]
        for seed: UInt64 in [0, 1, 42, .max] {
            let first = routes(songs, links, seed: seed)
            #expect(!first.isEmpty)
            #expect(routes(songs, links, seed: seed) == first)
            #expect(routes(songs.reversed(), links.reversed(), seed: seed) == first)
            var rng = SeededShuffle(seed: seed ^ 99)
            #expect(routes(songs.shuffled(using: &rng), links, seed: seed) == first)
        }
    }

    @Test("The noise is the same on every launch: pinned values, and one library's routes pinned too")
    func stableAcrossLaunches() {
        // FNV-1a and splitmix64 have published test values; Hasher would differ on every run.
        #expect(RouteNoise.hash("a") == 0xAF63_DC4C_8601_EC8C)
        #expect(RouteNoise.hash("") == 0xCBF2_9CE4_8422_2325)
        #expect(RouteNoise.mix(0) == 0xE220_A839_7B1D_CDAF)
        for bits in [0, 1, UInt64.max, 0x1234_5678_9ABC_DEF0] as [UInt64] {
            let u = RouteNoise.unit(bits), g = RouteNoise.gumbel(bits)
            #expect(u >= -1 && u < 1 && g.isFinite)
        }
        // The pair noise isn't symmetric.
        #expect(RouteNoise.pair(seed: 1, 2, 3) != RouteNoise.pair(seed: 1, 3, 2))
        let songs = RouteFixtures.choices()
        #expect(routes(songs, seed: 1).map(\.songIDs) == GoldenRoutes.seed1)
        #expect(routes(songs, seed: 2).map(\.songIDs) == GoldenRoutes.seed2)
        #expect(routes(songs, hops: 4...4, seed: 3).map(\.songIDs) == GoldenRoutes.fourHops)
    }

    @Test("Different seeds give different routes on a library with choices")
    func differentSeeds() {
        let songs = RouteFixtures.choices()
        let results = (UInt64(0)..<12).map { routes(songs, seed: $0) }
        #expect(Set(results.map { $0.map(\.songIDs) }).count >= 8, "twelve seeds gave too few different sets of routes")
        #expect(Set(results.map { $0[0].songIDs }).count >= 4, "twelve seeds gave too few different first routes")
        // Hops too: three hops have more room than two.
        let longer = (UInt64(0)..<12).map { routes(songs, hops: 4...4, seed: $0) }
        #expect(Set(longer.map { $0.map(\.songIDs) }).count >= 8)
    }

    @Test("The routes one call returns are all different, and each is a walk without repeats between the two songs")
    func distinctAndSimple() {
        let songs = RouteFixtures.choices()
        for seed: UInt64 in 0..<20 {
            for range in [nil, 3...3, 2...5] as [ClosedRange<Int>?] {
                let found = routes(songs, hops: range, seed: seed, count: 5)
                #expect(found.count == 5)
                #expect(Set(found.map(\.songIDs)).count == found.count)
                for route in found {
                    #expect(route.songIDs.first == "start")
                    #expect(route.songIDs.last == "end")
                    #expect(Set(route.songIDs).count == route.songIDs.count, "a song repeats in \(route.songIDs)")
                    #expect(route.hops.count == route.songIDs.count - 1)
                    for (hop, pair) in zip(route.hops, zip(route.songIDs, route.songIDs.dropFirst())) {
                        #expect(hop.from == pair.0 && hop.to == pair.1)
                        #expect((0...1).contains(hop.score))
                    }
                    #expect((0...1).contains(route.score))
                }
            }
        }
    }

    @Test("Count caps how many routes come back")
    func count() {
        let songs = RouteFixtures.choices()
        #expect(routes(songs, hops: 3...3, count: 6).count == 6)
        #expect(routes(songs, count: 1).count == 1)
        #expect(routes(songs).count == 3)
        #expect(routes(songs, count: 0).isEmpty)
        #expect(routes(songs, count: -2).isEmpty)
        // Two songs to choose between: two routes, however many are asked for.
        let few = Array(songs.prefix(4))
        #expect(routes(few, hops: 2...2, count: 10).count == 2)
    }

    @Test("The first route is the suggestion: usually the best, and asking again with another seed gives another")
    func firstRoute() {
        let songs = RouteFixtures.choices()
        let search = RouteSearch(from: "start", to: "end", songs: songs, transitions: [], seed: 0)!
        let best = search.candidates(hops: 2).map(\.score).max()!
        var firsts: [[String]] = []
        for seed: UInt64 in 0..<40 {
            let first = routes(songs, seed: seed)[0]
            #expect(first.score >= best - RouteSearch.margin - 1e-9)
            firsts.append(first.songIDs)
        }
        #expect(Set(firsts).count >= 6, "forty seeds gave only \(Set(firsts).count) different first routes")
        // The best route is the likeliest first, not the only one.
        let counts = Dictionary(firsts.map { ($0, 1) }, uniquingKeysWith: +)
        #expect(counts.values.max()! <= 20)
    }

    // MARK: - Hop counts

    @Test("A hop count is honoured exactly, and a range keeps to it")
    func hopCounts() {
        let songs = RouteFixtures.choices()
        for length in 1...6 {
            for seed: UInt64 in 0..<5 {
                let found = routes(songs, hops: length...length, seed: seed)
                #expect(!found.isEmpty)
                #expect(found.allSatisfy { $0.hopCount == length }, "asked for \(length) hops")
            }
        }
        // A range: every route is inside it, and a wide one can use more than one length.
        var lengths: Set<Int> = []
        for seed: UInt64 in 0..<20 {
            for route in routes(songs, hops: 2...5, seed: seed, count: 6) {
                #expect((2...5).contains(route.hopCount))
                lengths.insert(route.hopCount)
            }
        }
        #expect(lengths.count >= 2)
    }

    @Test("One hop is the two songs side by side, and a hop count the library can't fill gives nothing")
    func extremes() {
        let songs = RouteFixtures.choices(middles: 3)
        let direct = routes(songs, hops: 1...1)
        #expect(direct.count == 1)
        #expect(direct[0].songIDs == ["start", "end"])
        // Five songs: at most four hops, three songs in between.
        #expect(routes(songs, hops: 4...4).allSatisfy { $0.hopCount == 4 })
        #expect(!routes(songs, hops: 4...4).isEmpty)
        #expect(routes(songs, hops: 5...5).isEmpty)
        #expect(routes(songs, hops: 7...9).isEmpty)
        // A range that runs past what's possible is cut to it; one that starts below one is raised.
        #expect(routes(songs, hops: 0...Int.max, count: 20).allSatisfy { (1...4).contains($0.hopCount) })
        #expect(routes(songs, hops: -5...(-1)).isEmpty)
        // Two songs only: nothing in between to hop through.
        #expect(routes(Array(songs.prefix(2))).isEmpty)
        #expect(routes(Array(songs.prefix(2)), hops: 2...3).isEmpty)
    }

    @Test("With no hop count, an easy pair gets one song in between, and a pair far apart on the wheel gets a longer walk")
    func autoHops() {
        let songs = RouteFixtures.choices()
        for seed: UInt64 in 0..<10 {
            #expect(routes(songs, seed: seed).allSatisfy { $0.hopCount == 2 })
        }
        // 2B to 7A with only a few songs between: a clash in two or three hops, so it takes four.
        let sparse = [
            RouteFixtures.song("start", key: "2B", bpm: 124, energy: 5), RouteFixtures.song("end", key: "7A", bpm: 124, energy: 5),
            RouteFixtures.song("3B", key: "3B", bpm: 124, energy: 5), RouteFixtures.song("4B", key: "4B", bpm: 124, energy: 5),
            RouteFixtures.song("5B", key: "5B", bpm: 124, energy: 5), RouteFixtures.song("6B", key: "6B", bpm: 124, energy: 5),
            RouteFixtures.song("6A", key: "6A", bpm: 124, energy: 5),
        ]
        for seed: UInt64 in 0..<10 {
            let found = routes(sparse, seed: seed)
            #expect(!found.isEmpty)
            #expect(found.allSatisfy { $0.hopCount >= 4 }, "\(found.map(\.songIDs))")
            #expect(found.allSatisfy { !$0.keyKinds.contains(.clash) })
        }
    }

    @Test("When no length is good, the best routes it can find still come back")
    func bestEffort() {
        // Two far-apart keys and nothing to bridge them: every route clashes somewhere.
        let songs = [
            RouteFixtures.song("start", key: "1A", bpm: 124, energy: 5), RouteFixtures.song("end", key: "7B", bpm: 124, energy: 5),
            RouteFixtures.song("a", key: "4A", bpm: 124, energy: 5), RouteFixtures.song("b", key: "10B", bpm: 124, energy: 5),
        ]
        let found = routes(songs)
        #expect(!found.isEmpty)
        #expect(found.allSatisfy { $0.hopCount >= 2 })
    }

    // MARK: - The walk from 2B to 7A

    @Test("2B to 7A goes through keys that mix, hop by hop")
    func walkAcrossTheWheel() {
        let songs = RouteFixtures.wheel() + [
            RouteFixtures.song("start", key: "2B", bpm: 124, energy: 5), RouteFixtures.song("end", key: "7A", bpm: 124, energy: 5),
        ]
        let clashing: Set<KeyRelation.Kind> = [.clash, .unknown]
        for seed: UInt64 in 0..<10 {
            for range in [nil, 3...3, 4...4, 5...5, 3...6] as [ClosedRange<Int>?] {
                let found = routes(songs, hops: range, seed: seed)
                #expect(!found.isEmpty)
                for route in found {
                    #expect(route.keyKinds.count == route.hopCount)
                    #expect(clashing.isDisjoint(with: route.keyKinds), "\(route.songIDs) has a clash: \(route.keyKinds)")
                    #expect(route.hops.allSatisfy { $0.score >= RouteScoring.goodHop })
                    #expect(route.score >= RouteScoring.goodRoute)
                }
            }
        }
    }

    @Test("With room to spare, a walk takes the wheel's steps: a step, the relative, a boost, never a clash or a long jump")
    func smoothWalk() {
        // Songs on the B ring only, from 3B to 8B, so the walk has to go step by step or by boosts.
        var songs = [RouteFixtures.song("start", key: "2B", bpm: 124, energy: 5), RouteFixtures.song("end", key: "7A", bpm: 124, energy: 5)]
        for number in 3...8 {
            songs.append(RouteFixtures.song("\(number)B", key: "\(number)B", bpm: 124, energy: 5))
        }
        songs.append(RouteFixtures.song("7B", key: "7B", bpm: 124, energy: 5))
        songs.append(RouteFixtures.song("6A", key: "6A", bpm: 124, energy: 5))
        let smooth: Set<KeyRelation.Kind> = [.same, .up1, .down1, .relative, .boost2, .diagonal, .drop2]
        for seed: UInt64 in 0..<10 {
            for route in routes(songs, hops: 5...5, seed: seed) {
                #expect(route.keyKinds.filter { !smooth.contains($0) }.count <= 1, "\(route.songIDs): \(route.keyKinds)")
            }
        }
    }

    // MARK: - Saved transitions

    @Test("Songs Nick already has a tested link between are preferred, at every seed")
    func savedLinksPreferred() {
        // Twelve songs that fit equally well. Only the path through "pick" is one Nick has tested.
        var songs = [RouteFixtures.song("start", key: "8A", bpm: 124, energy: 5), RouteFixtures.song("end", key: "8A", bpm: 124, energy: 5)]
        for i in 0..<12 {
            songs.append(RouteFixtures.song("m\(i)", key: "8A", bpm: 124, energy: 5))
        }
        let links = [RouteFixtures.link("start", "m7", flames: 4, status: .tested), RouteFixtures.link("m7", "end", flames: 3, status: .played)]
        for seed: UInt64 in 0..<30 {
            let found = routes(songs, links, seed: seed, count: 3)
            #expect(found[0].songIDs == ["start", "m7", "end"], "seed \(seed): \(found[0].songIDs)")
            #expect(found[0].saved == [true, true])
            #expect(found[0].score > found[1].score)
        }
    }

    @Test("A tested link with decent harmony beats an untried hop that fits perfectly")
    func savedBeatsPerfect() {
        // "tested" is up two on the wheel (a boost, 0.62) both ways; "fresh" is the same key both ways.
        let songs = [
            RouteFixtures.song("start", key: "8A", bpm: 124, energy: 5), RouteFixtures.song("end", key: "10A", bpm: 124, energy: 5),
            RouteFixtures.song("tested", key: "9A", bpm: 124, energy: 5), RouteFixtures.song("fresh", key: "9A", bpm: 124, energy: 5),
        ]
        let links = [RouteFixtures.link("start", "tested", flames: 3, status: .tested), RouteFixtures.link("tested", "end", flames: 3, status: .tested)]
        for seed: UInt64 in 0..<20 {
            #expect(routes(songs, links, hops: 2...2, seed: seed, count: 1)[0].intermediateIDs == ["tested"])
        }
    }

    @Test("More flames and a better status make a stronger link")
    func strongerLinks() {
        let weak = RouteFixtures.link("a", "b", flames: 0, status: .idea)
        let flames = RouteFixtures.link("a", "b", flames: 5, status: .idea)
        let tested = RouteFixtures.link("a", "b", flames: 3, status: .tested)
        let played = RouteFixtures.link("a", "b", flames: 3, status: .played)
        let heard = RouteFixtures.link("a", "b", flames: 3, status: .heard)
        let fresh = RouteFixtures.link("a", "b", flames: 3, status: .idea)
        let all = [weak, fresh, heard, tested, played].map(RouteScoring.linkStrength)
        #expect(all == all.sorted() && Set(all).count == all.count)
        #expect(RouteScoring.linkStrength(flames) > RouteScoring.linkStrength(fresh))
        #expect(RouteScoring.linkStrength(weak) >= 0.55)
        let best = RouteScoring.linkStrength(RouteFixtures.link("a", "b", flames: 5, status: .played))
        #expect(best > 0.95 && best <= 1)
        // The better-tested of two routes through equal songs wins.
        let songs = [
            RouteFixtures.song("start", key: "8A", bpm: 124, energy: 5), RouteFixtures.song("end", key: "8A", bpm: 124, energy: 5),
            RouteFixtures.song("loved", key: "8A", bpm: 124, energy: 5), RouteFixtures.song("meh", key: "8A", bpm: 124, energy: 5),
        ]
        let links = [
            RouteFixtures.link("start", "loved", flames: 5, status: .played), RouteFixtures.link("loved", "end", flames: 5, status: .played),
            RouteFixtures.link("start", "meh", flames: 1, status: .idea), RouteFixtures.link("meh", "end", flames: 1, status: .idea),
        ]
        for seed: UInt64 in 0..<20 {
            let found = routes(songs, links, hops: 2...2, seed: seed, count: 2)
            #expect(found[0].intermediateIDs == ["loved"])
            #expect(found[0].saved == [true, true])
        }
    }

    @Test("A saved transition only counts in its own direction, but a mashup counts both ways")
    func linkDirection() {
        let songs = [
            RouteFixtures.song("start", key: "8A", bpm: 124, energy: 5), RouteFixtures.song("end", key: "8A", bpm: 124, energy: 5),
            RouteFixtures.song("backwards", key: "8A", bpm: 124, energy: 5), RouteFixtures.song("mashed", key: "8A", bpm: 124, energy: 5),
        ]
        // "end" into "backwards" into "start" is the wrong way round.
        let wrong = [RouteFixtures.link("end", "backwards", flames: 5, status: .played), RouteFixtures.link("backwards", "start", flames: 5, status: .played)]
        #expect(routes(songs, wrong, hops: 2...2, count: 4).allSatisfy { !$0.saved.contains(true) })
        let mash = [
            RouteFixtures.link("mashed", "start", flames: 5, status: .played, kind: .mashup),
            RouteFixtures.link("end", "mashed", flames: 5, status: .played, kind: .mashup),
        ]
        for seed: UInt64 in 0..<10 {
            #expect(routes(songs, mash, hops: 2...2, seed: seed, count: 1)[0].intermediateIDs == ["mashed"])
        }
    }

    @Test("A deleted transition, and one to a deleted song, count for nothing")
    func deletedLinks() {
        var gone = RouteFixtures.link("start", "m0", flames: 5, status: .played)
        gone.deletedAt = RouteFixtures.date
        var songs = [RouteFixtures.song("start", key: "8A", bpm: 124, energy: 5), RouteFixtures.song("end", key: "8A", bpm: 124, energy: 5)]
        songs += (0..<8).map { RouteFixtures.song("m\($0)", key: "8A", bpm: 124, energy: 5) }
        songs.append(RouteFixtures.song("ghost", key: "8A", bpm: 124, energy: 5, deleted: true))
        let links = [gone, RouteFixtures.link("start", "ghost", flames: 5, status: .played), RouteFixtures.link("ghost", "end", flames: 5, status: .played)]
        for seed: UInt64 in 0..<20 {
            let found = routes(songs, links, seed: seed, count: 5)
            #expect(found.allSatisfy { !$0.songIDs.contains("ghost") })
            #expect(found.allSatisfy { !$0.saved.contains(true) })
        }
    }

    // MARK: - Missing values

    @Test("A song with no key or tempo can be used, and scores lower than one that has both")
    func missingValues() {
        let ends = [RouteFixtures.song("start", key: "8A", bpm: 124, energy: 5), RouteFixtures.song("end", key: "9A", bpm: 124, energy: 5)]
        // Only songs with nothing known: the route exists, and says why it scores as it does.
        let blank = ends + [RouteFixtures.song("blank", energy: 5)]
        let only = routes(blank, hops: 2...2)
        #expect(only.count == 1)
        #expect(only[0].hops.allSatisfy { $0.reasons.contains(.missingKey) && $0.reasons.contains(.missingTempo) })

        // Next to a complete song, the incomplete ones lose at every seed, and the route is never one of them.
        let mixed = ends + [
            RouteFixtures.song("noKey", bpm: 124, energy: 5), RouteFixtures.song("noTempo", key: "8A", energy: 5),
            RouteFixtures.song("complete", key: "8A", bpm: 124, energy: 5), RouteFixtures.song("nothing"),
        ]
        for seed: UInt64 in 0..<20 {
            #expect(routes(mixed, hops: 2...2, seed: seed, count: 4).first?.intermediateIDs == ["complete"])
        }
        // With no complete song to use, the incomplete ones are used, the least incomplete first.
        let incomplete = Array(mixed.filter { $0.id != "complete" })
        for seed: UInt64 in 0..<20 {
            let found = routes(incomplete, hops: 2...2, seed: seed, count: 4)
            #expect(!found.isEmpty)
            #expect(["noKey", "noTempo"].contains(found[0].intermediateIDs[0]))
            #expect(!found.contains { $0.intermediateIDs == ["nothing"] && $0.score > found[0].score })
        }
        // And the same song scores lower for the missing value.
        let full = routes(ends + [RouteFixtures.song("m", key: "8A", bpm: 124, energy: 5)], hops: 2...2)[0]
        let noKey = routes(ends + [RouteFixtures.song("m", bpm: 124, energy: 5)], hops: 2...2)[0]
        let noTempo = routes(ends + [RouteFixtures.song("m", key: "8A", energy: 5)], hops: 2...2)[0]
        #expect(noKey.score < full.score)
        #expect(noTempo.score < full.score)
        #expect(noKey.hops[0].reasons.contains(.missingKey))
        #expect(noTempo.hops[0].reasons.contains(.missingTempo))
    }

    // MARK: - Energy and tempo

    @Test("Energy climbs toward the last song in smooth steps, and a dip or a leap is never what a route is built on")
    func energyWalk() {
        // One song at every energy from 1 to 10, all the same key and tempo.
        var songs: [Song] = []
        for energy in 1...10 {
            songs.append(RouteFixtures.song("e\(energy)", key: "8A", bpm: 124, energy: energy))
        }
        songs.append(RouteFixtures.song("start", key: "8A", bpm: 124, energy: 2))
        songs.append(RouteFixtures.song("end", key: "8A", bpm: 124, energy: 9))
        func energies(_ route: Route) -> [Int] {
            route.songIDs.map { id in
                switch id {
                case "start": 2
                case "end": 9
                default: Int(id.dropFirst()) ?? 0
                }
            }
        }
        for seed: UInt64 in 0..<20 {
            let found = routes(songs, hops: 4...4, seed: seed, count: 4)
            #expect(!found.isEmpty)
            for route in found {
                let steps = zip(energies(route), energies(route).dropFirst()).map { $1 - $0 }
                #expect(steps.allSatisfy { $0 <= 4 }, "a leap in \(energies(route))")
                #expect(steps.allSatisfy { $0 >= -1 }, "a dip in \(energies(route))")
            }
            // The best of them climbs without turning back.
            let best = found.max { $0.score < $1.score }!
            #expect(energies(best) == energies(best).sorted(), "\(energies(best))")
        }
    }

    @Test("The energy step scores smooth, toward the target, and middling when it's missing")
    func energyScores() {
        let score = RouteScoring.energyScore
        // Steps of none or one are full marks, and each step more costs a quarter.
        #expect(score(5, 5, 0) == 1 && score(5, 6, 0) == 1 && score(5, 4, 0) == 1)
        #expect(score(5, 7, 0) == 0.75 && score(5, 8, 0) == 0.5 && score(5, 9, 0) == 0.25 && score(5, 10, 0) == 0)
        // Toward the target is full marks; level while it's far costs a little; away costs more.
        #expect(score(3, 4, 9) == 1)
        #expect(score(3, 3, 9) == 0.85)
        #expect(score(3, 2, 9) < score(3, 3, 9))
        #expect(score(5, 4, 5) < score(5, 5, 5))
        // Missing: middling, and it can't hurt more than a leap does.
        #expect(score(0, 5, 5) == RouteScoring.missingEnergy)
        #expect(score(5, 0, 5) == RouteScoring.missingEnergy)
        #expect(score(5, 6, 0) == 1)
    }

    @Test("A hop's reasons say what happened, as data")
    func reasons() {
        let songs = [
            RouteFixtures.song("start", key: "8A", bpm: 120, energy: 4), RouteFixtures.song("end", key: "9A", bpm: 128, energy: 6),
            RouteFixtures.song("mid", key: "8A", bpm: 127.2, energy: 5),
        ]
        let link = RouteFixtures.link("start", "mid", flames: 4, status: .tested)
        let route = routes(songs, [link], hops: 2...2)[0]
        #expect(route.songIDs == ["start", "mid", "end"])
        let first = route.hops[0], second = route.hops[1]

        // start to mid: a saved link, the same key, up 6%, energy up one and toward the end.
        #expect(first.reasons.count == 4)
        #expect(first.reasons[0] == .savedTransition(kind: .transition, flames: 4, status: .tested, starred: false))
        guard case .key(let key) = first.reasons[1], case .tempo(let tempo) = first.reasons[2] else {
            Issue.record("expected a key and a tempo reason, got \(first.reasons)")
            return
        }
        #expect(key.kind == .same)
        #expect(tempo.multiplier == .single)
        #expect(abs(tempo.pct - 6) < 1e-9)
        #expect(tempo.direction == .up)
        #expect(first.reasons[3] == .energy(step: 1, towardTarget: true))

        // mid to end: no saved link, one step clockwise, a bit slower... faster by 0.6%, energy up one.
        #expect(second.reasons.count == 3)
        guard case .key(let relation) = second.reasons[0] else {
            Issue.record("expected the key first, got \(second.reasons)")
            return
        }
        #expect(relation.kind == .up1)
        #expect(second.reasons[2] == .energy(step: 1, towardTarget: true))
        #expect(first.score > second.score)
    }

    @Test("The search's tempo score is Camelot.tempoRelation's, to the last bit")
    func fastTempoScore() {
        var tempos: [Double] = [1, 60, 62, 64, 66.4, 70, 87.9, 93, 100, 119.5, 120, 124, 125.3, 128, 129, 132, 140, 174, 200, 256, 0.5]
        tempos += (0..<40).map { 60 + Double($0) * 3.37 }
        for a in tempos {
            for b in tempos {
                let expected = RouteScoring.tempoScore(Camelot.tempoRelation(a, b))
                #expect(RouteScoring.tempoScore(a, b) == expected, "\(a) into \(b)")
            }
        }
    }

    @Test("Half and double time count as the same tempo")
    func halfAndDoubleTime() {
        let songs = [
            RouteFixtures.song("start", key: "8A", bpm: 128, energy: 5), RouteFixtures.song("end", key: "8A", bpm: 128, energy: 5),
            RouteFixtures.song("slow", key: "8A", bpm: 64, energy: 5), RouteFixtures.song("far", key: "8A", bpm: 100, energy: 5),
        ]
        for seed: UInt64 in 0..<10 {
            let found = routes(songs, hops: 2...2, seed: seed, count: 2)
            #expect(found[0].intermediateIDs == ["slow"], "64 is half of 128")
        }
        let slow = routes(songs, hops: 2...2, count: 2)[0].hops[0]
        guard case .tempo(let relation) = slow.reasons[1] else {
            Issue.record("expected a tempo reason, got \(slow.reasons)")
            return
        }
        #expect(relation.multiplier == .double)
        #expect(abs(relation.pct) < 1e-9)
    }

    // MARK: - Good routes

    /// The best score over every route of `hops` hops, by trying them all.
    private func bestScore(_ songs: [Song], _ transitions: [Transition], hops: Int) -> Double {
        let search = RouteSearch(from: "start", to: "end", songs: songs, transitions: transitions, seed: 0)!
        var best = 0.0
        func walk(_ path: [Int]) {
            if path.count == hops {
                let full = path + [search.target]
                let scores = zip(full, full.dropFirst()).map { search.hop($0, $1).score }
                best = max(best, RouteScoring.routeScore(sum: scores.reduce(0, +), weakest: scores.min()!, hops: hops))
                return
            }
            for next in search.middles where !path.contains(next) {
                walk(path + [next])
            }
        }
        walk([search.start])
        return best
    }

    @Test("Every route returned is close to the best one that exists, whatever the seed")
    func goodWhateverTheSeed() {
        let library = RouteFixtures.random(count: 11, links: 14, seed: 5)
        var songs = library.songs
        songs[0] = RouteFixtures.song("start", key: "5A", bpm: 122, energy: 4)
        songs[1] = RouteFixtures.song("end", key: "6B", bpm: 130, energy: 8)
        let transitions = library.transitions.map { t in
            RouteFixtures.link(t.from == "s0" ? "start" : t.from == "s1" ? "end" : t.from, t.to == "s0" ? "start" : t.to == "s1" ? "end" : t.to, flames: t.rating.value, status: t.status)
        }
        for length in 2...4 {
            let best = bestScore(songs, transitions, hops: length)
            var topScores: [Double] = []
            for seed: UInt64 in 0..<25 {
                let found = routes(songs, transitions, hops: length...length, seed: seed, count: 3)
                #expect(!found.isEmpty)
                #expect(found.allSatisfy { $0.score >= best - RouteSearch.margin - 1e-9 }, "length \(length), seed \(seed)")
                topScores.append(found[0].score)
            }
            // And the search does find the best, or something within a hair of it, most of the time.
            #expect(topScores.max()! >= best - 0.02, "length \(length): best \(best), found \(topScores.max()!)")
        }
    }

    @Test("The beam finds routes about as good as a much wider beam does, well inside the margin")
    func beamIsNearOptimal() {
        var worstGap = 0.0
        for librarySeed: UInt64 in [7, 9] {
            let library = RouteFixtures.house(count: 150, links: 250, seed: librarySeed)
            for (a, b) in [("s1", "s90"), ("s20", "s21"), ("s149", "s3"), ("s60", "s61"), ("s100", "s7")] {
                let search = RouteSearch(from: a, to: b, songs: library.songs, transitions: library.transitions, seed: 4)!
                for length in 2...5 {
                    let narrow = search.candidates(hops: length).map(\.score).max()!
                    let wide = search.candidates(hops: length, width: 100).map(\.score).max()!
                    worstGap = max(worstGap, wide - narrow)
                }
            }
        }
        #expect(worstGap < RouteSearch.margin, "the beam fell \(worstGap) short of the wide one")
    }

    @Test("The beam is as wide as the library allows: 500 songs keep ten, Nick's thirty-two keep sixty")
    func beamWidths() {
        func width(_ count: Int) -> Int {
            let library = RouteFixtures.house(count: count, links: 0, seed: 1)
            return RouteSearch(from: "s0", to: "s1", songs: library.songs, transitions: [], seed: 0)!.defaultWidth
        }
        #expect(width(500) == 10)
        #expect(width(150) == 33)
        #expect(width(32) == 60)
        #expect(width(4) == 10)
    }

    @Test("With no data at all, the routes are the shortest there are")
    func noDataShortest() {
        let blank = (0..<60).map { RouteFixtures.song("b\($0)") }
        for seed: UInt64 in 0..<10 {
            let found = routes(blank, from: "b1", to: "b2", seed: seed)
            #expect(found.count == 3)
            #expect(found.allSatisfy { $0.hopCount == 2 })
        }
    }

    @Test("The score of a route is the one its hops add up to")
    func scoresAddUp() {
        let songs = RouteFixtures.choices()
        let links = [RouteFixtures.link("start", "mid-2"), RouteFixtures.link("mid-2", "end", flames: 5, status: .played)]
        for route in routes(songs, links, hops: 2...4, count: 6) {
            let scores = route.hops.map(\.score)
            let expected = RouteScoring.routeScore(sum: scores.reduce(0, +), weakest: scores.min()!, hops: scores.count)
            #expect(abs(route.score - expected) < 1e-12)
        }
    }

    // MARK: - Guards

    @Test("Missing songs, the same song twice and deleted songs give nothing, or are never used")
    func guards() {
        let songs = RouteFixtures.choices(middles: 6) + [RouteFixtures.song("gone", key: "8A", bpm: 124, energy: 5, deleted: true)]
        #expect(routes(songs, from: "nobody").isEmpty)
        #expect(routes(songs, to: "nobody").isEmpty)
        #expect(routes(songs, from: "start", to: "start").isEmpty)
        #expect(routes(songs, from: "gone", to: "end").isEmpty)
        #expect(routes(songs, from: "start", to: "gone").isEmpty)
        #expect(routes([], from: "a", to: "b").isEmpty)
        for seed: UInt64 in 0..<20 {
            #expect(routes(songs, hops: 2...4, seed: seed, count: 10).allSatisfy { !$0.songIDs.contains("gone") })
        }
    }

    @Test("Songs whose IDs look alike, or contain separators, can't be confused")
    func awkwardIDs() {
        let ids = ["am:1", "am:1>2", "am:1>2>3", "file:a b", "é", "e\u{301}", ""]
        let songs = ids.map { RouteFixtures.song($0, key: "8A", bpm: 124, energy: 5) }
        let found = routes(songs, from: "am:1", to: "é", hops: 2...3, count: 5)
        #expect(!found.isEmpty)
        #expect(found.allSatisfy { $0.songIDs.first == "am:1" && $0.songIDs.last == "é" })
        #expect(found.allSatisfy { Set($0.songIDs).count == $0.songIDs.count })
    }

    // MARK: - Size

    @Test("500 songs and their transitions take under 50 milliseconds")
    func fiveHundred() {
        let library = RouteFixtures.house(count: 500, links: 900, seed: 2026)
        let pairs = [("s3", "s77"), ("s10", "s400"), ("s250", "s251"), ("s499", "s0"), ("s123", "s321"), ("s77", "s3")]
        let clock = ContinuousClock()
        var slowest = Duration.zero
        var total = Duration.zero
        for (a, b) in pairs {
            for hops in [nil, 3...3, 2...4] as [ClosedRange<Int>?] {
                // The fastest of three: a busy machine slows one run, not all three.
                var found: [Route] = []
                var elapsed = Duration.seconds(10)
                for _ in 0..<3 {
                    elapsed = min(elapsed, clock.measure {
                        found = RouteFinder.routes(from: a, to: b, songs: library.songs, transitions: library.transitions, hops: hops, seed: 11)
                    })
                }
                #expect(!found.isEmpty, "\(a) to \(b), hops \(String(describing: hops))")
                slowest = max(slowest, elapsed)
                total += elapsed
            }
        }
        print("Routes, 500 songs: slowest \(slowest), mean \(total / (pairs.count * 3))")
        #expect(slowest < .milliseconds(50), "the slowest of \(pairs.count * 3) searches took \(slowest)")
    }

    @Test("A library with no keys, tempos or energies, and the worst case (a pair nothing can bridge), stay quick")
    func worstCases() {
        let clock = ContinuousClock()
        // No data: every length is tried, up to the longest.
        let blank = (0..<500).map { RouteFixtures.song("b\($0)") }
        var found: [Route] = []
        let blankTime = clock.measure {
            found = RouteFinder.routes(from: "b1", to: "b2", songs: blank, transitions: [], seed: 5)
        }
        #expect(!found.isEmpty)
        // Random keys and tempos: far-apart pairs go through the longest walks.
        let random = RouteFixtures.random(count: 500, links: 900, seed: 2026)
        var slowest = Duration.zero
        for (a, b) in [("s3", "s77"), ("s10", "s400"), ("s499", "s0"), ("s123", "s321")] {
            slowest = max(slowest, clock.measure {
                found = RouteFinder.routes(from: a, to: b, songs: random.songs, transitions: random.transitions, hops: 2...6, seed: 3)
            })
            #expect(!found.isEmpty)
        }
        print("Routes, worst cases: blank \(blankTime), random \(slowest)")
        #if DEBUG
        // A debug build runs this code about forty times slower than a release one.
        let budget = Duration.milliseconds(300)
        #else
        let budget = Duration.milliseconds(50)
        #endif
        #expect(blankTime < budget && slowest < budget, "blank \(blankTime), random \(slowest)")
    }
}

/// A shuffle that depends only on its seed, so a failure can be run again.
struct SeededShuffle: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = RouteNoise.mix(state)
        return state
    }
}

/// `RouteFixtures.choices()` from "start" to "end", three routes, as the engine drew them. If a scoring change
/// moves these, check the new routes are as good and update them.
enum GoldenRoutes {
    static let seed1: [[String]] = [["start", "mid-29", "end"], ["start", "mid-22", "end"], ["start", "mid-14", "end"]]
    static let seed2: [[String]] = [["start", "mid-29", "end"], ["start", "mid-1", "end"], ["start", "mid-21", "end"]]
    static let fourHops: [[String]] = [
        ["start", "mid-22", "mid-1", "mid-25", "end"], ["start", "mid-10", "mid-25", "mid-18", "end"],
        ["start", "mid-22", "mid-15", "mid-7", "end"],
    ]
}
