import Foundation
import Testing
@testable import StarhopCore

/// Transition labels never collide (Nick on build 143: "the labels are overlapping a bit"; the sprint's
/// note: "transition labels overlap"). The audit here is independent of the placement: it samples every line
/// finely and checks each label's box against every card, "N more" slot, empty slot, other line and other
/// label, however many labels are placed at once.
@Suite("MapLayout: transition labels")
struct MapLineLabelTests {
    /// What the app's pill is about, at the default text size (`MapEdgeLabel` measures the real ones).
    static func sizes(_ scale: Double = 1) -> MapLabelSizes {
        .fixed(
            full: MapSize(width: 190, height: 30), compact: MapSize(width: 76, height: 22),
            mark: MapSize(width: 30, height: 18), scale: scale
        )
    }

    /// Dynamic Type's steps as the factor a caption grows by: default, Large, XL, AX1, AX3 and AX5.
    static let textScales: [Double] = [1, 1.12, 1.3, 1.6, 2.35, 3.1]

    static let screens: [(String, MapMetrics, MapAxis)] = MapFourStepTests.screens

    /// Every way `labels` break the rule on `layout`; empty when none do.
    static func collisions(_ labels: [MapLineLabel], in layout: MapLayout, clearance: Double = MapLayout.labelClearance) -> [String] {
        var found: [String] = []
        // Sampled finely, and a pixel looser than the placement's own polyline.
        let margin = clearance - 1
        func padded(_ r: MapRect) -> MapRect {
            MapRect(x: r.minX - margin, y: r.minY - margin, width: r.width + 2 * margin, height: r.height + 2 * margin)
        }
        let blocks = layout.cards.map { ("card \($0.key)", $0.frame) }
            + layout.more.map { ("more \($0.id)", $0.frame) } + layout.empties.map { ("empty \($0.id)", $0.frame) }
        for label in labels {
            let box = padded(label.frame)
            for (name, frame) in blocks where frame.overlaps(box) { found.append("\(label.id) \(label.style) on \(name)") }
            for other in layout.edges where other.id != label.id {
                for i in 0...300 {
                    let p = other.point(at: Double(i) / 300)
                    if p.x > box.minX && p.x < box.maxX && p.y > box.minY && p.y < box.maxY {
                        found.append("\(label.id) \(label.style) on line \(other.id)")
                        break
                    }
                }
            }
        }
        for (i, a) in labels.enumerated() {
            for b in labels[(i + 1)...] where padded(a.frame).overlaps(b.frame) {
                found.append("\(a.id) \(a.style) on label \(b.id) \(b.style)")
            }
        }
        return found
    }

    private static func layout(_ tree: MapTree, axis: MapAxis, metrics: MapMetrics, zoom: Double) -> MapLayout {
        MapLayout.compute(tree: tree, axis: axis, metrics: metrics.scaled(zoom))
    }

    @Test("No label touches a card, a slot, a line or another label: every screen, step count, zoom and text size")
    func neverCollides() {
        let deep = MapFixtures.deep(fanout: 5, depth: 5)
        let wide = MapFixtures.busy(after: 6, before: 5, fanout: 3)
        let trees: [(String, MapTree)] = [
            ("Wasted", MapFixtures.nickTree("wasted")),
        ] + (1...4).flatMap { steps in
            [
                ("deep, \(steps) steps", MapTree(graph: deep.graph, focusID: "f", steps: steps, titles: deep.titles)),
                ("wide, \(steps) steps", MapTree(graph: wide.graph, focusID: "f", steps: steps, titles: wide.titles)),
            ]
        }
        var checked = 0, labelled = 0
        for (treeName, tree) in trees {
            for (screen, metrics, axis) in Self.screens {
                for zoom in [0.8, 1.0, 1.6] {
                    let layout = Self.layout(tree, axis: axis, metrics: metrics, zoom: zoom)
                    for scale in [1.0, 1.6, 3.1] {
                        let labels = layout.lineLabels(sizes: Self.sizes(scale))
                        let problems = Self.collisions(labels, in: layout)
                        #expect(problems.isEmpty, "\(treeName), \(screen), zoom \(zoom), text \(scale): \(problems.prefix(3))")
                        checked += 1
                        labelled += labels.count
                    }
                }
            }
        }
        #expect(checked == trees.count * 4 * 3 * 3)
        #expect(labelled > 1000)
    }

    @Test("Random libraries: every focus, every Show, every screen, labels for all lines at once")
    func neverCollidesRandom() {
        var checked = 0
        for seed in UInt64(401)...402 {
            let graph = MapFixtures.random(seed: seed, songs: 24, links: 80)
            for focus in graph.nodes.prefix(8) {
                for show in MapTree.Show.allCases {
                    for (screen, metrics, axis) in Self.screens {
                        let tree = MapTree(graph: graph, focusID: focus, show: show, expanded: seed % 2 == 0 ? ["out", "in"] : [])
                        let layout = Self.layout(tree, axis: axis, metrics: metrics, zoom: 0.8)
                        let problems = Self.collisions(layout.lineLabels(sizes: Self.sizes()), in: layout)
                        #expect(problems.isEmpty, "seed \(seed), \(focus), \(show), \(screen): \(problems.prefix(3))")
                        checked += 1
                    }
                }
            }
        }
        #expect(checked == 2 * 8 * 3 * 4)
    }

