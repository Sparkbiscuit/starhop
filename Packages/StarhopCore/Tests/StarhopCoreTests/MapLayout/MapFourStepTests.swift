import Foundation
import Testing
@testable import StarhopCore

/// The map at four steps (docs/design/m1-screens.md, Map: four steps; docs/plans/m1-step1.md, packet B).
@Suite("MapLayout: four steps")
struct MapFourStepTests {
    static let screens: [(String, MapMetrics, MapAxis)] = [
        ("phone portrait", .phonePortrait, .vertical),
        ("phone landscape", .phoneLandscape, .horizontal),
        ("iPad", .pad, .horizontal),
        ("Mac", .mac, .horizontal),
    ]

    static func overlaps(_ layout: MapLayout) -> [String] {
        let all = layout.cards.map { ("card \($0.key)", $0.frame) }
            + layout.more.map { ("more \($0.id)", $0.frame) }
            + layout.empties.map { ("empty \($0.id)", $0.frame) }
        var found: [String] = []
        for i in all.indices {
            for j in all.indices where j > i && all[i].1.overlaps(all[j].1) {
                found.append("\(all[i].0) overlaps \(all[j].0)")
            }
        }
        return found
    }

    @Test("Every preset shows four steps, 3, 2, 1, 1 on iPhone and 6, 3, 1, 1 on iPad and the Mac")
    func presets() {
        for (name, metrics, _) in Self.screens {
            #expect(metrics.steps == 4, "\(name)")
        }
        #expect(MapMetrics.phonePortrait.limits == [3, 2, 1, 1])
        #expect(MapMetrics.phoneLandscape.limits == [3, 2, 1, 1])
        #expect(MapMetrics.pad.limits == [6, 3, 1, 1])
        #expect(MapMetrics.mac.limits == [6, 3, 1, 1])
        #expect(MapMetrics.widestLimits == [6, 3, 1, 1])
    }

    @Test("A deep, busy map shows the limits at each step, with 'N more' at every step")
    func limitsByStep() throws {
        // Five songs after (and into) every song, five steps deep.
        let deep = MapFixtures.deep(fanout: 5, depth: 5)
        let tree = MapTree(graph: deep.graph, focusID: "f", titles: deep.titles)
        for (name, metrics, axis) in Self.screens {
            let layout = MapLayout.compute(tree: tree, axis: axis, metrics: metrics)
            let isPhone = metrics.limits == MapMetrics.phoneLimits
            for side in [MapLayout.Side.after, .before] {
                // iPhone: 3, then 2 under each, then one each. iPad and Mac: all 5 (under 6), 3 under each, one each.
                let perStep = (1...4).map { step in layout.cards.filter { $0.side == side && $0.step == step }.count }
                #expect(perStep == (isPhone ? [3, 6, 6, 6] : [5, 15, 15, 15]), "\(name) \(side)")
                // Every parent with more than its limit offers the rest, at every step.
                let moreSteps = Set(layout.more.filter { $0.side == side }.map(\.step))
                #expect(moreSteps == (isPhone ? [1, 2, 3, 4] : [2, 3, 4]), "\(name) \(side)")
                for more in layout.more where more.side == side {
                    #expect(more.count == 5 - metrics.limit(atStep: more.step), "\(name) \(more.id)")
                    #expect(more.hiddenIDs.count == more.count)
                }
            }
            #expect(!layout.cards.contains { $0.step > 4 }, "\(name)")
            // A card at step 4 counts where it could go on to.
            #expect(layout.cards.filter { $0.step == 4 }.allSatisfy { $0.continues == 5 }, "\(name)")
            #expect(layout.cards.filter { $0.step < 4 && !$0.isFocus }.allSatisfy { $0.continues == 0 }, "\(name)")
        }
    }

