import Foundation
import Testing
import StarhopCore

/// The Star Map's names at Larger Text (docs/design/map-larger-text.md): they grow to twice their default size
/// and stop; a bigger name is wider and may take two lines, never three and never cut; fewer names fit, and the
/// unlinked stars wait for a closer zoom; at accessibility sizes the camera opens closer.
@Suite("The Star Map's names at Larger Text")
struct LargerTextTests {
    /// A made-up face: 10pt a character, spaces included.
    private static func measure(_ string: String) -> Double {
        Double(string.count) * 10
    }

    @Test("At the default size every number is what it was")
    func defaultSizeUnchanged() {
        let size = NetworkLabels.defaultFontSize
        #expect(size == 11)
        #expect(NetworkLabels.fontSize(scaled: 11) == 11)
        #expect(NetworkLabels.growth(fontSize: size) == 1)
        for mapWidth in [200.0, 393, 1366] {
            #expect(NetworkLabels.maximumWidth(fontSize: size, mapWidth: mapWidth) == NetworkLabels.maximumWidth)
        }
        #expect(NetworkLabels.maximumWidth == 120)
        #expect(NetworkLabels.wheelMaximumWidth(fontSize: size) == NetworkLabels.wheelMaximumWidth)
        #expect(NetworkLabels.wheelMaximumWidth == 96)
        #expect(NetworkLabels.shadowRadius(fontSize: size) == 2)
        #expect(NetworkLabels.unlinkedZoomFactor(fontSize: size) == 1)
        #expect(NetworkLabels.unlinkedMinimumZoom(fontSize: size) == NetworkLabels.unlinkedMinimumZoom)
        #expect(NetworkLabels.wheelUnlinkedMinimumZoom(fit: 0.8, fontSize: size) == 0.8 * 1.25)
        #expect(NetworkCamera.accessibilityFitFactor(fontSize: size) == 1)
        // Below the default (no text style draws caption2 smaller), nothing shrinks.
        #expect(NetworkLabels.growth(fontSize: 10) == 1)
        #expect(NetworkLabels.maximumWidth(fontSize: 10, mapWidth: 393) == 120)
    }

    @Test("Names grow with Dynamic Type to exactly twice their default size, then stop")
    func growToTwice() {
        // caption2: 17 at xxxLarge, 20 at AX1, 24 at AX2, 40 at AX5.
        #expect(NetworkLabels.fontSize(scaled: 17) == 17)
        #expect(NetworkLabels.fontSize(scaled: 20) == 20)
        #expect(NetworkLabels.fontSize(scaled: 24) == 22)
        #expect(NetworkLabels.fontSize(scaled: 40) == 22)
        #expect(NetworkLabels.maximumFontSize == 2 * NetworkLabels.defaultFontSize)
        #expect(NetworkLabels.growth(fontSize: 22) == 2)
        #expect(NetworkLabels.growth(fontSize: 40) == 2)
    }

    @Test("A bigger name is wider: 120 × size ÷ 11, at most half the map; in the Wheel 96 × size ÷ 11, at most 160")
    func widths() {
        #expect(abs(NetworkLabels.maximumWidth(fontSize: 17, mapWidth: 1000) - 120 * 17 / 11) < 1e-9)
        #expect(NetworkLabels.maximumWidth(fontSize: 22, mapWidth: 1000) == 240)
        #expect(NetworkLabels.maximumWidth(fontSize: 22, mapWidth: 393) == 196.5)
        #expect(abs(NetworkLabels.wheelMaximumWidth(fontSize: 17) - 96 * 17 / 11) < 1e-9)
        #expect(NetworkLabels.wheelMaximumWidth(fontSize: 20) == 160)
        #expect(NetworkLabels.wheelMaximumWidth(fontSize: 22) == 160)
    }

    @Test("A name's shadow grows with it, to 4pt at most")
    func shadow() {
        #expect(abs(NetworkLabels.shadowRadius(fontSize: 17) - 2 * 17 / 11) < 1e-9)
        #expect(NetworkLabels.shadowRadius(fontSize: 22) == 4)
        #expect(NetworkLabels.shadowRadius(fontSize: 40) == 4)
    }

