import Observation
import StarhopCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The canvas's visible area: its full size (under the bars) and the bars' insets. The camera centres
/// things in the part the bars don't cover.
struct MapViewport: Equatable {
    var size: CGSize = .zero
    var insets = EdgeInsets()

    var isEmpty: Bool { size.width < 1 || size.height < 1 }

    var safeSize: CGSize {
        CGSize(
            width: max(1, size.width - insets.leading - insets.trailing),
            height: max(1, size.height - insets.top - insets.bottom)
        )
    }

    /// The middle of the uncovered area, in the canvas's coordinates.
    var safeCenter: CGPoint {
        CGPoint(x: insets.leading + safeSize.width / 2, y: insets.top + safeSize.height / 2)
    }
}

/// How the layout sits in the scroll content: where the layout's origin (the focus centre) lands, and the
/// content's size. The content is the layout's bounds plus room all round, so any point, the focus
/// included, can come to the middle of the visible area.
struct MapContent: Equatable {
    var origin: CGPoint
    var size: CGSize
}

/// A frozen copy of the map's tree (lines, cards, "N more" and the empty sides) as it was on screen, drawn
/// over the canvas while it fades, so a jump or a Reduce Motion refocus crossfades from the old tree to the
/// new one with no empty sky between. The stars aren't in it: they stay where they are on screen.
struct MapGhost: Identifiable {
    let id: Int
    let layout: MapLayout
    let content: MapContent
    /// The scroll offset it was seen at.
    let offset: CGPoint
    let undrawn: Set<String>
    /// How long it takes to fade out, from when it's first drawn.
    let fade: Double
}

/// One window's map: what's in focus, the zoom, and every change that moves the map, each made in one
/// transaction so the cards, the lines, the sky and the camera move together (docs/design/m0-screens.md,
/// Map and "What makes it magical").
///
/// Coordinates: the layout is centred on the focus; the scroll content places the layout's origin at
/// `content(for:).origin`, and the camera is the scroll offset. A camera centre is a layout point that
/// sits in the middle of the visible area.
@Observable @MainActor
final class MapModel {
    // MARK: Inputs, set by the screen

    var graph = TransitionGraph([])
    /// Display titles, the siblings' sort key.
    var titles: [String: String] = [:]
    var show: MapTree.Show = .both
    let device: MapDevice
    var viewport = MapViewport()
    var accessibilitySize = false

    // MARK: State

    /// The song the canvas draws in the middle. It follows `AppModel.focusID`, a moment later, through
    /// `refocus(to:)`, so every change of focus animates.
    private(set) var focusID: String?
    /// The committed zoom: it's in the layout's metrics, so type is drawn at size and stays sharp.
    private(set) var zoom: Double = 1
    /// A pinch in progress, as a scale effect over the committed zoom.
    var liveScale: CGFloat = 1
    var liveAnchor: UnitPoint = .center
    /// Parents whose "N more" was tapped.
    private(set) var expanded: Set<String> = []
    /// A tapped repeat card claims its song's identity for the hop.
    private(set) var claim: String?
    /// Lines waiting to draw on after a hop.
    private(set) var undrawn: Set<String> = []
    /// The card the keyboard ring is on.
    var ring: String?
    /// The line under the pointer.
    var hoveredEdge: String?
    /// During a hop: how far a card glued to the sky moves in the content, so leavers and arrivals travel
    /// with it rather than with the camera.
    private(set) var hopShift: CGSize = .zero
    /// Extra content while a transaction runs, so the old scroll offset stays valid.
    private(set) var extraContent: CGSize = .zero
    /// The focus's place in the sky, in zoom-1 points: the stars are fixed there, so a hop moves through
    /// them.
    private(set) var world: CGPoint = .zero
    /// The tree's opacity (not the stars'): after a jump or a Reduce Motion refocus the new tree fades in
    /// from 0 while the ghost of the old one fades out.
    private(set) var treeOpacity: Double = 1
    /// The old tree during a jump or a Reduce Motion refocus.
    private(set) var ghost: MapGhost?
    var position = ScrollPosition()
    /// The scroll offset as the scroll view reports it.
    private(set) var liveOffset: CGPoint = .zero
    private(set) var isPlaced = false
    /// What the camera keeps when the visible area changes (`MapCamera.Framing`): fitted until the map is
    /// moved by hand or refocused.
    private(set) var framing: MapCamera.Framing = .fitted

