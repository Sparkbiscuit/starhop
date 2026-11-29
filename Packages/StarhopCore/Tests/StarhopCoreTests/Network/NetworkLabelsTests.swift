import Foundation
import Testing
import StarhopCore

@Suite("NetworkLabels: name what fits")
struct NetworkLabelsTests {
    /// A label's size as the app measures it, roughly: 11pt medium is about 6pt a character.
    private static func sizes(_ titles: [String: String]) -> [String: MapSize] {
        titles.mapValues { MapSize(width: min(NetworkLabels.maximumWidth, Double($0.count) * 6 + 2), height: 14) }
    }

    private static var nickTitles: [String: String] {
        var titles = MapFixtures.nickTitles
        for id in NetworkFixtures.nickUnlinked { titles[id] = id.capitalized }
        return titles
    }

    private static func star(_ id: String, _ x: Double, _ y: Double, links: Int = 1) -> NetworkLayout.Star {
        NetworkLayout.Star(id: id, position: MapPoint(x: x, y: y), links: links)
    }

    /// Every label's rect on screen, as placed.
    private static func rects(
        _ placed: [String: NetworkLabels.Side], stars: [NetworkLayout.Star], zoom: Double, sizes: [String: MapSize]
    ) -> [String: MapRect] {
        let scale = NetworkMetrics.starScale(zoom: zoom)
        var rects: [String: MapRect] = [:]
        for star in stars {
            guard let side = placed[star.id], let size = sizes[star.id] else { continue }
            rects[star.id] = NetworkLabels.rect(
                center: star.position.scaled(zoom), coreRadius: NetworkMetrics.coreDiameter(links: star.links) * scale / 2,
                size: size, side: side
            )
        }
        return rects
    }

    /// No two labels within 4pt of each other, and no label within 4pt of another star's core.
    private static func expectClear(
        _ placed: [String: NetworkLabels.Side], stars: [NetworkLayout.Star], zoom: Double, sizes: [String: MapSize],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let rects = rects(placed, stars: stars, zoom: zoom, sizes: sizes)
        let ids = rects.keys.sorted()
        for (n, a) in ids.enumerated() {
            for b in ids[(n + 1)...] {
                #expect(!rects[a]!.outset(by: NetworkLabels.padding).overlaps(rects[b]!), "\(a) and \(b)", sourceLocation: sourceLocation)
            }
        }
        let scale = NetworkMetrics.starScale(zoom: zoom)
        for (id, rect) in rects {
            let padded = rect.outset(by: NetworkLabels.padding)
            for star in stars where star.id != id {
                let c = star.position.scaled(zoom), r = NetworkMetrics.coreDiameter(links: star.links) * scale / 2
                let x = min(max(c.x, padded.minX), padded.maxX), y = min(max(c.y, padded.minY), padded.maxY)
                #expect((c.x - x) * (c.x - x) + (c.y - y) * (c.y - y) >= r * r, "\(id) on \(star.id)", sourceLocation: sourceLocation)
            }
        }
    }

    @Test("On Nick's library no two labels overlap, nor a label and another star, at any zoom", arguments: [0.3, 0.49, 0.75, 1, 1.5, 2.5])
    func nickNoOverlaps(zoom: Double) {
        let titles = Self.nickTitles
        let sizes = Self.sizes(titles)
        for show in NetworkShow.allCases {
            for tall in [false, true] {
                var layout = NetworkLayout.compute(songIDs: NetworkFixtures.nickSongs, transitions: MapFixtures.nickLinks, show: show)
                if tall { layout = layout.swappingAxes() }
                let placed = NetworkLabels.place(layout, zoom: zoom, sizes: sizes, pinned: ["wasted"], titles: titles)
                #expect(placed["wasted"] != nil)
                Self.expectClear(placed, stars: layout.stars, zoom: zoom, sizes: sizes)
            }
        }
    }

