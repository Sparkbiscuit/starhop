import Observation
import os
import StarhopCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The old chart, frozen where it was on screen, fading out over the new one when Show changes or the
/// library does (docs/design/m1-network.md, Show): drawn outside the scroll view, so nothing in it moves.
struct NetworkGhost: Identifiable {
    let id: Int
    let layout: NetworkLayout
    let zoom: Double
    let content: MapContent
    /// The scroll offset it was seen at.
    let offset: CGPoint
    /// Its labels as they were.
    let labels: [String: NetworkLabels.Side]
}

/// One window's Network (docs/design/m1-network.md): the chart (`NetworkLayout`, computed once per
/// library and Show, then cached), the camera, and what's ringed, hovered and pressed.
///
/// The camera works as the tree's does (`MapModel`), on the same ledger (`MapScrollRequests`), so the
/// freeze can't come back: the canvas's `ScrollPosition` is the camera's latest request; what the scroll
/// view writes back is kept only when the user moved it; the same point is never asked for twice while it's
/// owed, and a second point waits for the next turn of the main queue; nothing is sent while the Network is
/// off screen (it's held, and asked for again when it's back); and placements the visible area causes go
/// out on a turn of their own, never inside the update that changed it.
///
/// Coordinates: a star's layout point times the zoom, plus the content's origin, is its place in the
/// scroll content; the camera is the scroll offset. A camera centre is a layout point (zoom 1) in the
/// middle of the visible area.
@Observable @MainActor
final class NetworkModel {
    // MARK: Inputs, set by the screen

    let device: MapDevice
    var viewport = MapViewport()
    var accessibilitySize = false

    // MARK: The chart

    /// Linked Songs or All Songs.
    private(set) var show: NetworkShow = .linked
    /// The chart as drawn: turned for a tall canvas (`NetworkLayout.oriented`). Nil until it's computed.
    private(set) var layout: NetworkLayout?
    /// The library's transitions by ID, as they are now: a cached chart's lines are styled from these, so a
    /// new rating or status shows without laying the chart out again.
    private(set) var transitions: [String: StarhopCore.Transition] = [:]
    /// Display titles, for the reading order and the labels' measure.
    @ObservationIgnored private(set) var titles: [String: String] = [:]
    /// The chart as computed, before it's turned.
    @ObservationIgnored private var computed: NetworkLayout?
    @ObservationIgnored private var computedKey: LayoutKey?
    @ObservationIgnored private var wantedKey: LayoutKey?
    @ObservationIgnored private var songIDs: [String] = []
    @ObservationIgnored private var allTransitions: [StarhopCore.Transition] = []
    /// The stars' reading order for VoiceOver (`NetworkOrder`), as each star's rank.
    private(set) var readingRank: [String: Int] = [:]

    // MARK: State

    private(set) var zoom: Double = 1
    /// A pinch in progress, as a scale effect over the committed zoom.
    var liveScale: CGFloat = 1
    var liveAnchor: UnitPoint = .center
    /// The named stars and the side of each one's label (`NetworkLabels`), placed in screen space for the
    /// committed zoom: again when a zoom is committed or the pinned stars change, not during a pinch.
    private(set) var labels: [String: NetworkLabels.Side] = [:]
    /// The ringed, playing and hovered stars, in that order: their labels are placed first and always show.
    @ObservationIgnored private var labelPins: [String] = []
    /// The labels' point size (11, growing with Dynamic Type to 15), as the canvas draws them.
    @ObservationIgnored private var labelFontSize: CGFloat = 11
    /// Labels measured in that size, by title.
    @ObservationIgnored private var labelSizes: [String: MapSize] = [:]
    /// The chart's opacity (stars, lines and labels; not the sky): 0 while a new chart waits to fade in.
    private(set) var chartOpacity: Double = 1
    /// The old chart, fading out.
    private(set) var ghost: NetworkGhost?
    /// Where the sky sits under the chart, in zoom-1 points: moved when a new chart replaces the old, so the
    /// stars of the sky keep their place on screen.
    private(set) var world: CGPoint = .zero
    /// Extra content while an animated move runs, so the old scroll offset stays valid.
    private(set) var extraContent: CGSize = .zero
    /// The star the arrow keys moved the ring to, when it isn't the focus.
    var keyRing: String?
    /// The star under the pointer.
    var hovered: String?
    /// The star a tap is pressing, for `Motion.press`.
    private(set) var pressed: String?
    private(set) var isPlaced = false
    /// Fitted until the chart is moved by hand, zoomed or centred on a song.
    private(set) var isFitted = true