    /// A placement made without animation, until the scroll view reports it has got there. A scroll view
    /// that has only just appeared can drop part of the first position it's given (it did on iPhone,
    /// leaving the default focus low on the screen), so it's given again.
    @ObservationIgnored private var placementTarget: CGPoint?
    @ObservationIgnored private var placementTries = 0
    /// Where a scroll view made now should start: the last placement, or the camera a Reduce Motion
    /// refocus asked for (`startAnchor(in:)`).
    @ObservationIgnored private var startOffset: CGPoint = .zero

    /// A tapped card, waiting for the focus to follow it.
    @ObservationIgnored private var pendingTap: MapLayout.Card?
    /// Counts refocuses, so a step scheduled for one (a trace, a reveal, a ghost leaving) is dropped once
    /// another has started.
    @ObservationIgnored private var hopSerial = 0
    /// Lines a hero title takes, by title (`MapTextFit`).
    @ObservationIgnored private var heroLines: [String: Int] = [:]
    /// The empty side's text, measured once (`MapTextFit`).
    @ObservationIgnored private lazy var emptyTextLength: Double = MapTextFit.emptySideLength()

    init(device: MapDevice) {
        self.device = device
    }

    // MARK: - Layout

    var axis: MapAxis { MapAxis.forCanvasWidth(viewport.size.width) }
    var baseMetrics: MapMetrics { MapMetrics.standard(device: device, axis: axis) }
    /// A node card's artist line and tempo: 13pt on the iPad, where the map is usually drawn at 0.8 to 0.9
    /// on a mostly empty sky (gate round 2); 12 elsewhere.
    var nodeDetailSize: CGFloat { device == .pad && axis == .horizontal ? 13 : 12 }

    /// The table's sizes for a map around `focus`: the hero card as tall as the focus's title needs, and
    /// left to right, an empty side's slot only as long as its text, so a small tree fits bigger.
    private func metrics(focus: String) -> MapMetrics {
        var m = baseMetrics
        if m.focusStyle == .hero {
            let title = titles[focus] ?? ""
            let lines = heroLines[title] ?? {
                let n = MapTextFit.heroTitleLines(title, width: m.focusSize.width - 20)
                heroLines[title] = n
                return n
            }()
            m = m.withHeroTitle(lines: lines)
        }
        if axis == .horizontal { m.emptyLength = emptyTextLength }
        return m
    }
    /// 16 on iPhone, 20 on iPad and the Mac.
    var margin: Double { device == .phone ? 16 : 20 }
    var maximumFitZoom: Double { accessibilitySize ? MapCamera.accessibilityZoom : MapCamera.fitMaximumZoom }

    func layout(
        focus: String, zoom: Double, expanded: Set<String>, claim: String?, show: MapTree.Show? = nil
    ) -> MapLayout {
        let metrics = metrics(focus: focus)
        let tree = MapTree(
            graph: graph, focusID: focus, steps: metrics.steps, show: show ?? self.show, titles: titles,
            expanded: expanded, claim: claim
        )
        return MapLayout.compute(tree: tree, axis: axis, metrics: zoom == 1 ? metrics : metrics.scaled(zoom))
    }

    /// What the canvas draws now.
    var current: MapLayout? {
        focusID.map { layout(focus: $0, zoom: zoom, expanded: expanded, claim: claim) }
    }

    func content(for layout: MapLayout) -> MapContent {
        let b = layout.bounds
        let c = viewport.safeCenter
        let size = CGSize(
            width: max(b.width + viewport.size.width, extraContent.width),
            height: max(b.height + viewport.size.height, extraContent.height)
        )
        return MapContent(origin: CGPoint(x: c.x - b.minX, y: c.y - b.minY), size: size)
    }

    /// The scroll offset that puts the (zoomed) layout point `center` in the middle of the visible area.
    func scrollOffset(centering center: MapPoint, in layout: MapLayout) -> CGPoint {
        CGPoint(x: center.x - layout.bounds.minX, y: center.y - layout.bounds.minY)
    }

