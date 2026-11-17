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

    /// 150ms in Release (`swift test -c release`), the look's budget. A Debug build has no optimiser and
    /// takes about 40 times as long (6.4s on this Mac), so it's held to 15s there, to catch a blow-up.
    @Test("500 songs, every one linked or not, inside the time budget")
    func fiveHundred() {
        #if DEBUG
        let budget = Duration.seconds(15)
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
    @Test("Fit shows the whole sky inside the margin, and caps at 1.5 and 0.3")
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
        #expect(huge.zoom == 0.3)
        let accessible = NetworkCamera.fit(bounds, visible: MapSize(width: 1000, height: 700), margin: 40, factor: 1.25)
        #expect(accessible.zoom == min(1.5, wide.zoom * 1.25))
    }

    @Test("Star sizes by links, scaled between 0.6 and 1.3")
    func stars() {
        #expect([0, 1, 2, 3, 4, 9].map(NetworkMetrics.coreDiameter(links:)) == [6, 13, 17, 20, 24, 24])
        #expect(NetworkMetrics.starScale(zoom: 0.3) == 0.6)
        #expect(NetworkMetrics.starScale(zoom: 1) == 1)
        #expect(NetworkMetrics.starScale(zoom: 2.5) == 1.3)
        #expect(NetworkCamera.clampedZoom(5) == 2.5)
        #expect(NetworkCamera.clampedZoom(0.1) == 0.3)
    }

    @Test("Labels come on at 0.9 and go off under 0.85")
    func labelHysteresis() {
        #expect(!NetworkMetrics.showsAllLabels(zoom: 0.88, before: false))
        #expect(NetworkMetrics.showsAllLabels(zoom: 0.9, before: false))
        #expect(NetworkMetrics.showsAllLabels(zoom: 0.86, before: true))
        #expect(!NetworkMetrics.showsAllLabels(zoom: 0.84, before: true))
        #expect(NetworkMetrics.isBright(links: 3) && !NetworkMetrics.isBright(links: 2))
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