    @Test("Fewer names, never smaller: past 15pt the unlinked stars wait for size ÷ 15 the zoom")
    func unlinkedThreshold() {
        #expect(NetworkLabels.unlinkedZoomFactor(fontSize: 15) == 1)
        #expect(abs(NetworkLabels.unlinkedZoomFactor(fontSize: 17) - 17.0 / 15) < 1e-9)
        #expect(abs(NetworkLabels.unlinkedZoomFactor(fontSize: 22) - 22.0 / 15) < 1e-9)
        // Fit × 1.25 × size ÷ 15: Fit × 1.83 at 22pt.
        #expect(abs(NetworkLabels.wheelUnlinkedMinimumZoom(fit: 1, fontSize: 22) - 1.8333) < 0.001)
        #expect(abs(NetworkLabels.wheelUnlinkedMinimumZoom(fit: 0.6, fontSize: 22) - 0.6 * 1.8333) < 0.001)
        // Constellations' zoom 1 grows the same way.
        #expect(abs(NetworkLabels.unlinkedMinimumZoom(fontSize: 22) - 22.0 / 15) < 1e-9)
    }

    @Test("At accessibility sizes the camera opens at Fit × √(size ÷ 11), at most 1.6, and pinching out still reaches Fit")
    func camera() {
        #expect(abs(NetworkCamera.accessibilityFitFactor(fontSize: 22) - 2.0.squareRoot()) < 1e-9)
        #expect(abs(NetworkCamera.accessibilityFitFactor(fontSize: 20) - (20.0 / 11).squareRoot()) < 1e-9)
        let bounds = MapRect(x: -300, y: -150, width: 600, height: 300)
        let visible = MapSize(width: 393, height: 700)
        let fit = NetworkCamera.fit(bounds, visible: visible, margin: 24)
        let factor = NetworkCamera.accessibilityFitFactor(fontSize: 22)
        let opening = NetworkCamera.fit(
            bounds, visible: visible, margin: 24, factor: factor, maximumZoom: NetworkCamera.accessibilityFitMaximumZoom
        )
        #expect(abs(opening.zoom - fit.zoom * factor) < 1e-9)
        #expect(NetworkCamera.clampedZoom(fit.zoom) == fit.zoom)
        // One star: as close as 1.6, no closer.
        let one = NetworkCamera.fit(
            MapRect(x: 0, y: 0, width: 0, height: 0), visible: visible, margin: 24, factor: factor,
            maximumZoom: NetworkCamera.accessibilityFitMaximumZoom
        )
        #expect(one.zoom == 1.6)
    }

    @Test("A name that fits goes on one line; one that doesn't breaks between words onto two, the most even break")
    func twoLines() throws {
        let one = try #require(NetworkLabels.lines("Glasshouse", width: 120, measure: Self.measure))
        #expect(one.lines == ["Glasshouse"])
        #expect(one.width == 100)
        let two = try #require(NetworkLabels.lines("Afterparty Rules", width: 120, measure: Self.measure))
        #expect(two.lines == ["Afterparty", "Rules"])
        #expect(two.width == 100)
        // The greedy break ("Aa Bb Cc Dd" / "Ee") leaves a ragged pair; the most even one is the narrowest block.
        let even = try #require(NetworkLabels.lines("Aa Bb Cc Dd Ee", width: 110, measure: Self.measure))
        #expect(even.lines == ["Aa Bb", "Cc Dd Ee"])
        #expect(even.width == 80)
    }

    @Test("Never a third line and never a cut word: a name that won't go in two isn't drawn")
    func noneRatherThanThree() {
        #expect(NetworkLabels.lines("Aa Bb Cc Dd Ee Ff Gg Hh", width: 100, measure: Self.measure) == nil)
        #expect(NetworkLabels.lines("Supercalifragilistic", width: 120, measure: Self.measure) == nil)
        // A no-break space holds its words together.
        #expect(NetworkLabels.lines("Kopf\u{00A0}hoch", width: 60, measure: Self.measure) == nil)
        #expect(NetworkLabels.lines("Kopf hoch", width: 60, measure: Self.measure)?.lines == ["Kopf", "hoch"])
    }

    @Test("A bigger name's spots are as wide as it is, up to its own limit")
    func widerSpots() {
        let center = MapPoint(x: 0, y: 0), size = MapSize(width: 200, height: 52)
        let grown = NetworkLabels.constellationSpots(center: center, coreRadius: 4, size: size, curves: [], maximum: 240)
        #expect(grown.allSatisfy { $0.rect.width == 200 && $0.rect.height == 52 })
        let capped = NetworkLabels.constellationSpots(center: center, coreRadius: 4, size: size, curves: [])
        #expect(capped.allSatisfy { $0.rect.width == NetworkLabels.maximumWidth })
        let wheel = NetworkLabels.wheelSpots(
            center: MapPoint(x: 200, y: 0), dialCenter: center, coreRadius: 4, size: size, maximum: 160
        )
        #expect(wheel.allSatisfy { $0.rect.width == 160 })
    }

