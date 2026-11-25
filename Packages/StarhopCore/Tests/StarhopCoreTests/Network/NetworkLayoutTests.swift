import Foundation
import Testing
import StarhopCore

/// Libraries for the Network's tests: Nick's (from `MapFixtures`, plus nine songs with no transitions, as
/// his library has), and big made-up ones.
enum NetworkFixtures {
    static let nickUnlinked = ["ikkimel", "skiaggu", "spring", "vicky", "outside", "gimmelove", "gross", "cops", "rivers"]

    static var nickSongs: [String] {
        Array(MapFixtures.nickTitles.keys) + nickUnlinked
    }

    /// `count` songs ("s000"...), the first `linked` of them in chains and branches, the rest with no links.
    /// Deterministic.
    static func library(count: Int, linked: Int) -> (songs: [String], transitions: [Transition]) {
        let songs = (0..<count).map { String(format: "s%03d", $0) }
        var transitions: [Transition] = []
        for i in 1..<max(1, linked) {
            // A chain, with a branch back to an earlier song every third.
            transitions.append(MapFixtures.link(songs[i - 1], songs[i], rating: i % 6))
            if i % 3 == 0 { transitions.append(MapFixtures.link(songs[i], songs[(i * 7) % i], status: .tested)) }
        }
        return (songs, transitions)
    }
}

@Suite("NetworkLayout: the web's forces, deterministic")
struct NetworkLayoutTests {
    private func nick(_ show: NetworkShow = .linked) -> NetworkLayout {
        NetworkLayout.compute(songIDs: NetworkFixtures.nickSongs, transitions: MapFixtures.nickLinks, show: show)
    }

    @Test("The same library gives the same sky, whatever order its songs and transitions come in")
    func deterministic() {
        let a = nick()
        let b = NetworkLayout.compute(
            songIDs: NetworkFixtures.nickSongs.reversed(), transitions: MapFixtures.nickLinks.reversed(), show: .linked
        )
        #expect(a == b)
        #expect(a.stars.map(\.position) == b.stars.map(\.position))
        let all1 = nick(.all), all2 = nick(.all)
        #expect(all1.stars.map(\.position) == all2.stars.map(\.position))
    }

    @Test("Linked Songs holds the songs with a transition; All Songs holds every song")
    func linkedVersusAll() {
        let linked = nick(.linked)
        #expect(linked.stars.count == MapFixtures.nickTitles.count)
        #expect(linked.stars.allSatisfy { $0.links > 0 })
        #expect(linked.lines.count == 14)
        let all = nick(.all)
        #expect(all.stars.count == MapFixtures.nickTitles.count + NetworkFixtures.nickUnlinked.count)
        #expect(all.stars.filter { $0.links == 0 }.map(\.id).sorted() == NetworkFixtures.nickUnlinked.sorted())
        #expect(all.lines.count == 14)
        // Stars come in ID order, and each line points at its songs.
        #expect(all.stars.map(\.id) == all.stars.map(\.id).sorted())
        for line in all.lines {
            #expect(all.stars[line.from].id == line.transition.from)
            #expect(all.stars[line.to].id == line.transition.to)
        }
    }

    @Test("Links count each transition once, a mashup too")
    func links() {
        let layout = nick()
        #expect(layout.star("wasted")?.links == 2)
        #expect(layout.star("sayname")?.links == 1)
        #expect(layout.star("kuduro")?.links == 2)
        #expect(NetworkLayout.layoutRadius(links: 0) == 12)
        #expect(NetworkLayout.layoutRadius(links: 1) == 19)
        #expect(NetworkLayout.layoutRadius(links: 5) == 30)
        #expect(NetworkLayout.layoutRadius(links: 9) == 30)
    }

    @Test("Deleted transitions, a song to itself and songs not in the library are left out")
    func filtering() {
        var deleted = MapFixtures.link("a", "b")
        deleted.deletedAt = Date(timeIntervalSince1970: 5)
        let layout = NetworkLayout.compute(
            songIDs: ["a", "b", "c", "d", "c"],
            transitions: [deleted, MapFixtures.link("c", "c"), MapFixtures.link("c", "ghost"), MapFixtures.link("c", "d")],
            show: .linked
        )
        #expect(layout.stars.map(\.id) == ["c", "d"])
        #expect(layout.lines.count == 1)
    }

