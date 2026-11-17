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
    /// What Fit keeps clear: the edge fade plus 8 (32 on iPhone, 48 on iPad and the Mac).
    private let phoneMargin = MapDevice.phone.fitMargin
    private let padMargin = MapDevice.pad.fitMargin
    private let macMargin = MapDevice.mac.fitMargin

    @Test("Fit keeps the edge fade plus 8pt clear: 32 on iPhone, 48 on iPad and the Mac")
    func fitMarginClearsTheFade() {
        #expect(MapDevice.phone.edgeFade == 24 && phoneMargin == 32)
        #expect(MapDevice.pad.edgeFade == 40 && padMargin == 48)
        #expect(MapDevice.mac.edgeFade == 40 && macMargin == 48)
    }

    @Test("Wasted fits whole on an iPhone 17 Pro at zoom 1, centred")
    func wastedOnPhone() {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .vertical, metrics: .phonePortrait)
        let fit = MapCamera.fit(layout, visible: phone, margin: phoneMargin)
        #expect(fit.zoom == 1)
        #expect(fit.center == layout.bounds.center)
        // The whole tree, zoomed, lies inside the visible area less its margins.
        #expect(layout.bounds.width * fit.zoom <= phone.width - 2 * phoneMargin)
        #expect(layout.bounds.height * fit.zoom <= phone.height - 2 * phoneMargin)
    }

    @Test("Fit never zooms past 1.0, or 1.25 at accessibility sizes")
    func cap() {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("saving", show: .after), axis: .horizontal, metrics: .mac)
        #expect(MapCamera.fit(layout, visible: mac, margin: macMargin).zoom == 1)
        #expect(MapCamera.fit(layout, visible: mac, margin: macMargin, maximumZoom: 1.25).zoom == 1.25)
    }

    @Test("A busy map that needs under 0.8 to fit fits the focus and step 1, but never below 0.8")
    func busyFitsNear() {
        let busy = MapFixtures.busy(after: 3, before: 3, fanout: 0)
        let layout = MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", titles: busy.titles), axis: .vertical, metrics: .phonePortrait
        )
        let fit = MapCamera.fit(layout, visible: phone, margin: phoneMargin)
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
        let fit = MapCamera.fit(layout, visible: phone, margin: phoneMargin)
        #expect(fit.zoom == 0.8)
        let halfWidth = (phone.width / 2 - phoneMargin) / fit.zoom
        let halfHeight = (phone.height / 2 - phoneMargin) / fit.zoom
        #expect(layout.more.count == 2)
        for more in layout.more {
            #expect(more.frame.minX >= fit.center.x - halfWidth && more.frame.maxX <= fit.center.x + halfWidth, "\(more.id)")
            #expect(more.frame.minY >= fit.center.y - halfHeight && more.frame.maxY <= fit.center.y + halfHeight, "\(more.id)")
        }
    }

    @Test("Wasted on an 11-inch iPad in landscape: the focus and step 1 at 1.0, clear of the fade")
    func wastedOnPad() throws {
        // brand new chanel$, Wasted, Ritual and Saving Up are 1168 long: whole, clear of the fade (884 of the
        // 980), they'd need 0.76. So Fit frames the focus and step 1 (864) at 1.0, all of it 48 or more in
        // from each edge, and Saving Up trails off past the right edge into the fade.
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .horizontal, metrics: .pad)
        let fit = MapCamera.fit(layout, visible: pad, margin: padMargin)
        #expect(layout.bounds.width * MapCamera.wholeTreeMinimumZoom > pad.width - 2 * padMargin)
        #expect(fit.zoom == 1)
        let clear = (pad.width / 2 - padMargin) / fit.zoom
        for card in layout.cards where card.step <= 1 {
            #expect(card.frame.minX >= fit.center.x - clear && card.frame.maxX <= fit.center.x + clear, "\(card.songID)")
        }
        let saving = try #require(layout.cards.first { $0.songID == "saving" })
        #expect(saving.frame.minX < fit.center.x + (pad.width / 2) / fit.zoom)
    }

    @Test("A tree that fits whole on an 11-inch iPad keeps 48 clear, and a shorter empty side lets it fit whole")
    func defaultMapOnPad() {
        // M0's map, at two steps: M1's four reach Saving Up, too long to fit whole, and the app's empty side
        // is now a node card's size ("Add Before…", m1-screens.md). This keeps `emptyLength` tested.
        let tree = MapTree(graph: MapFixtures.nickGraph, focusID: "chanel", steps: 2, titles: MapFixtures.nickTitles)
        let plain = MapLayout.compute(tree: tree, axis: .horizontal, metrics: .pad)
        var measured = MapMetrics.pad
        // "Nothing before this yet" at 14pt is about 150pt.
        measured.emptyLength = 150
        let sized = MapLayout.compute(tree: tree, axis: .horizontal, metrics: measured)
        let before = MapCamera.fit(plain, visible: pad, margin: padMargin)
        let after = MapCamera.fit(sized, visible: pad, margin: padMargin)
        #expect(sized.bounds.width == plain.bounds.width - 90)
        // With a node card's empty side (1168 long) the whole tree would need 0.76 to keep 48 clear, so Fit
        // frames the focus and step 1 at 1.0; with the shorter one (1078) it fits whole at about 0.82,
        // centred, 48 in from each edge.
        #expect(before.zoom == 1)
        #expect(before.center != plain.bounds.center)
        #expect(after.zoom > 0.81 && after.zoom < 0.83)
        #expect(after.center == sized.bounds.center)
        #expect(sized.bounds.width * after.zoom <= pad.width - 2 * padMargin + 1e-9)
    }

    @Test("The map beside the inspector on an 11-inch iPad: 0.8, focus at 42%, step 1 after on screen")
    func padBesideInspector() throws {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .horizontal, metrics: .pad)
        let visible = MapSize(width: pad.width - 360, height: pad.height)
        let fit = MapCamera.fit(layout, visible: visible, margin: padMargin)
        #expect(fit.zoom == 0.8)
        let ritual = try #require(layout.cards.first { $0.songID == "ritual" })
        #expect(ritual.frame.maxX <= fit.center.x + (visible.width / 2) / fit.zoom)
    }

    @Test("Wasted beside the Mac's inspector: 0.8, the focus centred, both step-1 cards whole")
    func macBesideInspector() throws {
        // A 1280-wide window less the sidebar (221) and the inspector (361), under the toolbar (52).
        let visible = MapSize(width: 698, height: 748)
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .horizontal, metrics: .mac)
        let fit = MapCamera.fit(layout, visible: visible, margin: macMargin)
        #expect(fit.zoom == MapCamera.fitMinimumZoom)
        // Step 1 needs 832 × 0.8 = 666: more than the 602 inside the margins, less than the 698 there is.
        let near = layout.bounds(throughStep: 1)
        #expect(near.width * fit.zoom > visible.width - 2 * macMargin)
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
        var placement = MapCamera.fit(layout, visible: areas[0], margin: phoneMargin)
        for area in areas.dropFirst() {
            placement = MapCamera.reframe(
                .fitted, layout: layout, zoom: placement.zoom, center: placement.center, visible: area, margin: phoneMargin
            )
            // The whole tree is inside the visible area, centred in it.
            #expect(placement.center == layout.bounds.center)
            #expect(layout.bounds.height * placement.zoom <= area.height - 2 * phoneMargin)
        }
        // Four steps show the whole chain, chanel$ to Saving Up (M0's two stopped at Ritual): with the
        // player up it fits at about 0.93, 32 clear of the fade's edges (596 tall in 619 less 64).
        #expect(placement.zoom > 0.92 && placement.zoom <= 1)
        #expect(layout.cards.map(\.songID) == ["chanel", "wasted", "ritual", "saving"])
    }

    @Test("Moved by hand, the camera keeps its middle; after a hop, it puts the focus back")
    func reframeKeeps() {
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("wasted"), axis: .vertical, metrics: .phonePortrait)
        let point = MapPoint(x: 40, y: -120)
        let moved = MapCamera.reframe(.moved, layout: layout, zoom: 1.3, center: point, visible: phone, margin: phoneMargin)
        #expect(moved == MapCamera.Placement(zoom: 1.3, center: point))
        let focused = MapCamera.reframe(.focused, layout: layout, zoom: 1.3, center: point, visible: phone, margin: phoneMargin)
        #expect(focused.zoom == 1.3)
        #expect(focused.center == MapCamera.center(for: layout, zoom: 1.3, visible: phone, margin: phoneMargin))
    }

    @Test("An overflowing horizontal tree puts the focus at 42% of the width, the step after clear of the fade")
    func overflowFortyTwo() {
        let busy = MapFixtures.busy(after: 3, before: 3, fanout: 2)
        let layout = MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", titles: busy.titles), axis: .horizontal, metrics: .pad
        )
        // Step 1 is 864 wide: it doesn't fit in 860 at all.
        let center = MapCamera.center(for: layout, zoom: 1, visible: MapSize(width: 860, height: 700), margin: padMargin)
        // The focus (x 0) sits at 42% of the width: the camera centre is 8% of the width to its right.
        #expect(abs(center.x - 0.08 * 860) < 1e-9)
        // In 820, 42% would leave the step after 44 in from the right edge, in the fade: the focus moves left
        // just enough to keep it 48 in (the step after ends at 128 + 64 + 240 = 432).
        let narrower = MapCamera.center(for: layout, zoom: 1, visible: MapSize(width: 820, height: 700), margin: padMargin)
        #expect(abs(narrower.x + 410 - 432 - padMargin) < 1e-9)
        #expect(narrower.x > 0.08 * 820)
        // In 900 it fits, though not inside the margins: then it's centred, both sides whole.
        let wider = MapCamera.center(for: layout, zoom: 1, visible: MapSize(width: 900, height: 700), margin: padMargin)
        #expect(abs(wider.x) < 1e-9)
    }

    @Test("Saving Up on an 11-inch iPad in portrait: Add Next… clear of the fade, though step 1 overflows")
    func savingUpInPortrait() throws {
        // 834 wide less the floating sidebar (230), under the toolbar (86) and over the home indicator (20).
        let visible = MapSize(width: 604, height: 1104)
        let layout = MapLayout.compute(tree: MapFixtures.nickTree("saving"), axis: .horizontal, metrics: .pad)
        let fit = MapCamera.fit(layout, visible: visible, margin: padMargin)
        // Ritual, Saving Up and the slot need 864 × 0.8 = 691: more than the 604 there is.
        #expect(fit.zoom == MapCamera.fitMinimumZoom)
        #expect(layout.bounds(throughStep: 1).width * fit.zoom > visible.width)
        let clear = (visible.width / 2 - padMargin) / fit.zoom
        let slot = try #require(layout.empties.first { $0.side == .after })
        let focus = try #require(layout.focus)
        #expect(slot.frame.maxX <= fit.center.x + clear + 1e-9)
        #expect(focus.frame.minX >= fit.center.x - clear - 1e-9)
    }

    @Test("Zoom stays within 0.6 to 1.6")
    func zoomRange() {
        #expect(MapCamera.clampedZoom(0.2) == 0.6)
        #expect(MapCamera.clampedZoom(1.2) == 1.2)
        #expect(MapCamera.clampedZoom(3) == 1.6)
    }
}