    @Test("In the Wheel a name on two lines goes only over or under its star, never outward along the radius")
    func wheelTwoLines() {
        let dial = MapPoint(x: 0, y: 0)
        // A star at 3 o'clock: outward is leading, to its right.
        let size = MapSize(width: 120, height: 52)
        let one = NetworkLabels.wheelSpots(center: MapPoint(x: 200, y: 0), dialCenter: dial, coreRadius: 4, size: size, maximum: 160)
        #expect(one.first?.alignment == .leading)
        let two = NetworkLabels.wheelSpots(
            center: MapPoint(x: 200, y: 0), dialCenter: dial, coreRadius: 4, size: size, maximum: 160, twoLines: true
        )
        #expect(!two.isEmpty)
        #expect(two.allSatisfy { $0.alignment == .center })
        #expect(two.allSatisfy { $0.rect.minY >= 4 || $0.rect.maxY <= -4 }, "over or under the star, clear of its core")
    }

    @Test("The Wheel's codes grow with the names, and the dial keeps their room")
    func wheelCodes() throws {
        let entries = [
            WheelLayout.Entry(id: "k", key: CamelotKey(number: 4, letter: .b), bpm: 124, links: 1),
            WheelLayout.Entry(id: "n", key: nil, bpm: nil, links: 1),
        ]
        let r = 200.0
        let plain = WheelLayout.compute(entries, radius: r)
        #expect(plain == WheelLayout.compute(entries, radius: r, codeScale: 1))
        #expect(plain.codeOffset == WheelLayout.outerCodeOffset)
        #expect(plain.extent == r * WheelLayout.rimRadius + WheelLayout.outerCodeOffset + 8)
        let grown = WheelLayout.compute(entries, radius: r, codeScale: 2)
        #expect(grown.codeOffset == 2 * WheelLayout.outerCodeOffset)
        #expect(grown.extent == r * WheelLayout.rimRadius + 2 * WheelLayout.outerCodeOffset + 16)
        let caption = try #require(grown.captionCenter), cluster = try #require(grown.cluster)
        #expect(caption.y == r * WheelLayout.rimRadius + 2 * WheelLayout.captionOffset)
        #expect(cluster.minY == r * WheelLayout.rimRadius + 2 * WheelLayout.clusterOffset)
        // The keyed stars don't move.
        #expect(grown.positions["k"] == plain.positions["k"])
        var memo = WheelLayout.Memo()
        _ = memo.layout(entries, radius: r)
        _ = memo.layout(entries, radius: r)
        #expect(memo.computeCount == 1)
        #expect(memo.layout(entries, radius: r, codeScale: 2) == grown)
        #expect(memo.computeCount == 2)
    }

    /// The placement pass with every name at 22pt (twice the default; up to 240pt wide on a 1,000pt map, some on
    /// two lines), as `NetworkModel.relabel` runs it: each title set, its spots, then the pass. Fewer names fit,
    /// so it should take no longer than at the default size.
    @Test("2,000 stars named at 22pt inside the time budget")
    func twoThousandAtTwice() {
        #if DEBUG
        let budget = Duration.seconds(30)
        #else
        let budget = Duration.milliseconds(150)
        #endif
        let count = 2000
        var seed: UInt64 = 0x5354_4152
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(1 << 53)
        }
        let words = ["Last", "Tram", "Home", "Velvet", "Static", "Night", "Ferry", "Copper", "Sun", "Paper", "Lanterns", "Golden", "Mile"]
        let titles = (0..<count).map { _ in
            (0..<(1 + Int(next() * 4))).map { _ in words[Int(next() * Double(words.count))] }.joined(separator: " ")
        }
        // The sky zoomed in on a 1,000 × 1,400pt window: most stars are off it.
        let cores = (0..<count).map { _ in MapPoint(x: next() * 3000 - 1000, y: next() * 4200 - 1400) }
        let radii = (0..<count).map { _ in 2 + next() * 5 }
        // 22pt: about 12pt a character, a 27pt line.
        func measure(_ string: String) -> Double { Double(string.count) * 12 + 1 }
        let maximum = NetworkLabels.maximumWidth(fontSize: 22, mapWidth: 1000)
        let clock = ContinuousClock()
        var placed: [Int: NetworkLabels.Spot] = [:]
        let elapsed = clock.measure {
            let spots = (0..<count).map { i -> [NetworkLabels.Spot] in
                guard let set = NetworkLabels.lines(titles[i], width: maximum, measure: measure) else { return [] }
                let size = MapSize(width: set.width, height: Double(27 * set.lines.count))
                return NetworkLabels.constellationSpots(center: cores[i], coreRadius: radii[i], size: size, curves: [], maximum: maximum)
            }
            placed = NetworkLabels.place(
                spots: spots, cores: cores, coreRadii: radii, order: Array(0..<count), forced: [0],
                bounds: MapRect(x: 0, y: 0, width: 1000, height: 1400)
            )
        }
        #expect(placed[0] != nil, "a forced name is always placed")
        #expect(placed.count > 20 && placed.count < count)
        // No two names run together.
        let rects = placed.values.map(\.rect)
        for (a, r) in rects.enumerated() {
            for s in rects[(a + 1)...] { #expect(!r.overlaps(s)) }
        }
        #expect(elapsed < budget, "2,000 names at 22pt took \(elapsed)")
    }

