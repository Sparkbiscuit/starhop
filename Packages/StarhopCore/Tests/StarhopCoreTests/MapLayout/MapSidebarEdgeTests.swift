import Foundation
import Testing
@testable import StarhopCore

/// A card the sidebar (or the inspector) covers is never left cut and crisp: where the tree runs on past the
/// visible map's edge, the edge fade is on at that edge, which on iPad and the Mac is the panel's edge
/// (`MapViewport`'s leading and trailing insets), not the screen's. The nav gate saw "brand new chanel$" cut
/// at the sidebar on an iPad in portrait, with no fade.
@Suite("MapEdgeFade: cards beside the sidebar")
struct MapSidebarEdgeTests {
    /// What the app does for one window: Fit (with the spread), then the fade for the camera it places.
    private struct Window {
        let name: String
        let device: MapDevice
        let metrics: MapMetrics
        /// The canvas, full bleed under the bars.
        let canvas: MapSize
        /// The bars' and the floating sidebar's insets.
        let top: Double
        let leading: Double
        let trailing: Double
        let bottom: Double

        var visible: MapSize {
            MapSize(width: canvas.width - leading - trailing, height: canvas.height - top - bottom)
        }

        /// The model's `fadeFrame`: the fade's edges at the panels', the camera's visible rect inside the bars.
        var frame: MapEdgeFade.Frame {
            MapEdgeFade.Frame(
                fade: MapRect(x: leading, y: 0, width: canvas.width - leading - trailing, height: canvas.height),
                visible: MapRect(x: leading, y: top, width: visible.width, height: visible.height),
                width: device.edgeFade
            )
        }
    }

    private static let windows: [Window] = [
        // iPad Pro 11-inch: 834×1210 in portrait with the 230pt sidebar over it, 1210×834 in landscape.
        Window(name: "iPad portrait", device: .pad, metrics: .pad, canvas: MapSize(width: 834, height: 1210),
               top: 86, leading: 230, trailing: 0, bottom: 20),
        Window(name: "iPad landscape", device: .pad, metrics: .pad, canvas: MapSize(width: 1210, height: 834),
               top: 86, leading: 230, trailing: 0, bottom: 20),
        Window(name: "iPad landscape, inspector", device: .pad, metrics: .pad, canvas: MapSize(width: 1210, height: 834),
               top: 86, leading: 230, trailing: 360, bottom: 20),
        Window(name: "Mac", device: .mac, metrics: .mac, canvas: MapSize(width: 1280, height: 800),
               top: 52, leading: 190, trailing: 0, bottom: 0),
        Window(name: "Mac, inspector", device: .mac, metrics: .mac, canvas: MapSize(width: 1280, height: 800),
               top: 52, leading: 190, trailing: 360, bottom: 0),
    ]

    /// Where a layout's origin lands on the canvas for a camera at `center` and `zoom`.
    private static func shift(_ window: Window, center: MapPoint, zoom: Double) -> MapPoint {
        MapEdgeFade.shift(center: center, zoom: zoom, visible: window.frame.visible)
    }

