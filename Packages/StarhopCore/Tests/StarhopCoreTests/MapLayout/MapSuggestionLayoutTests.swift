import Foundation
import Testing
@testable import StarhopCore

/// The ghost cards beside an empty side's add slot (docs/design/usability-1.md, 7): a lonely song's map
/// shows the songs the mix check suggests, never over the focus card, the slots or each other.
@Suite("MapLayout: ghost cards beside an empty side's slot")
struct MapSuggestionLayoutTests {
    private static let ghosts = MapTree.Suggestions(before: ["b1", "b2", "b3"], after: ["a1", "a2", "a3"])

    /// A song with no transitions in Nick's library, with three ghosts a side.
    private func lonely(_ suggestions: MapTree.Suggestions = ghosts, show: MapTree.Show = .both) -> MapTree {
        MapTree(
            graph: MapFixtures.nickGraph, focusID: "solo", show: show, titles: MapFixtures.nickTitles,
            suggestions: suggestions
        )
    }

    /// Every rect the layout draws for the focus and the empty sides: the focus card, the slots, the ghosts.
    private func pieces(_ layout: MapLayout) -> [(String, MapRect)] {
        var all: [(String, MapRect)] = layout.cards.map { ($0.id, $0.frame) }
        all += layout.empties.map { ("slot." + $0.id, $0.frame) }
        all += layout.suggestions.map { ($0.id, $0.frame) }
        return all
    }

    @Test("iPhone portrait: two ghosts a side, one row of node cards just past each slot, centred")
    func phonePortrait() throws {
        let layout = MapLayout.compute(tree: lonely(), axis: .vertical, metrics: .phonePortrait)
        #expect(layout.cards.map(\.songID) == ["solo"])
        // The slots stay at step 1, 260 wide, a step gap from the focus, and 48 long: the ghosts are the
        // card-sized things here.
        let after = try #require(layout.empties.first { $0.side == .after })
        let before = try #require(layout.empties.first { $0.side == .before })
        #expect(after.frame == MapRect(x: -130, y: 114, width: 260, height: 48))
        #expect(before.frame == MapRect(x: -130, y: -162, width: 260, height: 48))
        // Two a side (a third would run off the screen), a sibling gap past the slot and from each other.
        #expect(layout.suggestions.map(\.songID) == ["b1", "b2", "a1", "a2"])
        let frames = Dictionary(uniqueKeysWithValues: layout.suggestions.map { ($0.songID, $0.frame) })
        #expect(frames["a1"] == MapRect(x: -182, y: 174, width: 176, height: 72))
        #expect(frames["a2"] == MapRect(x: 6, y: 174, width: 176, height: 72))
        #expect(frames["b1"] == MapRect(x: -182, y: -246, width: 176, height: 72))
        #expect(frames["b2"] == MapRect(x: 6, y: -246, width: 176, height: 72))
        // 364 wide in all: inside an iPhone 17 Pro's 402 less its 16pt margins. 492 tall: at zoom 1 in the
        // 682 its bars leave, 95 clear above and below, so the view control floating at the bottom (about
        // 70) never reaches the row.
        #expect(layout.bounds == MapRect(x: -182, y: -246, width: 364, height: 492))
        // The ghosts aren't tree: the fade never looks at them.
        let focus = try #require(layout.focus)
        #expect(layout.treeBounds == focus.frame)
    }