    @Test("At accessibility sizes a forced name keeps clear of the obstacles before it keeps clear of other stars")
    func forcedNameKeepsClearOfObstacles() throws {
        // The selected star, a 110 x 27 name (22pt), the Wheel's centre readout just under it, and a neighbour
        // right over it: neither of its spots fits.
        let star = MapPoint(x: 0, y: 0), neighbour = MapPoint(x: 0, y: -24)
        let spots = NetworkLabels.constellationSpots(
            center: star, coreRadius: 4, size: MapSize(width: 110, height: 27), curves: []
        )
        let readout = MapRect(x: -60, y: 8, width: 120, height: 60)
        let bounds = MapRect(x: -300, y: -300, width: 600, height: 600)
        func place(_ keepsClear: Bool) throws -> MapRect {
            let placed = NetworkLabels.place(
                spots: [spots, []], cores: [star, neighbour], coreRadii: [4, 4], order: [0], forced: [0],
                obstacles: [readout], bounds: bounds, forcedKeepsClear: keepsClear
            )
            return try #require(placed[0]?.rect)
        }
        // As at every size before: the first spot, under the star and over the readout ("Glasshouse124").
        let usual = try place(false)
        #expect(usual.minY > 0)
        #expect(usual.overlaps(readout))
        // At accessibility sizes: over the star, across the neighbour's core but clear of the readout.
        let clear = try place(true)
        #expect(clear.maxY < 0)
        #expect(!clear.outset(by: NetworkLabels.padding).overlaps(readout))
    }

    @Test("A forced name with no spot clear of the obstacles still takes one, as before")
    func forcedNameWithNoClearSpot() throws {
        let star = MapPoint(x: 0, y: 0)
        let spots = NetworkLabels.constellationSpots(
            center: star, coreRadius: 4, size: MapSize(width: 110, height: 27), curves: []
        )
        // The docked nameplate over everything round the star.
        let card = MapRect(x: -200, y: -200, width: 400, height: 400)
        for keepsClear in [false, true] {
            let placed = NetworkLabels.place(
                spots: [spots], cores: [star], coreRadii: [4], order: [0], forced: [0], obstacles: [card],
                forcedKeepsClear: keepsClear
            )
            #expect(try #require(placed[0]) == spots[0])
        }
    }

    @Test("A forced name's nearby spots: every move up to the reach, nearest first, the usual spots not repeated")
    func nearbySpotsNearestFirst() {
        let spot = NetworkLabels.Spot(rect: MapRect(x: 0, y: 0, width: 60, height: 20), alignment: .center)
        let nearby = NetworkLabels.nearbySpots([spot], across: 30, down: 20, step: 10)
        // 7 columns by 5 rows, less the spot itself.
        #expect(nearby.count == 7 * 5 - 1)
        #expect(!nearby.contains(spot))
        func distance(_ s: NetworkLabels.Spot) -> Double { (s.rect.minX * s.rect.minX + s.rect.minY * s.rect.minY).squareRoot() }
        #expect(distance(nearby[0]) == 10)
        #expect(zip(nearby, nearby.dropFirst()).allSatisfy { distance($0) <= distance($1) })
        #expect(nearby.allSatisfy { abs($0.rect.minX) <= 30 && abs($0.rect.minY) <= 20 && $0.rect.width == 60 })
    }
}