    /// The canvas's scroll position (`.scrollPosition($model.position)`), as `MapModel.position`.
    var position: ScrollPosition {
        get {
            access(keyPath: \.position)
            return requested
        }
        set { scrollViewWrote(newValue) }
    }
    @ObservationIgnored private var requested = ScrollPosition()
    /// The scroll offset as the scroll view reports it. Nothing draws from it.
    @ObservationIgnored private(set) var liveOffset: CGPoint = .zero
    @ObservationIgnored private var scroll = MapScrollRequests()
    @ObservationIgnored private var startOffset: CGPoint = .zero
    @ObservationIgnored private var requestSerial = 0
    /// Counts chart swaps, so a fade scheduled for one is dropped once another has started.
    @ObservationIgnored private var swapSerial = 0
    /// A reframe for the visible area is scheduled for the next turn.
    @ObservationIgnored private var reframeScheduled = false
    /// Counts layouts asked for off the main actor, so only the latest is taken.
    @ObservationIgnored private var computeSerial = 0
    /// The focus a click made, which moves the ring but not the camera.
    @ObservationIgnored private var clickedFocus: String?
    /// The Network is showing (or fading in): only then is a chart laid out.
    @ObservationIgnored private var isActive = false
    /// A chart is being laid out off the main actor while the sky shows alone: it fades in when it comes.
    @ObservationIgnored private var awaitingLayout = false
    /// Counts placements, so one scheduled for the next turn is dropped once another has been made.
    @ObservationIgnored private var placeSerial = 0

    init(device: MapDevice) {
        self.device = device
    }

    // MARK: - Layout

    /// What a chart is made from: the songs, the transitions that link them, and Show.
    private struct LayoutKey: Hashable {
        let songs: [String]
        let transitions: [String]
        let show: NetworkShow
    }

    /// Charts computed this run, by what they were made from, for every window (switching Show back, or a
    /// second window, finds its chart here).
    private static var cache: [LayoutKey: NetworkLayout] = [:]
    private static var cacheOrder: [LayoutKey] = []
    private static let cacheSize = 6

    /// A chart this small is laid out at once on the main actor (under a few milliseconds in Release); a
    /// bigger one off it, while the sky shows alone.
    private static let synchronousLimit = 120

    /// 24 on iPhone, 40 on iPad and the Mac.
    var fitMargin: Double { device == .phone ? 24 : 40 }