    @Test("Labels sit on their own line, in line order, one at most for each")
    func onTheLine() throws {
        let deep = MapFixtures.deep(fanout: 4, depth: 5)
        let tree = MapTree(graph: deep.graph, focusID: "f", titles: deep.titles)
        for (screen, metrics, axis) in Self.screens {
            let layout = Self.layout(tree, axis: axis, metrics: metrics, zoom: 1)
            let labels = layout.lineLabels(sizes: Self.sizes())
            #expect(Set(labels.map(\.id)).count == labels.count, "\(screen)")
            let edges = Dictionary(uniqueKeysWithValues: layout.edges.map { ($0.id, $0) })
            var last = -1
            for label in labels {
                let edge = try #require(edges[label.id])
                let on = edge.point(at: label.t)
                #expect(abs(label.frame.midX - on.x) < 1e-9 && abs(label.frame.midY - on.y) < 1e-9, "\(screen)")
                #expect(label.t > 0.1 && label.t < 0.9, "\(screen)")
                // Line order is step 1 first, outward.
                let index = try #require(layout.edges.firstIndex { $0.id == label.id })
                #expect(index > last, "\(screen)")
                last = index
            }
        }
    }

    @Test("One line's label, asked for alone, is clear of everything and can be the biggest style that fits")
    func oneLabel() throws {
        let deep = MapFixtures.deep(fanout: 4, depth: 5)
        let tree = MapTree(graph: deep.graph, focusID: "f", titles: deep.titles)
        for (screen, metrics, axis) in Self.screens {
            let layout = Self.layout(tree, axis: axis, metrics: metrics, zoom: 1)
            var placed = 0
            for edge in layout.edges {
                guard let label = layout.lineLabel(for: edge.id, sizes: Self.sizes()) else { continue }
                #expect(Self.collisions([label], in: layout).isEmpty, "\(screen) \(edge.id)")
                // Alone, it's the same label the whole set would give the first line, and never smaller than
                // one the whole set gave this line (the others in the set only take room).
                let together = layout.lineLabels(sizes: Self.sizes()).first { $0.id == edge.id }
                if let together { #expect(label.style <= together.style, "\(screen) \(edge.id)") }
                placed += 1
            }
            // Most lines have a spot for their label on every screen at the table's gaps.
            #expect(Double(placed) > Double(layout.edges.count) * 0.6, "\(screen): \(placed) of \(layout.edges.count)")
        }
    }

    @Test("A label that doesn't fit is left out, not squeezed: huge text means no labels, and no collisions")
    func leftOut() {
        let deep = MapFixtures.deep(fanout: 4, depth: 5)
        let tree = MapTree(graph: deep.graph, focusID: "f", titles: deep.titles)
        for (screen, metrics, axis) in Self.screens {
            let layout = Self.layout(tree, axis: axis, metrics: metrics, zoom: 1)
            let huge = layout.lineLabels(sizes: .fixed(scale: 20))
            #expect(huge.isEmpty, "\(screen)")
            #expect(layout.lineLabel(for: layout.edges[0].id, sizes: .fixed(scale: 20)) == nil, "\(screen)")
            // A zero-sized label is none.
            #expect(layout.lineLabels(sizes: .fixed(full: .zero, compact: .zero, mark: .zero)).isEmpty, "\(screen)")
        }
    }

    @Test("More room gives a bigger label: a fan takes marks at the table's gaps, compact ones once the tree spreads")
    func roomBuysBiggerStyles() throws {
        // One song with three after it: its three lines fan out of one card.
        let links = (0..<3).map { MapFixtures.link("f", "a\($0)", rating: $0 + 1, status: .tested, createdAt: Double($0)) }
        let tree = MapTree(graph: TransitionGraph(links), focusID: "f", show: .after)
        func styles(_ spread: MapSpread, metrics: MapMetrics = .mac) -> [MapLineLabel.Style] {
            let layout = MapLayout.compute(tree: tree, axis: .horizontal, metrics: metrics.spread(spread))
            return layout.lineLabels(sizes: Self.sizes()).map(\.style)
        }
        #expect(styles(.none) == [.mark, .mark, .mark])
        // The gap alone doesn't open the fan, where its lines are close; the first column spread too does.
        #expect(styles(MapSpread(along: 1.8)) == [.mark, .mark, .mark])
        #expect(styles(MapSpread(along: 1.8, across: 4)) == [.compact, .compact, .compact], "\(styles(MapSpread(along: 1.8, across: 4)))")
        // A map that runs top to bottom has the width but only a 40pt band: the pill's full size sits between
        // the rows for the two outer lines of a fan of three; the straight one between them has no spot.
        let down = MapLayout.compute(tree: tree, axis: .vertical, metrics: .phonePortrait)
        #expect(down.lineLabels(sizes: Self.sizes()).map(\.style) == [.full, .full])
    }

    @Test("Sixty labels at once are placed inside a budget")
    func budget() {
        let deep = MapFixtures.deep(fanout: 6, depth: 5)
        let tree = MapTree(graph: deep.graph, focusID: "f", titles: deep.titles)
        let layout = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .mac)
        let clock = ContinuousClock()
        var count = 0
        let took = clock.measure { count = layout.lineLabels(sizes: Self.sizes()).count }
        let edge = layout.edges[0].id
        let one = clock.measure { _ = layout.lineLabel(for: edge, sizes: Self.sizes()) }
        print("Map labels: \(layout.edges.count) lines, \(count) labelled, all at once \(took), one \(one)")
        #expect(took < .milliseconds(500) && one < .milliseconds(100))
    }
}
