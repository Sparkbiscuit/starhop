import Foundation
import Testing
@testable import StarhopCore

/// The tree spreading to fill a wide window (Nick on build 143: "the tree view doesn't necessarily take
/// advantage of the space in the way it should").
@Suite("MapSpread: filling the window")
struct MapSpreadTests {
    /// A Mac window's map area, a 13-inch iPad in landscape, and the 11-inch iPad as the camera tests use.
    static let bigMac = MapSize(width: 1500, height: 900)
    static let mac = MapSize(width: 1040, height: 748)
    static let bigPad = MapSize(width: 1100, height: 900)
    static let pad = MapSize(width: 980, height: 728)

    private func fit(
        _ tree: MapTree, metrics: MapMetrics, axis: MapAxis = .horizontal, device: MapDevice, visible: MapSize
    ) -> (MapFit.Result, MapLayout, MapLayout) {
        let result = MapFit.fit(
            tree: tree, axis: axis, metricsAt: { _ in metrics }, startZoom: 1, visible: visible,
            margins: device.fitMargins, limits: device.spreadLimits(axis: axis), maximumZoom: device.fitMaximumZoom
        )
        let compact = MapLayout.compute(tree: tree, axis: axis, metrics: metrics)
        let spread = MapLayout.compute(tree: tree, axis: axis, metrics: metrics.spread(result.spread))
        return (result, compact, spread)
    }

    @Test("iPad and the Mac zoom in to 1.25 on a tree with room; iPhone stays at 1")
    func zoomCaps() {
        #expect(MapDevice.phone.fitMaximumZoom == 1)
        #expect(MapDevice.pad.fitMaximumZoom == 1.25)
        #expect(MapDevice.mac.fitMaximumZoom == 1.25)
        // Nothing before or after: the focus and two add slots, 864 across, in a window 1500 wide.
        let tree = MapTree(graph: TransitionGraph([]), focusID: "alone")
        let (result, compact, _) = fit(tree, metrics: .mac, device: .mac, visible: Self.bigMac)
        #expect(result.zoom == 1.25)
        #expect(compact.bounds.width * 1.25 < Self.bigMac.width)
    }

