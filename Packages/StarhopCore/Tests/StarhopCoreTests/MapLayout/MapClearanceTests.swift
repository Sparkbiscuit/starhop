import Foundation
import Testing
@testable import StarhopCore

/// The other things drawn between the cards, the "N more" capsules and the lines, clear of each other and of
/// the cards, at every step count, spread and zoom (the sprint's "find every case where labels collide with
/// each other, with a card or with a line").
@Suite("MapLayout: lines and 'N more' slots stay clear")
struct MapClearanceTests {
    /// A layout's lines with the box each lies inside (a Bezier curve stays within its four points'), so most
    /// are ruled out without sampling.
    private struct Lines {
        let layout: MapLayout
        let boxes: [(minX: Double, maxX: Double, minY: Double, maxY: Double)]

        init(_ layout: MapLayout) {
            self.layout = layout
            boxes = layout.edges.map { e in
                let xs = [e.start.x, e.control1.x, e.control2.x, e.end.x], ys = [e.start.y, e.control1.y, e.control2.y, e.end.y]
                return (xs.min()!, xs.max()!, ys.min()!, ys.max()!)
            }
        }

        /// The lines with a sampled point inside `frame`, apart from a hair at each end of each line.
        func through(_ frame: MapRect) -> [String] {
            var found: [String] = []
            for (i, edge) in layout.edges.enumerated() {
                let box = boxes[i]
                guard box.minX < frame.maxX, box.maxX > frame.minX, box.minY < frame.maxY, box.maxY > frame.minY else { continue }
                for k in 2...298 {
                    let p = edge.point(at: Double(k) / 300)
                    if p.x > frame.minX + 1e-6, p.x < frame.maxX - 1e-6, p.y > frame.minY + 1e-6, p.y < frame.maxY - 1e-6 {
                        found.append("\(edge.id) at \(p)")
                        break
                    }
                }
            }
            return found
        }
    }

    @Test("No line runs through a card or a slot, spread or not, at any zoom and step count")
    func linesClearOfCardsAndSlots() {
        let deep = MapFixtures.deep(fanout: 5, depth: 5)
        let wide = MapFixtures.busy(after: 7, before: 6, fanout: 4)
        var checked = 0
        for (graph, titles, name) in [(deep.graph, deep.titles, "deep"), (wide.graph, wide.titles, "wide")] {
            for steps in 1...4 {
                let tree = MapTree(graph: graph, focusID: "f", steps: steps, titles: titles)
                for (screen, metrics, axis) in MapLineLabelTests.screens {
                    let spreads: [MapSpread] = axis == .horizontal
                        ? [.none, MapSpread(along: 1.4, across: 1.5), MapSpread(along: 1.8, across: 3)] : [.none]
                    for spread in spreads {
                        for zoom in [0.8, 1.25] {
                            let layout = MapLayout.compute(tree: tree, axis: axis, metrics: metrics.spread(spread).scaled(zoom))
                            let context = "\(name) \(steps) steps, \(screen), \(spread), zoom \(zoom)"
                            let lines = Lines(layout)
                            for card in layout.cards {
                                let inside = lines.through(card.frame)
                                #expect(inside.isEmpty, "\(context): \(card.key) \(inside.prefix(2))")
                            }
                            for slot in layout.more {
                                let inside = lines.through(slot.frame)
                                #expect(inside.isEmpty, "\(context): \(slot.id) \(inside.prefix(2))")
                            }
                            for empty in layout.empties {
                                #expect(lines.through(empty.frame).isEmpty, "\(context)")
                            }
                            #expect(MapFourStepTests.overlaps(layout).isEmpty, "\(context)")
                            checked += 1
                        }
                    }
                }
            }
        }
        #expect(checked > 100)
    }

    @Test("An open 'N more' keeps every card, slot and line clear too")
    func expandedClear() {
        let deep = MapFixtures.deep(fanout: 5, depth: 5)
        for (screen, metrics, axis) in MapLineLabelTests.screens {
            let collapsed = MapLayout.compute(
                tree: MapTree(graph: deep.graph, focusID: "f", titles: deep.titles), axis: axis, metrics: metrics
            )
            let open = Set(collapsed.more.map(\.parentKey))
            let layout = MapLayout.compute(
                tree: MapTree(graph: deep.graph, focusID: "f", titles: deep.titles, expanded: open), axis: axis, metrics: metrics
            )
            #expect(MapFourStepTests.overlaps(layout).isEmpty, "\(screen)")
            let lines = Lines(layout)
            for slot in layout.more {
                #expect(lines.through(slot.frame).isEmpty, "\(screen) \(slot.id)")
            }
            for card in layout.cards {
                #expect(lines.through(card.frame).isEmpty, "\(screen) \(card.key)")
            }
        }
    }

    @Test("Random libraries, collapsed and with every 'N more' opened: no card, slot or line runs into another")
    func randomLibrariesClear() {
        var checked = 0
        for seed in UInt64(501)...502 {
            let graph = MapFixtures.random(seed: seed, songs: 26, links: 110)
            for focus in graph.nodes.prefix(5) {
                for show in MapTree.Show.allCases {
                    for (screen, metrics, axis) in MapLineLabelTests.screens {
                        let collapsed = MapTree(graph: graph, focusID: focus, show: show)
                        let first = MapLayout.compute(tree: collapsed, axis: axis, metrics: metrics)
                        var layouts = [first]
                        // Opening every "N more" there is.
                        var open = Set(first.more.map(\.parentKey))
                        for _ in 0..<1 where !open.isEmpty {
                            let opened = MapLayout.compute(
                                tree: MapTree(graph: graph, focusID: focus, show: show, expanded: open), axis: axis, metrics: metrics
                            )
                            layouts.append(opened)
                            open.formUnion(opened.more.map(\.parentKey))
                        }
                        for layout in layouts {
                            let context = "seed \(seed), \(focus), \(show), \(screen), \(layout.cards.count) cards"
                            let lines = Lines(layout)
                            #expect(MapFourStepTests.overlaps(layout).isEmpty, "\(context)")
                            for slot in layout.more {
                                #expect(lines.through(slot.frame).isEmpty, "\(context): \(slot.id)")
                            }
                            for card in layout.cards {
                                #expect(lines.through(card.frame).isEmpty, "\(context): \(card.key)")
                            }
                            checked += 1
                        }
                    }
                }
            }
        }
        #expect(checked > 100)
    }
}