    /// The zoom-1 layout point in the middle of the visible area now.
    private var currentCenter: MapPoint? {
        guard let layout = current else { return nil }
        let origin = content(for: layout).origin
        let c = viewport.safeCenter
        return MapPoint(
            x: (liveOffset.x + c.x - origin.x) / zoom,
            y: (liveOffset.y + c.y - origin.y) / zoom
        )
    }

    private func fitPlacement(focus: String, show: MapTree.Show? = nil) -> MapCamera.Placement {
        let one = layout(focus: focus, zoom: 1, expanded: expanded, claim: nil, show: show)
        if accessibilitySize && !isPlaced {
            let zoom = MapCamera.accessibilityZoom
            return MapCamera.Placement(zoom: zoom, center: MapCamera.center(for: one, zoom: zoom, visible: mapSize(viewport.safeSize), margin: margin))
        }
        return MapCamera.fit(one, visible: mapSize(viewport.safeSize), margin: margin, maximumZoom: maximumFitZoom)
    }

    private func mapSize(_ size: CGSize) -> MapSize {
        MapSize(width: size.width, height: size.height)
    }

    // MARK: - Placing

    /// The first look, or after the window changes shape enough to turn the axis: Fit, without animation.
    func place(focus: String?) {
        guard let focus, !viewport.isEmpty else { return }
        focusID = focus
        expanded = []
        claim = nil
        undrawn = []
        hopShift = .zero
        extraContent = .zero
        hopSerial += 1
        ghost = nil
        treeOpacity = 1
        let placement = fitPlacement(focus: focus)
        zoom = placement.zoom
        let layout = layout(focus: focus, zoom: zoom, expanded: [], claim: nil)
        framing = .fitted
        settle(at: scrollOffset(centering: placement.center.scaled(zoom), in: layout))
        isPlaced = true
    }

    /// The canvas changed size or its bars moved (they settle just after launch; the player comes and
    /// goes; the inspector opens): place it all again if the axis turned; otherwise fit again if nothing
    /// has moved the map since it was fitted, put the focus back after a hop, or keep the middle where
    /// it was once it's been moved by hand.
    func viewportChanged(from old: MapViewport, focus: String?) {
        guard !viewport.isEmpty else { return }
        guard isPlaced, !old.isEmpty, MapAxis.forCanvasWidth(old.size.width) == axis else {
            place(focus: focus ?? focusID)
            return
        }
        guard let focus = focusID, let layout = current else { return }
        // The zoom-1 layout point that was in the middle, from the old viewport's geometry.
        let center = MapPoint(x: (liveOffset.x + layout.bounds.minX) / zoom, y: (liveOffset.y + layout.bounds.minY) / zoom)
        reframe(focus: focus, center: center)
    }

    /// The library's transitions or titles, from the screen. When they change under a placed map (an
    /// import, an edit), a fitted map fits again; otherwise the focus keeps its place on screen.
    func setLibrary(graph: TransitionGraph, titles: [String: String]) {
        let oldOrigin = current.map { content(for: $0).origin }
        self.graph = graph
        self.titles = titles
        guard isPlaced, let oldOrigin, let focus = focusID, let new = current else { return }
        guard framing == .moved else {
            reframe(focus: focus, center: .zero)
            return
        }
        let newOrigin = content(for: new).origin
        let offset = clampedOffset(
            CGPoint(x: liveOffset.x + newOrigin.x - oldOrigin.x, y: liveOffset.y + newOrigin.y - oldOrigin.y), in: new
        )
        withoutAnimation { position.scrollTo(point: offset) }
    }

    /// The camera for the current framing in the current viewport, without animation.
    private func reframe(focus: String, center: MapPoint) {
        let one = layout(focus: focus, zoom: 1, expanded: expanded, claim: claim)
        let placement = MapCamera.reframe(
            framing, layout: one, zoom: zoom, center: center, visible: mapSize(viewport.safeSize), margin: margin,
            maximumZoom: maximumFitZoom
        )
        let new = layout(focus: focus, zoom: placement.zoom, expanded: expanded, claim: claim)
        let offset = scrollOffset(centering: placement.center.scaled(placement.zoom), in: new)
        withoutAnimation { zoom = placement.zoom }
        settle(at: framing == .moved ? clampedOffset(offset, in: new) : offset)
    }

