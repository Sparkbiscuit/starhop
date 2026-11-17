import Foundation
import Testing
@testable import StarhopCore

@Suite("MapLayout: Nick's map around Wasted")
struct MapLayoutNickTests {
    @Test("iPhone portrait runs top to bottom: brand new chanel$ above, Ritual then Saving Up below")
    func phonePortrait() throws {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .vertical, metrics: .phonePortrait)
        #expect(layout.cards.map(\.songID) == ["chanel", "wasted", "ritual", "saving"])
        let byID = Dictionary(uniqueKeysWithValues: layout.cards.map { ($0.songID, $0) })
        #expect(try #require(byID["wasted"]).frame == MapRect(x: -169, y: -74, width: 338, height: 148))
        // Each is alone in its row, so 260 wide rather than 176, about the same middle.
        #expect(try #require(byID["ritual"]).frame == MapRect(x: -130, y: 114, width: 260, height: 72))
        #expect(try #require(byID["saving"]).frame == MapRect(x: -130, y: 226, width: 260, height: 72))
        #expect(try #require(byID["chanel"]).frame == MapRect(x: -130, y: -186, width: 260, height: 72))
        #expect(layout.bounds == MapRect(x: -169, y: -186, width: 338, height: 484))
        #expect(layout.more.isEmpty)
        #expect(layout.empties.isEmpty)
        #expect(byID["ritual"]?.side == .after && byID["ritual"]?.step == 1)
        #expect(byID["saving"]?.step == 2 && byID["saving"]?.parentSongID == "ritual")
        #expect(byID["chanel"]?.side == .before && byID["chanel"]?.parentSongID == "wasted")
    }

    @Test("Lines run from the from-song's facing edge to the to-song's, curving max(40, half the gap)")
    func phoneEdges() throws {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .vertical, metrics: .phonePortrait)
        #expect(layout.edges.count == 3)
        let into = try #require(layout.edges.first { $0.toSongID == "wasted" })
        #expect(into.fromSongID == "chanel" && into.side == .before && into.step == 1)
        #expect(into.start == MapPoint(x: 0, y: -114) && into.end == MapPoint(x: 0, y: -74))
        #expect(into.control1 == MapPoint(x: 0, y: -74) && into.control2 == MapPoint(x: 0, y: -114))
        let out = try #require(layout.edges.first { $0.fromSongID == "wasted" })
        #expect(out.start == MapPoint(x: 0, y: 74) && out.end == MapPoint(x: 0, y: 114))
        let far = try #require(layout.edges.first { $0.toSongID == "saving" })
        #expect(far.start == MapPoint(x: 0, y: 186) && far.end == MapPoint(x: 0, y: 226) && far.step == 2)
        // Step 1 before step 2, after side first.
        #expect(layout.edges.map(\.step) == [1, 1, 2])
        #expect(layout.edges.first?.side == .after)
    }

    @Test("The Mac runs left to right with the hero card, 240 wide")
    func mac() throws {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .horizontal, metrics: .mac)
        let byID = Dictionary(uniqueKeysWithValues: layout.cards.map { ($0.songID, $0) })
        let height = MapMetrics.heroHeight(art: 224)
        #expect(height == 333)
        #expect(try #require(byID["wasted"]).frame == MapRect(x: -120, y: -166.5, width: 240, height: 333))
        #expect(try #require(byID["ritual"]).frame == MapRect(x: 192, y: -28, width: 224, height: 56))
        #expect(try #require(byID["saving"]).frame == MapRect(x: 488, y: -28, width: 224, height: 56))
        #expect(try #require(byID["chanel"]).frame == MapRect(x: -416, y: -28, width: 224, height: 56))
        let out = try #require(layout.edges.first { $0.fromSongID == "wasted" })
        #expect(out.start == MapPoint(x: 120, y: 0) && out.end == MapPoint(x: 192, y: 0))
        #expect(out.control1 == MapPoint(x: 160, y: 0) && out.control2 == MapPoint(x: 152, y: 0))
    }

    @Test("Saving Up has nothing after it: an empty slot at after step 1")
    func emptyAfter() throws {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("saving"), axis: .vertical, metrics: .phonePortrait)
        // Four steps reach back to brand new chanel$, three before (M1; two steps stopped at Wasted).
        #expect(layout.cards.map(\.songID) == ["chanel", "wasted", "ritual", "saving"])
        let empty = try #require(layout.empties.first)
        #expect(layout.empties.count == 1)
        #expect(empty.side == .after && empty.reason == .nothingOnThisSide)
        // The size of the card it stands in for: alone in its row, 260 wide (not a sibling card's 176).
        #expect(empty.frame == MapRect(x: -130, y: 114, width: 260, height: 72))
        #expect(layout.bounds.maxY == 186)
        let ritual = try #require(layout.cards.first { $0.songID == "ritual" })
        #expect(ritual.frame.width == empty.frame.width && ritual.frame.height == empty.frame.height)
        // Zoomed, it's the zoomed card's width.
        let zoomed = MapLayout.compute(
            tree: MapFixtures.nickTree("saving"), axis: .vertical, metrics: MapMetrics.phonePortrait.scaled(0.98)
        )
        #expect(abs((zoomed.empties.first?.frame.width ?? 0) - 260 * 0.98) < 1e-9)
    }

    @Test("A library with no transitions: the focus alone, both sides 'Nothing saved yet'")
    func noTransitions() {
        let tree = MapTree(graph: TransitionGraph([]), focusID: "solo")
        let layout = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        #expect(layout.cards.map(\.songID) == ["solo"])
        #expect(layout.edges.isEmpty)
        #expect(Set(layout.empties.map(\.side)) == [.after, .before])
        #expect(layout.empties.allSatisfy { $0.reason == .noTransitions })
    }

    @Test("Show: Before draws only the before side, with no slot after")
    func showBefore() {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("saving", show: .before), axis: .vertical, metrics: .phonePortrait)
        #expect(layout.cards.map(\.songID) == ["chanel", "wasted", "ritual", "saving"])
        #expect(layout.empties.isEmpty)
        let afterOnly = MapLayout.compute(tree: MapFixtures.nickTree("wasted", show: .after), axis: .vertical, metrics: .phonePortrait)
        #expect(afterOnly.cards.map(\.songID) == ["wasted", "ritual", "saving"])
    }

    @Test("A mashup shows on the way out only, as the ported tree does")
    func mashup() {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("kuduro"), axis: .horizontal, metrics: .mac)
        let after = layout.cards.filter { $0.side == .after }.map(\.songID)
        #expect(Set(after) == ["openhearts", "danza2014"])
        #expect(layout.cards.filter { $0.side == .before }.isEmpty)
        #expect(layout.empties.map(\.side) == [.before])
        let back = layout.edges.first { $0.toSongID == "danza2014" }
        #expect(back?.edge.reversed == true && back?.id.hasSuffix("r") == true)
    }

    @Test("The hero card is as tall as its text: 21pt a title line, 18 an artists line, so one line leaves no gap")
    func heroFitsItsTitle() {
        #expect(MapMetrics.heroHeight(art: 240) == 349)
        #expect(MapMetrics.heroHeight(art: 240, titleLines: 2) == 370)
        #expect(MapMetrics.heroHeight(art: 240, titleLines: 5) == 370)
        // Artists that need a second line get 18 more, as many as two.
        #expect(MapMetrics.heroHeight(art: 240, artistLines: 2) == 367)
        #expect(MapMetrics.heroHeight(art: 240, titleLines: 2, artistLines: 2) == 388)
        #expect(MapMetrics.heroHeight(art: 240, artistLines: 4) == 367)
        #expect(MapMetrics.pad.withHeroTitle(lines: 1, artistLines: 2).focusSize == MapSize(width: 256, height: 367))
        #expect(abs(MapMetrics.mac.scaled(0.9).withHeroTitle(lines: 2, artistLines: 2).focusSize.height
            - MapMetrics.heroHeight(art: 224, titleLines: 2, artistLines: 2) * 0.9) < 1e-9)
        #expect(MapMetrics.phonePortrait.withHeroTitle(lines: 2, artistLines: 2) == .phonePortrait)
        #expect(MapMetrics.pad.withHeroTitle(lines: 2).focusSize == MapSize(width: 256, height: 370))
        #expect(abs(MapMetrics.pad.scaled(0.8).withHeroTitle(lines: 2).focusSize.height - 370 * 0.8) < 1e-9)
        // The compact card doesn't change.
        #expect(MapMetrics.phonePortrait.withHeroTitle(lines: 2) == .phonePortrait)
        // A taller hero stays centred on the focus, so its lines still meet it in the middle.
        let tall = MapLayout.compute(
            tree: MapFixtures.nickTree("wasted"), axis: .horizontal, metrics: MapMetrics.pad.withHeroTitle(lines: 2)
        )
        #expect(tall.focus?.frame == MapRect(x: -128, y: -185, width: 256, height: 370))
        #expect(tall.edges.allSatisfy { $0.start.y == 0 && $0.end.y == 0 })
    }

    @Test("An empty side's slot is as long as its text when the app measures it, a step gap from the focus")
    func emptySlotFitsItsText() throws {
        var metrics = MapMetrics.pad
        metrics.emptyLength = 150
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("saving"), axis: .horizontal, metrics: metrics)
        let empty = try #require(layout.empties.first)
        // Saving Up's hero is 256 wide: 128 + 64 to the slot, 150 long, a node card's height across.
        #expect(empty.frame == MapRect(x: 192, y: -32, width: 150, height: 64))
        #expect(layout.bounds.maxX == 342)
        // Before the focus it ends a step gap short of it.
        let before = MapLayout.compute(tree: MapFixtures.nickTree("chanel"), axis: .horizontal, metrics: metrics)
        #expect(try #require(before.empties.first).frame == MapRect(x: -342, y: -32, width: 150, height: 64))
        // Zoom scales it with everything else.
        let zoomed = MapLayout.compute(tree: MapFixtures.nickTree("saving"), axis: .horizontal, metrics: metrics.scaled(0.8))
        #expect(zoomed.empties.first?.frame == empty.frame.scaled(0.8))
        // Without a measured length it's a node card's.
        let plain = MapLayout.compute(tree: MapFixtures.nickTree("saving"), axis: .horizontal, metrics: .pad)
        #expect(plain.empties.first?.frame.width == 240)
    }

    @Test("iPhone: a card alone in its row is 260 wide; rows with siblings keep 176")
    func loneCardsAreWider() {
        let links = [
            MapFixtures.link("f", "a0", rating: 3), MapFixtures.link("f", "a1", rating: 2), MapFixtures.link("f", "a2", rating: 1),
            MapFixtures.link("b0", "f", rating: 1),
            // One song after the first after card: alone at after step 2.
            MapFixtures.link("a0", "solo", rating: 1),
        ]
        let tree = MapTree(graph: TransitionGraph(links), focusID: "f")
        let layout = MapLayout.compute(tree: tree, axis: .vertical, metrics: .phonePortrait)
        for card in layout.cards where !card.isFocus {
            let row = layout.cards.filter { $0.side == card.side && $0.step == card.step }
            #expect(card.frame.width == (row.count == 1 ? 260 : 176), "\(card.songID)")
        }
        #expect(layout.cards.filter { $0.frame.width == 260 }.map(\.songID).sorted() == ["b0", "solo"])
        // The lone step-2 card keeps its middle under its parent, so its line still meets both.
        let solo = layout.cards.first { $0.songID == "solo" }
        let parent = layout.cards.first { $0.songID == "a0" }
        #expect(solo?.frame.midX == parent?.frame.midX)
        // Left to right the table's sizes hold: there a row is a column.
        let wide = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        #expect(wide.cards.filter { !$0.isFocus }.allSatisfy { $0.frame.height == 64 && $0.frame.width == 240 })
    }
}