    @Test("Nothing overlaps at four steps: a deep map, collapsed and with every 'N more' open, on every screen")
    func noOverlapsDeep() {
        let deep = MapFixtures.deep(fanout: 4, depth: 5)
        for (name, metrics, axis) in Self.screens {
            let collapsed = MapLayout.compute(
                tree: MapTree(graph: deep.graph, focusID: "f", titles: deep.titles), axis: axis, metrics: metrics
            )
            #expect(Self.overlaps(collapsed).isEmpty, "\(name): \(Self.overlaps(collapsed).prefix(3))")
            let open = Set(collapsed.more.map(\.parentKey))
            let expanded = MapLayout.compute(
                tree: MapTree(graph: deep.graph, focusID: "f", titles: deep.titles, expanded: open), axis: axis, metrics: metrics
            )
            #expect(expanded.cards.count > collapsed.cards.count, "\(name)")
            #expect(Self.overlaps(expanded).isEmpty, "\(name) expanded: \(Self.overlaps(expanded).prefix(3))")
        }
    }

    @Test("Nothing overlaps at four steps: random libraries, every focus, every screen, every Show")
    func noOverlapsRandom() {
        var checked = 0
        for seed in UInt64(101)...103 {
            let graph = MapFixtures.random(seed: seed, songs: 30, links: 120)
            for focus in graph.nodes {
                for show in MapTree.Show.allCases {
                    for (name, metrics, axis) in Self.screens {
                        let tree = MapTree(graph: graph, focusID: focus, show: show, expanded: seed % 2 == 0 ? ["out", "in"] : [])
                        let layout = MapLayout.compute(tree: tree, axis: axis, metrics: metrics)
                        let problems = Self.overlaps(layout)
                        #expect(problems.isEmpty, "seed \(seed), \(focus), \(show), \(name): \(problems.prefix(3))")
                        checked += 1
                    }
                }
            }
        }
        #expect(checked > 1000)
    }

    @Test("Top to bottom, each row with an 'N more' gets a lane, steps 3 and 4 too, clear of the lines leaving it")
    func lanesAtEveryStep() throws {
        let deep = MapFixtures.deep(fanout: 4, depth: 5)
        let layout = MapLayout.compute(
            tree: MapTree(graph: deep.graph, focusID: "f", show: .after, titles: deep.titles), axis: .vertical,
            metrics: .phonePortrait
        )
        let m = MapMetrics.phonePortrait
        #expect(Set(layout.more.map(\.step)) == [1, 2, 3, 4])
        for more in layout.more {
            let row = layout.cards.filter { $0.step == more.step }
            let siblings = row.filter { $0.key.hasPrefix(more.parentKey + "/") }
            let first = try #require(siblings.min { $0.frame.minX < $1.frame.minX })
            let last = try #require(siblings.max { $0.frame.maxX < $1.frame.maxX })
            let rowBottom = row.map(\.frame.maxY).max() ?? 0
            // In its own lane just past the row, under its siblings (or beside one, by half the group gap
            // at most, to clear its line).
            #expect(more.frame.minY == rowBottom + m.moreGap, "\(more.id)")
            let slack = m.groupGap / 2 + 1e-9
            #expect(more.frame.minX >= first.frame.minX - slack && more.frame.maxX <= last.frame.maxX + slack, "\(more.id)")
            // The next row moves out by the lane.
            if let next = layout.cards.first(where: { $0.step == more.step + 1 }) {
                #expect(abs(next.frame.minY - (more.frame.maxY + m.stepGap)) < 1e-9, "\(more.id)")
            }
            // No line leaving the row runs through it.
            for edge in layout.edges where edge.step == more.step + 1 {
                for i in 0...200 {
                    let p = edge.point(at: Double(i) / 200)
                    let inside = p.y > more.frame.minY && p.y < more.frame.maxY && p.x > more.frame.minX && p.x < more.frame.maxX
                    #expect(!inside, "\(edge.id) through \(more.id) at \(p)")
                }
            }
        }
    }