    /// Scrolls there at once, and again if the scroll view doesn't get there (`placementTarget`).
    private func settle(at offset: CGPoint) {
        startOffset = offset
        placementTarget = offset
        placementTries = 0
        withoutAnimation { position.scrollTo(point: offset) }
    }

    /// The scroll view's offset, as it reports it.
    func scrollReported(_ offset: CGPoint) {
        liveOffset = offset
        guard let target = placementTarget else { return }
        guard abs(offset.x - target.x) > 1 || abs(offset.y - target.y) > 1, placementTries < 3 else {
            placementTarget = nil
            return
        }
        placementTries += 1
        DispatchQueue.main.async { [self] in
            guard let target = placementTarget else { return }
            withoutAnimation { position.scrollTo(point: target) }
        }
    }

    /// Where a scroll view that's made now starts, as a point of its scrollable range (the content is
    /// the layout's bounds plus one viewport, so the range is the bounds), so a fresh canvas fades in where
    /// it should be rather than at the top left.
    func startAnchor(in layout: MapLayout) -> UnitPoint {
        let b = layout.bounds
        return UnitPoint(
            x: b.width > 0 ? min(max(startOffset.x / b.width, 0), 1) : 0.5,
            y: b.height > 0 ? min(max(startOffset.y / b.height, 0), 1) : 0.5
        )
    }

    /// A finger or the trackpad has started moving the map: from now on the camera keeps what's in the
    /// middle.
    func userMoved() {
        placementTarget = nil
        framing = .moved
    }

    // MARK: - Refocus: the hop

    /// A card was tapped (or Return pressed on the ringed card): it takes the focus.
    func tap(_ card: MapLayout.Card, app: AppModel) {
        guard !card.isFocus else {
            app.showSong(card.songID)
            return
        }
        pendingTap = card
        app.focus(on: card.songID)
    }

    /// When a neighbour hop's new lines start to draw on, after the tap: as the cards land (gate round 3:
    /// from the spring's completion they started at about 850ms, with the new map sitting lineless for
    /// almost half a second).
    private static let traceDelay: Double = 0.38
    /// A jump: how long the old tree takes to fade out, when the new one starts to fade in (so the two
    /// overlap briefly at low opacity, and the sky is never empty), and how long that takes.
    private static let jumpFadeOut: Double = 0.12
    private static let jumpFadeInStart: Double = 0.06
    private static let jumpFadeIn: Double = 0.24
    /// From the new tree starting in to its first lines drawing on.
    private static let jumpTraceDelay: Double = 0.14
    /// Reduce Motion: the old tree out, the new one in, overlapping by 60ms.
    private static let fadeOut: Double = 0.15
    private static let fadeInStart: Double = 0.09
    private static let fadeIn: Double = 0.2