@Suite("MapLayout: sorting, limits and more")
struct MapLayoutLimitTests {
    @Test("Siblings sort by rating, then played, tested, heard, idea, then title")
    func siblingOrder() {
        let links = [
            MapFixtures.link("f", "idea5", rating: 5, status: .idea, createdAt: 1),
            MapFixtures.link("f", "played2", rating: 2, status: .played, createdAt: 2),
            MapFixtures.link("f", "tested2", rating: 2, status: .tested, createdAt: 3),
            MapFixtures.link("f", "heard2", rating: 2, status: .heard, createdAt: 4),
            MapFixtures.link("f", "zebra", rating: 0, status: .idea, createdAt: 5),
            MapFixtures.link("f", "apple", rating: 0, status: .idea, createdAt: 6),
            MapFixtures.link("f", "eclair", rating: 0, status: .idea, createdAt: 7),
        ]
        let titles = ["idea5": "M", "played2": "Z", "tested2": "A", "heard2": "B", "zebra": "zebra", "apple": "Apple",
                      "eclair": "Éclair"]
        let tree = MapTree(graph: TransitionGraph(links), focusID: "f", show: .after, titles: titles, expanded: ["out"])
        let layout = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        let order = layout.cards.filter { $0.side == .after }.map(\.songID)
        #expect(order == ["idea5", "played2", "tested2", "heard2", "apple", "eclair", "zebra"])
    }