    /// The library's songs, transitions and titles, on every change to it.
    func setLibrary(songs: [Song], transitions: [StarhopCore.Transition], titles: [String: String], graph: TransitionGraph) {
        songIDs = songs.map(\.id).sorted()
        allTransitions = transitions
        self.transitions = Dictionary(transitions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.titles = titles
        self.graph = graph
        update()
        // A renamed song keeps its chart; its label is measured again.
        relabel()
    }

    @ObservationIgnored private var graph = TransitionGraph([])

    /// Show changed (the toolbar, the View menu, the empty state's button).
    func setShow(_ newValue: NetworkShow) {
        guard newValue != show else { return }
        show = newValue
        update()
    }

    private func key() -> LayoutKey {
        let known = Set(songIDs)
        let linking = allTransitions
            .filter { !$0.isDeleted && $0.from != $0.to && known.contains($0.from) && known.contains($0.to) }
            .map(\.id)
            .sorted()
        return LayoutKey(songs: songIDs, transitions: linking, show: show)
    }

    /// Lays the chart out again if what it's made from has changed: from the cache, at once if it's
    /// small, or off the main actor. Only while the Network shows; `enter()` catches up.
    private func update() {
        guard isActive else { return }
        let key = key()
        guard key != wantedKey else { return }
        wantedKey = key
        if let cached = Self.cache[key] {
            take(cached, key: key)
            return
        }
        if key.songs.count <= Self.synchronousLimit {
            let layout = NetworkLayout.compute(songIDs: key.songs, transitions: allTransitions, show: key.show)
            Self.store(layout, key: key)
            take(layout, key: key)
            return
        }
        computeSerial += 1
        let serial = computeSerial
        awaitingLayout = true
        let songs = key.songs, transitions = allTransitions, show = key.show
        Task { @MainActor [weak self] in
            let layout = await Task.detached(priority: .userInitiated) {
                NetworkLayout.compute(songIDs: songs, transitions: transitions, show: show)
            }.value
            Self.store(layout, key: key)
            guard let self, self.computeSerial == serial, self.wantedKey == key else { return }
            self.take(layout, key: key)
        }
    }

    private static func store(_ layout: NetworkLayout, key: LayoutKey) {
        if cache[key] == nil {
            cacheOrder.append(key)
            if cacheOrder.count > cacheSize { cache[cacheOrder.removeFirst()] = nil }
        }
        cache[key] = layout
    }

    /// A new chart: the first one is placed at Fit; one replacing another crossfades with it, then fits
    /// if the chart was fitted.
    private func take(_ new: NetworkLayout, key: LayoutKey) {
        computed = new
        computedKey = key
        readingRank = Dictionary(
            uniqueKeysWithValues: NetworkOrder.reading(new, graph: graph, titles: titles).enumerated().map { ($1, $0) }
        )
        let oriented = orient(new)
        if awaitingLayout {
            // Late, off the main actor: the stars fade in over the sky.
            awaitingLayout = false
            withoutAnimation { chartOpacity = 0 }
            DispatchQueue.main.async { [self] in
                withAnimation(.easeOut(duration: 0.25)) { chartOpacity = 1 }
            }
        }
        guard isPlaced, let old = layout, !viewport.isEmpty else {
            layout = oriented
            isPlaced = false
            placeWhenReady()
            return
        }
        swap(from: old, to: oriented)
    }

    private func orient(_ layout: NetworkLayout) -> NetworkLayout {
        guard !viewport.isEmpty else { return layout }
        return layout.oriented(width: viewport.size.width, height: viewport.size.height)
    }

    func content(for layout: NetworkLayout, zoom: Double) -> MapContent {
        let b = layout.bounds
        let c = viewport.safeCenter
        let size = CGSize(
            width: max(b.width * zoom + viewport.size.width, extraContent.width),
            height: max(b.height * zoom + viewport.size.height, extraContent.height)
        )
        return MapContent(origin: CGPoint(x: c.x - b.minX * zoom, y: c.y - b.minY * zoom), size: size)
    }

    /// The scroll offset that puts layout point `center` (zoom 1) in the middle of the visible area.
    private func scrollOffset(centering center: MapPoint, in layout: NetworkLayout, zoom: Double) -> CGPoint {
        CGPoint(x: (center.x - layout.bounds.minX) * zoom, y: (center.y - layout.bounds.minY) * zoom)
    }

    private func clampedOffset(_ offset: CGPoint, in layout: NetworkLayout, zoom: Double) -> CGPoint {
        CGPoint(
            x: min(max(offset.x, 0), layout.bounds.width * zoom),
            y: min(max(offset.y, 0), layout.bounds.height * zoom)
        )
    }

    /// The layout point (zoom 1) in the middle of the visible area now.
    private var currentCenter: MapPoint? {
        guard let layout else { return nil }
        return MapPoint(x: liveOffset.x / zoom + layout.bounds.minX, y: liveOffset.y / zoom + layout.bounds.minY)
    }

    private func fitPlacement(_ layout: NetworkLayout) -> NetworkCamera.Placement {
        NetworkCamera.fit(
            layout.bounds, visible: MapSize(width: viewport.safeSize.width, height: viewport.safeSize.height),
            margin: fitMargin, factor: accessibilitySize ? NetworkCamera.accessibilityFitFactor : 1
        )
    }

    // MARK: - Showing

    /// The Network is about to show (the switch, or a window opening on it): it opens on the whole sky,
    /// with a camera of its own for its new scroll view.
    func enter() {
        isActive = true
        scroll = MapScrollRequests()
        requested = ScrollPosition()
        liveOffset = .zero
        isPlaced = false
        ghost = nil
        chartOpacity = 1
        keyRing = nil
        hovered = nil
        pressed = nil
        swapSerial += 1
        let key = key()
        if let computed, computedKey == key {
            wantedKey = key
            layout = orient(computed)
            placeWhenReady()
        } else {
            // Not laid out for this library yet: the sky shows alone until it is.
            layout = nil
            wantedKey = nil
            update()
        }
    }

    /// The Network has gone (the switch back to Tree): its scroll view goes with it, and what was owed to
    /// it is dropped. Nothing's laid out again until it's back.
    func leave() {
        isActive = false
        isPlaced = false
        scroll = MapScrollRequests()
        scroll.hide()
        swapSerial += 1
        placeSerial += 1
        ghost = nil
        hovered = nil
        keyRing = nil
    }

    /// Off screen (iPhone: another tab, a page pushed over the map): what the camera is owed is held.
    func disappeared() {
        scroll.hide()
    }

    /// On screen again: whatever's still owed is asked for again, on the next turn.
    func appeared() {
        guard scroll.show(live: MapPoint(liveOffset)) == .nextTurn else { return }
        scheduleFlush()
    }

    /// Places the chart at Fit, without animation, once there's a chart and a visible area. The zoom and
    /// where a new scroll view starts are set now (`startAnchor`); the request goes out on the next turn,
    /// never inside the update that brings the scroll view on screen.
    private func placeWhenReady() {
        guard isActive, !isPlaced, let layout, !viewport.isEmpty else { return }
        let placement = fitPlacement(layout)
        let offset = clampedOffset(scrollOffset(centering: placement.center, in: layout, zoom: placement.zoom), in: layout, zoom: placement.zoom)
        withoutAnimation {
            zoom = placement.zoom
            extraContent = .zero
        }
        isFitted = true
        startOffset = offset
        isPlaced = true
        relabel()
        placeSerial += 1
        let serial = placeSerial
        DispatchQueue.main.async { [self] in
            guard placeSerial == serial, isActive else { return }
            settle(at: offset)
        }
    }

    /// The visible area changed (the bars settling, the player, the inspector or the sidebar, a rotation):
    /// on the next turn, never inside the update that changed it, turn the chart if the canvas turned; fit
    /// again if the camera hasn't moved since the last Fit; otherwise pan just enough to bring the ringed
    /// star `ringClearance` inside the visible area (docs/design/m1-network.md, Moving around). The visible
    /// area is the viewport's, the one the tree's camera and the edge fade use.
    func viewportChanged(ring: String?) {
        reframeRing = ring
        guard !reframeScheduled else { return }
        reframeScheduled = true
        DispatchQueue.main.async { [self] in
            reframeScheduled = false
            reframe()
        }
    }

    /// How far inside the visible area's edges the ringed star is kept when the area changes under a chart
    /// moved by hand.
    static let ringClearance: CGFloat = 48

    /// The ringed star when the visible area last changed.
    @ObservationIgnored private var reframeRing: String?

    private func reframe() {
        guard isActive, !viewport.isEmpty, let computed else { return }
        guard isPlaced, let layout else {
            // Not for a chart that's still being laid out for a newer library.
            guard computedKey == wantedKey else { return }
            if self.layout == nil || self.layout?.isSwapped != orient(computed).isSwapped { self.layout = orient(computed) }
            placeWhenReady()
            return
        }
        let oriented = orient(computed)
        if oriented.isSwapped != layout.isSwapped {
            withoutAnimation { self.layout = oriented }
            isPlaced = false
            placeWhenReady()
        } else if isFitted {
            let placement = fitPlacement(layout)
            let zoomChanged = placement.zoom != zoom
            withoutAnimation { zoom = placement.zoom }
            if zoomChanged { relabel() }
            settle(at: clampedOffset(scrollOffset(centering: placement.center, in: layout, zoom: zoom), in: layout, zoom: zoom))
        } else if let ring = reframeRing, let target = offset(bringing: ring, inside: Self.ringClearance, frame: .zero) {
            settle(at: target)
        }
    }

    /// The visible area in the scroll content's coordinates, at the camera's offset now.
    private var visibleContentRect: CGRect {
        let insets = viewport.insets
        return CGRect(
            x: liveOffset.x + insets.leading, y: liveOffset.y + insets.top,
            width: viewport.safeSize.width, height: viewport.safeSize.height
        )
    }

    /// The scroll offset that brings `frame`, centred on a star, `clearance` inside the visible area, moving
    /// as little as it can; nil when it's there already.
    private func offset(bringing id: String, inside clearance: CGFloat, frame size: CGSize) -> CGPoint? {
        guard let layout, let star = layout.star(id) else { return nil }
        let origin = content(for: layout, zoom: zoom).origin
        let p = CGPoint(x: star.position.x * zoom + origin.x, y: star.position.y * zoom + origin.y)
        let frame = CGRect(x: p.x - size.width / 2, y: p.y - size.height / 2, width: size.width, height: size.height)
        let visible = visibleContentRect.insetBy(dx: clearance, dy: clearance)
        guard !visible.contains(frame) else { return nil }
        var offset = liveOffset
        if frame.minX < visible.minX { offset.x -= visible.minX - frame.minX }
        if frame.maxX > visible.maxX { offset.x += frame.maxX - visible.maxX }
        if frame.minY < visible.minY { offset.y -= visible.minY - frame.minY }
        if frame.maxY > visible.maxY { offset.y += frame.maxY - visible.maxY }
        return clampedOffset(offset, in: layout, zoom: zoom)
    }

    // MARK: - A new chart

    /// The old chart fades out where it was (a ghost) while the new one fades in under it at the same
    /// zoom, the middle and the sky kept where they were; then, if the chart was fitted, it fits.
    private func swap(from old: NetworkLayout, to new: NetworkLayout) {
        swapSerial += 1
        let serial = swapSerial
        let reduceMotion = Motion.systemReduceMotion
        let oldContent = content(for: old, zoom: zoom)
        let center = currentCenter ?? MapPoint(x: new.bounds.midX, y: new.bounds.midY)
        let offset = clampedOffset(scrollOffset(centering: center, in: new, zoom: zoom), in: new, zoom: zoom)
        let newContent = content(for: new, zoom: zoom)
        // A sky star is drawn at (its sky point − world) × zoom + the content's origin − the camera.
        let shift = CGPoint(
            x: (newContent.origin.x - offset.x - oldContent.origin.x + liveOffset.x) / zoom,
            y: (newContent.origin.y - offset.y - oldContent.origin.y + liveOffset.y) / zoom
        )
        let wasFitted = isFitted
        withoutAnimation {
            ghost = NetworkGhost(id: serial, layout: old, zoom: zoom, content: oldContent, offset: liveOffset, labels: labels)
            layout = new
            world.x += shift.x
            world.y += shift.y
            chartOpacity = 0
            keyRing = keyRing.flatMap { new.star($0) == nil ? nil : $0 }
            hovered = nil
            extraContent = .zero
        }
        relabel()
        settle(at: offset)
        DispatchQueue.main.async { [self] in
            guard swapSerial == serial else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeOut(duration: 0.25).delay(0.1)) {
                chartOpacity = 1
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.25 : 0.4)) { [self] in
            guard swapSerial == serial else { return }
            ghost = nil
            if wasFitted { fit(animated: true) }
        }
    }