    @Test("Step 1 is as compact at four steps as at two, so Fit frames the same near map")
    func stepOneCompact() {
        let deep = MapFixtures.deep(fanout: 5, depth: 5)
        for (name, metrics, axis) in Self.screens {
            let two = MapLayout.compute(
                tree: MapTree(graph: deep.graph, focusID: "f", steps: 2, titles: deep.titles), axis: axis, metrics: metrics
            )
            let four = MapLayout.compute(
                tree: MapTree(graph: deep.graph, focusID: "f", steps: 4, titles: deep.titles), axis: axis, metrics: metrics
            )
            #expect(four.bounds(throughStep: 1) == two.bounds(throughStep: 1), "\(name)")
            #expect(four.cards.filter { $0.step <= 1 }.map(\.frame) == two.cards.filter { $0.step <= 1 }.map(\.frame), "\(name)")
        }
    }

    @Test("Fit keeps the focus and step 1 at 0.8 or more on a busy four-step map")
    func fitKeepsNear() throws {
        let deep = MapFixtures.deep(fanout: 7, depth: 4)
        let tree = MapTree(graph: deep.graph, focusID: "f", titles: deep.titles)
        let cases: [(String, MapMetrics, MapAxis, MapSize, MapCamera.Margins)] = [
            ("iPad", .pad, .horizontal, MapSize(width: 980, height: 728), MapDevice.pad.fitMargins),
            ("iPad beside the inspector", .pad, .horizontal, MapSize(width: 620, height: 728), MapDevice.pad.fitMargins),
            ("Mac", .mac, .horizontal, MapSize(width: 1040, height: 748), MapDevice.mac.fitMargins),
            ("phone landscape", .phoneLandscape, .horizontal, MapSize(width: 750, height: 330), MapDevice.phone.fitMargins),
            ("phone portrait", .phonePortrait, .vertical, MapSize(width: 402, height: 675), MapDevice.phone.fitMargins),
        ]
        for (name, metrics, axis, visible, margins) in cases {
            let layout = MapLayout.compute(tree: tree, axis: axis, metrics: metrics)
            let fit = MapCamera.fit(layout, visible: visible, margins: margins)
            #expect(fit.zoom >= 0.8 && fit.zoom <= 1, "\(name): \(fit.zoom)")
            // What's on screen, in zoom-1 layout points.
            let half = MapSize(width: visible.width / 2 / fit.zoom, height: visible.height / 2 / fit.zoom)
            func onScreen(_ r: MapRect) -> Bool {
                r.minX >= fit.center.x - half.width - 1e-9 && r.maxX <= fit.center.x + half.width + 1e-9
                    && r.minY >= fit.center.y - half.height - 1e-9 && r.maxY <= fit.center.y + half.height + 1e-9
            }
            let focus = try #require(layout.focus)
            #expect(onScreen(focus.frame), "\(name): the focus")
            let near = layout.bounds(throughStep: 1)
            let room = MapSize(width: (visible.width - 2 * margins.overflow) / fit.zoom, height: (visible.height - 2 * margins.overflow) / fit.zoom)
            if near.width <= room.width + 1e-9, near.height <= room.height + 1e-9 {
                // The focus and every step-1 card, whole.
                for card in layout.cards where card.step == 1 {
                    #expect(onScreen(card.frame), "\(name): \(card.songID)")
                }
            } else {
                // Too big at 0.8 (three across an iPhone, or an iPad beside the inspector): 0.8, and the step-1
                // card after the focus nearest its middle whole, as in M0.
                #expect(fit.zoom == MapCamera.fitMinimumZoom, "\(name)")
                func across(_ r: MapRect) -> Double { axis == .horizontal ? r.midY : r.midX }
                let middle = layout.cards.filter { $0.step == 1 && $0.side == .after }
                    .min { abs(across($0.frame) - across(focus.frame)) < abs(across($1.frame) - across(focus.frame)) }
                #expect(middle.map { onScreen($0.frame) } == true, "\(name)")
            }
            // Four steps frame the near map exactly as two did.
            let two = MapLayout.compute(
                tree: MapTree(graph: deep.graph, focusID: "f", steps: 2, titles: deep.titles), axis: axis, metrics: metrics
            )
            #expect(MapCamera.fit(two, visible: visible, margins: margins).zoom == fit.zoom, "\(name)")
        }
    }