    @Test("Every star sits inside the bounds")
    func fitsBounds() {
        let big = NetworkFixtures.library(count: 120, linked: 80)
        for layout in [nick(), nick(.all), NetworkLayout.compute(songIDs: big.songs, transitions: big.transitions, show: .all)] {
            let b = layout.bounds
            let e = 1e-9
            for star in layout.stars {
                #expect(star.position.x >= b.minX - e && star.position.x <= b.maxX + e)
                #expect(star.position.y >= b.minY - e && star.position.y <= b.maxY + e)
            }
            // And it's tight: some star touches each edge.
            #expect(layout.stars.contains { abs($0.position.x - b.minX) < e })
            #expect(layout.stars.contains { abs($0.position.x - b.maxX) < e })
            #expect(layout.stars.contains { abs($0.position.y - b.minY) < e })
            #expect(layout.stars.contains { abs($0.position.y - b.maxY) < e })
        }
    }

    @Test("No two stars are closer than their layout radii together plus 8")
    func spacing() {
        for layout in [nick(), nick(.all)] {
            for (i, a) in layout.stars.enumerated() {
                for b in layout.stars[(i + 1)...] {
                    let d = hypot(a.position.x - b.position.x, a.position.y - b.position.y)
                    #expect(d >= a.layoutRadius + b.layoutRadius + 8, "\(a.id) and \(b.id) are \(d) apart")
                }
            }
        }
    }

    @Test("Linked pairs sit closer on average than unlinked pairs")
    func linkedCloser() {
        let layout = nick(.all)
        var linked: [Double] = [], unlinked: [Double] = []
        let pairs = Set(layout.lines.map { [min($0.from, $0.to), max($0.from, $0.to)] })
        for i in layout.stars.indices {
            for j in layout.stars.indices where j > i {
                let a = layout.stars[i].position, b = layout.stars[j].position
                let d = hypot(a.x - b.x, a.y - b.y)
                if pairs.contains([i, j]) { linked.append(d) } else { unlinked.append(d) }
            }
        }
        let mean = { (values: [Double]) in values.reduce(0, +) / Double(values.count) }
        #expect(mean(linked) < mean(unlinked) / 2)
        // Each line about the web's link distance of 110.
        #expect(linked.allSatisfy { $0 > 60 && $0 < 200 })
    }

    @Test("No songs, an empty sky; one song, alone at the middle")
    func emptyAndOne() {
        let none = NetworkLayout.compute(songIDs: [], transitions: [], show: .all)
        #expect(none.isEmpty)
        #expect(none.bounds.width == 0 && none.bounds.height == 0)
        let noLinks = NetworkLayout.compute(songIDs: ["a", "b"], transitions: [], show: .linked)
        #expect(noLinks.isEmpty)
        let one = NetworkLayout.compute(songIDs: ["a"], transitions: [], show: .all)
        #expect(one.stars.count == 1)
        #expect(abs(one.stars[0].position.x) < 1 && abs(one.stars[0].position.y) < 1)
        #expect(one.bounds.width == 0 && one.bounds.height == 0)
        let pair = NetworkLayout.compute(songIDs: ["a", "b"], transitions: [MapFixtures.link("a", "b")], show: .linked)
        #expect(pair.stars.count == 2)
        let d = hypot(pair.stars[0].position.x - pair.stars[1].position.x, pair.stars[0].position.y - pair.stars[1].position.y)
        #expect(d > 60 && d < 200)
    }