    /// The window's focus moved (a tapped card, back or forward, Go to Song, Show on Map): hop to it.
    ///
    /// To a song on the map now, the hop morphs. First, without animation, a tapped repeat claims its
    /// song's identity and every card learns how far the sky will move, so leavers can travel with it.
    /// Then, a moment later and in one transaction: the new layout, the camera, and the sky. The tapped
    /// card and its art grow into the focus card, the old focus shrinks into its slot, cards that stay
    /// glide, leavers fade and shrink to 96%, new cards fade in. As they land, 0.4s after the tap, the new
    /// lines draw on, step 1 then step 2.
    ///
    /// To a song that isn't on the map (a jump: Go to Song, back or forward), see `jump`. With Reduce Motion
    /// every refocus is a crossfade, the same way.
    func refocus(to id: String?, reduceMotion: Bool) {
        guard let id, isPlaced, let oldFocus = focusID, let old = current else {
            place(focus: id)
            return
        }
        guard id != oldFocus else { return }
        let tapped = pendingTap.flatMap { $0.songID == id ? $0 : nil }
        pendingTap = nil
        let hopCard = tapped ?? old.cards.first { $0.id == id } ?? old.cards.first { $0.songID == id }

        let newOne = layout(focus: id, zoom: 1, expanded: [], claim: nil)
        let new = layout(focus: id, zoom: zoom, expanded: [], claim: nil)
        let camera = MapCamera.center(for: newOne, zoom: zoom, visible: mapSize(viewport.safeSize), margin: margin)
        let offset = scrollOffset(centering: camera.scaled(zoom), in: new)

        placementTarget = nil
        framing = .focused
        hopSerial += 1
        let serial = hopSerial
        guard let hopCard, !reduceMotion else {
            // A moment later, as for a hop: changed inside the update that saw the focus move, the scroll
            // view and its position fed each other without end.
            DispatchQueue.main.async { [self] in
                guard hopSerial == serial else { return }
                jump(to: id, from: old, to: new, offset: offset, serial: serial, reduceMotion: reduceMotion)
            }
            return
        }

        // Where the new focus sat (zoomed), and how far a card glued to the sky moves in the content.
        let p = CGPoint(x: hopCard.frame.midX, y: hopCard.frame.midY)
        let oldOrigin = content(for: old).origin
        let newOrigin = CGPoint(x: viewport.safeCenter.x - new.bounds.minX, y: viewport.safeCenter.y - new.bounds.minY)
        let shift = CGSize(width: newOrigin.x - oldOrigin.x - p.x, height: newOrigin.y - oldOrigin.y - p.y)
        let newEdges = Set(new.edges.map(\.id)).subtracting(old.edges.map(\.id))

        withoutAnimation {
            if let tapped, tapped.id != tapped.songID { claim = tapped.key }
            hopShift = shift
            extraContent = CGSize(width: liveOffset.x + viewport.size.width, height: liveOffset.y + viewport.size.height)
            // A jump or a Reduce Motion fade still under way ends here: the whole tree shows.
            treeOpacity = 1
            ghost = nil
        }
        DispatchQueue.main.async { [self] in
            guard hopSerial == serial else { return }
            withAnimation(Motion.refocus.animation(reduceMotion: false)) {
                setFocus(id)
                world.x += p.x / zoom
                world.y += p.y / zoom
                undrawn = newEdges
                position.scrollTo(point: offset)
            } completion: { [self] in
                guard hopSerial == serial else { return }
                withoutAnimation {
                    hopShift = .zero
                    extraContent = .zero
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.traceDelay) { [self] in
                guard hopSerial == serial else { return }
                trace(newEdges, in: new)
            }
        }
    }

    /// A refocus that doesn't morph. Cards the two trees share would fly across the screen over the
    /// arriving ones (gate round 3: a jump across the library was a pile-up), so nothing travels.
    ///
    /// At once and without animation, a ghost of the old tree takes its place on screen (`MapGhost`), and
    /// under it the focus and the camera change, with the stars moved so they keep their place on screen,
    /// and the new tree is drawn at 0 (so the work of drawing it is done while the old map still shows).
    /// Then the ghost fades out in 120ms while the new tree fades in over 240ms, starting 60ms in; then its
    /// lines draw on, step 1 then step 2, so the map opens outward from the focus. (The tree fades in as one
    /// layer: fading each step's cards in on its own made every card draw itself again for each step.)
    ///
    /// With Reduce Motion: a crossfade, the ghost out in 0.15s and the whole new tree in over 0.2s,
    /// overlapping by 60ms, so the sky never shows empty (gate round 3: a fade through it blinked). No card
    /// moves, no line traces.
    private func jump(to id: String, from old: MapLayout, to new: MapLayout, offset: CGPoint, serial: Int, reduceMotion: Bool) {
        let oldContent = content(for: old)
        let newOrigin = CGPoint(x: viewport.safeCenter.x - new.bounds.minX, y: viewport.safeCenter.y - new.bounds.minY)
        // A star is drawn at (its sky point − world) × zoom + the content's origin − the camera.
        let starShift = CGPoint(
            x: (newOrigin.x - offset.x - oldContent.origin.x + liveOffset.x) / zoom,
            y: (newOrigin.y - offset.y - oldContent.origin.y + liveOffset.y) / zoom
        )
        let edges = Set(new.edges.map(\.id))
        withoutAnimation {
            ghost = MapGhost(
                id: serial, layout: old, content: oldContent, offset: liveOffset, undrawn: undrawn,
                fade: reduceMotion ? Self.fadeOut : Self.jumpFadeOut
            )
            setFocus(id)
            world.x += starShift.x
            world.y += starShift.y
            hopShift = .zero
            extraContent = .zero
            treeOpacity = 0
            undrawn = reduceMotion ? [] : edges
        }
        settle(at: offset)
        // The ghost fades itself from when it's first drawn (MapGhostView), and goes once it has.
        DispatchQueue.main.async { [self] in
            open(serial, reduceMotion: reduceMotion, new: new, edges: edges)
        }
    }

    /// A jump's second half, from the frame after the swap: the new tree fades in (and, at full motion, its
    /// lines then draw on), and the ghost goes once it has faded.
    private func open(_ serial: Int, reduceMotion: Bool, new: MapLayout, edges: Set<String>) {
        guard let ghost, ghost.id == serial else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + ghost.fade + 0.05) { [self] in
            if self.ghost?.id == serial { self.ghost = nil }
        }
        guard hopSerial == serial else { return }
        let start = reduceMotion ? Self.fadeInStart : Self.jumpFadeInStart
        DispatchQueue.main.asyncAfter(deadline: .now() + start) { [self] in
            guard hopSerial == serial else { return }
            withAnimation(.easeOut(duration: reduceMotion ? Self.fadeIn : Self.jumpFadeIn)) { treeOpacity = 1 }
            guard !reduceMotion else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.jumpTraceDelay) { [self] in
                guard hopSerial == serial else { return }
                trace(edges, in: new)
            }
        }
    }

    private func setFocus(_ id: String) {
        focusID = id
        expanded = []
        claim = nil
        if ring != nil { ring = id }
        hoveredEdge = nil
    }

    /// Lines trace on: step 1, then step 2 50ms later (`Motion.drawOn`).
    private func trace(_ ids: Set<String>, in layout: MapLayout) {
        guard !ids.isEmpty else { return }
        for step in 1...max(1, layout.metrics.steps) {
            let batch = Set(layout.edges.filter { $0.step == step && ids.contains($0.id) }.map(\.id))
            guard !batch.isEmpty else { continue }
            withAnimation(Motion.drawOn(step: step - 1, reduceMotion: false)) {
                undrawn.subtract(batch)
            }
        }
        // Anything left (a line that moved steps) draws with the last step.
        if !undrawn.isEmpty {
            withAnimation(Motion.drawOn(step: 1, reduceMotion: false)) { undrawn.removeAll() }
        }
    }

    // MARK: - Fit, zoom and expand

    /// Fit (toolbar, ⌘0, double tap on the sky).
    func fit(animated: Bool) {
        guard let focus = focusID, !viewport.isEmpty else { return }
        let placement = fitPlacement(focus: focus)
        apply(zoom: placement.zoom, center: placement.center, animation: animated ? Motion.standard.current : nil)
        framing = .fitted
    }

    /// "Show Map" after an import: fit, then draw every line on.
    func reveal(reduceMotion: Bool) {
        guard let focus = focusID else { return }
        fit(animated: false)
        guard !reduceMotion else { return }
        let layout = layout(focus: focus, zoom: zoom, expanded: expanded, claim: nil)
        let ids = Set(layout.edges.map(\.id))
        withoutAnimation { undrawn = ids }
        DispatchQueue.main.async { [self] in trace(ids, in: layout) }
    }

    /// ⌘+ and ⌘−: zoom about the middle of the visible area.
    func zoom(by factor: Double) {
        guard let center = currentCenter else { return }
        let target = MapCamera.clampedZoom(zoom * factor)
        guard target != zoom else { return }
        apply(zoom: target, center: center, animation: Motion.standard.current)
        framing = .moved
    }

    private func apply(zoom target: Double, center: MapPoint, animation: Animation?) {
        guard let focus = focusID else { return }
        let new = layout(focus: focus, zoom: target, expanded: expanded, claim: nil)
        let offset = clampedOffset(scrollOffset(centering: center.scaled(target), in: new), in: new)
        placementTarget = nil
        guard let animation else {
            withoutAnimation { zoom = target }
            settle(at: offset)
            return
        }
        withoutAnimation {
            extraContent = CGSize(width: liveOffset.x + viewport.size.width, height: liveOffset.y + viewport.size.height)
        }
        withAnimation(animation) {
            zoom = target
            position.scrollTo(point: offset)
        } completion: { [self] in
            withoutAnimation { extraContent = .zero }
        }
    }

    /// A pinch in progress.
    func pinchChanged(magnification: CGFloat, anchor: UnitPoint) {
        let target = MapCamera.clampedZoom(zoom * magnification)
        liveScale = target / zoom
        liveAnchor = anchor
    }

    /// The pinch ended: the zoom goes into the layout so type is sharp again, with the point under the
    /// fingers kept where it is.
    func pinchEnded() {
        guard let focus = focusID, let old = current else { return }
        let target = MapCamera.clampedZoom(zoom * liveScale)
        let oldContent = content(for: old)
        let anchor = CGPoint(x: liveAnchor.x * oldContent.size.width, y: liveAnchor.y * oldContent.size.height)
        let point = MapPoint(x: (anchor.x - oldContent.origin.x) / zoom, y: (anchor.y - oldContent.origin.y) / zoom)
        let new = layout(focus: focus, zoom: target, expanded: expanded, claim: nil)
        let newOrigin = CGPoint(x: viewport.safeCenter.x - new.bounds.minX, y: viewport.safeCenter.y - new.bounds.minY)
        let moved = CGPoint(x: point.x * target + newOrigin.x, y: point.y * target + newOrigin.y)
        let offset = clampedOffset(
            CGPoint(x: moved.x - anchor.x + liveOffset.x, y: moved.y - anchor.y + liveOffset.y), in: new
        )
        userMoved()
        withoutAnimation {
            zoom = target
            liveScale = 1
            position.scrollTo(point: offset)
        }
    }

    /// "N more" expands in place; the focus stays where it is on screen.
    func expand(_ parentKey: String) {
        guard let focus = focusID else { return }
        let next = expanded.union([parentKey])
        let new = layout(focus: focus, zoom: zoom, expanded: next, claim: nil)
        userMoved()
        keepFocusOnScreen(in: new, animation: Motion.standard.current) {
            self.expanded = next
        }
    }

    /// The Show picker: the new tree, fitted, in one transaction.
    func setShow(_ newValue: MapTree.Show, animated: Bool) {
        guard newValue != show else { return }
        guard animated, isPlaced, let focus = focusID else {
            show = newValue
            if isPlaced { fit(animated: false) }
            return
        }
        let placement = fitPlacement(focus: focus, show: newValue)
        let new = layout(focus: focus, zoom: placement.zoom, expanded: expanded, claim: nil, show: newValue)
        let offset = clampedOffset(scrollOffset(centering: placement.center.scaled(placement.zoom), in: new), in: new)
        withoutAnimation {
            extraContent = CGSize(width: liveOffset.x + viewport.size.width, height: liveOffset.y + viewport.size.height)
        }
        placementTarget = nil
        framing = .fitted
        withAnimation(Motion.standard.current) {
            show = newValue
            zoom = placement.zoom
            position.scrollTo(point: offset)
        } completion: { [self] in
            withoutAnimation { extraContent = .zero }
        }
    }

    /// Moves the camera so the focus keeps its place on screen when the layout's bounds change.
    private func keepFocusOnScreen(in new: MapLayout, animation: Animation?, change: () -> Void = {}) {
        guard let old = current else { return change() }
        let oldOrigin = content(for: old).origin
        let newOrigin = CGPoint(x: viewport.safeCenter.x - new.bounds.minX, y: viewport.safeCenter.y - new.bounds.minY)
        let offset = clampedOffset(
            CGPoint(x: liveOffset.x + newOrigin.x - oldOrigin.x, y: liveOffset.y + newOrigin.y - oldOrigin.y), in: new
        )
        guard let animation else {
            withoutAnimation {
                change()
                position.scrollTo(point: offset)
            }
            return
        }
        withoutAnimation {
            extraContent = CGSize(width: liveOffset.x + viewport.size.width, height: liveOffset.y + viewport.size.height)
        }
        withAnimation(animation) {
            change()
            position.scrollTo(point: offset)
        } completion: { [self] in
            withoutAnimation { extraContent = .zero }
        }
    }

    private func clampedOffset(_ offset: CGPoint, in layout: MapLayout) -> CGPoint {
        CGPoint(
            x: min(max(offset.x, 0), layout.bounds.width),
            y: min(max(offset.y, 0), layout.bounds.height)
        )
    }

    // MARK: - Keyboard ring

    enum Direction {
        case up, down, left, right
    }

    /// Moves the ring to the nearest card that way, by position. The first press starts from the focus.
    func moveRing(_ direction: Direction) {
        guard let layout = current, let focus = layout.focus else { return }
        guard let from = ring.flatMap(layout.card(id:)) else {
            ring = nearest(from: focus, direction, in: layout)?.id ?? focus.id
            return
        }
        if let next = nearest(from: from, direction, in: layout) {
            ring = next.id
            reveal(next, in: layout)
        }
    }

    private func nearest(from card: MapLayout.Card, _ direction: Direction, in layout: MapLayout) -> MapLayout.Card? {
        let c = card.frame.center
        var best: (MapLayout.Card, Double)?
        for other in layout.cards where other.id != card.id {
            let o = other.frame.center
            let dx = o.x - c.x, dy = o.y - c.y
            let (along, across): (Double, Double) = switch direction {
            case .up: (-dy, abs(dx))
            case .down: (dy, abs(dx))
            case .left: (-dx, abs(dy))
            case .right: (dx, abs(dy))
            }
            guard along > 1 else { continue }
            // Prefer what's straight ahead: sideways distance counts double.
            let score = along + 2 * across
            if best == nil || score < best!.1 { best = (other, score) }
        }
        return best?.0
    }

    /// Scrolls just enough to bring a ringed card into view.
    private func reveal(_ card: MapLayout.Card, in layout: MapLayout) {
        let origin = content(for: layout).origin
        let frame = CGRect(x: card.frame.minX + origin.x, y: card.frame.minY + origin.y, width: card.frame.width, height: card.frame.height)
            .insetBy(dx: -margin, dy: -margin)
        let insets = viewport.insets
        let visible = CGRect(
            x: liveOffset.x + insets.leading, y: liveOffset.y + insets.top,
            width: viewport.safeSize.width, height: viewport.safeSize.height
        )
        guard !visible.contains(frame) else { return }
        var offset = liveOffset
        if frame.minX < visible.minX { offset.x -= visible.minX - frame.minX }
        if frame.maxX > visible.maxX { offset.x += frame.maxX - visible.maxX }
        if frame.minY < visible.minY { offset.y -= visible.minY - frame.minY }
        if frame.maxY > visible.maxY { offset.y += frame.maxY - visible.maxY }
        userMoved()
        withAnimation(Motion.standard.current) { position.scrollTo(point: offset) }
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}