    @Test("Siblings sort by rating, then starred, then status, then title")
    func starredOrder() {
        var starred = MapFixtures.link("f", "starIdea", rating: 2, status: .idea, createdAt: 1)
        starred.starred = true
        let links = [
            MapFixtures.link("f", "played", rating: 2, status: .played, createdAt: 2),
            starred,
            MapFixtures.link("f", "top", rating: 3, status: .idea, createdAt: 3),
            MapFixtures.link("f", "tested", rating: 2, status: .tested, createdAt: 4),
            MapFixtures.link("f", "alpha", rating: 2, status: .tested, createdAt: 5),
        ]
        let titles = ["starIdea": "Zed", "played": "Played", "top": "Top", "tested": "Tested", "alpha": "Alpha"]
        let tree = MapTree(graph: TransitionGraph(links), focusID: "f", show: .after, titles: titles)
        let layout = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        #expect(layout.cards.filter { $0.side == .after }.map(\.songID) == ["top", "starIdea", "played", "alpha", "tested"])
    }

    @Test("The capped tree lays out exactly as every simple path would, from far fewer places")
    func cappedMatchesEveryPath() {
        func places(_ node: TransitionGraph.TreeNode?) -> Int {
            guard let node else { return 0 }
            return 1 + node.children.reduce(0) { $0 + places($1) }
        }
        var compared = 0
        for seed in UInt64(201)...204 {
            let graph = MapFixtures.random(seed: seed, songs: 16, links: 60)
            for focus in graph.nodes {
                for (name, metrics, axis) in Self.screens {
                    let expanded: Set<String> = seed % 2 == 0 ? ["out"] : []
                    let capped = MapTree(graph: graph, focusID: focus, expanded: expanded)
                    let every = MapTree(graph: graph, focusID: focus, limits: [Int.max], expanded: expanded)
                    let a = MapLayout.compute(tree: capped, axis: axis, metrics: metrics)
                    let b = MapLayout.compute(tree: every, axis: axis, metrics: metrics)
                    #expect(a == b, "seed \(seed), \(focus), \(name)")
                    compared += 1
                }
            }
        }
        #expect(compared > 200)
        // On a busy library the cap is what keeps four steps cheap.
        let busy = MapFixtures.random(seed: 7, songs: 40, links: 400)
        let focus = busy.nodes.max { busy.outEdges($0).count < busy.outEdges($1).count }!
        let capped = MapTree(graph: busy, focusID: focus, show: .after)
        let every = MapTree(graph: busy, focusID: focus, limits: [Int.max], show: .after)
        // 1 + 6 + 18 + 18 + 18 at most, against every simple path four steps out.
        #expect(places(capped.after) <= 61)
        #expect(places(every.after) > 5000)
    }

    @Test("Cards and their lines fade with distance: 100, 85, 70 and 55%")
    func opacity() {
        #expect(MapMetrics.opacity(atStep: 0) == 1)
        #expect(MapMetrics.opacity(atStep: 1) == 1)
        #expect(MapMetrics.opacity(atStep: 2) == 0.85)
        #expect(MapMetrics.opacity(atStep: 3) == 0.7)
        #expect(MapMetrics.opacity(atStep: 4) == 0.55)
        #expect(MapMetrics.opacity(atStep: 6) == 0.55)
    }

