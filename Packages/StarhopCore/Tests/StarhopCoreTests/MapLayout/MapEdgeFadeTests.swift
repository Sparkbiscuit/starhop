import Foundation
import Testing
@testable import StarhopCore

@Suite("MapEdgeFade: the fade only where the tree runs on, and add slots only whole")
struct MapEdgeFadeTests {
    /// An 11-inch iPad in landscape: the canvas is the whole screen (1210×834), the floating sidebar a 230pt
    /// leading inset, the toolbar 86 and the home indicator 20. The fade's leading edge is the sidebar's.
    private let padLandscape = MapEdgeFade.Frame(
        fade: MapRect(x: 230, y: 0, width: 980, height: 834),
        visible: MapRect(x: 230, y: 86, width: 980, height: 728),
        width: 40
    )
    /// The same iPad in portrait (834×1210).
    private let padPortrait = MapEdgeFade.Frame(
        fade: MapRect(x: 230, y: 0, width: 604, height: 1210),
        visible: MapRect(x: 230, y: 86, width: 604, height: 1104),
        width: 40
    )
    private let margins = MapDevice.pad.fitMargins

    private func size(_ frame: MapEdgeFade.Frame) -> MapSize {
        MapSize(width: frame.visible.width, height: frame.visible.height)
    }

    /// The layout as drawn at `placement`'s zoom, and the shift that puts it on the canvas there.
    private func drawn(_ tree: MapTree, _ placement: MapCamera.Placement, in frame: MapEdgeFade.Frame) -> MapEdgeFade.State {
        let layout = MapLayout.compute(tree: tree, axis: .horizontal, metrics: MapMetrics.pad.scaled(placement.zoom))
        let shift = MapEdgeFade.shift(center: placement.center, zoom: placement.zoom, visible: frame.visible)
        return MapEdgeFade.state(layout, shift: shift, in: frame)
    }

    // MARK: - Which edges