    // MARK: - Moving the camera

    /// Fit (⌘0, Fit Map, a double tap on the sky).
    func fit(animated: Bool) {
        guard let layout, isPlaced else { return }
        let placement = fitPlacement(layout)
        apply(zoom: placement.zoom, center: placement.center, animation: animated ? cameraAnimation(.refocus) : nil)
        isFitted = true
    }

    /// ⌘+ and ⌘−: zoom about the middle of the visible area.
    func zoom(by factor: Double) {
        guard let center = currentCenter else { return }
        let target = NetworkCamera.clampedZoom(zoom * factor)
        guard target != zoom else { return }
        userMoved()
        apply(zoom: target, center: center, animation: cameraAnimation(.standard))
    }

    /// Go to Song, Show on Map: the song's star comes to the middle, at the zoom the chart has.
    func center(on id: String) {
        guard let layout, isPlaced, let star = layout.star(id) else { return }
        userMoved()
        apply(zoom: zoom, center: star.position, animation: cameraAnimation(.refocus))
    }

    private func apply(zoom target: Double, center: MapPoint, animation: Animation?) {
        guard let layout else { return }
        let offset = clampedOffset(scrollOffset(centering: center, in: layout, zoom: target), in: layout, zoom: target)
        guard let animation else {
            withoutAnimation { zoom = target }
            relabel()
            settle(at: offset)
            return
        }
        withoutAnimation {
            extraContent = CGSize(width: liveOffset.x + viewport.size.width, height: liveOffset.y + viewport.size.height)
        }
        animate(to: offset, with: animation) {
            zoom = target
        } completion: { [self] in
            withoutAnimation { extraContent = .zero }
        }
        // The labels for where the camera's going, fading as it moves.
        relabel()
    }

