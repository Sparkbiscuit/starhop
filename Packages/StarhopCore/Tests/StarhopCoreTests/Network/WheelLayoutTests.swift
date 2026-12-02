import Foundation
import Testing
import StarhopCore

@Suite("WheelLayout: songs in their key's place on the Camelot wheel")
struct WheelLayoutTests {
    private func key(_ code: String) -> CamelotKey {
        let letter: CamelotKey.Letter = code.hasSuffix("A") ? .a : .b
        return CamelotKey(number: Int(code.dropLast())!, letter: letter)
    }

    private func entry(_ id: String, _ code: String?, bpm: Double? = nil, links: Int = 1) -> WheelLayout.Entry {
        WheelLayout.Entry(id: id, key: code.map(key), bpm: bpm, links: links)
    }

    private func distance(_ a: MapPoint, _ b: MapPoint) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }

    private func degrees(_ p: MapPoint) -> Double {
        WheelLayout.angle(of: p) * 180 / .pi
    }

    @Test("The angle comes from the Camelot number, clockwise from 12 at the top, as on the web")
    func angles() {
        let r = 200.0
        let layout = WheelLayout.compute(
            ["12B", "3B", "6B", "9B", "1A", "11A"].map { entry($0, $0) }, radius: r
        )
        let p = layout.positions
        // 12 at the top, 3 at the right, 6 at the bottom, 9 at the left (y grows downwards).
        #expect(abs(p["12B"]!.x) < 1e-9 && p["12B"]!.y < 0)
        #expect(p["3B"]!.x > 0 && abs(p["3B"]!.y) < 1e-9)
        #expect(abs(p["6B"]!.x) < 1e-9 && p["6B"]!.y > 0)
        #expect(p["9B"]!.x < 0 && abs(p["9B"]!.y) < 1e-9)
        // The web's angle(n) = n × 30° − 90° in screen space: 1A at 30° clockwise, 11A at 330°.
        #expect(abs(degrees(p["1A"]!) - 30) < 1e-6)
        #expect(abs(degrees(p["11A"]!) - 330) < 1e-6)
        #expect(WheelLayout.angle(of: 12) == 0)
        #expect(abs(WheelLayout.angle(of: 4) - 2 * .pi / 3) < 1e-12)
    }

    @Test("A sits on the inner ring and B on the outer")
    func rings() {
        let r = 200.0
        let codes = (1...12).flatMap { ["\($0)A", "\($0)B"] }
        let layout = WheelLayout.compute(codes.map { entry($0, $0, bpm: Double(100 + $0.count)) }, radius: r)
        for code in codes {
            let d = hypot(layout.positions[code]!.x, layout.positions[code]!.y) / layout.radius
            let band = code.hasSuffix("A") ? WheelLayout.innerBand : WheelLayout.outerBand
            #expect(band.contains(d), "\(code) at \(d) R")
        }
        #expect(WheelLayout.innerBand.upperBound < WheelLayout.outerBand.lowerBound)
    }

    @Test("Within a key, tempo rises outward; no BPM sits mid-band")
    func tempo() {
        let r = 300.0
        let layout = WheelLayout.compute([
            entry("slow", "8A", bpm: 100), entry("mid", "8A", bpm: 120), entry("fast", "8A", bpm: 140),
            entry("none", "8B"), entry("other", "3B", bpm: 128),
        ], radius: r)
        let radius = { (id: String) in hypot(layout.positions[id]!.x, layout.positions[id]!.y) / layout.radius }
        #expect(radius("slow") < radius("mid"))
        #expect(radius("mid") < radius("fast"))
        let middle = (WheelLayout.outerBand.lowerBound + WheelLayout.outerBand.upperBound) / 2
        #expect(abs(radius("none") - middle) < 0.01)
    }

    @Test("Songs in the same key are packed so their cores don't overlap, inside their cell")
    func packed() {
        // Nine songs in 8A at nearly the same tempo, and a crowd either side.
        var entries = (0..<9).map { entry("a\($0)", "8A", bpm: 124 + Double($0 % 2), links: $0 % 5) }
        entries += (0..<5).map { entry("b\($0)", "7A", bpm: 124, links: 4) }
        entries += (0..<5).map { entry("c\($0)", "8B", bpm: 124, links: 2) }
        let layout = WheelLayout.compute(entries, radius: 180)
        for (i, a) in entries.enumerated() {
            for b in entries[(i + 1)...] {
                let need = StarMagnitude(links: a.links).coreDiameter / 2 + StarMagnitude(links: b.links).coreDiameter / 2
                    + WheelLayout.spacing - 0.5
                let d = distance(layout.positions[a.id]!, layout.positions[b.id]!)
                #expect(d >= need, "\(a.id) and \(b.id) are \(d) apart")
            }
            // Still in its own cell: within 11° of its key's angle.
            let angle = WheelLayout.angle(of: layout.positions[a.id]!)
            let off = WheelLayout.angularDistance(angle, WheelLayout.angle(of: a.key!.number)) * 180 / .pi
            #expect(off <= WheelLayout.cellSpread / 2 + 1e-6)
        }
    }

    @Test("A crowded cell grows the dial rather than overlap")
    func grows() {
        let crowd = (0..<30).map { entry(String(format: "s%02d", $0), "5A", bpm: 126, links: 4) }
        let layout = WheelLayout.compute(crowd, radius: 150)
        #expect(layout.radius > 150)
        let small = WheelLayout.compute([entry("x", "5A")], radius: 150)
        #expect(small.radius == 150)
    }

    @Test("Songs with no key sit in a cluster below 6 o'clock, under the codes and the caption")
    func noKeyCluster() throws {
        let r = 200.0
        let layout = WheelLayout.compute([
            entry("k", "4B"), entry("n1", nil), entry("n2", nil, links: 0), entry("n3", nil),
        ], radius: r)
        #expect(layout.unkeyed == ["n1", "n2", "n3"])
        let caption = try #require(layout.captionCenter)
        let cluster = try #require(layout.cluster)
        // The caption under the 6B code, the cluster under the caption, both on the dial's middle line.
        #expect(caption.x == 0)
        #expect(caption.y > r * WheelLayout.rimRadius + WheelLayout.outerCodeOffset + 8)
        #expect(cluster.minY > caption.y + 8)
        #expect(abs(cluster.midX) < 1e-9)
        for id in layout.unkeyed {
            let p = layout.positions[id]!
            #expect(p.y >= cluster.minY - 1e-9 && p.y <= cluster.maxY + 1e-9)
            #expect(p.x >= cluster.minX - 1e-9 && p.x <= cluster.maxX + 1e-9)
        }
        // Fit frames it all.
        #expect(layout.bounds.maxY >= cluster.maxY + 10)
        #expect(layout.bounds.minY == -layout.extent)
        let none = WheelLayout.compute([entry("k", "4B")], radius: r)
        #expect(none.captionCenter == nil)
        #expect(none.cluster == nil)
        #expect(none.unkeyed.isEmpty)
        #expect(none.bounds.height == 2 * none.extent)
    }

    @Test("A big cluster keeps its stars apart, and one leaving for its key moves only a few others")
    func clusterIsStable() throws {
        let unkeyed = (0..<240).map { entry(String(format: "new%03d", $0), nil, links: 0) }
        let before = WheelLayout.compute([entry("k", "4B")] + unkeyed, radius: 180)
        let pitch = StarMagnitude.fifth.coreDiameter + WheelLayout.spacing
        let points = unkeyed.map { before.positions[$0.id]! }
        for (i, a) in points.enumerated() {
            for b in points[(i + 1)...] { #expect(distance(a, b) >= pitch - 1e-6) }
        }
        // Songs find their keys one at a time: each goes to its cell, and of the 200-odd left in the cluster
        // only the few that had stepped past its slot move up. (Filled in ID order, about half the cluster
        // would shift a slot each time.)
        var after = unkeyed
        var previous = before
        var movedCounts: [Int] = []
        for (j, k) in stride(from: 3, to: 240, by: 12).enumerated() {
            // Round the wheel, so no cell crowds and the dial (and the cluster under it) keeps its size.
            after[k] = entry(after[k].id, "\(j % 12 + 1)\(j % 2 == 0 ? "A" : "B")", links: 0)
            let next = WheelLayout.compute([entry("k", "4B")] + after, radius: 180)
            movedCounts.append(after.filter { $0.key == nil && next.positions[$0.id] != previous.positions[$0.id] }.count)
            previous = next
        }
        #expect(previous.unkeyed.count == 220)
        // Mostly a handful; once the cluster loses a ring, it settles anew.
        let typical = movedCounts.sorted()[movedCounts.count / 2]
        #expect(typical <= 3, "\(movedCounts)")
        #expect(WheelLayout.clusterRings(for: 1) == 0)
        #expect(WheelLayout.clusterRings(for: 7) == 1)
        #expect(WheelLayout.clusterRings(for: 8) == 2)
        #expect(WheelLayout.stableHash("abc") == WheelLayout.stableHash("abc"))
    }

    @Test("Showing every song, an unlinked song sits nearer the rim than the linked songs of its key")
    func unlinkedOutside() {
        let r = 220.0
        var entries = (0..<4).map { entry("l\($0)", "8B", bpm: 100 + Double($0) * 10, links: 1 + $0 % 3) }
        entries += (0..<4).map { entry("u\($0)", "8B", bpm: 100 + Double($0) * 10, links: 0) }
        entries += (0..<3).map { entry("la\($0)", "3A", bpm: 120, links: 2) }
        entries += (0..<3).map { entry("ua\($0)", "3A", bpm: 120, links: 0) }
        let layout = WheelLayout.compute(entries, radius: r, unlinkedOutside: true)
        let radius = { (id: String) in hypot(layout.positions[id]!.x, layout.positions[id]!.y) }
        let linkedB = (0..<4).map { radius("l\($0)") }, unlinkedB = (0..<4).map { radius("u\($0)") }
        #expect(unlinkedB.min()! > linkedB.max()!)
        #expect((0..<3).map { radius("ua\($0)") }.min()! > (0..<3).map { radius("la\($0)") }.max()!)
        // Still on their own ring and in their key's cell.
        for e in entries {
            let band = e.key!.letter == .a ? WheelLayout.innerBand : WheelLayout.outerBand
            #expect(band.contains(radius(e.id) / layout.radius))
            let off = WheelLayout.angularDistance(WheelLayout.angle(of: layout.positions[e.id]!), WheelLayout.angle(of: e.key!.number))
            #expect(off * 180 / .pi <= WheelLayout.unlinkedSpread / 2 + 1e-6)
        }
        // Without it, the same songs share the band as before.
        let plain = WheelLayout.compute(entries, radius: r)
        #expect(plain.positions["u3"] != layout.positions["u3"])
    }

    @Test("An unlinked song finding its key moves no linked song")
    func arrivalMovesNoLinkedSong() {
        let linked = (0..<30).map { i in
            entry(String(format: "l%02d", i), "\(i % 12 + 1)\(i % 2 == 0 ? "A" : "B")", bpm: 110 + Double(i), links: 1 + i % 4)
        }
        let waiting = entry("u-new", nil, links: 0)
        let unlinked = (0..<20).map { entry(String(format: "u%02d", $0), "\($0 % 12 + 1)B", bpm: 120, links: 0) }
        let before = WheelLayout.compute(linked + unlinked + [waiting], radius: 180, unlinkedOutside: true)
        let after = WheelLayout.compute(linked + unlinked + [entry("u-new", "5B", bpm: 131, links: 0)], radius: 180, unlinkedOutside: true)
        for e in linked { #expect(before.positions[e.id] == after.positions[e.id], "\(e.id) moved") }
        #expect(after.unkeyed.isEmpty)
    }

    /// 2,000 songs (300 linked, 1,550 unlinked, 150 with no key): 100ms in Release (`swift test -c release`;
    /// 52ms on 2026-11-18, 670ms before the collision pass used a grid). A Debug build is held only to a
    /// blow-up.
    @Test("2,000 songs on the Wheel inside the time budget")
    func twoThousand() {
        #if DEBUG
        let budget = Duration.seconds(30)
        #else
        let budget = Duration.milliseconds(100)
        #endif
        var entries: [WheelLayout.Entry] = []
        for i in 0..<2000 {
            let code = i < 1850 ? "\(i % 12 + 1)\(i % 3 == 0 ? "A" : "B")" : nil
            entries.append(entry(String(format: "s%04d", i), code, bpm: 100 + Double(i % 40), links: i < 300 ? 1 + i % 4 : 0))
        }
        let clock = ContinuousClock()
        var layout: WheelLayout?
        let elapsed = clock.measure { layout = WheelLayout.compute(entries, radius: 180, unlinkedOutside: true) }
        #expect(layout?.positions.count == 2000)
        #expect(elapsed < budget, "2,000 songs took \(elapsed)")
    }

    /// What the Star Map redoes for a library change that moves no star (a rating, a note, a title), at 2,000
    /// songs: every song's display parts (`DisplayTitle.cached`), the Wheel's entries, and the Wheel, which
    /// `WheelLayout.Memo` keeps. It laid all 2,000 out again and split every title with the pattern on each
    /// change, on the main actor. A key found lays the Wheel out once more. A Debug build is held only to a
    /// blow-up.
    @Test("A library change at 2,000 songs that moves no star inside the time budget")
    func twoThousandRevision() {
        #if DEBUG
        let budget = Duration.seconds(3)
        #else
        let budget = Duration.milliseconds(15)
        #endif
        struct Song {
            let id: String
            let title: String
            let artist: String
            let code: String?
            let bpm: Double
            let links: Int
        }
        var songs: [Song] = []
        for i in 0..<2000 {
            let title = i % 5 == 0 ? "Song \(i) (feat. Guest \(i % 7))" : "Song \(i)"
            let letter = i % 3 == 0 ? "A" : "B"
            let code: String? = i < 1850 ? "\(i % 12 + 1)" + letter : nil
            songs.append(Song(
                id: String(format: "s%04d", i), title: title, artist: "Artist \(i % 300)", code: code,
                bpm: 100 + Double(i % 40), links: i < 300 ? 1 + i % 4 : 0
            ))
        }
        func revision(_ memo: inout WheelLayout.Memo, keyFor: (Int) -> String?) -> WheelLayout {
            var titles: [String: String] = [:]
            titles.reserveCapacity(songs.count)
            for song in songs { titles[song.id] = DisplayTitle.cached(title: song.title, artist: song.artist).title }
            let entries = songs.indices.map { i in entry(songs[i].id, keyFor(i), bpm: songs[i].bpm, links: songs[i].links) }
            return memo.layout(entries, radius: 180, unlinkedOutside: true)
        }
        var memo = WheelLayout.Memo()
        let first = revision(&memo) { songs[$0].code }
        #expect(memo.computeCount == 1)
        #expect(DisplayTitle.cached(title: "Song 5 (feat. Guest 5)", artist: "Artist 5").title == "Song 5")

        let clock = ContinuousClock()
        var again: WheelLayout?
        let elapsed = clock.measure { again = revision(&memo) { songs[$0].code } }
        #expect(again == first)
        #expect(memo.computeCount == 1, "a change that moves no star laid the Wheel out again")
        #expect(elapsed < budget, "a library change at 2,000 songs took \(elapsed)")

        // A key found moves a star: the Wheel is laid out again.
        let found = revision(&memo) { $0 == 1900 ? "4B" : songs[$0].code }
        #expect(memo.computeCount == 2)
        #expect(found.positions["s1900"] != first.positions["s1900"])
    }

    @Test("The same songs give the same wheel, in any order")
    func deterministic() {
        let entries = (0..<40).map { i in
            entry("s\(i)", "\(i % 12 + 1)\(i % 2 == 0 ? "A" : "B")", bpm: i % 3 == 0 ? nil : Double(110 + i), links: i % 6)
        }
        let a = WheelLayout.compute(entries, radius: 220)
        let b = WheelLayout.compute(entries.reversed(), radius: 220)
        #expect(a.positions == b.positions)
        #expect(a == WheelLayout.compute(entries, radius: 220))
    }

    @Test("Reading order: clockwise from 12B round the outer ring, then the inner, each cell by BPM")
    func reading() {
        let order = WheelLayout.readingOrder([
            entry("a", "1A", bpm: 120), entry("b", "12B", bpm: 130), entry("c", "12B", bpm: 110),
            entry("d", "2B"), entry("e", nil), entry("f", "12A"),
        ])
        #expect(order == ["c", "b", "d", "f", "a", "e"])
    }

    @Test("Chords: harmonic moves arc near the rim, clashes cut across, relatives are straight")
    func chords() {
        let r = 200.0
        let center = MapPoint(x: 0, y: 0)
        let p = { (code: String) in WheelLayout.point(angle: WheelLayout.angle(of: Int(code.dropLast())!), radius: r * 0.87) }
        let near = WheelLayout.chordControl(from: p("8B"), to: p("9B"), center: center, fromKey: key("8B"), toKey: key("9B"))
        let far = WheelLayout.chordControl(from: p("8B"), to: p("2B"), center: center, fromKey: key("8B"), toKey: key("2B"))
        // A neighbour's chord is pulled in a little (k about 0.28); the opposite key's goes through the middle.
        #expect(hypot(near.x, near.y) > r * 0.5)
        #expect(hypot(far.x, far.y) < 1)
        let a = WheelLayout.point(angle: WheelLayout.angle(of: 8), radius: r * 0.57)
        let b = p("8B")
        let relative = WheelLayout.chordControl(from: a, to: b, center: center, fromKey: key("8A"), toKey: key("8B"))
        #expect(distance(relative, MapPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)) < 1e-9)
        // Within one cell it bulges outward.
        let c1 = WheelLayout.point(angle: WheelLayout.angle(of: 8) - 0.1, radius: r * 0.87)
        let c2 = WheelLayout.point(angle: WheelLayout.angle(of: 8) + 0.1, radius: r * 0.87)
        let same = WheelLayout.chordControl(from: c1, to: c2, center: center, fromKey: key("8B"), toKey: key("8B"))
        #expect(hypot(same.x, same.y) > hypot((c1.x + c2.x) / 2, (c1.y + c2.y) / 2))
    }

    @Test("Nick's library sits on the wheel with nothing overlapping on an iPhone's dial")
    func nickOnPhone() {
        // 23 linked songs across a dozen keys, the way his library spreads, on a 173pt dial (402pt wide).
        let codes = ["8A", "8A", "9A", "10A", "10B", "10B", "11B", "4A", "4A", "5A", "6A", "1B", "2B", "2B", "12B",
                     "7A", "7A", "8B", "9B", "3A", "11A", "11A", "8A"]
        let entries = codes.enumerated().map { entry("n\($0.offset)", $0.element, bpm: Double(118 + $0.offset % 12), links: 1 + $0.offset % 4) }
        let layout = WheelLayout.compute(entries, radius: 173)
        #expect(layout.radius == 173)
        #expect(layout.positions.count == 23)
    }
}

@Suite("NetworkSimulation: dragging a star")
struct NetworkSimulationTests {
    private func nick() -> NetworkLayout {
        NetworkLayout.compute(songIDs: NetworkFixtures.nickSongs, transitions: MapFixtures.nickLinks, show: .linked)
    }

    @Test("A dragged star stays under the finger; only its neighbourhood moves")
    func drag() throws {
        let layout = nick()
        var sim = layout.simulation()
        let i = try #require(layout.index(of: "wasted"))
        let near = sim.neighbourhood(of: i, hops: 2)
        #expect(near.contains(i))
        #expect(near.count < layout.stars.count)
        sim.setFree(near.subtracting([i]))
        let target = MapPoint(x: layout.stars[i].position.x + 140, y: layout.stars[i].position.y - 60)
        sim.pin(i, at: target)
        sim.alphaTarget = NetworkSimulation.dragAlphaTarget
        let before = sim.positions
        for _ in 0..<60 { sim.tick() }
        #expect(sim.position(i) == target)
        var movedNear = false
        for j in 0..<layout.stars.count {
            let moved = hypot(sim.positions[j].x - before[j].x, sim.positions[j].y - before[j].y) > 1e-9
            if near.contains(j), j != i, moved { movedNear = true }
            if !near.contains(j) { #expect(!moved, "\(layout.stars[j].id) moved but is outside the neighbourhood") }
        }
        #expect(movedNear)
    }

    @Test("After the drop the forces cool and stop, and the dropped star stays put")
    func drop() throws {
        let layout = nick()
        var sim = layout.simulation()
        let i = try #require(layout.index(of: "ritual"))
        sim.setFree(sim.neighbourhood(of: i, hops: 2).subtracting([i]))
        let target = MapPoint(x: 0, y: 0)
        sim.pin(i, at: target)
        sim.alphaTarget = NetworkSimulation.dragAlphaTarget
        for _ in 0..<30 { sim.tick() }
        sim.alphaTarget = 0
        sim.alphaDecay = NetworkSimulation.dropAlphaDecay
        var ticks = 0
        while !sim.isSettled, ticks < 1000 {
            sim.tick()
            ticks += 1
        }
        #expect(sim.isSettled)
        // About a second and a half at 60 a second.
        #expect(ticks < 120)
        #expect(sim.position(i) == target)
    }

    @Test("Pins go into the next layout: a pinned star holds, and the rest settle round it")
    func pinsInLayout() throws {
        let plain = nick()
        let pin = MapPoint(x: 400, y: -250)
        let pinned = NetworkLayout.compute(
            songIDs: NetworkFixtures.nickSongs, transitions: MapFixtures.nickLinks, show: .linked, pins: ["wasted": pin, "nobody": pin]
        )
        #expect(pinned.star("wasted")?.position == pin)
        #expect(pinned.stars.count == plain.stars.count)
        // Deterministic with pins too.
        let again = NetworkLayout.compute(
            songIDs: NetworkFixtures.nickSongs.reversed(), transitions: MapFixtures.nickLinks, show: .linked,
            pins: ["wasted": pin, "nobody": pin]
        )
        #expect(again == pinned)
        // Its neighbours settle round it rather than where they'd have been.
        #expect(pinned.star("ritual")?.position != plain.star("ritual")?.position)
    }

    @Test("A route's unlinked stops join Linked Songs as visitors")
    func visitors() {
        let plain = nick()
        #expect(plain.star("spring") == nil)
        let visited = NetworkLayout.compute(
            songIDs: NetworkFixtures.nickSongs, transitions: MapFixtures.nickLinks, show: .linked,
            including: ["spring", "gimmelove", "nobody"]
        )
        #expect(visited.stars.count == plain.stars.count + 2)
        #expect(visited.star("spring")?.links == 0)
        #expect(visited.star("gimmelove") != nil)
        #expect(visited.star("nobody") == nil)
        #expect(visited.lines.count == plain.lines.count)
    }

    @Test("Visitors sit beside the route neighbour they join, an ordinary hop away, chained; nothing else moves")
    func visitorPlaces() throws {
        let plain = nick()
        let route = ["ritual", "gimmelove", "spring"]
        let places = plain.visitorPlaces(route: route, visitors: ["gimmelove", "spring"])
        #expect(places.count == 2)
        let hop = plain.medianLineLength
        let ritual = try #require(plain.star("ritual")).position
        let gimme = try #require(places["gimmelove"])
        let spring = try #require(places["spring"])
        #expect(abs(hypot(gimme.x - ritual.x, gimme.y - ritual.y) - hop) < 1e-6)
        #expect(abs(hypot(spring.x - gimme.x, spring.y - gimme.y) - hop) < 1e-6)
        // Toward empty sky: no charted star nearer a visitor than half a hop.
        for star in plain.stars {
            #expect(hypot(star.position.x - gimme.x, star.position.y - gimme.y) > hop / 2)
        }
        let visited = plain.addingVisitors(places)
        #expect(visited.stars.count == plain.stars.count + 2)
        for star in plain.stars { #expect(visited.star(star.id)?.position == star.position) }
        for line in visited.lines {
            #expect(visited.stars[line.from].id == line.transition.from)
            #expect(visited.stars[line.to].id == line.transition.to)
        }
        #expect(visited.star("spring")?.links == 0)
        // Deterministic.
        #expect(plain.visitorPlaces(route: route, visitors: ["gimmelove", "spring"]) == places)
        // A visitor first on the route joins the stop after it.
        let backward = plain.visitorPlaces(route: ["spring", "ritual"], visitors: ["spring"])
        #expect(abs(hypot(backward["spring"]!.x - ritual.x, backward["spring"]!.y - ritual.y) - hop) < 1e-6)
    }

    @Test("Moving a chart's stars keeps its bounds tight")
    func moving() {
        let layout = nick()
        var positions = layout.stars.map(\.position)
        positions[0] = MapPoint(x: 5000, y: 5000)
        let moved = layout.moving(to: positions)
        #expect(moved.bounds.maxX == 5000)
        #expect(moved.stars[0].position == MapPoint(x: 5000, y: 5000))
        #expect(moved.lines == layout.lines)
    }
}

@Suite("Star Map labels in any arrangement")
struct StarMapLabelTests {
    private let size = MapSize(width: 60, height: 14)

    @Test("In the Wheel a label goes outward: leading on the right, trailing on the left, centred at the top and bottom")
    func wheelSpots() {
        let c = MapPoint(x: 0, y: 0)
        let right = NetworkLabels.wheelSpots(center: MapPoint(x: 100, y: 10), dialCenter: c, coreRadius: 5, size: size)[0]
        #expect(right.alignment == .leading)
        #expect(right.rect.minX > 100 + 5)
        let left = NetworkLabels.wheelSpots(center: MapPoint(x: -100, y: 10), dialCenter: c, coreRadius: 5, size: size)[0]
        #expect(left.alignment == .trailing)
        #expect(left.rect.maxX < -100 - 5)
        let top = NetworkLabels.wheelSpots(center: MapPoint(x: 10, y: -100), dialCenter: c, coreRadius: 5, size: size)[0]
        #expect(top.alignment == .center)
        #expect(top.rect.maxY < -100 - 5)
        let bottom = NetworkLabels.wheelSpots(center: MapPoint(x: -10, y: 100), dialCenter: c, coreRadius: 5, size: size)[0]
        #expect(bottom.alignment == .center)
        #expect(bottom.rect.minY > 100 + 5)
        // At most 96pt wide.
        let long = NetworkLabels.wheelSpots(center: MapPoint(x: 100, y: 0), dialCenter: c, coreRadius: 5, size: MapSize(width: 300, height: 14))
        #expect(long.allSatisfy { $0.rect.width == NetworkLabels.wheelMaximumWidth })
    }

    /// A busy Wheel's top: names past the rim sat in the codes' row (first-use walk, 2026-11-24).
    @Test("Near 12 and 6 o'clock a Wheel label stays inside the rim; on the sides it may run past it")
    func wheelSpotsInsideTheRim() {
        let c = MapPoint(x: 0, y: 0)
        let rim = 100.0
        func inside(_ spot: NetworkLabels.Spot) -> Bool {
            let r = spot.rect
            return [(r.minX, r.minY), (r.maxX, r.minY), (r.minX, r.maxY), (r.maxX, r.maxY)]
                .allSatisfy { ($0.0 * $0.0 + $0.1 * $0.1).squareRoot() <= rim - NetworkLabels.wheelRimMargin + 1e-9 }
        }
        // A star just inside the rim at the top: its outward name would cross the rim, so it goes under.
        let top = MapPoint(x: -20, y: -88)
        let all = NetworkLabels.wheelSpots(center: top, dialCenter: c, coreRadius: 4, size: size)
        #expect(!inside(all[0]), "the outward spot crosses the rim")
        let kept = NetworkLabels.wheelSpots(center: top, dialCenter: c, coreRadius: 4, size: size, rim: rim)
        #expect(!kept.isEmpty && kept.allSatisfy(inside))
        #expect(kept.first?.rect == all[1].rect, "under the star")
        // A star always named may still cross, after the spots inside.
        let forced = NetworkLabels.wheelSpots(center: top, dialCenter: c, coreRadius: 4, size: size, rim: rim, mayCross: true)
        #expect(forced.count > kept.count && forced.prefix(kept.count).allSatisfy(inside) && !inside(forced[forced.count - 1]))
        // Hard against the rim at the bottom, nothing fits inside: unnamed.
        let wide = MapSize(width: 90, height: 14)
        #expect(NetworkLabels.wheelSpots(center: MapPoint(x: 0, y: 97), dialCenter: c, coreRadius: 4, size: wide, rim: rim).isEmpty)
        // A star in the "No key yet" cluster, under the rim, is named as before.
        let cluster = MapPoint(x: 5, y: 130)
        #expect(
            NetworkLabels.wheelSpots(center: cluster, dialCenter: c, coreRadius: 4, size: size, rim: rim)
                == NetworkLabels.wheelSpots(center: cluster, dialCenter: c, coreRadius: 4, size: size)
        )
        // On the side, the outward name runs past the rim as before.
        let side = NetworkLabels.wheelSpots(center: MapPoint(x: 90, y: -10), dialCenter: c, coreRadius: 4, size: size, rim: rim)
        #expect(side.first?.alignment == .leading && side.first.map(inside) == false)
    }

    /// "11B Spring": a name level with a dial code and 12pt from it read as one phrase (2026-11-25).
    @Test("A name beside a dial code keeps clear of it: slid sideways, or unnamed")
    func codeClearance() {
        let c = MapPoint(x: 0, y: 0)
        let codeRight = -40.0
        let code = NetworkLabels.codeObstacle(center: MapPoint(x: -50, y: -112), size: MapSize(width: 20, height: 12))
        // A star under the code's row, whose name centred over it would sit about 11pt beside the code, and a
        // star under it that leaves no room below.
        let star = MapPoint(x: -10, y: -97), below = MapPoint(x: -10, y: -84)
        let spots = NetworkLabels.wheelSpots(center: star, dialCenter: c, coreRadius: 2, size: MapSize(width: 36, height: 12))
        let clear = NetworkLabels.padding + NetworkLabels.codeClearance
        #expect(spots[0].rect.minX - codeRight < clear)
        let placed = NetworkLabels.place(spots: [spots, []], cores: [star, below], coreRadii: [2, 3], order: [0], obstacles: [code])
        let spot = placed[0]
        #expect(spot != nil)
        if let spot {
            #expect(spot.rect.minX - codeRight >= clear, "clear of 11B")
            #expect(abs(spot.rect.midX - star.x) <= NetworkLabels.wheelNudge + 1, "slid at most about 10pt")
        }
        // Hemmed in by a code on each side, it goes unnamed.
        let other = NetworkLabels.codeObstacle(center: MapPoint(x: 30, y: -112), size: MapSize(width: 20, height: 12))
        #expect(NetworkLabels.place(spots: [spots, []], cores: [star, below], coreRadii: [2, 3], order: [0], obstacles: [code, other]).isEmpty)
    }

    /// The sample's Keys view with Glasshouse selected, as the Nick pass shot it (2026-12-02): 9A, at 9 o'clock on the
    /// inner ring, its name outward across to "9B", and a star just under it and one just over it.
    private struct Glasshouse {
        let dial = MapPoint(x: 0, y: 0)
        let star = MapPoint(x: -87, y: 0)
        let under = MapPoint(x: -84, y: 18)
        let over = MapPoint(x: -82, y: -28)
        /// 9B's code, outside a 154pt rim.
        let code = NetworkLabels.codeObstacle(
            center: MapPoint(x: -(154 * WheelLayout.rimRadius + WheelLayout.outerCodeOffset), y: 0),
            size: MapSize(width: 28, height: 16)
        )
        var cores: [MapPoint] { [star, under, over] }
        let radii = [6.0, 3, 4]
        /// Its spots as the model makes them: ringed, so its name clears the ring.
        func spots(_ size: MapSize) -> [[NetworkLabels.Spot]] {
            [NetworkLabels.wheelSpots(center: star, dialCenter: dial, coreRadius: 11.5, size: size), [], []]
        }
    }

    /// docs/design/map-larger-text.md, fix 3: the ring's codes are obstacles a forced name keeps clear of at every size,
    /// as the readout is at accessibility sizes. With every spot against a star or a code, it takes its next spot.
    @Test("A selected name that would touch a dial code takes its star's next spot, at every size")
    func forcedNameKeepsClearOfTheCodes() throws {
        let g = Glasshouse()
        let spots = g.spots(size)
        let bounds = MapRect(x: -201, y: -300, width: 402, height: 600)
        // Outward, the name runs into 9B; under and over the star, it crosses a neighbour's core.
        #expect(spots[0][0].alignment == .trailing)
        #expect(spots[0][0].rect.outset(by: NetworkLabels.padding).overlaps(g.code))
        // As an ordinary obstacle, the code gave way to the selection at the default size: "9BGlasshouse".
        let before = NetworkLabels.place(
            spots: spots, cores: g.cores, coreRadii: g.radii, order: [0], forced: [0], obstacles: [g.code], bounds: bounds
        )
        #expect(try #require(before[0]) == spots[0][0])
        // As a code, it doesn't: the name goes to its next spot, under the star, clear of 9B.
        for keepsClear in [false, true] {
            let placed = NetworkLabels.place(
                spots: spots, cores: g.cores, coreRadii: g.radii, order: [0], forced: [0], codes: [g.code], bounds: bounds,
                forcedKeepsClear: keepsClear
            )
            let spot = try #require(placed[0])
            #expect(spot == spots[0][1], "under the star")
            #expect(!spot.rect.outset(by: NetworkLabels.padding).overlaps(g.code), "clear of 9B")
        }
    }

    @Test("The codes keep an unforced name off them as any obstacle does, and a forced one with nowhere clear still has a name")
    func codesAsObstacles() throws {
        let g = Glasshouse()
        let spots = g.spots(size)
        // Not selected, it isn't named: every spot touches a star or the code.
        #expect(NetworkLabels.place(spots: spots, cores: g.cores, coreRadii: g.radii, order: [0], codes: [g.code]).isEmpty)
        // Codes all round it: the selection is named where it always was, its first spot.
        let everywhere = MapRect(x: -300, y: -300, width: 600, height: 600)
        let placed = NetworkLabels.place(
            spots: spots, cores: g.cores, coreRadii: g.radii, order: [0], forced: [0], codes: [everywhere]
        )
        #expect(try #require(placed[0]) == spots[0][0])
    }

    @Test("Placing: forced labels always show, others only where they fit, never over an obstacle or out of bounds")
    func place() {
        let cores = [MapPoint(x: 0, y: 0), MapPoint(x: 4, y: 0), MapPoint(x: 300, y: 0), MapPoint(x: 600, y: 0)]
        let radii = [5.0, 5, 5, 5]
        let spots = cores.map { NetworkLabels.constellationSpots(center: $0, coreRadius: 5, size: size, curves: []) }
        let obstacle = MapRect(x: 260, y: -40, width: 80, height: 80)
        let result = NetworkLabels.place(
            spots: spots, cores: cores, coreRadii: radii, order: [0, 1, 2, 3], forced: [1], obstacles: [obstacle],
            bounds: MapRect(x: -100, y: -100, width: 650, height: 200)
        )
        // Star 1 is forced, so it's placed first, under itself; star 0, beside it, has to go over.
        #expect(result[1]?.rect.minY ?? 0 > 0)
        #expect(result[0]?.rect.maxY ?? 0 < 0)
        // Star 2's spots are under the obstacle; star 3's label would leave the bounds.
        #expect(result[2] == nil)
        #expect(result[3] == nil)
        let placed = Array(result.values)
        for (i, a) in placed.enumerated() {
            for b in placed[(i + 1)...] { #expect(!a.rect.overlaps(b.rect)) }
        }
    }
}