    @Test("iPhone shows 3 at step 1 and 2 at step 2; the rest go in an 'N more' slot under the row")
    func phoneLimits() throws {
        let busy = MapFixtures.busy(after: 8, before: 0, fanout: 4)
        let tree = MapTree(graph: busy.graph, focusID: "f", show: .after, titles: busy.titles)
        let layout = MapLayout.compute(tree: tree, axis: .vertical, metrics: .phonePortrait)
        let step1 = layout.cards.filter { $0.step == 1 }
        let step2 = layout.cards.filter { $0.step == 2 }
        #expect(step1.count == 3)
        #expect(step2.count == 6)
        let rootMore = try #require(layout.more.first { $0.parentKey == "out" })
        #expect(rootMore.count == 5 && rootMore.step == 1 && rootMore.hiddenIDs.count == 5)
        // Each step-1 card hides two of its four.
        #expect(layout.more.filter { $0.step == 2 }.map(\.count) == [2, 2, 2])
        // Top to bottom, the slot sits in a lane 8pt under the row, within the row's ends, never beside it.
        let row = step1.reduce(step1[0].frame) { $0.union($1.frame) }
        #expect(rootMore.frame.width == 88 && rootMore.frame.height == 28)
        #expect(rootMore.frame.minY == row.maxY + 8)
        #expect(rootMore.frame.minX >= row.minX && rootMore.frame.maxX <= row.maxX)
        // Step 2 moves out by the lane, so the slot and its row never meet.
        #expect(step2.allSatisfy { $0.frame.minY == rootMore.frame.maxY + 40 })
    }