    /// A pinch in progress, shown as a scale effect: the labels stay as they were placed until it ends.
    func pinchChanged(magnification: CGFloat, anchor: UnitPoint) {
        let target = NetworkCamera.clampedZoom(zoom * magnification)
        liveScale = target / zoom
        liveAnchor = anchor
    }

    /// The pinch ended: the zoom goes into the chart so type and lines are sharp again, with the point under
    /// the fingers kept where it is.
    func pinchEnded() {
        guard let layout else { return }
        let target = NetworkCamera.clampedZoom(zoom * liveScale)
        let oldContent = content(for: layout, zoom: zoom)
        let anchor = CGPoint(x: liveAnchor.x * oldContent.size.width, y: liveAnchor.y * oldContent.size.height)
        let point = MapPoint(x: (anchor.x - oldContent.origin.x) / zoom, y: (anchor.y - oldContent.origin.y) / zoom)
        let newOrigin = CGPoint(
            x: viewport.safeCenter.x - layout.bounds.minX * target, y: viewport.safeCenter.y - layout.bounds.minY * target
        )
        let moved = CGPoint(x: point.x * target + newOrigin.x, y: point.y * target + newOrigin.y)
        let offset = clampedOffset(
            CGPoint(x: moved.x - anchor.x + liveOffset.x, y: moved.y - anchor.y + liveOffset.y), in: layout, zoom: target
        )
        userMoved()
        withoutAnimation {
            zoom = target
            liveScale = 1
            request(offset)
        }
        relabel()
    }