    @Test("Play order runs from before step 4 to after step 4, breadth order within a step")
    func playOrder() {
        let deep = MapFixtures.deep(fanout: 3, depth: 5)
        for (name, metrics, axis) in Self.screens {
            let layout = MapLayout.compute(
                tree: MapTree(graph: deep.graph, focusID: "f", titles: deep.titles), axis: axis, metrics: metrics
            )
            let rank: (MapLayout.Card) -> Int = { card in
                switch card.side {
                case .before: 4 - card.step
                case .focus: 4
                case .after: 4 + card.step
                }
            }
            let ranks = layout.cards.map(rank)
            #expect(ranks == ranks.sorted(), "\(name)")
            #expect(layout.cards.first?.step == 4 && layout.cards.last?.step == 4, "\(name)")
            #expect(layout.edges.map(\.step) == layout.edges.map(\.step).sorted(), "\(name)")
        }
    }

    @Test("At four steps every line still starts and ends on its two cards' facing edge centres")
    func linesMeetCards() throws {
        let deep = MapFixtures.deep(fanout: 4, depth: 5)
        for (name, metrics, axis) in Self.screens {
            let layout = MapLayout.compute(
                tree: MapTree(graph: deep.graph, focusID: "f", titles: deep.titles), axis: axis, metrics: metrics
            )
            let byID = Dictionary(uniqueKeysWithValues: layout.cards.map { ($0.id, $0) })
            #expect(layout.edges.count == layout.cards.count - 1, "\(name)")
            for edge in layout.edges {
                let card = try #require(byID[edge.cardID])
                let parent = try #require(card.parentID.flatMap { byID[$0] })
                #expect(parent.step == card.step - 1, "\(name)")
                let (from, to) = card.side == .after ? (parent.frame, card.frame) : (card.frame, parent.frame)
                if axis == .horizontal {
                    #expect(edge.start == MapPoint(x: from.maxX, y: from.midY) && edge.end == MapPoint(x: to.minX, y: to.midY))
                } else {
                    #expect(edge.start == MapPoint(x: from.midX, y: from.maxY) && edge.end == MapPoint(x: to.midX, y: to.minY))
                }
            }
        }
    }

    @Test("Each parent's children sit centred on it where there's room, and in order where they're pushed")
    func fanOut() {
        let deep = MapFixtures.deep(fanout: 4, depth: 5)
        for (name, metrics, axis) in Self.screens {
            let layout = MapLayout.compute(
                tree: MapTree(graph: deep.graph, focusID: "f", show: .after, titles: deep.titles), axis: axis, metrics: metrics
            )
            let byID = Dictionary(uniqueKeysWithValues: layout.cards.map { ($0.id, $0) })
            func breadth(_ r: MapRect) -> Double { axis == .horizontal ? r.midY : r.midX }
            for step in 2...4 {
                // Children keep their parents' order, so no two lines cross.
                let row = layout.cards.filter { $0.step == step }.sorted { breadth($0.frame) < breadth($1.frame) }
                let parentOrder = row.compactMap { $0.parentID.flatMap { byID[$0] }.map { breadth($0.frame) } }
                #expect(parentOrder == parentOrder.sorted(), "\(name) step \(step)")
            }
            // Steps 3 and 4 show one each: a trail straight out from its parent.
            for card in layout.cards where card.step == 4 {
                let parent = byID[card.parentID!]!
                #expect(abs(breadth(card.frame) - breadth(parent.frame)) < 1e-9, "\(name) \(card.key)")
            }
        }
    }

    @Test("Zoom scales a four-step layout linearly")
    func zoomIsLinear() {
        let deep = MapFixtures.deep(fanout: 4, depth: 5)
        let tree = MapTree(graph: deep.graph, focusID: "f", titles: deep.titles)
        let one = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .mac)
        let zoomed = MapLayout.compute(tree: tree, axis: .horizontal, metrics: MapMetrics.mac.scaled(1.25))
        #expect(zoomed.cards.map(\.frame) == one.cards.map { $0.frame.scaled(1.25) })
        #expect(zoomed.more.map(\.frame) == one.more.map { $0.frame.scaled(1.25) })
        #expect(zoomed.bounds == one.bounds.scaled(1.25))
    }
}

@Suite("MapLibraryShape: what moves the map")
struct MapLibraryShapeTests {
    private func shape(_ links: [Transition], titles: [String: String] = MapFixtures.nickTitles) -> MapLibraryShape {
        MapLibraryShape(graph: TransitionGraph(links), titles: titles)
    }