    @Test("Top to bottom, a lane's 'N more' keeps off the lines crossing it, on the gap after the middle card")
    func laneMoreClearOfLines() throws {
        // Three after the focus (and two more): the first leads on to two songs, the middle one to one, the
        // last to none, as on the debug map around Spring.
        var links = [
            MapFixtures.link("f", "a", rating: 5), MapFixtures.link("f", "b", rating: 4), MapFixtures.link("f", "c", rating: 3),
            MapFixtures.link("f", "d", rating: 1), MapFixtures.link("f", "e", rating: 0),
            MapFixtures.link("a", "a1", rating: 2), MapFixtures.link("a", "a2", rating: 1), MapFixtures.link("b", "b1", rating: 1),
        ]
        links.append(MapFixtures.link("z", "f", rating: 1))
        let tree = MapTree(graph: TransitionGraph(links), focusID: "f")
        let layout = MapLayout.compute(tree: tree, axis: .vertical, metrics: .phonePortrait)
        let more = try #require(layout.more.first { $0.parentKey == "out" })
        #expect(more.count == 2)
        let lane = more.frame
        for edge in layout.edges where edge.step == 2 {
            // Sample the line where it crosses the lane: it never passes through the slot.
            for i in 0...100 {
                let p = edge.point(at: Double(i) / 100)
                #expect(!(p.y > lane.minY && p.y < lane.maxY && p.x > lane.minX && p.x < lane.maxX), "\(edge.id) at \(p)")
            }
        }
        // Three shown: centred on the gap after the middle card, between b and c.
        let middle = try #require(layout.cards.first { $0.songID == "b" })
        let next = try #require(layout.cards.first { $0.songID == "c" })
        #expect(abs(lane.midX - (middle.frame.maxX + next.frame.minX) / 2) < 1e-9)
    }