    /// A finger, the trackpad or the keyboard moved the chart: from now on the camera keeps its middle.
    func userMoved() {
        scroll.userMoved()
        isFitted = false
    }

    // MARK: - Labels

    /// The ringed, playing and hovered stars changed (the canvas, as they change): their labels go first.
    func setLabelPins(_ pins: [String]) {
        guard pins != labelPins else { return }
        labelPins = pins
        relabel()
    }

    /// The labels' point size, from the canvas's Dynamic Type.
    func setLabelFontSize(_ size: CGFloat) {
        guard size != labelFontSize else { return }
        labelFontSize = size
        labelSizes = [:]
        relabel()
    }

    /// Places the labels for the chart at the committed zoom (`NetworkLabels`); the ones that change fade
    /// with `Motion.standard`, whatever moves the camera.
    private func relabel() {
        guard let layout, isPlaced else {
            if !labels.isEmpty { withoutAnimation { labels = [:] } }
            return
        }
        var sizes: [String: MapSize] = [:]
        for star in layout.stars {
            sizes[star.id] = labelSize(titles[star.id] ?? "")
        }
        let placed = NetworkLabels.place(layout, zoom: zoom, sizes: sizes, pinned: labelPins, titles: titles)
        guard placed != labels else { return }
        withAnimation(Motion.standard.current) { labels = placed }
    }

