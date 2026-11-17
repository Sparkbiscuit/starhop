import Foundation
import Testing
@testable import StarhopCore

@Suite("MapCamera: Fit and the camera")
struct MapCameraTests {
    /// The iPhone 17 Pro's map area: 402 wide, 874 tall less the status and navigation bars (116) and the
    /// tab bar (83).
    private let phone = MapSize(width: 402, height: 675)
    private let mac = MapSize(width: 1040, height: 748)
    /// An iPad Pro 11-inch in landscape (1210×834), right of the sidebar (230) and under the toolbar (86).
    private let pad = MapSize(width: 980, height: 728)

    @Test("Wasted fits whole on an iPhone 17 Pro at zoom 1, centred")
    func wastedOnPhone() {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .vertical, metrics: .phonePortrait)
        let fit = MapCamera.fit(layout, visible: phone, margin: 16)
        #expect(fit.zoom == 1)
        #expect(fit.center == layout.bounds.center)
        // The whole tree, zoomed, lies inside the visible area less its margins.
        #expect(layout.bounds.width * fit.zoom <= phone.width - 32)
        #expect(layout.bounds.height * fit.zoom <= phone.height - 32)
    }

    @Test("Fit never zooms past 1.0, or 1.25 at accessibility sizes")
    func cap() {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("saving", show: .after), axis: .horizontal, metrics: .mac)
        #expect(MapCamera.fit(layout, visible: mac, margin: 20).zoom == 1)
        #expect(MapCamera.fit(layout, visible: mac, margin: 20, maximumZoom: 1.25).zoom == 1.25)
    }

    @Test("A busy map that needs under 0.8 to fit fits the focus and step 1, but never below 0.8")
    func busyFitsNear() {
        let busy = MapFixtures.busy(after: 3, before: 3, fanout: 0)
        let layout = MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", titles: busy.titles), axis: .vertical, metrics: .phonePortrait
        )
        let fit = MapCamera.fit(layout, visible: phone, margin: 16)
        let near = layout.bounds(throughStep: 1)
        // Three step-1 cards across: 3 × 176 + 2 × 12 = 552, which would need 0.67.
        #expect(near.width == 552)
        #expect(fit.zoom == MapCamera.fitMinimumZoom)
        // The focus sits in the middle across; the outer cards run off the edges, to pan to.
        #expect(abs(fit.center.x - layout.focus!.frame.midX) < 1e-9)
        // The focus card and the middle card of each row are whole on screen.
        let halfWidth = (phone.width / 2) / fit.zoom
        for card in layout.cards where abs(card.frame.midX) < 1 {
            #expect(card.frame.minX >= fit.center.x - halfWidth && card.frame.maxX <= fit.center.x + halfWidth)
        }
    }

    @Test("The debug map around Spring on an iPhone: 0.8, the focus in the middle, both 'N more' on screen")
    func busySpringOnPhone() throws {
        // Five after Spring and four before it, with a few one step further (DebugLaunch's made-up links).
        let links = [
            MapFixtures.link("f", "a0", rating: 4, status: .played), MapFixtures.link("f", "a1", rating: 3, status: .tested),
            MapFixtures.link("f", "a2", status: .idea), MapFixtures.link("f", "a3", status: .heard),
            MapFixtures.link("f", "a4", rating: 2, status: .tested),
            MapFixtures.link("b0", "f", rating: 5, status: .tested), MapFixtures.link("b1", "f", status: .idea),
            MapFixtures.link("b2", "f", rating: 2, status: .heard), MapFixtures.link("b3", "f", status: .tested),
            MapFixtures.link("a0", "c0", rating: 3, status: .tested), MapFixtures.link("a0", "c1", status: .idea),
            MapFixtures.link("a1", "c2", kind: .mashup, status: .idea), MapFixtures.link("c0", "b0", rating: 1, status: .tested),
        ]
        let layout = MapLayout.compute(tree: MapTree(graph: TransitionGraph(links), focusID: "f"), axis: .vertical, metrics: .phonePortrait)
        let fit = MapCamera.fit(layout, visible: phone, margin: 16)
        #expect(fit.zoom == 0.8)
        let halfWidth = (phone.width / 2 - 16) / fit.zoom
        let halfHeight = (phone.height / 2 - 16) / fit.zoom
        #expect(layout.more.count == 2)
        for more in layout.more {
            #expect(more.frame.minX >= fit.center.x - halfWidth && more.frame.maxX <= fit.center.x + halfWidth, "\(more.id)")
            #expect(more.frame.minY >= fit.center.y - halfHeight && more.frame.maxY <= fit.center.y + halfHeight, "\(more.id)")
        }
    }

    @Test("Wasted fits whole on an 11-inch iPad in landscape, Saving Up included, at 0.8 or more")
    func wastedOnPad() {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .horizontal, metrics: .pad)
        let fit = MapCamera.fit(layout, visible: pad, margin: 20)
        #expect(fit.zoom >= MapCamera.wholeTreeMinimumZoom)
        #expect(layout.bounds.width * fit.zoom <= pad.width - 40)
        #expect(fit.center == layout.bounds.center)
    }

    @Test("The default iPad map (brand new chanel$) fits bigger once its empty side is only as long as its text")
    func defaultMapOnPad() {
        // M0's map, at two steps: M1's four reach Saving Up, too long to fit whole, and the app's empty side
        // is now a node card's size ("Add Before…", m1-screens.md). This keeps `emptyLength` tested.
        let tree = MapTree(graph: MapFixtures.nickGraph, focusID: "chanel", steps: 2, titles: MapFixtures.nickTitles)
        let plain = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        var measured = MapMetrics.pad
        // "Nothing before this yet" at 14pt is about 150pt.
        measured.emptyLength = 150
        let sized = MapLayout.compute(tree: tree, axis: .horizontal, metrics: measured)
        let before = MapCamera.fit(plain, visible: pad, margin: 20)
        let after = MapCamera.fit(sized, visible: pad, margin: 20)
        #expect(sized.bounds.width == plain.bounds.width - 90)
        // About 0.8 before, about 0.87 now: titles 13pt rather than 12, artists 11.3 rather than 9.6.
        #expect(before.zoom < 0.81)
        #expect(after.zoom > 0.86)
        #expect(after.center == sized.bounds.center)
    }

    @Test("The map beside the inspector on an 11-inch iPad: 0.8, focus at 42%, step 1 after on screen")
    func padBesideInspector() throws {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .horizontal, metrics: .pad)
        let visible = MapSize(width: pad.width - 360, height: pad.height)
        let fit = MapCamera.fit(layout, visible: visible, margin: 20)
        #expect(fit.zoom == 0.8)
        let ritual = try #require(layout.cards.first { $0.songID == "ritual" })
        #expect(ritual.frame.maxX <= fit.center.x + (visible.width / 2) / fit.zoom)
    }

    @Test("Wasted beside the Mac's inspector: 0.8, the focus centred, both step-1 cards whole")
    func macBesideInspector() throws {
        // A 1280-wide window less the sidebar (221) and the inspector (361), under the toolbar (52).
        let visible = MapSize(width: 698, height: 748)
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .horizontal, metrics: .mac)
        let fit = MapCamera.fit(layout, visible: visible, margin: 20)
        #expect(fit.zoom == MapCamera.fitMinimumZoom)
        // Step 1 needs 832 × 0.8 = 666: more than the 658 inside the margins, less than the 698 there is.
        let near = layout.bounds(throughStep: 1)
        #expect(near.width * fit.zoom > visible.width - 40)
        #expect(near.width * fit.zoom <= visible.width)
        // So the focus is in the middle (not at 42%), and both its neighbours show whole.
        let focus = try #require(layout.focus)
        #expect(abs(fit.center.x - focus.frame.midX) < 1e-9)
        let half = (visible.width / 2) / fit.zoom
        for id in ["chanel", "ritual"] {
            let card = try #require(layout.cards.first { $0.songID == id })
            #expect(card.frame.minX >= fit.center.x - half && card.frame.maxX <= fit.center.x + half, "\(id)")
        }
    }

    @Test("After an import, the first focus stays framed as the bars settle and the player comes up")
    func importThenDefaultFocus() {
        // The library's chain start, brand new chanel$, is the first focus. The visible area changes three
        // times at launch: the status bar alone, then the navigation bar, then the player over the tab bar.
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("chanel"), axis: .vertical, metrics: .phonePortrait)
        let areas = [MapSize(width: 402, height: 874 - 62 - 83), phone, MapSize(width: 402, height: 874 - 116 - 139)]
        var placement = MapCamera.fit(layout, visible: areas[0], margin: 16)
        for area in areas.dropFirst() {
            placement = MapCamera.reframe(
                .fitted, layout: layout, zoom: placement.zoom, center: placement.center, visible: area, margin: 16
            )
            // The whole tree is inside the visible area, centred in it.
            #expect(placement.center == layout.bounds.center)
            #expect(layout.bounds.height * placement.zoom <= area.height - 32)
        }
        // Four steps show the whole chain, chanel$ to Saving Up (M0's two stopped at Ritual): with the
        // player up it fits just under zoom 1.
        #expect(placement.zoom > 0.95 && placement.zoom <= 1)
        #expect(layout.cards.map(\.songID) == ["chanel", "wasted", "ritual", "saving"])
    }

    @Test("Moved by hand, the camera keeps its middle; after a hop, it puts the focus back")
    func reframeKeeps() {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .vertical, metrics: .phonePortrait)
        let point = MapPoint(x: 40, y: -120)
        let moved = MapCamera.reframe(.moved, layout: layout, zoom: 1.3, center: point, visible: phone, margin: 16)
        #expect(moved == MapCamera.Placement(zoom: 1.3, center: point))
        let focused = MapCamera.reframe(.focused, layout: layout, zoom: 1.3, center: point, visible: phone, margin: 16)
        #expect(focused.zoom == 1.3)
        #expect(focused.center == MapCamera.center(for: layout, zoom: 1.3, visible: phone, margin: 16))
    }

    @Test("An overflowing horizontal tree puts the focus at 42% of the width")
    func overflowFortyTwo() {
        let busy = MapFixtures.busy(after: 3, before: 3, fanout: 2)
        let layout = MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", titles: busy.titles), axis: .horizontal, metrics: .pad
        )
        // Step 1 is 864 wide: it doesn't fit in 820 at all.
        let visible = MapSize(width: 820, height: 700)
        let center = MapCamera.center(for: layout, zoom: 1, visible: visible, margin: 20)
        // The focus (x 0) sits at 42% of the width: the camera centre is 8% of the width to its right.
        #expect(abs(center.x - 0.08 * 820) < 1e-9)
        // In 900 it fits, though not inside the margins: then it's centred, both sides whole.
        let wider = MapCamera.center(for: layout, zoom: 1, visible: MapSize(width: 900, height: 700), margin: 20)
        #expect(abs(wider.x) < 1e-9)
    }

    @Test("Zoom stays within 0.6 to 1.6")
    func zoomRange() {
        #expect(MapCamera.clampedZoom(0.2) == 0.6)
        #expect(MapCamera.clampedZoom(1.2) == 1.2)
        #expect(MapCamera.clampedZoom(3) == 1.6)
    }
}