    @Test("A tree inside the visible map has no fade; past an edge, the fade is on at that edge only")
    func edgesWhereTheTreeRunsOn() {
        let fade = padLandscape.fade
        #expect(MapEdgeFade.edges(tree: MapRect(x: 250, y: 100, width: 940, height: 600), fade: fade) == .none)
        #expect(MapEdgeFade.edges(tree: MapRect(x: 200, y: 100, width: 900, height: 600), fade: fade) == MapFadeEdges(leading: true))
        #expect(MapEdgeFade.edges(tree: MapRect(x: 300, y: 100, width: 1000, height: 600), fade: fade) == MapFadeEdges(trailing: true))
        #expect(MapEdgeFade.edges(tree: MapRect(x: 300, y: 300, width: 600, height: 600), fade: fade) == MapFadeEdges(bottom: true))
        #expect(
            MapEdgeFade.edges(tree: MapRect(x: 100, y: 300, width: 1300, height: 600), fade: fade)
                == MapFadeEdges(leading: true, trailing: true, bottom: true)
        )
    }

    @Test("The top is never faded, and rounding at an edge isn't running on")
    func topAndRounding() {
        let fade = padLandscape.fade
        // Up under the toolbar and past the canvas's top: the toolbar's scroll edge effect has it.
        #expect(MapEdgeFade.edges(tree: MapRect(x: 300, y: -200, width: 600, height: 600), fade: fade) == .none)
        // Within half a point of the sidebar's edge and the screen's.
        #expect(MapEdgeFade.edges(tree: MapRect(x: 229.6, y: 100, width: 980.8, height: 734.4), fade: fade) == .none)
    }

    // MARK: - Add slots

    @Test("An add slot shows only whole inside the visible map")
    func slotOnlyWhole() {
        let inside = MapRect(x: 300, y: 300, width: 240, height: 64)
        #expect(MapEdgeFade.showsWhole(inside, in: padLandscape, fades: .none))
        // Part of it under the sidebar, under the toolbar, past the screen's edge, over the home indicator.
        for partial in [
            MapRect(x: 200, y: 300, width: 240, height: 64), MapRect(x: 300, y: 60, width: 240, height: 64),
            MapRect(x: 1000, y: 300, width: 240, height: 64), MapRect(x: 300, y: 770, width: 240, height: 64),
        ] {
            #expect(!MapEdgeFade.showsWhole(partial, in: padLandscape, fades: .none), "\(partial)")
        }
    }

    @Test("An add slot in the fade shows only while the fade is off there")
    func slotClearOfTheFade() {
        // 20 in from the sidebar's edge: whole, but inside the 40pt fade when it's on.
        let near = MapRect(x: 250, y: 300, width: 240, height: 64)
        #expect(MapEdgeFade.showsWhole(near, in: padLandscape, fades: .none))
        #expect(MapEdgeFade.showsWhole(near, in: padLandscape, fades: MapFadeEdges(trailing: true, bottom: true)))
        #expect(!MapEdgeFade.showsWhole(near, in: padLandscape, fades: MapFadeEdges(leading: true)))
        // 40 in: clear of it.
        let clear = MapRect(x: 270, y: 300, width: 240, height: 64)
        #expect(MapEdgeFade.showsWhole(clear, in: padLandscape, fades: MapFadeEdges(leading: true)))
        // The bottom fade runs from the screen's edge: 40 up from 834 is 794, above the home indicator's 814.
        let low = MapRect(x: 300, y: 740, width: 240, height: 64)
        #expect(MapEdgeFade.showsWhole(low, in: padLandscape, fades: .none))
        #expect(!MapEdgeFade.showsWhole(low, in: padLandscape, fades: MapFadeEdges(bottom: true)))
    }

    // MARK: - Maps at Fit

    @Test("Wasted at Fit on an 11-inch iPad in landscape: all four cards whole, no fade on any edge")
    func wastedIsCrisp() throws {
        let tree = MapFixtures.nickTree("wasted")
        let one = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        let fit = MapCamera.fit(one, visible: size(padLandscape), margins: margins)
        let state = drawn(tree, fit, in: padLandscape)
        #expect(state == MapEdgeFade.State())
        // Each card 20 or more in from the sidebar's edge and the screen's.
        let shift = MapEdgeFade.shift(center: fit.center, zoom: fit.zoom, visible: padLandscape.visible)
        let layout = MapLayout.compute(tree: tree, axis: .horizontal, metrics: MapMetrics.pad.scaled(fit.zoom))
        #expect(layout.cards.count == 4)
        for card in layout.cards {
            #expect(card.frame.minX + shift.x >= padLandscape.visible.minX + 20 - 1e-6, "\(card.songID)")
            #expect(card.frame.maxX + shift.x <= padLandscape.visible.maxX - 20 + 1e-6, "\(card.songID)")
        }
    }

    @Test("A busy map at Fit fades left and right, where it runs on, and not at the bottom, where it fits")
    func busyFadesWhereItContinues() throws {
        let busy = MapFixtures.busy(after: 3, before: 3, fanout: 2)
        let tree = MapTree(graph: busy.graph, focusID: "f", titles: busy.titles)
        let one = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        let fit = MapCamera.fit(one, visible: size(padLandscape), margins: margins)
        #expect(drawn(tree, fit, in: padLandscape).fades == MapFadeEdges(leading: true, trailing: true))
        // Panned so the after side's last step is 30 in from the screen's edge: the right fade goes off.
        let right = one.bounds.maxX - (padLandscape.visible.width / 2 - 30) / fit.zoom
        let panned = MapCamera.Placement(zoom: fit.zoom, center: MapPoint(x: right, y: fit.center.y))
        #expect(drawn(tree, panned, in: padLandscape).fades == MapFadeEdges(leading: true))
    }

    @Test("Nothing before, on an iPad in portrait: Add Before… under the sidebar is hidden, and the fade stays off there")
    func partialSlotHidden() throws {
        // brand new chanel$ has nothing before it, like Rivers: at Fit the chain after it runs off the right,
        // and Add Before… would be cut by the sidebar's edge.
        let tree = MapFixtures.nickTree("chanel")
        let one = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        let fit = MapCamera.fit(one, visible: size(padPortrait), margins: margins)
        #expect(fit.zoom == MapCamera.fitMinimumZoom)
        let state = drawn(tree, fit, in: padPortrait)
        #expect(state.hiddenEmpties == ["before"])
        // The hidden slot isn't the tree: nothing else crosses the sidebar's edge, so no fade there.
        #expect(state.fades == MapFadeEdges(trailing: true))
        // Panned right until the slot is 10 in from the sidebar's edge: whole, so it shows.
        let slot = try #require(one.empties.first)
        let left = slot.frame.minX - 10 / fit.zoom + (padPortrait.visible.width / 2) / fit.zoom
        let panned = MapCamera.Placement(zoom: fit.zoom, center: MapPoint(x: left, y: fit.center.y))
        #expect(drawn(tree, panned, in: padPortrait).hiddenEmpties.isEmpty)
    }

    @Test("Saving Up at Fit on an iPad in portrait: Add Next… shows, whole and clear of the fade")
    func addNextShows() {
        let tree = MapFixtures.nickTree("saving")
        let one = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        let fit = MapCamera.fit(one, visible: size(padPortrait), margins: margins)
        let state = drawn(tree, fit, in: padPortrait)
        #expect(state.hiddenEmpties.isEmpty)
        #expect(state.fades == MapFadeEdges(leading: true))
    }
}