    @Test("At the iPhone's Fit, Nick's sky names most of its stars")
    func nickFitNamesMost() {
        let titles = Self.nickTitles
        let layout = NetworkLayout.compute(songIDs: NetworkFixtures.nickSongs, transitions: MapFixtures.nickLinks, show: .linked)
            .oriented(width: 402, height: 874)
        let fit = NetworkCamera.fit(layout.bounds, visible: MapSize(width: 402, height: 874 - 62 - 34 - 34), margin: 24)
        let placed = NetworkLabels.place(layout, zoom: fit.zoom, sizes: Self.sizes(titles), pinned: ["wasted"], titles: titles)
        // The old rule named only the ringed star here.
        #expect(placed.count >= layout.stars.count * 3 / 4)
    }

    @Test("The same input gives the same labels, in any order")
    func deterministic() {
        let titles = Self.nickTitles
        let sizes = Self.sizes(titles)
        let layout = NetworkLayout.compute(songIDs: NetworkFixtures.nickSongs, transitions: MapFixtures.nickLinks, show: .all)
        let a = NetworkLabels.place(layout, zoom: 0.8, sizes: sizes, pinned: ["ritual"], titles: titles)
        let b = NetworkLabels.place(layout, zoom: 0.8, sizes: sizes, pinned: ["ritual"], titles: titles)
        #expect(a == b)
        // Reversed stars, the lines pointing at the same songs.
        let count = layout.stars.count
        let reversed = NetworkLabels.place(
            stars: layout.stars.reversed(), lines: layout.lines.map { (count - 1 - $0.from, count - 1 - $0.to) }, zoom: 0.8,
            sizes: sizes, pinned: ["ritual", "ritual", "nobody"], titles: titles
        )
        #expect(reversed == a)
    }

    @Test("Pinned stars first, then the most links, then by title")
    func priority() {
        // Two stars 45pt apart across and 10 down, with 60pt labels: their labels can't both go under, so
        // whichever is placed first goes under and the other goes above.
        let sizes = ["a": MapSize(width: 60, height: 14), "b": MapSize(width: 60, height: 14)]
        func named(bLinks: Int, pinned: [String] = [], titles: [String: String]) -> [String: NetworkLabels.Side] {
            let stars = [Self.star("a", 0, 0, links: 1), Self.star("b", 45, 10, links: bLinks)]
            return NetworkLabels.place(stars: stars, lines: [], zoom: 1, sizes: sizes, pinned: pinned, titles: titles)
        }
        let alphabetical = ["a": "Alpha", "b": "Bravo"]
        // More links first.
        #expect(named(bLinks: 2, titles: alphabetical) == ["b": .below, "a": .above])
        // The ringed star before them.
        #expect(named(bLinks: 2, pinned: ["a"], titles: alphabetical) == ["a": .below, "b": .above])
        // Pinned stars in their order: ringed, playing, hovered.
        #expect(named(bLinks: 1, pinned: ["b", "a"], titles: alphabetical) == ["b": .below, "a": .above])
        #expect(named(bLinks: 1, pinned: ["a", "b"], titles: alphabetical) == ["a": .below, "b": .above])
        // With the same links, by title.
        #expect(named(bLinks: 1, titles: alphabetical) == ["a": .below, "b": .above])
        #expect(named(bLinks: 1, titles: ["a": "Zulu", "b": "Bravo"]) == ["b": .below, "a": .above])
        // The order itself.
        let stars = [Self.star("a", 0, 0, links: 1), Self.star("b", 0, 0, links: 3), Self.star("c", 0, 0, links: 1)]
        #expect(NetworkLabels.order(stars, titles: ["a": "Charlie", "c": "Alpha"]) == [1, 2, 0])
    }