    @Test("Top to bottom, 'N more' centres on the gap nearest its row's middle, before the focus and after it")
    func laneMoreOnTheMiddleGap() throws {
        // Two shown at step 2 (the centre gap), three at step 1 (after the middle card), on both sides; the
        // lanes above the rows before the focus follow the same rule as those below the rows after it.
        let busy = MapFixtures.busy(after: 5, before: 5, fanout: 4)
        let layout = MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", titles: busy.titles), axis: .vertical, metrics: .phonePortrait
        )
        let lanes = layout.more.filter { $0.step <= 2 }
        #expect(lanes.count == 8)
        for more in lanes {
            let siblings = layout.cards
                .filter { $0.step == more.step && $0.side == more.side && $0.key.hasPrefix(more.parentKey + "/") }
                .sorted { $0.frame.minX < $1.frame.minX }
            #expect(siblings.count == (more.step == 1 ? 3 : 2), "\(more.id)")
            let left = siblings[(siblings.count - 1) / 2], right = siblings[(siblings.count - 1) / 2 + 1]
            #expect(abs(more.frame.midX - (left.frame.maxX + right.frame.minX) / 2) < 1e-9, "\(more.id)")
        }
    }

    @Test("Left to right, 'N more' sits where it did: under the last shown card, down their column")
    func horizontalMoreUnchanged() throws {
        let busy = MapFixtures.busy(after: 8, before: 8, fanout: 0)
        let tree = MapTree(graph: busy.graph, focusID: "f", titles: busy.titles)
        let layout = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        for side in [MapLayout.Side.after, .before] {
            let more = try #require(layout.more.first { $0.side == side && $0.step == 1 })
            let last = try #require(layout.cards.filter { $0.side == side && $0.step == 1 }.max { $0.frame.midY < $1.frame.midY })
            #expect(more.frame.minY == last.frame.maxY + MapMetrics.pad.siblingGap, "\(side)")
        }
    }

    @Test("Left to right, 'N more' still follows the shown ones down their column")
    func horizontalMoreFollows() throws {
        let busy = MapFixtures.busy(after: 8, before: 0, fanout: 0)
        let tree = MapTree(graph: busy.graph, focusID: "f", show: .after, titles: busy.titles)
        let layout = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        let more = try #require(layout.more.first { $0.parentKey == "out" })
        let step1 = layout.cards.filter { $0.step == 1 }
        let last = try #require(step1.max { $0.frame.midY < $1.frame.midY })
        #expect(more.frame.minY >= last.frame.maxY)
        #expect(more.frame.minX == last.frame.minX && more.frame.width == 240 && more.frame.height == 32)
    }

    @Test("iPad and Mac show 6 and 3")
    func wideLimits() {
        let busy = MapFixtures.busy(after: 9, before: 7, fanout: 5)
        let tree = MapTree(graph: busy.graph, focusID: "f", titles: busy.titles)
        for metrics in [MapMetrics.pad, .mac] {
            let layout = MapLayout.compute(tree: tree, axis: .horizontal, metrics: metrics)
            #expect(layout.cards.filter { $0.side == .after && $0.step == 1 }.count == 6)
            #expect(layout.cards.filter { $0.side == .before && $0.step == 1 }.count == 6)
            #expect(layout.cards.filter { $0.side == .after && $0.step == 2 }.count == 18)
            #expect(layout.more.first { $0.parentKey == "out" }?.count == 3)
            #expect(layout.more.first { $0.parentKey == "in" }?.count == 1)
            #expect(layout.more.filter { $0.step == 2 }.allSatisfy { $0.count == 2 })
        }
    }

    @Test("Expanding a parent shows all its children in place")
    func expand() {
        let busy = MapFixtures.busy(after: 8, before: 0, fanout: 1)
        let collapsed = MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", show: .after, titles: busy.titles), axis: .vertical, metrics: .phonePortrait
        )
        let expanded = MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", show: .after, titles: busy.titles, expanded: ["out"]),
            axis: .vertical, metrics: .phonePortrait
        )
        #expect(collapsed.cards.filter { $0.step == 1 }.count == 3)
        #expect(expanded.cards.filter { $0.step == 1 }.count == 8)
        #expect(expanded.more.isEmpty)
        // The first three keep their order.
        let first3 = expanded.cards.filter { $0.step == 1 }.sorted { $0.frame.midX < $1.frame.midX }.prefix(3).map(\.songID)
        #expect(first3 == collapsed.cards.filter { $0.step == 1 }.sorted { $0.frame.midX < $1.frame.midX }.map(\.songID))
    }

    @Test("Limits come from the metrics: step 1, step 2, and the last carries on")
    func metricLimits() {
        #expect(MapMetrics.phonePortrait.limit(atStep: 1) == 3)
        #expect(MapMetrics.phonePortrait.limit(atStep: 2) == 2)
        #expect(MapMetrics.pad.limit(atStep: 1) == 6)
        // M1: 6, 3, 1, 1 on iPad and the Mac (it was 6, 3 and the 3 carrying on).
        #expect(MapMetrics.pad.limit(atStep: 3) == 1)
        #expect(MapMetrics.pad.limit(atStep: 5) == 1)
    }
}

@Suite("MapLayout: geometry")
struct MapLayoutGeometryTests {
    private static let allMetrics: [(String, MapMetrics, MapAxis)] = [
        ("phone portrait", .phonePortrait, .vertical),
        ("phone landscape", .phoneLandscape, .horizontal),
        ("iPad", .pad, .horizontal),
        ("Mac", .mac, .horizontal),
        ("iPad narrow", .phonePortrait, .vertical),
    ]

    private func rects(_ layout: MapLayout) -> [(String, MapRect)] {
        layout.cards.map { ("card \($0.key)", $0.frame) }
            + layout.more.map { ("more \($0.id)", $0.frame) }
            + layout.empties.map { ("empty \($0.id)", $0.frame) }
    }

    private func overlaps(_ layout: MapLayout) -> [String] {
        let all = rects(layout)
        var found: [String] = []
        for i in all.indices {
            for j in all.indices where j > i && all[i].1.overlaps(all[j].1) {
                found.append("\(all[i].0) overlaps \(all[j].0)")
            }
        }
        return found
    }