    /// A title's label on screen: as wide as it's drawn (at most 120pt) and one line tall.
    private func labelSize(_ title: String) -> MapSize {
        if let size = labelSizes[title] { return size }
        let font = NetworkFont.systemFont(ofSize: labelFontSize, weight: .medium)
        let width = NSAttributedString(string: title, attributes: [.font: font])
            .boundingRect(
                with: CGSize(width: Double.greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin], context: nil
            )
            .width
        let size = MapSize(width: min(ceil(width), NetworkLabels.maximumWidth), height: ceil(font.lineHeight))
        labelSizes[title] = size
        return size
    }

    // MARK: - The ring

    /// The ringed star: where the arrow keys put it, else the window's focus.
    func ring(focus: String?) -> String? {
        if let keyRing, layout?.star(keyRing) != nil { return keyRing }
        return focus.flatMap { layout?.star($0) == nil ? nil : $0 }
    }

    /// The window's focus moved. Go to Song and Show on Map bring its star to the middle; a click, which
    /// is on screen already, only moves the ring.
    func focusChanged(to id: String?) {
        keyRing = nil
        guard let id else { return }
        if clickedFocus == id {
            clickedFocus = nil
            return
        }
        center(on: id)
    }

    /// A click (the Mac) is about to make `id` the focus.
    func clicked(_ id: String) {
        clickedFocus = id
        keyRing = nil
    }

    /// Arrow keys: the ring goes to the nearest star that way, within 45°, and the camera follows if it
    /// leaves the screen.
    func moveRing(_ direction: NetworkNavigation.Direction, focus: String?) {
        guard let layout else { return }
        guard let from = ring(focus: focus) else {
            keyRing = NetworkOrder.reading(layout, graph: graph, titles: titles).first
            return
        }
        guard let next = NetworkNavigation.nearest(from: from, direction, in: layout) else { return }
        keyRing = next
        reveal(next)
    }

    /// Scrolls just enough to bring a star (and its label) into view, as far as the chart scrolls.
    private func reveal(_ id: String) {
        // The star and its label, above or below it.
        guard let target = offset(bringing: id, inside: fitMargin, frame: CGSize(width: 120, height: 70)) else { return }
        userMoved()
        if let animation = cameraAnimation(.standard) {
            animate(to: target, with: animation)
        } else {
            settle(at: target)
        }
    }

    /// The camera's motion, or none with Reduce Motion: there the camera jumps.
    private func cameraAnimation(_ motion: Motion) -> Animation? {
        Motion.systemReduceMotion ? nil : motion.current
    }

    /// A tap is pressing a star (`Motion.press`, none with Reduce Motion).
    func press(_ id: String?) {
        withAnimation(Motion.press.current) { pressed = id }
    }

    // MARK: - The scroll view