    @Test("Wasted on an iPad in portrait beside the sidebar: the leading card is cut, so the fade is on at the sidebar's edge")
    func wastedInPortrait() throws {
        let window = Self.windows[0]
        let tree = MapFixtures.nickTree("wasted")
        let result = MapFit.fit(
            tree: tree, axis: .horizontal, metricsAt: { _ in window.metrics }, startZoom: 1, visible: window.visible,
            margins: window.device.fitMargins, limits: window.device.spreadLimits(axis: .horizontal),
            maximumZoom: window.device.fitMaximumZoom
        )
        let layout = MapLayout.compute(
            tree: tree, axis: .horizontal, metrics: window.metrics.spread(result.spread).scaled(result.zoom)
        )
        let shift = Self.shift(window, center: result.placement.center.scaled(result.zoom), zoom: 1)
        let state = MapEdgeFade.state(layout, shift: shift, in: window.frame)
        // 604pt of map can't hold the focus and both its neighbours at 0.8: the tree runs on past the sidebar's
        // edge, and the fade is on there; the card after the focus is whole.
        #expect(result.zoom == MapCamera.fitMinimumZoom)
        #expect(state.fades == MapFadeEdges(leading: true, trailing: true), "\(state.fades), \(layout.treeBounds), \(shift), \(window.frame)")
        #expect(state.fades.leading, "the fade starts at the sidebar's edge, \(window.leading)")
        let before = try #require(layout.cards.first { $0.side == .before && $0.step == 1 })
        let after = try #require(layout.cards.first { $0.side == .after && $0.step == 1 })
        let beforeFrame = MapRect(x: before.frame.minX + shift.x, y: before.frame.minY + shift.y, width: before.frame.width, height: before.frame.height)
        let afterFrame = MapRect(x: after.frame.minX + shift.x, y: after.frame.minY + shift.y, width: after.frame.width, height: after.frame.height)
        #expect(beforeFrame.minX < window.leading, "brand new chanel$ runs under the sidebar")
        #expect(afterFrame.minX >= window.leading + window.device.edgeFade && afterFrame.maxX <= window.canvas.width - window.device.edgeFade - 0.5 || state.fades.trailing,
                "Ritual is whole, or the trailing fade is on")
    }

    @Test("Wherever Fit puts the camera, a card past an edge of the visible map has the fade on at that edge")
    func noCardCutWithoutFade() throws {
        var checked = 0
        let deep = MapFixtures.deep(fanout: 6, depth: 4)
        let busy = MapFixtures.busy(after: 5, before: 4, fanout: 2)
        let trees: [(String, MapTree)] = [
            ("Wasted", MapFixtures.nickTree("wasted")), ("Ritual", MapFixtures.nickTree("ritual")),
            ("deep", MapTree(graph: deep.graph, focusID: "f", titles: deep.titles)),
            ("busy", MapTree(graph: busy.graph, focusID: "f", titles: busy.titles)),
        ]
        for window in Self.windows {
            for (name, tree) in trees {
                let result = MapFit.fit(
                    tree: tree, axis: .horizontal, metricsAt: { _ in window.metrics }, startZoom: 1, visible: window.visible,
                    margins: window.device.fitMargins, limits: window.device.spreadLimits(axis: .horizontal),
                    maximumZoom: window.device.fitMaximumZoom
                )
                let layout = MapLayout.compute(
                    tree: tree, axis: .horizontal, metrics: window.metrics.spread(result.spread).scaled(result.zoom)
                )
                let shift = Self.shift(window, center: result.placement.center.scaled(result.zoom), zoom: 1)
                let state = MapEdgeFade.state(layout, shift: shift, in: window.frame)
                let fade = window.frame.fade
                for card in layout.cards {
                    let x0 = card.frame.minX + shift.x, x1 = card.frame.maxX + shift.x
                    if x0 < fade.minX - MapEdgeFade.tolerance {
                        #expect(state.fades.leading, "\(window.name), \(name): \(card.key) is cut at the leading edge with no fade")
                    }
                    if x1 > fade.maxX + MapEdgeFade.tolerance {
                        #expect(state.fades.trailing, "\(window.name), \(name): \(card.key) is cut at the trailing edge with no fade")
                    }
                    if card.frame.maxY + shift.y > fade.maxY + MapEdgeFade.tolerance {
                        #expect(state.fades.bottom, "\(window.name), \(name): \(card.key) is cut at the bottom with no fade")
                    }
                }
                checked += 1
            }
        }
        #expect(checked == Self.windows.count * trees.count)
    }

    @Test("A tree that fits beside the sidebar has no fade, and a card the sidebar would cover is never left whole under it")
    func fitsBesideTheSidebar() throws {
        let window = Self.windows[1]
        let tree = MapFixtures.nickTree("wasted")
        let result = MapFit.fit(
            tree: tree, axis: .horizontal, metricsAt: { _ in window.metrics }, startZoom: 1, visible: window.visible,
            margins: window.device.fitMargins, limits: window.device.spreadLimits(axis: .horizontal),
            maximumZoom: window.device.fitMaximumZoom
        )
        let layout = MapLayout.compute(
            tree: tree, axis: .horizontal, metrics: window.metrics.spread(result.spread).scaled(result.zoom)
        )
        let shift = Self.shift(window, center: result.placement.center.scaled(result.zoom), zoom: 1)
        let state = MapEdgeFade.state(layout, shift: shift, in: window.frame)
        // The iPad's default map: the whole chain, 20 clear of the sidebar, no fade.
        #expect(state.fades == .none)
        for card in layout.cards {
            #expect(card.frame.minX + shift.x >= window.leading + window.device.margin - 1e-6, "\(card.key)")
        }
    }
}