    @Test("A small tree in a big window spreads its steps apart and its first column over the height")
    func smallTreeSpreads() {
        // Spring-like: three after, two before, one step further.
        let links = [
            MapFixtures.link("f", "a0", rating: 3, status: .tested), MapFixtures.link("f", "a1", status: .idea),
            MapFixtures.link("f", "a2", status: .heard), MapFixtures.link("b0", "f", rating: 2, status: .tested),
            MapFixtures.link("b1", "f", status: .idea),
        ]
        let tree = MapTree(graph: TransitionGraph(links), focusID: "f", show: .both)
        for (name, metrics, device, visible) in [
            ("Mac", MapMetrics.mac, MapDevice.mac, Self.bigMac), ("iPad", MapMetrics.pad, MapDevice.pad, Self.bigPad),
        ] {
            let (result, compact, spread) = fit(tree, metrics: metrics, device: device, visible: visible)
            let limits = device.spreadLimits(axis: .horizontal)
            // The Mac has width to spare; an iPad at this size is width-limited, so only its height spreads.
            #expect(result.spread.along >= 1 && result.spread.along <= limits.along, "\(name): \(result.spread)")
            if device == .mac { #expect(result.spread.along > 1, "\(name): \(result.spread)") }
            #expect(result.spread.across > 1, "\(name): \(result.spread)")
            #expect(metrics.siblingGap * result.spread.across <= limits.acrossGap + 1e-9, "\(name)")
            // The spread tree is bigger than the compact one, and still inside the window with the art bar's
            // margins round it: Fit still shows the whole tree.
            // The first column grew taller (the focus card may still be the tallest thing on the map).
            func column(_ layout: MapLayout) -> Double {
                let cards = layout.cards.filter { $0.side == .after && $0.step == 1 }
                return (cards.map(\.frame.maxY).max() ?? 0) - (cards.map(\.frame.minY).min() ?? 0)
            }
            #expect(column(spread) > column(compact), "\(name)")
            #expect(spread.bounds.width >= compact.bounds.width, "\(name)")
            let margin = device.margin
            #expect(spread.bounds.width * result.zoom <= visible.width - 2 * margin + 1e-6, "\(name)")
            #expect(spread.bounds.height * result.zoom <= visible.height - 2 * margin + 1e-6, "\(name)")
            #expect(result.placement.center == spread.bounds.center, "\(name): centred")
            // Cards only moved apart: no overlaps, and the same cards.
            #expect(MapFourStepTests.overlaps(spread).isEmpty, "\(name)")
            #expect(spread.cards.map(\.id) == compact.cards.map(\.id), "\(name)")
        }
    }

    @Test("Spread takes only what's left: the zoom is the compact tree's, and a tree that fills the window doesn't spread")
    func spreadLeavesTheZoomAlone() throws {
        for (name, tree, metrics, device, visible) in [
            ("Wasted on an iPad", MapFixtures.nickTree("wasted"), MapMetrics.pad, MapDevice.pad, Self.pad),
            ("Wasted on a Mac", MapFixtures.nickTree("wasted"), MapMetrics.mac, MapDevice.mac, Self.mac),
            ("Wasted on a big Mac", MapFixtures.nickTree("wasted"), MapMetrics.mac, MapDevice.mac, Self.bigMac),
        ] {
            let (result, compact, _) = fit(tree, metrics: metrics, device: device, visible: visible)
            let plain = MapCamera.fit(compact, visible: visible, margins: device.fitMargins, maximumZoom: device.fitMaximumZoom)
            #expect(result.zoom == plain.zoom, "\(name)")
            if name == "Wasted on an iPad" {
                // 1168 across at 0.805 is the iPad's whole width: nothing left to spread into.
                #expect(result.spread.along == 1, "\(name)")
            }
        }
        // Wasted is a row of four cards: it can spread along but has no siblings to spread across.
        let (big, _, _) = fit(MapFixtures.nickTree("wasted"), metrics: .mac, device: .mac, visible: Self.bigMac)
        #expect(big.spread.along >= 1)
    }

    @Test("A tree that overflows frames its focus and step 1, and spreads inside that")
    func nearRegime() throws {
        let deep = MapFixtures.deep(fanout: 7, depth: 4)
        let tree = MapTree(graph: deep.graph, focusID: "f", titles: deep.titles)
        for (name, metrics, device, visible) in [
            ("Mac", MapMetrics.mac, MapDevice.mac, Self.bigMac), ("iPad", MapMetrics.pad, MapDevice.pad, Self.bigPad),
        ] {
            let (result, compact, spread) = fit(tree, metrics: metrics, device: device, visible: visible)
            let near = spread.bounds(throughStep: 1)
            let margin = device.overflowMargin
            #expect(near.width * result.zoom <= visible.width - 2 * margin + 1e-6, "\(name)")
            #expect(near.height * result.zoom <= visible.height - 2 * margin + 1e-6, "\(name)")
            // Only step 1's gap spreads across: every step past it keeps the table's.
            for step in 2...4 {
                let column = spread.cards.filter { $0.side == .after && $0.step == step }
                let plain = compact.cards.filter { $0.side == .after && $0.step == step }
                let spacing: ([MapLayout.Card]) -> [Double] = { cards in
                    zip(cards.sorted { $0.frame.minY < $1.frame.minY }, cards.sorted { $0.frame.minY < $1.frame.minY }.dropFirst())
                        .map { $1.frame.minY - $0.frame.maxY }
                }
                #expect(spacing(column) == spacing(plain), "\(name) step \(step)")
            }
            // Step 1 is as wide a column as the room allows, and in order.
            let step1 = spread.cards.filter { $0.side == .after && $0.step == 1 }.sorted { $0.frame.minY < $1.frame.minY }
            #expect(step1.count == 6, "\(name)")
            for pair in zip(step1, step1.dropFirst()) {
                #expect(abs((pair.1.frame.minY - pair.0.frame.maxY) - (metrics.siblingGap * result.spread.across)) < 1e-9, "\(name)")
            }
        }
    }

    @Test("A tree that overflows even the focus and step 1 doesn't spread")
    func overflowIsLeftAlone() {
        let deep = MapFixtures.deep(fanout: 7, depth: 4)
        let tree = MapTree(graph: deep.graph, focusID: "f", titles: deep.titles)
        // An iPad beside the inspector: 620 wide cannot hold the focus and a column either side.
        let (result, _, _) = fit(tree, metrics: .pad, device: .pad, visible: MapSize(width: 620, height: 728))
        #expect(result.spread == .none)
    }

    @Test("iPhone portrait keeps its look: nothing spreads")
    func phonePortraitUnchanged() {
        #expect(MapSpread.Limits.standard(device: .phone, axis: .vertical) == .none)
        let tree = MapFixtures.nickTree("wasted")
        let visible = MapSize(width: 402, height: 675)
        let (result, compact, spread) = fit(
            tree, metrics: .phonePortrait, axis: .vertical, device: .phone, visible: visible
        )
        #expect(result.spread == .none)
        #expect(compact == spread)
        #expect(result.zoom == 1)
    }

    @Test("A spread layout scales with the zoom like the table's: a pinch never moves a card relative to another")
    func zoomIsLinear() {
        let tree = MapFixtures.nickTree("wasted")
        let spread = MapSpread(along: 1.4, across: 2)
        let one = MapLayout.compute(tree: tree, axis: .horizontal, metrics: MapMetrics.mac.spread(spread))
        let zoomed = MapLayout.compute(tree: tree, axis: .horizontal, metrics: MapMetrics.mac.spread(spread).scaled(1.25))
        let spreadFirst = MapLayout.compute(tree: tree, axis: .horizontal, metrics: MapMetrics.mac.scaled(1.25).spread(spread))
        #expect(zoomed.cards.map(\.frame) == one.cards.map { $0.frame.scaled(1.25) })
        #expect(zoomed.bounds == one.bounds.scaled(1.25))
        #expect(zoomed.cards.map(\.frame) == spreadFirst.cards.map(\.frame))
    }

    @Test("Spreading never overlaps anything, on any screen, with any Show, at four steps")
    func noOverlapsWhenSpread() {
        var checked = 0
        let visibles: [(MapDevice, MapMetrics, MapSize)] = [
            (.pad, .pad, Self.bigPad), (.mac, .mac, Self.bigMac), (.mac, .mac, Self.mac), (.phone, .phoneLandscape, MapSize(width: 750, height: 330)),
        ]
        for seed in UInt64(301)...303 {
            let graph = MapFixtures.random(seed: seed, songs: 24, links: 70)
            for focus in graph.nodes.prefix(12) {
                for show in MapTree.Show.allCases {
                    for (device, metrics, visible) in visibles {
                        let tree = MapTree(graph: graph, focusID: focus, show: show)
                        let (result, _, spread) = fit(tree, metrics: metrics, device: device, visible: visible)
                        let problems = MapFourStepTests.overlaps(spread)
                        #expect(problems.isEmpty, "seed \(seed), \(focus), \(show), \(device): \(problems.prefix(3))")
                        // Fit still frames what it says: when the whole tree fits, the spread one does.
                        if result.spread != .none {
                            let near = spread.bounds(throughStep: 1)
                            let margin = device.overflowMargin
                            #expect(near.width * result.zoom <= visible.width - 2 * margin + 1e-6, "seed \(seed), \(focus), \(show), \(device)")
                            #expect(near.height * result.zoom <= visible.height - 2 * margin + 1e-6, "seed \(seed), \(focus), \(show), \(device)")
                        }
                        checked += 1
                    }
                }
            }
        }
        #expect(checked == 3 * 12 * 3 * 4)
    }

    @Test("A busy library's spread is solved inside a budget")
    func budget() {
        let graph = MapFixtures.random(seed: 2026, songs: 500, links: 5000)
        let busiest = graph.nodes
            .sorted { (graph.outEdges($0).count + graph.inEdges($0).count) > (graph.outEdges($1).count + graph.inEdges($1).count) }
            .prefix(10)
        let clock = ContinuousClock()
        var times: [Duration] = []
        for focus in busiest {
            let tree = MapTree(graph: graph, focusID: focus, steps: 4, limits: MapMetrics.mac.limits)
            times.append(clock.measure {
                _ = MapFit.fit(
                    tree: tree, axis: .horizontal, metricsAt: { _ in .mac }, startZoom: 1, visible: Self.bigMac,
                    margins: MapDevice.mac.fitMargins, limits: MapDevice.mac.spreadLimits(axis: .horizontal),
                    maximumZoom: MapDevice.mac.fitMaximumZoom
                )
            })
        }
        times.sort()
        print("Map spread: Fit with the spread, median \(times[times.count / 2]), slowest \(times[times.count - 1])")
        // About a dozen layouts of at most 121 cards, in a debug build on a shared Mac.
        #expect(times[times.count - 1] < .milliseconds(400), "slowest \(times[times.count - 1])")
    }
}