    @Test("Nothing overlaps: random libraries, every focus, every device, every Show")
    func noOverlaps() {
        var checked = 0
        for seed in UInt64(1)...12 {
            let graph = MapFixtures.random(seed: seed, songs: 18, links: 40)
            for focus in graph.nodes {
                for show in MapTree.Show.allCases {
                    for (name, metrics, axis) in Self.allMetrics {
                        let expanded: Set<String> = seed % 3 == 0 ? ["out", "in"] : []
                        let tree = MapTree(graph: graph, focusID: focus, show: show, expanded: expanded)
                        let layout = MapLayout.compute(tree: tree, axis: axis, metrics: metrics)
                        let problems = overlaps(layout)
                        #expect(problems.isEmpty, "seed \(seed), focus \(focus), \(show), \(name): \(problems)")
                        checked += 1
                    }
                }
            }
        }
        #expect(checked > 1000)
    }

    @Test("Nothing overlaps on a busy map, collapsed and fully expanded")
    func busyNoOverlaps() {
        let busy = MapFixtures.busy(after: 9, before: 7, fanout: 5)
        let everyKey = Set(MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", titles: busy.titles), axis: .horizontal, metrics: .pad
        ).more.map(\.parentKey))
        for expanded in [Set<String>(), everyKey] {
            for (name, metrics, axis) in Self.allMetrics {
                let tree = MapTree(graph: busy.graph, focusID: "f", titles: busy.titles, expanded: expanded)
                let layout = MapLayout.compute(tree: tree, axis: axis, metrics: metrics)
                #expect(overlaps(layout).isEmpty, "\(name), expanded \(expanded.count)")
            }
        }
    }

    @Test("Every line starts and ends on a facing edge centre of its two cards")
    func linesMeetCards() throws {
        let busy = MapFixtures.busy(after: 4, before: 3, fanout: 3)
        for (name, metrics, axis) in Self.allMetrics {
            let layout = MapLayout.compute(
                tree: MapTree(graph: busy.graph, focusID: "f", titles: busy.titles), axis: axis, metrics: metrics
            )
            for edge in layout.edges {
                let card = try #require(layout.card(id: edge.cardID), "\(name)")
                let parentID = try #require(card.parentID)
                let parent = try #require(layout.card(id: parentID), "\(name)")
                let (from, to) = card.side == .after ? (parent.frame, card.frame) : (card.frame, parent.frame)
                if axis == .horizontal {
                    #expect(edge.start == MapPoint(x: from.maxX, y: from.midY), "\(name)")
                    #expect(edge.end == MapPoint(x: to.minX, y: to.midY), "\(name)")
                } else {
                    #expect(edge.start == MapPoint(x: from.midX, y: from.maxY), "\(name)")
                    #expect(edge.end == MapPoint(x: to.midX, y: to.minY), "\(name)")
                }
                #expect(edge.point(at: 0) == edge.start && edge.point(at: 1) == edge.end)
            }
        }
    }

    @Test("A mirrored library lays out mirrored about the focus")
    func symmetry() {
        // Two songs after the focus, the first with two after it; the same shape before it.
        let links = [
            MapFixtures.link("f", "a1", rating: 4, status: .tested), MapFixtures.link("f", "a2", rating: 2),
            MapFixtures.link("a1", "a11", rating: 3), MapFixtures.link("a1", "a12", rating: 1),
            MapFixtures.link("b1", "f", rating: 4, status: .tested), MapFixtures.link("b2", "f", rating: 2),
            MapFixtures.link("b11", "b1", rating: 3), MapFixtures.link("b12", "b1", rating: 1),
        ]
        let tree = MapTree(graph: TransitionGraph(links), focusID: "f")
        for (name, metrics, axis) in Self.allMetrics {
            let layout = MapLayout.compute(tree: tree, axis: axis, metrics: metrics)
            for card in layout.cards where card.side == .after {
                let mirror = "b" + card.songID.dropFirst()
                let other = layout.cards.first { $0.songID == mirror }
                let expected = axis == .horizontal
                    ? MapRect(x: -card.frame.maxX, y: card.frame.minY, width: card.frame.width, height: card.frame.height)
                    : MapRect(x: card.frame.minX, y: -card.frame.maxY, width: card.frame.width, height: card.frame.height)
                #expect(other?.frame == expected, "\(name): \(card.songID)")
            }
            #expect(layout.bounds.midX == 0 || axis == .vertical, "\(name)")
            #expect(layout.bounds.midY == 0 || axis == .horizontal, "\(name)")
        }
    }

    @Test("Vertical is horizontal with x and y swapped, given the same sizes turned on their side")
    func axisMapping() {
        let busy = MapFixtures.busy(after: 5, before: 4, fanout: 3)
        let tree = MapTree(graph: busy.graph, focusID: "f", titles: busy.titles)
        let wide = MapMetrics.pad
        var tall = wide
        tall.focusSize = MapSize(width: wide.focusSize.height, height: wide.focusSize.width)
        tall.nodeSize = MapSize(width: wide.nodeSize.height, height: wide.nodeSize.width)
        tall.moreBreadthVertical = wide.moreBreadthHorizontal
        let h = MapLayout.compute(tree: tree, axis: .horizontal, metrics: wide)
        let v = MapLayout.compute(tree: tree, axis: .vertical, metrics: tall)
        func swapped(_ r: MapRect) -> MapRect { MapRect(x: r.minY, y: r.minX, width: r.height, height: r.width) }
        #expect(h.cards.map(\.key) == v.cards.map(\.key))
        #expect(h.cards.map { swapped($0.frame) } == v.cards.map(\.frame))
        #expect(h.more.map { swapped($0.frame) } == v.more.map(\.frame))
        #expect(swapped(h.bounds) == v.bounds)
        // After runs right when horizontal and down when vertical; before, left and up.
        let focus = v.focus!.frame
        #expect(v.cards.filter { $0.side == .after }.allSatisfy { $0.frame.minY >= focus.maxY })
        #expect(v.cards.filter { $0.side == .before }.allSatisfy { $0.frame.maxY <= focus.minY })
        #expect(h.cards.filter { $0.side == .after }.allSatisfy { $0.frame.minX >= h.focus!.frame.maxX })
        #expect(h.cards.filter { $0.side == .before }.allSatisfy { $0.frame.maxX <= h.focus!.frame.minX })
    }

    @Test("The axis turns vertical under 600pt; each device gets its row of the table")
    func axisRule() {
        #expect(MapAxis.forCanvasWidth(402) == .vertical)
        #expect(MapAxis.forCanvasWidth(599.5) == .vertical)
        #expect(MapAxis.forCanvasWidth(600) == .horizontal)
        #expect(MapAxis.forCanvasWidth(874) == .horizontal)
        #expect(MapMetrics.standard(device: .phone, axis: .vertical) == .phonePortrait)
        #expect(MapMetrics.standard(device: .phone, axis: .horizontal) == .phoneLandscape)
        #expect(MapMetrics.standard(device: .pad, axis: .horizontal) == .pad)
        #expect(MapMetrics.standard(device: .pad, axis: .vertical) == .phonePortrait)
        #expect(MapMetrics.standard(device: .mac, axis: .horizontal) == .mac)
        #expect(MapMetrics.pad.focusSize == MapSize(width: 256, height: 349))
        #expect(MapMetrics.phoneLandscape.nodeSize == MapSize(width: 208, height: 56))
    }

    @Test("Zoom scales the layout linearly, so a committed zoom keeps every proportion")
    func zoomIsLinear() {
        let busy = MapFixtures.busy(after: 4, before: 3, fanout: 2)
        let tree = MapTree(graph: busy.graph, focusID: "f", titles: busy.titles)
        let one = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .mac)
        let zoomed = MapLayout.compute(tree: tree, axis: .horizontal, metrics: MapMetrics.mac.scaled(1.25))
        #expect(zoomed.metrics.zoom == 1.25)
        #expect(zoomed.cards.map(\.frame) == one.cards.map { $0.frame.scaled(1.25) })
        #expect(zoomed.edges.map(\.end) == one.edges.map { $0.end.scaled(1.25) })
        #expect(zoomed.bounds == one.bounds.scaled(1.25))
    }

    @Test("The same library draws the same map every time")
    func deterministic() {
        let graph = MapFixtures.random(seed: 99, songs: 20, links: 50)
        for focus in graph.nodes.prefix(8) {
            let a = MapLayout.compute(tree: MapTree(graph: graph, focusID: focus), axis: .horizontal, metrics: .pad)
            let b = MapLayout.compute(tree: MapTree(graph: graph, focusID: focus), axis: .horizontal, metrics: .pad)
            #expect(a == b)
        }
    }

    @Test("Play order runs before step 2, before step 1, the focus, after step 1, after step 2")
    func playOrder() {
        let busy = MapFixtures.busy(after: 2, before: 2, fanout: 2)
        let layout = MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", titles: busy.titles), axis: .vertical, metrics: .phonePortrait
        )
        let rank: (MapLayout.Card) -> Int = { card in
            switch card.side {
            case .before: 2 - card.step
            case .focus: 2
            case .after: 2 + card.step
            }
        }
        let ranks = layout.cards.map(rank)
        #expect(ranks == ranks.sorted())
        #expect(layout.cards.first?.step == 2 && layout.cards.first?.side == .before)
        // Within a step, breadth order.
        let after2 = layout.cards.filter { $0.side == .after && $0.step == 2 }.map(\.frame.midX)
        #expect(after2 == after2.sorted())
    }
}