    @Test("iPad: the slot and three ghosts are step 1's column, the slot first, centred on the focus")
    func pad() throws {
        let layout = MapLayout.compute(tree: lonely(), axis: .horizontal, metrics: .pad)
        let after = try #require(layout.empties.first { $0.side == .after })
        // 64 + 3 × (12 + 64) = 292 tall, from −146.
        #expect(after.frame == MapRect(x: 192, y: -146, width: 240, height: 64))
        let afterGhosts = layout.suggestions.filter { $0.side == .after }
        #expect(afterGhosts.map(\.songID) == ["a1", "a2", "a3"])
        #expect(afterGhosts.map(\.index) == [0, 1, 2])
        #expect(afterGhosts.map(\.frame) == [
            MapRect(x: 192, y: -70, width: 240, height: 64),
            MapRect(x: 192, y: 6, width: 240, height: 64),
            MapRect(x: 192, y: 82, width: 240, height: 64),
        ])
        let beforeGhosts = layout.suggestions.filter { $0.side == .before }
        #expect(beforeGhosts.map(\.frame.minX) == [-432, -432, -432])
        #expect(layout.suggestions.first?.side == .before)
        // The column sits inside the hero card's height, so Fit frames no more than the card does.
        let focus = try #require(layout.focus)
        #expect(layout.bounds.minY == focus.frame.minY && layout.bounds.maxY == focus.frame.maxY)
    }

    @Test("Nothing overlaps on any screen, at any zoom: the focus card, the slots and the ghosts each stand clear")
    func nothingOverlaps() {
        let screens: [(MapAxis, MapMetrics)] = [
            (.vertical, .phonePortrait), (.horizontal, .phoneLandscape), (.horizontal, .pad), (.horizontal, .mac),
            (.horizontal, MapMetrics.pad.withHeroTitle(lines: 2)),
        ]
        for (axis, base) in screens {
            for zoom in [0.8, 1, 1.25] {
                let metrics = base.scaled(zoom)
                let layout = MapLayout.compute(tree: lonely(), axis: axis, metrics: metrics)
                #expect(layout.suggestions.count == 2 * min(3, metrics.suggestionLimit))
                let all = pieces(layout)
                for i in all.indices {
                    #expect(layout.bounds.union(all[i].1) == layout.bounds, "\(all[i].0) is outside the bounds")
                    for j in all.indices where j > i {
                        #expect(!all[i].1.overlaps(all[j].1), "\(all[i].0) overlaps \(all[j].0) on \(axis) at \(zoom)")
                    }
                }
                // A sibling gap between a slot and its ghosts, and between ghosts.
                let gap = metrics.siblingGap - 1e-9
                for side in [MapLayout.Side.before, .after] {
                    guard let slot = layout.empties.first(where: { $0.side == side }) else { continue }
                    let rects = [slot.frame] + layout.suggestions.filter { $0.side == side }.map(\.frame)
                    for i in rects.indices {
                        for j in rects.indices where j > i {
                            let apart = max(rects[j].minX - rects[i].maxX, rects[i].minX - rects[j].maxX,
                                            rects[j].minY - rects[i].maxY, rects[i].minY - rects[j].maxY)
                            #expect(apart >= gap, "\(side) pieces \(i) and \(j) are \(apart) apart on \(axis)")
                        }
                    }
                }
            }
        }
    }

    @Test("Ghosts go only on a side with nothing on it, never repeat the focus or each other, and leave a plain slot alone")
    func onlyOnAnEmptySide() throws {
        // Saving Up has a before tree and nothing after.
        let tree = MapTree(
            graph: MapFixtures.nickGraph, focusID: "saving", titles: MapFixtures.nickTitles,
            suggestions: MapTree.Suggestions(before: ["x"], after: ["saving", "y", "y", "z"])
        )
        let layout = MapLayout.compute(tree: tree, axis: .vertical, metrics: .phonePortrait)
        #expect(layout.suggestions.map(\.songID) == ["y", "z"])
        #expect(layout.suggestions.allSatisfy { $0.side == .after })
        // No suggestions: the slot is exactly where it always was.
        let plain = MapLayout.compute(tree: MapFixtures.nickTree("saving"), axis: .vertical, metrics: .phonePortrait)
        #expect(plain.suggestions.isEmpty)
        #expect(plain.empties.first?.frame == MapRect(x: -130, y: 114, width: 260, height: 72))
        // A side the Show picker hides gets no slot and so no ghosts.
        let afterOnly = MapLayout.compute(tree: lonely(show: .after), axis: .horizontal, metrics: .mac)
        #expect(afterOnly.suggestions.map(\.songID) == ["a1", "a2", "a3"])
        // A short list draws what there is: one ghost, still a sibling gap past the slot.
        let one = MapLayout.compute(
            tree: lonely(MapTree.Suggestions(after: ["a1"])), axis: .horizontal, metrics: .pad
        )
        #expect(one.suggestions.map(\.songID) == ["a1"])
        let slot = try #require(one.empties.first { $0.side == .after })
        #expect(slot.frame == MapRect(x: 192, y: -70, width: 240, height: 64))
        #expect(one.suggestions.first?.frame == MapRect(x: 192, y: 6, width: 240, height: 64))
        #expect(one.empties.first { $0.side == .before }?.frame == MapRect(x: -432, y: -32, width: 240, height: 64))
    }

    @Test("Fit frames the ghosts whole: iPhone portrait at zoom 1, the iPad around its hero card")
    func fitFramesThem() {
        // An iPhone 17 Pro's map under its bars, 402 wide.
        let phone = MapFit.fit(
            tree: lonely(), axis: .vertical, metricsAt: { _ in .phonePortrait }, startZoom: 1,
            visible: MapSize(width: 402, height: 680), margins: MapDevice.phone.fitMargins, limits: .none,
            maximumZoom: MapDevice.phone.fitMaximumZoom
        )
        #expect(phone.zoom == 1)
        let pad = MapFit.fit(
            tree: lonely(), axis: .horizontal, metricsAt: { _ in .pad }, startZoom: 1,
            visible: MapSize(width: 980, height: 728), margins: MapDevice.pad.fitMargins,
            limits: MapDevice.pad.spreadLimits(axis: .horizontal), maximumZoom: MapDevice.pad.fitMaximumZoom
        )
        let spread = MapLayout.compute(tree: lonely(), axis: .horizontal, metrics: MapMetrics.pad.spread(pad.spread))
        let width = spread.bounds.width * pad.zoom
        #expect(width <= 980 - 2 * MapDevice.pad.margin + 1e-6)
    }

    @Test("A ghost shows only whole, as a slot does, and never turns the fade on")
    func edgeFade() {
        let layout = MapLayout.compute(tree: lonely(), axis: .vertical, metrics: .phonePortrait)
        // An iPhone 17 Pro: 402×874, bars 116 on top and 83 below.
        let frame = MapEdgeFade.Frame(
            fade: MapRect(x: 0, y: 0, width: 402, height: 874),
            visible: MapRect(x: 0, y: 116, width: 402, height: 675),
            width: 24
        )
        let centred = MapEdgeFade.state(layout, shift: MapPoint(x: 201, y: 116 + 337.5), in: frame)
        #expect(centred.fades == .none)
        #expect(centred.hiddenEmpties.isEmpty)
        // Panned 150 up: the before row runs up under the bar, its slot just clear of it; the after side
        // is still whole.
        let panned = MapEdgeFade.state(layout, shift: MapPoint(x: 201, y: 116 + 337.5 - 150), in: frame)
        #expect(panned.fades == .none)
        #expect(panned.hiddenEmpties == ["suggestion.before.b1", "suggestion.before.b2"])
        // Off the side: the ghost past the screen's edge goes, its neighbour stays.
        let aside = MapEdgeFade.state(layout, shift: MapPoint(x: 201 + 30, y: 116 + 337.5), in: frame)
        #expect(aside.hiddenEmpties == ["suggestion.before.b2", "suggestion.after.a2"])
    }
}