/// Text the map's layout needs measured before it draws: whether the hero card's title takes one line or
/// two, and how long the empty side's text is. At the card's fixed sizes (zoom 1), the same fonts the cards
/// use.
@MainActor
enum MapTextFit {
    /// Lines (1 or 2) the hero card's 17pt semibold title takes in `width`.
    static func heroTitleLines(_ title: String, width: Double) -> Int {
        guard !title.isEmpty else { return 1 }
        let font = PlatformFont.systemFont(ofSize: 17, weight: .semibold)
        let one = height("A", font: font, width: .greatestFiniteMagnitude)
        let all = height(title, font: font, width: width)
        return all > one * 1.5 ? 2 : 1
    }

    /// The longest of the empty side's three texts at 14pt, plus 8, so "Nothing before this yet" gets a slot
    /// of its own length.
    static func emptySideLength() -> Double {
        let font = PlatformFont.systemFont(ofSize: 14, weight: .regular)
        let texts = [
            String(localized: .mapSideNothingBefore), String(localized: .mapSideNothingAfter),
            String(localized: .mapSideNothingSaved),
        ]
        let widest = texts.map { width($0, font: font) }.max() ?? 0
        return (widest + 8).rounded(.up)
    }

    private static func height(_ text: String, font: PlatformFont, width: Double) -> Double {
        NSAttributedString(string: text, attributes: [.font: font])
            .boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil)
            .height
    }

    private static func width(_ text: String, font: PlatformFont) -> Double {
        NSAttributedString(string: text, attributes: [.font: font])
            .boundingRect(with: CGSize(width: Double.greatestFiniteMagnitude, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil)
            .width
    }
}

#if canImport(UIKit)
private typealias PlatformFont = UIFont
#else
private typealias PlatformFont = NSFont
#endif