    /// 150ms in Release (`swift test -c release`; 116ms on 2026-11-17), the look's budget. A Debug build
    /// has no optimiser and takes about 60 times as long (7s alone on this Mac, 18s with the whole suite
    /// running beside it), so it's held to 30s there, only to catch a blow-up.
    @Test("500 songs, every one linked or not, inside the time budget")
    func fiveHundred() {
        #if DEBUG
        let budget = Duration.seconds(30)
        #else
        let budget = Duration.milliseconds(150)
        #endif
        let library = NetworkFixtures.library(count: 500, linked: 500)
        let clock = ContinuousClock()
        var layout: NetworkLayout?
        let elapsed = clock.measure {
            layout = NetworkLayout.compute(songIDs: library.songs, transitions: library.transitions, show: .all)
        }
        #expect(layout?.stars.count == 500)
        #expect(elapsed < budget, "500 songs took \(elapsed)")
        // The forces settle: nothing piled on top of anything.
        let stars = layout?.stars ?? []
        var closest = Double.infinity
        for i in stars.indices {
            for j in stars.indices where j > i {
                closest = min(closest, hypot(stars[i].position.x - stars[j].position.x, stars[i].position.y - stars[j].position.y))
            }
        }
        #expect(closest > 30)
    }

    @Test("A big library under Linked Songs leaves its unlinked songs out")
    func bigLinkedOnly() {
        let library = NetworkFixtures.library(count: 150, linked: 60)
        let linked = NetworkLayout.compute(songIDs: library.songs, transitions: library.transitions, show: .linked)
        let all = NetworkLayout.compute(songIDs: library.songs, transitions: library.transitions, show: .all)
        #expect(linked.stars.count == 60)
        #expect(all.stars.count == 150)
        #expect(all.stars.filter { $0.links == 0 }.count == 90)
    }

    @Test("Under All Songs the unlinked songs ring the groups")
    func unlinkedRing() {
        let layout = nick(.all)
        let radius = { (s: NetworkLayout.Star) in hypot(s.position.x, s.position.y) }
        let unlinked = layout.stars.filter { $0.links == 0 }.map(radius)
        let linked = layout.stars.filter { $0.links > 0 }.map(radius)
        #expect(unlinked.reduce(0, +) / Double(unlinked.count) > linked.reduce(0, +) / Double(linked.count))
    }