@Suite("MapLayout: card identity")
struct MapLayoutIdentityTests {
    @Test("A card is its song ID where the song first appears, so a hop keeps it")
    func songIDs() {
        let wasted = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .vertical, metrics: .phonePortrait)
        let ritual = MapLayout.compute(tree: MapFixtures.nickTree("ritual"), axis: .vertical, metrics: .phonePortrait)
        #expect(wasted.cards.map(\.id) == wasted.cards.map(\.songID))
        // Hopping to Ritual: Ritual, Wasted, Saving Up and chanel$ all keep their identities.
        #expect(Set(ritual.cards.map(\.id)) == ["ritual", "wasted", "saving", "chanel"])
        #expect(ritual.focus?.id == "ritual")
        // The lines keep theirs too: the transition ID.
        let shared = Set(wasted.edges.map(\.id)).intersection(ritual.edges.map(\.id))
        #expect(shared.count == 3)
    }

    @Test("A repeat uses its tree path; step 1 wins over step 2, after over before")
    func repeats() throws {
        // f → a → b and b → f: b is after step 2 and before step 1. a is after step 1 and before step 2.
        let links = [MapFixtures.link("f", "a"), MapFixtures.link("a", "b"), MapFixtures.link("b", "f")]
        let layout = MapLayout.compute(tree: MapTree(graph: TransitionGraph(links), focusID: "f"), axis: .horizontal, metrics: .mac)
        let bCards = layout.cards.filter { $0.songID == "b" }
        let aCards = layout.cards.filter { $0.songID == "a" }
        #expect(bCards.count == 2 && aCards.count == 2)
        let bBefore = try #require(bCards.first { $0.side == .before })
        let bAfter = try #require(bCards.first { $0.side == .after })
        #expect(bBefore.step == 1 && bBefore.id == "b")
        #expect(bAfter.step == 2 && bAfter.id == bAfter.key && bAfter.id.hasPrefix("out/"))
        let aAfter = try #require(aCards.first { $0.side == .after })
        let aBefore = try #require(aCards.first { $0.side == .before })
        #expect(aAfter.id == "a" && aBefore.id == aBefore.key && aBefore.id.hasPrefix("in/"))
        #expect(Set(layout.cards.map(\.id)).count == layout.cards.count)
        #expect(Set(layout.edges.map(\.id)).count == layout.edges.count)
    }

    @Test("Same song at step 1 on both sides: the after card keeps the song ID")
    func bothSides() throws {
        let links = [MapFixtures.link("f", "x"), MapFixtures.link("x", "f")]
        let layout = MapLayout.compute(tree: MapTree(graph: TransitionGraph(links), focusID: "f"), axis: .vertical, metrics: .phonePortrait)
        let after = try #require(layout.cards.first { $0.side == .after })
        let before = try #require(layout.cards.first { $0.side == .before })
        #expect(after.id == "x" && before.id == before.key)
    }

    @Test("A claimed repeat takes the song ID, and the first appearance falls back to its path")
    func claim() throws {
        let links = [MapFixtures.link("f", "x"), MapFixtures.link("x", "f")]
        let graph = TransitionGraph(links)
        let plain = MapLayout.compute(tree: MapTree(graph: graph, focusID: "f"), axis: .vertical, metrics: .phonePortrait)
        let beforeKey = try #require(plain.cards.first { $0.side == .before }).key
        let claimed = MapLayout.compute(
            tree: MapTree(graph: graph, focusID: "f", claim: beforeKey), axis: .vertical, metrics: .phonePortrait
        )
        let before = try #require(claimed.cards.first { $0.side == .before })
        let after = try #require(claimed.cards.first { $0.side == .after })
        #expect(before.id == "x" && after.id == after.key)
        // A claim that isn't in the tree changes nothing.
        let stale = MapLayout.compute(
            tree: MapTree(graph: graph, focusID: "f", claim: "in/nothing"), axis: .vertical, metrics: .phonePortrait
        )
        #expect(stale.cards.map(\.id) == plain.cards.map(\.id))
    }

    @Test("Parents are named by identity and by song, for VoiceOver's 'After Wasted'")
    func parents() throws {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .horizontal, metrics: .pad)
        let saving = try #require(layout.cards.first { $0.songID == "saving" })
        #expect(saving.parentID == "ritual" && saving.parentSongID == "ritual")
        let ritual = try #require(layout.cards.first { $0.songID == "ritual" })
        #expect(ritual.parentID == "wasted" && ritual.edge?.transition.status == .idea)
    }
}