    @Test("A label goes above when below is taken, and is skipped when both are")
    func sides() {
        let size = MapSize(width: 60, height: 14)
        // "low" sits 22pt under "top": "top"'s label can't go below (it would cover "low"'s core), so it goes
        // above.
        let pair = [Self.star("top", 0, 0, links: 4), Self.star("low", 0, 30, links: 1)]
        let placed = NetworkLabels.place(stars: pair, lines: [], zoom: 1, sizes: ["top": size, "low": size])
        #expect(placed["top"] == .above)
        #expect(placed["low"] == .below)
        // Hemmed in above and below by bigger stars: skipped.
        let stack = [Self.star("up", 0, -26, links: 4), Self.star("mid", 0, 0, links: 1), Self.star("down", 0, 26, links: 4)]
        let sizes = ["up": size, "mid": size, "down": size]
        let hemmed = NetworkLabels.place(stars: stack, lines: [], zoom: 1, sizes: sizes)
        #expect(hemmed["mid"] == nil)
        // Pinned, it shows anyway.
        #expect(NetworkLabels.place(stars: stack, lines: [], zoom: 1, sizes: sizes, pinned: ["mid"])["mid"] != nil)
    }

    @Test("A star whose line leaves through the bottom is named above it")
    func lineBelow() {
        let size = MapSize(width: 60, height: 14)
        let stars = [Self.star("a", 0, 0, links: 1), Self.star("b", 10, 120, links: 1)]
        let sizes = ["a": size, "b": size]
        let placed = NetworkLabels.place(stars: stars, lines: [(0, 1)], zoom: 1, sizes: sizes)
        #expect(placed["a"] == .above)
        // "b"'s line arrives from above, so its label stays under it.
        #expect(placed["b"] == .below)
        // With no line, both go under.
        #expect(NetworkLabels.place(stars: stars, lines: [], zoom: 1, sizes: sizes) == ["a": .below, "b": .below])
    }

    @Test("Unlinked stars are named only from zoom 1, unless pinned; a star with no size isn't named")
    func unlinked() {
        let size = MapSize(width: 40, height: 14)
        let stars = [Self.star("lone", 0, 0, links: 0), Self.star("far", 500, 0, links: 0), Self.star("linked", 0, 300)]
        let sizes = ["lone": size, "far": size]
        #expect(NetworkLabels.place(stars: stars, lines: [], zoom: 0.8, sizes: sizes) == [:])
        #expect(NetworkLabels.place(stars: stars, lines: [], zoom: 0.8, sizes: sizes, pinned: ["far"]) == ["far": .below])
        #expect(NetworkLabels.place(stars: stars, lines: [], zoom: 1, sizes: sizes) == ["lone": .below, "far": .below])
    }

    @Test("A label is at most 120pt wide, centred 5pt under or over the core")
    func rect() {
        let below = NetworkLabels.rect(center: MapPoint(x: 100, y: 50), coreRadius: 6, size: MapSize(width: 300, height: 14), side: .below)
        #expect(below == MapRect(x: 40, y: 61, width: 120, height: 14))
        let above = NetworkLabels.rect(center: MapPoint(x: 100, y: 50), coreRadius: 6, size: MapSize(width: 50, height: 14), side: .above)
        #expect(above == MapRect(x: 75, y: 25, width: 50, height: 14))
    }

    @Test("A line's curve runs rim to rim, 3pt off each core, bending to its right")
    func curve() {
        let a = Self.star("a", 0, 0, links: 4), b = Self.star("b", 100, 0, links: 1)
        let curve = NetworkLayout.curve(from: a, to: b, zoom: 1)!
        // A magnitude 1 core is 15pt across, a magnitude 4 core 8pt.
        #expect(curve.start == MapPoint(x: 7.5 + 3, y: 0))
        #expect(abs(curve.end.x - (100 - 4 - 3)) < 1e-9)
        // To its right, going along +x on a y-down screen, is +y.
        #expect(curve.control.y > 0)
        #expect(curve.points(segments: 4).count == 5)
        #expect(NetworkLayout.curve(from: a, to: Self.star("c", 10, 0), zoom: 1) == nil)
    }