    @Test("Notes, cue points, technique and bars change nothing the map draws")
    func notesAndCues() {
        let base = shape(MapFixtures.nickLinks)
        var edited = MapFixtures.nickLinks
        edited[0].notes = "Loop the outro, then cut on the drop"
        edited[0].outAt = 182.5
        edited[0].inAt = 31
        edited[0].bars = 16
        edited[0].technique = Technique.allCases.first
        edited[0].updatedAt = Date(timeIntervalSince1970: 99)
        #expect(shape(edited) == base)
        #expect(shape(MapFixtures.nickLinks) == base)
    }

    @Test("A rating, a star, a status, a mashup, a new or deleted link, or a title changes the shape")
    func whatCounts() {
        let base = shape(MapFixtures.nickLinks)
        var rated = MapFixtures.nickLinks
        rated[1].rating = Rating(4)
        #expect(shape(rated) != base)
        var starred = MapFixtures.nickLinks
        starred[1].starred = true
        #expect(shape(starred) != base)
        var played = MapFixtures.nickLinks
        played[1].status = .played
        #expect(shape(played) != base)
        #expect(shape(MapFixtures.nickLinks + [MapFixtures.link("saving", "judas")]) != base)
        var deleted = MapFixtures.nickLinks
        deleted[1].deletedAt = Date(timeIntervalSince1970: 50)
        #expect(shape(deleted) != base)
        var renamed = MapFixtures.nickTitles
        renamed["ritual"] = "Ritual (Extended Mix)"
        #expect(shape(MapFixtures.nickLinks, titles: renamed) != base)
        #expect(MapLibraryShape.empty == shape([], titles: [:]))
    }
}

@Suite("MapLayout: the four-step budget")
struct MapBudgetTests {
    @Test("500 songs and 5,000 transitions: the tree and layout around the busiest songs, inside the budget")
    func budget() {
        let graph = MapFixtures.random(seed: 2026, songs: 500, links: 5000)
        let titles = Dictionary(uniqueKeysWithValues: (0..<500).map { ("s\($0)", "Song \($0)") })
        // The 20 busiest songs, by links in and out: the widest trees there are.
        let busiest = graph.nodes
            .sorted { (graph.outEdges($0).count + graph.inEdges($0).count) > (graph.outEdges($1).count + graph.inEdges($1).count) }
            .prefix(20)
        let clock = ContinuousClock()
        var times: [Duration] = []
        var cards = 0
        for focus in busiest {
            for (_, metrics, axis) in MapFourStepTests.screens {
                var layout: MapLayout?
                times.append(clock.measure {
                    let tree = MapTree(graph: graph, focusID: focus, steps: metrics.steps, limits: metrics.limits, titles: titles)
                    layout = MapLayout.compute(tree: tree, axis: axis, metrics: metrics)
                })
                cards = max(cards, layout?.cards.count ?? 0)
            }
        }
        // iPad and Mac draw the full 6, 18, 18, 18 a side here, plus the focus.
        #expect(cards == 121)
        times.sort()
        let median = times[times.count / 2], slowest = times[times.count - 1]
        print("Map budget: tree and layout, median \(median), slowest \(slowest), for up to \(cards) cards")
        #expect(median < Self.medianBudget, "median \(median)")
        #expect(slowest < Self.budget, "slowest \(slowest)")
    }

    /// One tree and layout, in the debug build `swift test` makes, on a Mac shared with other builds.
    /// Measured on 2026-11-16: median about 4ms, slowest about 6ms (a release build: about 1.5ms and 5ms,
    /// the slowest a first run). A hop makes two new ones (the layout to draw and the one Fit works on);
    /// `MapModel` keeps the last few, so the canvas and the camera ask for the same one at no cost.
    static let budget = Duration.milliseconds(25)
    static let medianBudget = Duration.milliseconds(10)
}