    /// Scrolls there without animation, and again if the scroll view doesn't get there; not again while the
    /// same point is owed, and on the next turn if another request is unanswered (`MapScrollRequests`).
    private func settle(at offset: CGPoint) {
        startOffset = offset
        switch scroll.ask(MapPoint(offset), live: MapPoint(liveOffset)) {
        case .now: send(offset)
        case .nextTurn: scheduleFlush()
        case .none: break
        }
    }

    /// A request sent now, inside the caller's transaction (a pinch's end).
    private func request(_ offset: CGPoint) {
        scroll.sent(MapPoint(offset))
        post(offset)
    }

    /// `change` and a request for `offset` in one transaction animated by `animation`, so the chart, the
    /// sky and the camera move together. Once the animation is done the request expires if the scroll view
    /// never got there.
    private func animate(
        to offset: CGPoint, with animation: Animation, _ change: () -> Void = {}, completion: @escaping () -> Void = {}
    ) {
        let id = scroll.sent(MapPoint(offset))
        withAnimation(animation) {
            change()
            post(offset)
        } completion: { [self] in
            _ = scroll.animationEnded(id, live: MapPoint(liveOffset))
            completion()
        }
    }

    /// The camera's request, into the binding the scroll view reads. Nothing while off screen: the ledger
    /// holds it and it goes out when the Network is back.
    private func post(_ offset: CGPoint) {
        guard scroll.isShown else { return }
        requestSerial += 1
        withMutation(keyPath: \.position) { requested.scrollTo(point: offset) }
    }

    /// A placement, sent now, and looked at again shortly in case a scroll view that has only just appeared
    /// dropped it.
    private func send(_ offset: CGPoint) {
        guard scroll.isShown else { return }
        requestSerial += 1
        let serial = requestSerial
        withoutAnimation {
            withMutation(keyPath: \.position) { requested.scrollTo(point: offset) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in
            guard requestSerial == serial else { return }
            lookAgain()
        }
    }

    private func scheduleFlush() {
        DispatchQueue.main.async { [self] in
            if let offset = scroll.flush() { send(CGPoint(x: offset.x, y: offset.y)) }
        }
    }

    /// The scroll view's offset, as it reports it.
    func scrollReported(_ offset: CGPoint) {
        liveOffset = offset
        lookAgain()
    }

    private func lookAgain() {
        switch scroll.reported(MapPoint(liveOffset)) {
        case .resend: scheduleFlush()
        case .gaveUp(let target):
            Self.log.error("Network camera: the scroll view never reached \(target.x), \(target.y)")
        case .reached, .waiting: break
        }
    }

    /// What the scroll view writes back through `position`: only the user's moves are kept.
    private func scrollViewWrote(_ new: ScrollPosition) {
        let verdict = scroll.wroteBack(isLatest: new == requested, byUser: new.isPositionedByUser)
        if scroll.isFirstWriteBackThisTurn {
            DispatchQueue.main.async { [self] in scroll.turnEnded() }
        }
        switch verdict {
        case .take: withMutation(keyPath: \.position) { requested = new }
        case .drop: break
        case .overLimit(let log):
            guard log else { break }
            Self.log.error("Network camera: the scroll view wrote its position back too often in one turn; ignoring it until the next")
        }
    }

    /// Where a scroll view made now should start, as a point of its scrollable range.
    func startAnchor(in layout: NetworkLayout) -> UnitPoint {
        let w = layout.bounds.width * zoom, h = layout.bounds.height * zoom
        return UnitPoint(
            x: w > 0 ? min(max(startOffset.x / w, 0), 1) : 0.5,
            y: h > 0 ? min(max(startOffset.y / h, 0), 1) : 0.5
        )
    }

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "network")

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}

private extension MapPoint {
    init(_ point: CGPoint) {
        self.init(x: point.x, y: point.y)
    }
}

#if canImport(UIKit)
private typealias NetworkFont = UIFont
#else
private typealias NetworkFont = NSFont
private extension NSFont {
    /// One line of text, top to bottom.
    var lineHeight: CGFloat { ascender - descender + leading }
}
#endif
