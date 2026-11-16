import Foundation
import Testing
@testable import StarhopCore

@Suite("MapCamera: Fit and the camera")
struct MapCameraTests {
    /// The iPhone 17 Pro's map area: 402 wide, 874 tall less the status and navigation bars (116) and the
    /// tab bar (83).
    private let phone = MapSize(width: 402, height: 675)
    private let mac = MapSize(width: 1040, height: 748)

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

    @Test("A busy map that needs under 0.8 to fit fits the focus and step 1 instead")
    func busyFitsNear() {
        let busy = MapFixtures.busy(after: 3, before: 3, fanout: 0)
        let layout = MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", titles: busy.titles), axis: .vertical, metrics: .phonePortrait
        )
        let fit = MapCamera.fit(layout, visible: phone, margin: 16)
        let near = layout.bounds(throughStep: 1)
        // Three step-1 cards across: 3 × 176 + 2 × 12 = 552.
        #expect(near.width == 552)
        #expect(abs(fit.zoom - 370.0 / 552) < 1e-9)
        #expect(fit.zoom >= MapCamera.zoomRange.lowerBound)
        // The focus and step 1 are all on screen.
        let halfWidth = (phone.width / 2 - 16) / fit.zoom
        #expect(near.minX >= fit.center.x - halfWidth - 1e-9 && near.maxX <= fit.center.x + halfWidth + 1e-9)
    }

    @Test("An overflowing horizontal tree puts the focus at 42% of the width")
    func overflowFortyTwo() {
        let busy = MapFixtures.busy(after: 3, before: 3, fanout: 2)
        let layout = MapLayout.compute(
            tree: MapTree(graph: busy.graph, focusID: "f", titles: busy.titles), axis: .horizontal, metrics: .pad
        )
        let visible = MapSize(width: 900, height: 700)
        let center = MapCamera.center(for: layout, zoom: 1, visible: visible, margin: 20)
        // The focus (x 0) sits at 42% of the width: the camera centre is 8% of the width to its right.
        #expect(abs(center.x - 0.08 * 900) < 1e-9)
    }

    @Test("Zoom stays within 0.6 to 1.6")
    func zoomRange() {
        #expect(MapCamera.clampedZoom(0.2) == 0.6)
        #expect(MapCamera.clampedZoom(1.2) == 1.2)
        #expect(MapCamera.clampedZoom(3) == 1.6)
    }
}