    @Test("Two forced labels that would run together: the later one takes its star's other side, clear of the first")
    func forcedLabelsKeepClear() throws {
        // Two stars 40pt apart with 70pt names: under both, the names run into each other.
        let cores = [MapPoint(x: 0, y: 0), MapPoint(x: 40, y: 0)]
        let size = MapSize(width: 70, height: 14)
        let spots = cores.map { NetworkLabels.constellationSpots(center: $0, coreRadius: 4, size: size, curves: []) }
        let result = NetworkLabels.place(spots: spots, cores: cores, coreRadii: [4, 4], order: [0, 1], forced: [0, 1], clearance: 8)
        let first = try #require(result[0]?.rect), second = try #require(result[1]?.rect)
        #expect(first.minY > 0, "the first in the route keeps its first side, under its star")
        #expect(second.maxY < 0, "the later one goes over its star")
        #expect(!first.outset(by: 8).overlaps(second), "8pt clear of each other")
    }

    @Test("A route's word goes on the far side of its star from the star's label")
    func farSide() {
        let star = MapPoint(x: 0, y: 0), size = MapSize(width: 40, height: 16)
        let below = NetworkLabels.rect(center: star, coreRadius: 4, size: MapSize(width: 60, height: 14), side: .below)
        let above = NetworkLabels.rect(center: star, coreRadius: 4, size: MapSize(width: 60, height: 14), side: .above)
        #expect(NetworkLabels.farSideSpots(center: star, coreRadius: 4, size: size, label: below)[0].rect.maxY < 0)
        #expect(NetworkLabels.farSideSpots(center: star, coreRadius: 4, size: size, label: above)[0].rect.minY > 0)
        #expect(NetworkLabels.farSideSpots(center: star, coreRadius: 4, size: size, label: nil)[0].rect.maxY < 0)
        let right = MapRect(x: 10, y: -7, width: 60, height: 14)
        #expect(NetworkLabels.farSideSpots(center: star, coreRadius: 4, size: size, label: right)[0].rect.maxX < 0)
    }

    @Test("A route's word keeps off its star's own line, sliding to the side the line doesn't take")
    func wordClearOfItsLine() throws {
        let star = MapPoint(x: 0, y: 0), size = MapSize(width: 40, height: 16)
        let label = NetworkLabels.rect(center: star, coreRadius: 4, size: MapSize(width: 60, height: 14), side: .above)
        // The star's line leaves down and to the right, through the spot straight under it.
        let line = [MapPoint(x: 3, y: 3), MapPoint(x: 60, y: 60)]
        let spots = NetworkLabels.farSideSpots(center: star, coreRadius: 4, size: size, label: label)
        let word = try #require(NetworkLabels.placeWord(
            spots, star: 0, cores: [star], coreRadii: [4], curves: [line], placed: [label], clearance: 8
        ))
        #expect(word.rect.minY > 0, "under the star, across from its label")
        #expect(word.rect.maxX <= 0, "on the side away from the line")
        #expect(!label.outset(by: 8).overlaps(word.rect))
    }

    @Test("A sliding route label tries the spots clear of its star's line first")
    func slidingClearOfItsLine() {
        let star = MapPoint(x: 0, y: 0), size = MapSize(width: 60, height: 14)
        let spots = NetworkLabels.constellationSpots(center: star, coreRadius: 4, size: size, curves: [])
        // The line runs straight down just left of the star's centre, through the centred spot under it.
        let line = [MapPoint(x: -3, y: 4), MapPoint(x: -3, y: 80)]
        let sliding = NetworkLabels.slidingSpots(spots, center: star, curves: [line])
        #expect(sliding.count > spots.count, "each centred spot slid both ways")
        let centred = sliding.firstIndex { $0.alignment == .center && $0.rect.minY > 0 }
        let slid = sliding.firstIndex { $0.alignment == .leading && $0.rect.minY > 0 }
        #expect(centred != nil && slid != nil && slid! < centred!, "under the star, slid right off the line, before centred on it")
    }
}