    @Test("All Songs keeps the constellations where Linked Songs has them, and belts the rest round them")
    func beltKeepsConstellations() {
        let linked = nick(.linked), all = nick(.all)
        for star in linked.stars { #expect(all.star(star.id)?.position == star.position, "\(star.id) moved") }
        #expect(all.belt == Set(NetworkFixtures.nickUnlinked))
        #expect(all.show == .all)
        #expect(all.removingBelt() == linked)
        // Clear of the constellations by most of the gap.
        for id in NetworkFixtures.nickUnlinked {
            let p = all.star(id)!.position
            let nearest = linked.stars.map { hypot($0.position.x - p.x, $0.position.y - p.y) }.min()!
            #expect(nearest > NetworkLayout.beltGap / 2, "\(id) is \(nearest) from a constellation")
        }
    }

    @Test("The belt is grouped by key in the wheel's order, with the songs with no key at 6 o'clock")
    func beltByKey() throws {
        let library = NetworkFixtures.library(count: 160, linked: 40)
        let unlinked = Array(library.songs.dropFirst(40))
        var keys: [String: CamelotKey] = [:]
        for (i, id) in unlinked.enumerated() where i % 9 != 0 {
            keys[id] = CamelotKey(number: i % 12 + 1, letter: i % 2 == 0 ? .a : .b)
        }
        let layout = NetworkLayout.compute(songIDs: library.songs, transitions: library.transitions, show: .all, keys: keys)
        #expect(layout.stars.count == 160)
        let core = layout.removingBelt()
        let middle = MapPoint(x: core.bounds.midX, y: core.bounds.midY)
        // Clockwise from 6 o'clock, the keyed songs come in the wheel's order: 7A, 7B ... 6B.
        func clockwiseFromSix(_ p: MapPoint) -> Double {
            let a = WheelLayout.angle(of: MapPoint(x: p.x - middle.x, y: p.y - middle.y)) - .pi
            return a < 0 ? a + 2 * .pi : a
        }
        let keyed = unlinked.filter { keys[$0] != nil }.sorted { clockwiseFromSix(layout.star($0)!.position) < clockwiseFromSix(layout.star($1)!.position) }
        let ranks = keyed.map { id -> Int in
            let key = keys[id]!
            return ((key.number - 7 + 12) % 12) * 2 + (key.letter == .a ? 0 : 1)
        }
        // Rows stagger, so neighbours a row apart may swap; the order holds within one key step.
        for (r0, r1) in zip(ranks, ranks.dropFirst()) { #expect(r1 >= r0 - 1, "\(r0) then \(r1)") }
        // The songs with no key sit below the constellations' middle, about the middle line.
        let unkeyed = unlinked.filter { keys[$0] == nil }.map { layout.star($0)!.position }
        let meanX = unkeyed.map(\.x).reduce(0, +) / Double(unkeyed.count)
        #expect(unkeyed.allSatisfy { $0.y > middle.y })
        #expect(abs(meanX - middle.x) < core.bounds.width / 4)
        // A key changes only the belt.
        var moreKeys = keys
        moreKeys[unlinked[0]] = CamelotKey(number: 3, letter: .b)
        let next = NetworkLayout.compute(songIDs: library.songs, transitions: library.transitions, show: .all, keys: moreKeys)
        for star in core.stars { #expect(next.star(star.id)?.position == star.position) }
    }

    /// docs/plans/belt-stable-slots.md: nothing moves at rest. A key found moves that one star (and the odd
    /// no-key song that had wanted the slot it leaves); the whole belt is laid out anew only when a group
    /// outgrows its slots or the no-key group steps down a size.
    @Test("A key found moves one star in the belt, unless its group outgrows its slots")
    func beltIsStable() {
        let library = NetworkFixtures.library(count: 240, linked: 40)
        let unlinked = Array(library.songs.dropFirst(40))
        var keys: [String: CamelotKey] = [:]
        var keyedAt: [String: Double] = [:]
        func belt() -> NetworkLayout {
            NetworkLayout.compute(songIDs: library.songs, transitions: library.transitions, show: .all, keys: keys, keyedAt: keyedAt)
        }
        func slots() -> Int {
            var counts: [Int: Int] = [:]
            for key in keys.values { counts[key.number * 2 + (key.letter == .a ? 0 : 1), default: 0] += 1 }
            let step = NetworkLayout.beltGroupStep
            let grouped = counts.values.reduce(0) { $0 + ($1 + step - 1) / step * step }
            return grouped + NetworkLayout.beltNoKeySlots(for: unlinked.count - keys.count)
        }
        var previous = belt()
        var previousSlots = slots()
        #expect(belt() == previous, "the same library, the same belt")
        var keyedMoves: [Int] = [], unkeyedMoves: [Int] = [], laidOut = 0
        // Keys arrive one at a time, in no order, round the wheel.
        for step in 0..<160 {
            let id = unlinked[(step * 97) % unlinked.count]
            keys[id] = CamelotKey(number: (step * 5) % 12 + 1, letter: step % 3 == 0 ? .b : .a)
            keyedAt[id] = Double(step)
            let next = belt(), nextSlots = slots()
            let moved = unlinked.filter { $0 != id && next.star($0)?.position != previous.star($0)?.position }
            if nextSlots == previousSlots {
                keyedMoves.append(moved.filter { keys[$0] != nil }.count)
                unkeyedMoves.append(moved.filter { keys[$0] == nil }.count)
            } else {
                laidOut += 1
            }
            previous = next
            previousSlots = nextSlots
        }
        #expect(unkeyedMoves.count > 100, "\(laidOut) of 160 laid the belt out anew")
        // A key's songs keep their places: the new one takes its group's next spare slot.
        #expect(keyedMoves.allSatisfy { $0 == 0 }, "\(keyedMoves)")
        // The songs with no key: mostly none moves, at most a few step into the slot that was freed.
        let typical = unkeyedMoves.sorted()[unkeyedMoves.count / 2]
        #expect(typical <= 1, "\(unkeyedMoves)")
        #expect(unkeyedMoves.allSatisfy { $0 <= 6 }, "\(unkeyedMoves)")
        // The no-key slots: at most three quarters full, from a ladder, so they step down only now and then.
        #expect(NetworkLayout.beltNoKeySlots(for: 0) == 0)
        #expect(NetworkLayout.beltNoKeySlots(for: 3) == 4)
        #expect((1...2000).allSatisfy { Double($0) <= Double(NetworkLayout.beltNoKeySlots(for: $0)) * NetworkLayout.beltNoKeyLoad })
        #expect(Set((150...200).map(NetworkLayout.beltNoKeySlots(for:))).count <= 3)
    }

    @Test("A belt round an empty sky, and a pinned belt star stays put")
    func beltAlone() {
        let songs = (0..<50).map { String(format: "x%02d", $0) }
        let layout = NetworkLayout.compute(songIDs: songs, transitions: [], show: .all, pins: ["x07": MapPoint(x: 900, y: 40)])
        #expect(layout.stars.count == 50)
        #expect(layout.star("x07")?.position == MapPoint(x: 900, y: 40))
        #expect(NetworkLayout.compute(songIDs: songs, transitions: [], show: .linked).isEmpty)
        for (i, a) in layout.stars.enumerated() {
            for b in layout.stars[(i + 1)...] {
                #expect(hypot(a.position.x - b.position.x, a.position.y - b.position.y) >= 32, "\(a.id) and \(b.id)")
            }
        }
    }

    /// Nick's import made a library of 271 songs, 240 with no transitions; this is 2,000, 300 linked. In
    /// Release the forces see only the linked songs, so it's well inside the 500-song budget.
    @Test("2,000 songs, 300 linked, inside the time budget")
    func twoThousand() {
        #if DEBUG
        let budget = Duration.seconds(30)
        #else
        let budget = Duration.milliseconds(150)
        #endif
        let library = NetworkFixtures.library(count: 2000, linked: 300)
        let clock = ContinuousClock()
        var layout: NetworkLayout?
        let elapsed = clock.measure {
            layout = NetworkLayout.compute(songIDs: library.songs, transitions: library.transitions, show: .all)
        }
        #expect(layout?.stars.count == 2000)
        #expect(layout?.belt.count == 1700)
        #expect(elapsed < budget, "2,000 songs took \(elapsed)")
    }

    @Test("The forces make a sky wider than tall; a tall canvas turns it")
    func orientation() {
        let layout = nick(.all)
        #expect(layout.bounds.width > layout.bounds.height)
        let tall = layout.oriented(width: 393, height: 852)
        #expect(tall.isSwapped)
        #expect(tall.bounds.height == layout.bounds.width)
        #expect(tall.star("wasted")?.position == MapPoint(x: layout.star("wasted")!.position.y, y: layout.star("wasted")!.position.x))
        #expect(tall.oriented(width: 1000, height: 700) == layout)
        #expect(layout.oriented(width: 1000, height: 700) == layout)
    }
}

@Suite("NetworkCamera and NetworkMetrics")
struct NetworkCameraTests {
    @Test("Fit shows the whole sky inside the margin, and caps at 1.5 and 0.2")
    func fit() {
        let bounds = MapRect(x: -300, y: -150, width: 600, height: 300)
        let wide = NetworkCamera.fit(bounds, visible: MapSize(width: 1000, height: 700), margin: 40)
        #expect(wide.zoom > 0.9 && wide.zoom < 1.5)
        // The padded sky fits both ways.
        #expect(600 * wide.zoom + 2 * NetworkCamera.starPadding <= 1000 - 80 + 0.001)
        #expect(300 * wide.zoom + 2 * NetworkCamera.starPadding + NetworkCamera.labelPadding <= 700 - 80 + 0.001)
        #expect(abs(wide.center.x) < 0.001)
        let one = NetworkCamera.fit(MapRect(x: 0, y: 0, width: 0, height: 0), visible: MapSize(width: 393, height: 700), margin: 24)
        #expect(one.zoom == 1.5)
        let huge = NetworkCamera.fit(MapRect(x: 0, y: 0, width: 50_000, height: 50_000), visible: MapSize(width: 393, height: 700), margin: 24)
        #expect(huge.zoom == 0.2)
        let accessible = NetworkCamera.fit(bounds, visible: MapSize(width: 1000, height: 700), margin: 40, factor: 1.25)
        #expect(accessible.zoom == min(1.5, wide.zoom * 1.25))
    }

    @Test("Star sizes by magnitude, scaled between 0.85 and 1.3")
    func stars() {
        // An unlinked star is 70% of a one-link star (docs/design/usability-1.md, 2).
        #expect([0, 1, 2, 3, 4, 9].map(NetworkMetrics.coreDiameter(links:)) == [5.6, 8, 10, 12, 15, 15])
        #expect([0, 1, 2, 3, 4, 9].map { StarMagnitude(links: $0).rawValue } == [5, 4, 3, 2, 1, 1])
        #expect(StarMagnitude.allCases.map(\.bloomDiameter) == [68, 52, 42, 34, 0])
        #expect(StarMagnitude.allCases.filter(\.hasSpikes) == [.first])
        #expect(NetworkMetrics.starScale(zoom: 0.3) == 0.85)
        #expect(NetworkMetrics.starScale(zoom: 0.49) == 0.85)
        #expect(NetworkMetrics.starScale(zoom: 1) == 1)
        #expect(NetworkMetrics.starScale(zoom: 2.5) == 1.3)
        #expect(NetworkCamera.clampedZoom(5) == 2.5)
        #expect(NetworkCamera.clampedZoom(0.1) == 0.2)
    }
}

@Suite("NetworkOrder and NetworkNavigation")
struct NetworkOrderTests {
    @Test("VoiceOver reads groups biggest first, breadth first from the most-linked song, unlinked last by title")
    func reading() {
        var titles = MapFixtures.nickTitles
        for id in NetworkFixtures.nickUnlinked { titles[id] = id.capitalized }
        let layout = NetworkLayout.compute(songIDs: NetworkFixtures.nickSongs, transitions: MapFixtures.nickLinks, show: .all)
        let order = NetworkOrder.reading(layout, graph: MapFixtures.nickGraph, titles: titles)
        #expect(order.count == layout.stars.count)
        #expect(Set(order) == Set(layout.stars.map(\.id)))
        // The two four-song groups first; the chanel group's most-linked song is Wasted or Ritual (2 each),
        // and Ritual comes first by title.
        #expect(Array(order.prefix(4)) == ["ritual", "saving", "wasted", "chanel"])
        #expect(Set(order[4..<8]) == ["sanfran", "3am", "messy", "judas"])
        #expect(Array(order.suffix(9)) == NetworkFixtures.nickUnlinked.sorted { titles[$0]!.localizedStandardCompare(titles[$1]!) == .orderedAscending })
    }

    @Test("Arrow keys go to the nearest star within 45 degrees")
    func arrows() {
        let star = { (id: String, x: Double, y: Double) in NetworkLayout.Star(id: id, position: MapPoint(x: x, y: y), links: 1) }
        let stars = [
            star("m", 0, 0), star("right", 100, 20), star("farRight", 300, 0), star("steep", 40, 100),
            star("up", 10, -80), star("left", -90, 89),
        ]
        #expect(NetworkNavigation.nearest(from: "m", .right, among: stars) == "right")
        // "steep" is 68 degrees off right, so down finds it, and right doesn't.
        #expect(NetworkNavigation.nearest(from: "m", .down, among: stars) == "steep")
        #expect(NetworkNavigation.nearest(from: "m", .up, among: stars) == "up")
        // 44.7 degrees below left still counts as left.
        #expect(NetworkNavigation.nearest(from: "m", .left, among: stars) == "left")
        #expect(NetworkNavigation.nearest(from: "up", .up, among: stars) == nil)
        #expect(NetworkNavigation.nearest(from: "nobody", .up, among: stars) == nil)
    }
}
