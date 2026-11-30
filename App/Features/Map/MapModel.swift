import Observation
import os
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

    /// Smaller than any window a map is shown in (the narrowest is an iPhone Duo's outer screen or an iPad
    /// in Slide Over, both over 250pt across): a layout measuring the column, not a place to frame the map.
    var isProbe: Bool { safeSize.width < 160 || safeSize.height < 120 }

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
    /// What was held back from it (`MapModel.held`), so a card still waiting to fade in stays hidden.
    let held: Set<String>
    /// Its empty sides whose add slot was hidden (`MapModel.edgeState`): they stay hidden in the copy.
    let hiddenEmpties: Set<String>
    /// The opacity it's drawn at first: what the live tree had dimmed to before the swap (a jump's lead).
    let startOpacity: Double
    /// How long it takes to fade out, from when it's first drawn.
    let fade: Double
    /// A jump's ghost (after the lead): it eases in and out, which keeps the two trees on screen together
    /// for the shortest time; a Reduce Motion crossfade's eases in. A jump's ghost also tells the model when
    /// it has gone.
    let isJump: Bool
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

    /// The library's transitions and display titles (the siblings' sort key), from `setLibrary`.
    private(set) var graph = TransitionGraph([])
    private(set) var titles: [String: String] = [:]
    /// Counts the libraries `setLibrary` has stored, so a cached layout is never one of an older library.
    private(set) var libraryRevision = 0
    var show: MapTree.Show = .both
    /// The window's sizes (`setDevice`): the iPhone's in a compact window, the iPad's in a regular one.
    private(set) var device: MapDevice
    var viewport = MapViewport()
    var accessibilitySize = false

    // MARK: State

    /// The song the canvas draws in the middle. It follows `AppModel.focusID`, a moment later, through
    /// `refocus(to:)`, so every change of focus animates.
    private(set) var focusID: String?
    /// The committed zoom: it's in the layout's metrics, so type is drawn at size and stays sharp.
    private(set) var zoom: Double = 1
    /// How far the tree spreads to fill the window (`MapSpread`): worked out when the camera frames something
    /// new (Fit, a refocus, a window that changed shape), then left alone, so a pinch scales the layout
    /// as it is and never moves a card relative to another. It's in the layout's key and its metrics.
    private(set) var spread = MapSpread.none
    /// A pinch in progress, as a scale effect over the committed zoom.
    var liveScale: CGFloat = 1
    var liveAnchor: UnitPoint = .center
    /// Parents whose "N more" was tapped.
    private(set) var expanded: Set<String> = []
    /// A tapped repeat card claims its song's identity for the hop.
    private(set) var claim: String?
    /// Lines waiting to draw on after a hop.
    private(set) var undrawn: Set<String> = []
    /// What a two-step hop holds back until its movers have landed: the new cards, "N more" slots and
    /// empty sides (`heldKeys`), drawn at 0 where they'll be, then faded in as the lines trace on.
    private(set) var held: Set<String> = []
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
    /// The canvas's scroll position (`.scrollPosition($model.position)`): the camera's latest request. The
    /// model asks through `request(_:)` and `settle(at:)`; what the scroll view writes back goes through
    /// `scrollViewWrote(_:)`, which keeps only what the user did (`MapScrollRequests`).
    var position: ScrollPosition {
        get {
            access(keyPath: \.position)
            return requested
        }
        set { scrollViewWrote(newValue) }
    }
    @ObservationIgnored private var requested = ScrollPosition()
    /// The scroll offset as the scroll view reports it.
    private(set) var liveOffset: CGPoint = .zero
    private(set) var isPlaced = false
    /// What the camera keeps when the visible area changes (`MapCamera.Framing`): fitted until the map is
    /// moved by hand or refocused.
    private(set) var framing: MapCamera.Framing = .fitted
    /// Where the edge fade is on and which empty sides' add slots are hidden, for the map as it's seen
    /// (`MapEdgeFade`; art director, M1 re-gate): a tree that fits is crisp with no fade, one that doesn't
    /// fades only where it runs on, and a slot shows only whole. Written only when an edge or a slot flips,
    /// with `Motion.standard`; only the mask and the slots read it, so a pan never redraws the canvas for it.
    private(set) var edgeState = MapEdgeFade.State()

    /// What the camera has asked the scroll view for and what's still owed (`MapScrollRequests`). A placement
    /// made without animation is given again until the scroll view reports it has got there: one that has
    /// only just appeared can drop part of the first position it's given (it did on iPhone, leaving the
    /// default focus low on the screen).
    @ObservationIgnored private var scroll = MapScrollRequests()
    /// Where a scroll view made now should start: the last placement, or the camera a Reduce Motion
    /// refocus asked for (`startAnchor(in:)`).
    @ObservationIgnored private var startOffset: CGPoint = .zero

    /// A tapped card, waiting for the focus to follow it.
    @ObservationIgnored private var pendingTap: MapLayout.Card?
    /// Counts refocuses, so a step scheduled for one (a trace, a reveal, a ghost leaving) is dropped once
    /// another has started.
    @ObservationIgnored private var hopSerial = 0
    /// Lines a hero card's title takes, by its text and the zoom it's drawn at (`MapTextFit`).
    @ObservationIgnored private var heroLineCache: [HeroLineKey: Int] = [:]
    /// The last two songs that had the focus: their cards may still be shrinking from the hero card, so
    /// their titles keep its lines (`heroTitleLines`).
    @ObservationIgnored private var recentFoci: [String] = []
    /// What the map was last drawn from (`setLibrary`).
    @ObservationIgnored private var libraryShape = MapLibraryShape.empty
    /// The scroll offset `edgeState` was last worked out for: where the camera was going, or where the scroll
    /// view reported it.
    @ObservationIgnored private var edgeOffset: CGPoint = .zero
    /// Where the fade was on as a jump's ghost was made: it stays on there until the ghost has faded, so the
    /// old tree never shows cut at an edge the new one doesn't need faded.
    @ObservationIgnored private var ghostFades = MapFadeEdges.none
    /// The animated camera move in flight (`animate`), counted. Its reports come from between two layouts,
    /// so until it ends, or the user takes over, the fade and the slots keep what they were given as it
    /// started.
    @ObservationIgnored private var cameraMove: Int?
    @ObservationIgnored private var cameraMoves = 0
    /// The library's songs and the mix check's context for them (`setLibrary`), for the ghost cards a
    /// lonely focus shows (`suggestions(for:)`).
    @ObservationIgnored private var songs: [Song] = []
    @ObservationIgnored private var mixContext = MixCheck.Context.standalone
    /// The ghost cards worked out for each focus since the songs or the shape of the graph last changed.
    @ObservationIgnored private var suggestionCache: [String: MapTree.Suggestions] = [:]
    /// Which songs lead to which (`topology(of:)`), for the ghost cards' cache.
    @ObservationIgnored private var suggestionTopology = 0

    /// The sizes changed since the map was last placed (`setDevice`): the next visible area frames it again
    /// for them.
    @ObservationIgnored private var deviceChanged = false
    /// How many screens show this map: the window's map outlives its screen (`WindowMap`), and while a window
    /// swaps roots the new screen can appear before the old one has gone.
    @ObservationIgnored private var screens = 0

    init(device: MapDevice) {
        self.device = device
    }

    /// The window became compact or regular (an iPhone Duo folded or opened out, an iPad split resized): the
    /// map takes the other sizes. Nothing it laid out for the old ones is kept, and the next visible area
    /// (`viewportChanged`) frames it again on the same focus: Fit if it was fitted, else at the zoom it had,
    /// with the focus where a refocus puts it. The cards are other sizes now, so the old middle means nothing.
    func setDevice(_ new: MapDevice) {
        guard new != device else { return }
        device = new
        layoutCache.removeAll()
        heroLineCache.removeAll()
        suggestionCache.removeAll()
        if isPlaced { deviceChanged = true }
    }

    // MARK: - Layout

    /// Across or down, by the room the camera frames (`safeSize`), not the full-bleed canvas: iPadOS 26's
    /// floating sidebar lies over the canvas's leading edge, and upright it leaves One Song about 514 of 834pt,
    /// where a tree laid across drew nothing (usability-2 re-gate). The sidebar coming or going turns it.
    var axis: MapAxis { MapAxis.forCanvasWidth(viewport.safeSize.width) }
    var baseMetrics: MapMetrics { MapMetrics.standard(device: device, axis: axis) }
    /// A node card's artist line and tempo: 13pt on the iPad, where the map is usually drawn at 0.8 to 0.9
    /// on a mostly empty sky (gate round 2); 12 elsewhere.
    var nodeDetailSize: CGFloat { device == .pad && axis == .horizontal ? 13 : 12 }

    /// The table's sizes for a map around `focus` drawn at `textZoom`: the hero card as tall as the focus's
    /// title needs at that zoom (its artists take one line, scaled down to fit: Nick, 2026-11-16, "It's
    /// cleaner"). An empty side's slot is a node card's size, where the first card would land (its "Add
    /// Next…", m1-screens.md, Empty side).
    private func metrics(focus: String, textZoom: Double) -> MapMetrics {
        var m = baseMetrics
        if m.focusStyle == .hero {
            m = m.withHeroTitle(lines: measuredHeroTitleLines(focus, zoom: textZoom))
        }
        return m
    }

    /// Lines (1 or 2) the hero card gives `songID`'s title at `zoom`, for `SongCard`. Only a focus card
    /// uses them, or one that was the focus a hop or two ago and is still shrinking into its slot, so the
    /// many node cards at four steps get 1 without measuring their titles at every new zoom.
    func heroTitleLines(_ songID: String, zoom: Double) -> Int {
        guard songID == focusID || recentFoci.contains(songID) else { return 1 }
        return measuredHeroTitleLines(songID, zoom: zoom)
    }

    /// Lines (1 or 2) the hero card gives `songID`'s title at `zoom`: the card's height is fitted to them,
    /// and `SongCard` draws the title in no more, so the two always agree (Mac gate: "Pretty Fly (For a
    /// White Guy)" was measured as one line at zoom 1 and wrapped to two at Fit's 0.8, under the stats).
    /// Always 1 for the compact card, which has room for its own.
    private func measuredHeroTitleLines(_ songID: String, zoom: Double) -> Int {
        let base = baseMetrics
        guard base.focusStyle == .hero, let text = titles[songID], !text.isEmpty else { return 1 }
        let width = base.focusSize.width - 20
        let key = HeroLineKey(text: text, width: width, zoom: (zoom * 1000).rounded())
        if let n = heroLineCache[key] { return n }
        let n = MapTextFit.heroTitleLines(text, width: width, zoom: zoom)
        // Every zoom a pinch commits is a new key: keep the cache small.
        if heroLineCache.count > 2000 { heroLineCache.removeAll() }
        heroLineCache[key] = n
        return n
    }
    /// What Fit and the camera keep clear round the visible area (`MapDevice.fitMargins`): 16 on iPhone and
    /// 20 on iPad and the Mac round a tree framed whole, which then has no fade; the edge fade plus 8 (32
    /// and 48) round the focus and step 1 when the tree overflows, so they sit clear of the fade.
    var fitMargins: MapCamera.Margins { device.fitMargins }
    /// How far the keyboard ring's reveal keeps a card from the edge: Fit's overflow margin, 32 on iPhone and
    /// 48 on iPad and the Mac, so a ringed card is never left in the fade (art director, M1 re-gate).
    var ringMargin: Double { device.overflowMargin }
    /// The most Fit zooms in: 1.0 on iPhone and 1.25 on iPad and the Mac (`MapDevice.fitMaximumZoom`), and
    /// 1.25 at accessibility sizes wherever.
    var maximumFitZoom: Double {
        accessibilitySize ? max(MapCamera.accessibilityZoom, device.fitMaximumZoom) : device.fitMaximumZoom
    }
    /// How far the tree may spread on this screen, for the axis it runs along.
    private var spreadLimits: MapSpread.Limits { device.spreadLimits(axis: axis) }

    /// The layout at `zoom`. Its hero card is sized for its text drawn at `textZoom` (the same zoom unless
    /// said): a zoom-1 layout the camera works on is given the zoom the map will be drawn at, so its
    /// bounds, scaled, are the drawn map's.
    ///
    /// The last few are kept (a hop asks for the same ones several times over, and at four steps a busy
    /// map is over a hundred cards). The key holds everything a layout is made from, `libraryRevision`
    /// standing in for the library, and reading it registers the same observation a fresh layout would.
    func layout(
        focus: String, zoom: Double, expanded: Set<String>, claim: String?, show: MapTree.Show? = nil,
        textZoom: Double? = nil, spread: MapSpread? = nil
    ) -> MapLayout {
        let key = LayoutKey(
            focus: focus, zoom: zoom, textZoom: textZoom ?? zoom, expanded: expanded, claim: claim,
            show: show ?? self.show, axis: axis, library: libraryRevision, spread: spread ?? self.spread
        )
        if let cached = layoutCache.first(where: { $0.key == key }) { return cached.layout }
        let metrics = metrics(focus: focus, textZoom: key.textZoom).spread(key.spread)
        let tree = tree(focus: focus, metrics: metrics, expanded: expanded, claim: claim, show: key.show)
        let layout = MapLayout.compute(tree: tree, axis: key.axis, metrics: zoom == 1 ? metrics : metrics.scaled(zoom))
        layoutCache.insert((key, layout), at: 0)
        if layoutCache.count > Self.layoutCacheSize { layoutCache.removeLast() }
        return layout
    }

    /// The tree around `focus` for a map laid out with `metrics`: its steps and limits, the library's links.
    private func tree(
        focus: String, metrics: MapMetrics, expanded: Set<String> = [], claim: String? = nil, show: MapTree.Show? = nil
    ) -> MapTree {
        MapTree(
            graph: graph, focusID: focus, steps: metrics.steps, limits: metrics.limits, show: show ?? self.show,
            titles: titles, expanded: expanded, claim: claim, suggestions: suggestions(for: focus)
        )
    }

    /// The ghost cards for `focus` (docs/design/usability-1.md, 7): for a song with no transitions at all,
    /// the songs the mix check says could follow it and could lead into it, by the rules Try Next uses
    /// (`MixBand.isFit`: Should work, Needs a trick, Worth a try, in `MixCheck.shippedRanking`'s order), as
    /// many a side as this screen's layout shows (`MapMetrics.suggestionLimit`: three, or two on iPhone
    /// portrait). A song the after side offers isn't offered again before, so the two sides never show the
    /// same pair of cards and a lonely song has as many places to go as there's room for. None for a song
    /// with any transition, in or out: its sides have their own cards.
    func suggestions(for focus: String) -> MapTree.Suggestions {
        let limit = baseMetrics.suggestionLimit
        let key = "\(limit)|" + focus
        if let cached = suggestionCache[key] { return cached }
        var found = MapTree.Suggestions.none
        if limit > 0, graph.outEdges(focus).isEmpty, graph.inEdges(focus).isEmpty,
           let song = songs.first(where: { $0.id == focus }), !song.isDeleted {
            func fits(_ ranked: [MixSuggestion]) -> [String] {
                ranked.lazy.filter { $0.result.band.isFit }.prefix(limit).map(\.song.id)
            }
            found.after = fits(MixCheck.ranked(after: song, among: songs, context: mixContext))
            found.before = fits(MixCheck.ranked(
                before: song, among: songs, excluding: Set(found.after), context: mixContext
            ))
        }
        suggestionCache[key] = found
        return found
    }

    /// How far the tree around `focus` spreads at `zoom` in the visible area now (`MapSpread.solve`), for a
    /// camera that frames a new tree at a zoom it already has: a refocus, or a window that changed shape.
    private func spreadFor(
        focus: String, zoom: Double, expanded: Set<String> = [], show: MapTree.Show? = nil
    ) -> MapSpread {
        let metrics = metrics(focus: focus, textZoom: zoom)
        return MapSpread.solve(
            tree: tree(focus: focus, metrics: metrics, expanded: expanded, show: show), axis: axis, metrics: metrics,
            zoom: zoom,
            visible: mapSize(viewport.safeSize), margins: fitMargins, limits: spreadLimits
        )
    }

    /// What a layout is made from.
    private struct LayoutKey: Equatable {
        let focus: String
        let zoom: Double
        let textZoom: Double
        let expanded: Set<String>
        let claim: String?
        let show: MapTree.Show
        let axis: MapAxis
        let library: Int
        let spread: MapSpread
    }

    @ObservationIgnored private var layoutCache: [(key: LayoutKey, layout: MapLayout)] = []
    private static let layoutCacheSize = 8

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

    /// Fit for `focus`: the zoom and camera, and how far the tree spreads into the room the zoom leaves
    /// (`MapFit`). The camera is placed on the spread tree, so what Fit frames is what's drawn.
    private func fitPlacement(
        focus: String, show: MapTree.Show? = nil
    ) -> (placement: MapCamera.Placement, spread: MapSpread) {
        let visible = mapSize(viewport.safeSize)
        if accessibilitySize && !isPlaced {
            let zoom = MapCamera.accessibilityZoom
            let spread = spreadFor(focus: focus, zoom: zoom, show: show)
            let one = layout(
                focus: focus, zoom: 1, expanded: expanded, claim: nil, show: show, textZoom: zoom, spread: spread
            )
            let center = MapCamera.center(for: one, zoom: zoom, visible: visible, margins: fitMargins)
            return (MapCamera.Placement(zoom: zoom, center: center), spread)
        }
        let result = MapFit.fit(
            tree: tree(focus: focus, metrics: baseMetrics, expanded: expanded, claim: nil, show: show), axis: axis,
            metricsAt: { metrics(focus: focus, textZoom: $0) }, startZoom: zoom, visible: visible,
            margins: fitMargins, limits: spreadLimits, maximumZoom: maximumFitZoom
        )
        return (result.placement, result.spread)
    }

    private func mapSize(_ size: CGSize) -> MapSize {
        MapSize(width: size.width, height: size.height)
    }

    // MARK: - Placing

    /// The first look, or after the window changes shape enough to turn the axis: Fit, without animation.
    func place(focus: String?) {
        guard let focus, !viewport.isEmpty else { return }
        deviceChanged = false
        focusID = focus
        expanded = []
        claim = nil
        undrawn = []
        held = []
        hopShift = .zero
        extraContent = .zero
        hopSerial += 1
        ghost = nil
        treeOpacity = 1
        let fit = fitPlacement(focus: focus)
        let placement = fit.placement
        zoom = placement.zoom
        spread = fit.spread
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
        if isPlaced, deviceChanged, let focus = focusID {
            // Other sizes (`setDevice`): fitted stays fitted; a zoom the person chose stays.
            deviceChanged = false
            if framing == .moved { framing = .focused }
            reframe(focus: focus, center: .zero)
            return
        }
        guard isPlaced, !old.isEmpty, MapAxis.forCanvasWidth(old.safeSize.width) == axis else {
            place(focus: focus ?? focusID)
            return
        }
        guard let focus = focusID, let layout = current else { return }
        // The zoom-1 layout point that was in the middle, from the old viewport's geometry.
        let center = MapPoint(x: (liveOffset.x + layout.bounds.minX) / zoom, y: (liveOffset.y + layout.bounds.minY) / zoom)
        reframe(focus: focus, center: center)
    }

    /// The library's transitions or titles, from the screen, on every change to the library.
    ///
    /// When nothing the map draws from has changed (`MapLibraryShape`: a transition's notes or cue points,
    /// a song's tempo), the new transitions are kept for what reads them and the camera is left alone, so
    /// an edit in the inspector beside the map never moves it. When the shape changes under a placed map
    /// (an import, a new transition, a rating that reorders cards), a fitted map fits again, and otherwise
    /// the focus keeps its place on screen: one request to the scroll view either way.
    ///
    /// `songs` and `mixContext` are for a lonely focus's ghost cards (`suggestions(for:)`): a change to
    /// them (a tempo or key found, a song added) counts as a new shape when it changes the ghosts in focus.
    func setLibrary(
        graph: TransitionGraph, titles: [String: String], songs: [Song] = [], mixContext: MixCheck.Context = .standalone
    ) {
        let shape = MapLibraryShape(graph: graph, titles: titles)
        let oldLayout = current
        let oldSuggestions = focusID.map { suggestions(for: $0) }
        // Stored either way, so a layout's transitions are never older than the library's (their notes and
        // cues); the same shape lays out the same map, so the canvas draws what it did.
        // The ghost cards rank every song against a lonely focus (two mix check rankings): they stay while
        // the songs and which songs lead to which stay. A rating, a note or a cue changes neither, and the
        // focus has no transitions of its own to order. The context is the library's own, made from the graph.
        let topology = Self.topology(of: graph)
        if songs != self.songs || topology != suggestionTopology { suggestionCache.removeAll() }
        suggestionTopology = topology
        self.graph = graph
        self.songs = songs
        self.mixContext = mixContext
        let reshaped = shape != libraryShape || focusID.map { suggestions(for: $0) } != oldSuggestions
        let oldOrigin = reshaped ? oldLayout.map { content(for: $0).origin } : nil
        libraryShape = shape
        if reshaped { self.titles = titles }
        libraryRevision += 1
        guard reshaped else { return }
        guard isPlaced, let oldOrigin, let focus = focusID, let new = current else { return }
        guard framing == .moved else {
            reframe(focus: focus, center: .zero)
            return
        }
        let newOrigin = content(for: new).origin
        let offset = clampedOffset(
            CGPoint(x: liveOffset.x + newOrigin.x - oldOrigin.x, y: liveOffset.y + newOrigin.y - oldOrigin.y), in: new
        )
        settle(at: offset)
    }

    /// Which songs lead to which, as a hash: what the mix check's graph factor reads (shared neighbours, a
    /// bridge, a saved reverse).
    private static func topology(of graph: TransitionGraph) -> Int {
        var hasher = Hasher()
        for id in graph.nodes {
            for edge in graph.outEdges(id) {
                hasher.combine(edge.from)
                hasher.combine(edge.to)
            }
        }
        return hasher.finalize()
    }

    /// The camera for the current framing in the current viewport, without animation. A fitted map fits again
    /// (and spreads again); one put by a refocus keeps its zoom and spreads for what's in the window now; one
    /// moved by hand keeps its spread and the point in the middle.
    private func reframe(focus: String, center: MapPoint) {
        let visible = mapSize(viewport.safeSize)
        let placement: MapCamera.Placement
        let newSpread: MapSpread
        switch framing {
        case .fitted:
            let fit = fitPlacement(focus: focus)
            (placement, newSpread) = (fit.placement, fit.spread)
        case .focused:
            newSpread = spreadFor(focus: focus, zoom: zoom)
            let one = layout(focus: focus, zoom: 1, expanded: expanded, claim: claim, textZoom: zoom, spread: newSpread)
            placement = MapCamera.Placement(
                zoom: zoom, center: MapCamera.center(for: one, zoom: zoom, visible: visible, margins: fitMargins)
            )
        case .moved:
            newSpread = spread
            placement = MapCamera.Placement(zoom: zoom, center: center)
        }
        let new = layout(focus: focus, zoom: placement.zoom, expanded: expanded, claim: claim, spread: newSpread)
        let offset = scrollOffset(centering: placement.center.scaled(placement.zoom), in: new)
        withoutAnimation {
            zoom = placement.zoom
            spread = newSpread
        }
        settle(at: framing == .moved ? clampedOffset(offset, in: new) : offset)
    }

    /// Scrolls there without animation, and again if the scroll view doesn't get there. Not again while
    /// the same point is still asked for, and on the next turn of the main queue if another request is
    /// still unanswered: a second request inside the update that moved the scroll view's insets froze the
    /// app (`MapScrollRequests`).
    private func settle(at offset: CGPoint) {
        startOffset = offset
        updateEdges(at: offset)
        switch scroll.ask(MapPoint(offset), live: MapPoint(liveOffset)) {
        case .now: send(offset)
        case .nextTurn: scheduleFlush()
        case .none: break
        }
    }

    /// A request sent now, inside the caller's transaction (a pinch's end), so the camera moves with the
    /// rest of the change. Animated ones go through `animate(to:with:_:completion:)`.
    private func request(_ offset: CGPoint) {
        scroll.sent(MapPoint(offset))
        post(offset)
        updateEdges(at: offset)
    }

    /// `change` and a request for `offset` in one transaction animated by `animation`, so the camera moves
    /// with the rest of the change (a hop, a zoom, the Show picker, "N more", the keyboard ring). The scroll
    /// view reports every step, so the request isn't re-sent; once the animation is done, it expires if the
    /// scroll view never got there (`animationEnded(_:)`), then `completion` runs.
    ///
    /// The edge fade and the slots go to where the camera is going as it starts, keeping on any fade and
    /// hidden any slot the map needs either side of the move (`updateEdges(at:during:)`), and settle on what
    /// the scroll view reports once it's done.
    private func animate(
        to offset: CGPoint, with animation: Animation, _ change: () -> Void = {},
        completion: @escaping () -> Void = {}
    ) {
        let id = scroll.sent(MapPoint(offset))
        cameraMoves += 1
        let move = cameraMoves
        cameraMove = move
        withAnimation(animation) {
            change()
            post(offset)
            updateEdges(at: offset, during: true)
        } completion: { [self] in
            animationEnded(id)
            cameraMoveEnded(move)
            completion()
        }
        // In case the completion never comes: no camera move takes a second.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            cameraMoveEnded(move)
        }
    }

    /// The animated camera move `move` is done: the fade and the slots follow the scroll view again.
    private func cameraMoveEnded(_ move: Int) {
        guard cameraMove == move else { return }
        cameraMove = nil
        updateEdges(at: liveOffset)
    }

    // MARK: - The edge fade and the add slots

    /// The canvas for `MapEdgeFade`: the fade's leading and trailing edges at the visible map's on iPad and
    /// the Mac (the camera's rect: the floating sidebar's edge, the inspector's), at the screen's on iPhone;
    /// its bottom at the canvas's; and the visible map the bars leave uncovered.
    var fadeFrame: MapEdgeFade.Frame {
        let insets = viewport.insets
        let leading = device == .phone ? 0 : insets.leading
        let trailing = device == .phone ? 0 : insets.trailing
        return MapEdgeFade.Frame(
            fade: MapRect(
                x: leading, y: 0, width: max(0, viewport.size.width - leading - trailing),
                height: viewport.size.height
            ),
            visible: MapRect(
                x: insets.leading, y: insets.top, width: viewport.safeSize.width, height: viewport.safeSize.height
            ),
            width: device.edgeFade
        )
    }

    /// Works out the fade and the slots for the canvas scrolled to `offset`, with the layout drawn now, and
    /// stores them if they've changed. `during` a camera move, a fade on now stays on and a slot hidden now
    /// stays hidden until the move ends, so nothing shows cut or partial on the way.
    private func updateEdges(at offset: CGPoint, during move: Bool = false) {
        edgeOffset = offset
        guard let layout = current, !viewport.isEmpty else { return }
        let origin = content(for: layout).origin
        var new = MapEdgeFade.state(
            layout, shift: MapPoint(x: origin.x - offset.x, y: origin.y - offset.y), in: fadeFrame
        )
        if move {
            new.fades = new.fades.union(edgeState.fades)
            new.hiddenEmpties.formUnion(
                edgeState.hiddenEmpties.intersection(layout.empties.map(\.id) + layout.suggestions.map(\.id))
            )
        }
        if ghost != nil { new.fades = new.fades.union(ghostFades) }
        guard new != edgeState else { return }
        #if DEBUG
        // For finding a fade that's missing on screen: where the fade's edges and the visible map are, and
        // which edges it's on at (`log stream --predicate 'subsystem == "com.christoforakis.starhop"'`).
        let f = fadeFrame
        Self.log.debug("Map fade: on at leading \(new.fades.leading), trailing \(new.fades.trailing), bottom \(new.fades.bottom); fade rect x \(f.fade.minX) to \(f.fade.maxX), viewport \(self.viewport.size.width)x\(self.viewport.size.height), insets leading \(self.viewport.insets.leading) trailing \(self.viewport.insets.trailing) top \(self.viewport.insets.top)")
        #endif
        // Each edge's fade grows from nothing to whole, or back, and a slot fades, with Motion.standard
        // (at once on the first placement), whatever transaction the camera moved in.
        var transaction = Transaction(animation: isPlaced ? Motion.standard.current : nil)
        transaction.disablesAnimations = !isPlaced
        withTransaction(transaction) { edgeState = new }
    }

    /// The animation that carried request `id` is done: nothing is owed for it now, even if the scroll view
    /// never got there, so a later placement for that point is sent rather than taken as on its way.
    private func animationEnded(_ id: Int) {
        guard let missed = scroll.animationEnded(id, live: MapPoint(liveOffset)) else { return }
        Self.log.debug(
            "Map camera: an animated scroll ended short of \(missed.x), \(missed.y), at \(self.liveOffset.x), \(self.liveOffset.y)"
        )
    }

    /// The camera's request, into the binding the scroll view reads.
    private func post(_ offset: CGPoint) {
        requestSerial += 1
        withMutation(keyPath: \.position) { requested.scrollTo(point: offset) }
    }

    /// A placement, sent now. A scroll view that has only just appeared can take it and stay where it was,
    /// with nothing to report (the iPad's map beside the inspector stayed at the top), so it's looked at
    /// again shortly, as a report would be: re-sent if it isn't there, within `MapScrollRequests`' limit.
    private func send(_ offset: CGPoint) {
        requestSerial += 1
        let serial = requestSerial
        withoutAnimation {
            withMutation(keyPath: \.position) { requested.scrollTo(point: offset) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.placementCheck) { [self] in
            guard requestSerial == serial else { return }
            lookAgain()
        }
    }

    /// How long after a placement it's looked at again.
    private static let placementCheck: Double = 0.2
    /// Counts requests, so a placement's second look is dropped once another has gone out.
    @ObservationIgnored private var requestSerial = 0

    /// One send on the next turn of the main queue, of whatever is owed by then.
    private func scheduleFlush() {
        DispatchQueue.main.async { [self] in
            if let offset = scroll.flush() { send(CGPoint(offset)) }
        }
    }

    /// The scroll view's offset, as it reports it.
    ///
    /// A pan moves the edge fade and the slots with it: each report is worked out against the layout (a few
    /// comparisons), and `edgeState` is written only when an edge or a slot flips. While the camera is on its
    /// way somewhere (an animated move, or a placement not yet reached) they already show where it's going.
    func scrollReported(_ offset: CGPoint) {
        liveOffset = offset
        lookAgain()
        if cameraMove == nil, scroll.pending == nil { updateEdges(at: offset) }
    }

    /// Whether the scroll view is where the camera asked: re-sent if not, within the limit.
    private func lookAgain() {
        switch scroll.reported(MapPoint(liveOffset)) {
        case .resend: scheduleFlush()
        case .gaveUp(let target):
            Self.log.error(
                "Map camera: the scroll view never reached \(target.x), \(target.y) after \(MapScrollRequests.resendLimit) re-sends; it stays at \(self.liveOffset.x), \(self.liveOffset.y)"
            )
            updateEdges(at: liveOffset)
        case .reached, .waiting: break
        }
    }

    /// What the scroll view writes back through `position`: the user's moves are kept. Its answer to the
    /// latest request changes nothing, and an older request's answer is stale, so neither is stored (two
    /// seeds written back in turn, each redrawing the canvas and asking again, was the freeze).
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
            Self.log.error(
                "Map camera: the scroll view wrote its position back over \(MapScrollRequests.writeBackLimit) times in one turn; ignoring it until the next"
            )
        }
    }

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "map")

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
        scroll.userMoved()
        framing = .moved
        // A camera move the user takes over: the fade and the slots follow the scroll view from here.
        cameraMove = nil
    }

    /// The map has gone off screen (iPhone: the Library tab, or a Song page pushed over it). Its scroll view
    /// acts on nothing and reports nothing there, so what the camera is owed is held, not re-sent or given
    /// up on: the backstop logged a false "never reached" about 0.8s after every jump made off screen.
    func disappeared() {
        screens = max(0, screens - 1)
        guard screens == 0 else { return }
        scroll.hide()
    }

    /// The map is on screen again: whatever the camera is still owed is asked for again, on the next turn,
    /// unless the scroll view reports getting there first. Traced on the off-screen tests' jumps to Wayside:
    /// the scroll view takes the binding's latest request as it comes back and reports it, before this runs
    /// (a Song page popped) or about 10ms after (the Map tab again), ahead of the turn, so nothing more goes
    /// out. Before, that was all there was: the backstop had given up on the point by then, and the only
    /// send of our own came from `setLibrary`'s reframe on appearing, which sent again only because it had.
    func appeared() {
        screens += 1
        guard screens == 1 else { return }
        guard scroll.show(live: MapPoint(liveOffset)) == .nextTurn, let owed = scroll.pending else { return }
        Self.log.debug("Map camera: back on screen, asking again for \(owed.x), \(owed.y)")
        scheduleFlush()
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

    /// The farthest step a card morphs into the focus from; a hop to a card farther out jumps.
    static let morphSteps = 2

    /// When a neighbour hop's new lines start to draw on, after the tap: as the cards land (gate round 3:
    /// from the spring's completion they started at about 850ms, with the new map sitting lineless for
    /// almost half a second). A two-step hop's held-back arrivals fade in then too, over `arrivalFade`.
    private static let traceDelay: Double = 0.38
    private static let arrivalFade: Double = 0.25
    /// A jump's lead: the old tree dims to 80% over the first 40ms after the focus moves, before the frame
    /// that builds the new tree (about 100ms of work on the simulator, during which nothing on screen can
    /// move), so the map answers in the first frame or two.
    private static let jumpLead: Double = 0.04
    private static let jumpLeadOpacity: Double = 0.8
    /// A jump: how long the old tree takes to fade out from there, when the new one starts to fade in (so
    /// the two overlap briefly at low opacity, and the sky is never empty), and how long that takes.
    private static let jumpFadeOut: Double = 0.12
    private static let jumpFadeInStart: Double = 0.02
    private static let jumpFadeIn: Double = 0.24
    /// From the new tree starting in to its first lines drawing on (200ms after the swap, as before).
    private static let jumpTraceDelay: Double = 0.18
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
    /// lines draw on, a step at a time outward.
    ///
    /// A hop to a card two steps out moves the cards twice as far, right through the places new cards take
    /// (gate final check: "Batman Theme" faded in under the gliding "brand new chanel$"), so there the new
    /// cards, "N more" slots and empty sides are held back (`held`): drawn at 0 where they'll be, with no
    /// travel, and faded in with the lines once the movers have landed.
    ///
    /// To a song that isn't on the map, or only three or four steps out (a morph that far crosses the whole
    /// map, m1-screens.md), see `jump`: Go to Song, back or forward, a tap on a far card. With Reduce
    /// Motion every refocus is a crossfade, the same way.
    func refocus(to id: String?, reduceMotion: Bool) {
        guard let id, isPlaced, let oldFocus = focusID, let old = current else {
            place(focus: id)
            return
        }
        guard id != oldFocus else { return }
        let tapped = pendingTap.flatMap { $0.songID == id ? $0 : nil }
        pendingTap = nil
        // The tapped card, else the song's nearest card (its identity is its song ID where it first
        // appears, nearest first); a hop morphs only from step 1 or 2.
        let hopCard = (tapped ?? old.cards.first { $0.id == id } ?? old.cards.first { $0.songID == id })
            .flatMap { $0.step <= Self.morphSteps ? $0 : nil }

        // The new tree spreads for the room it has at this zoom, so a quiet song's few cards fan out and a
        // busy one's don't crowd the window.
        let newSpread = spreadFor(focus: id, zoom: zoom)
        let newOne = layout(focus: id, zoom: 1, expanded: [], claim: nil, textZoom: zoom, spread: newSpread)
        let new = layout(focus: id, zoom: zoom, expanded: [], claim: nil, spread: newSpread)
        let camera = MapCamera.center(for: newOne, zoom: zoom, visible: mapSize(viewport.safeSize), margins: fitMargins)
        let offset = scrollOffset(centering: camera.scaled(zoom), in: new)

        framing = .focused
        hopSerial += 1
        let serial = hopSerial
        guard let hopCard, !reduceMotion else {
            // A moment later, as for a hop: changed inside the update that saw the focus move, the scroll
            // view and its position fed each other without end. At full motion the old tree dims first
            // (`jumpLead`), so something moves before the heavy frame.
            if reduceMotion {
                DispatchQueue.main.async { [self] in
                    guard hopSerial == serial else { return }
                    jump(to: id, from: old, to: new, spread: newSpread, offset: offset, serial: serial, reduceMotion: true)
                }
            } else {
                // The swap waits for the dim to be drawn: on a timer, its heavy frame could start before the
                // dim's first frame was made, and the map sat still for 90ms after all. The timer here only
                // stands in if the dim never finishes (a map that isn't being drawn); whichever comes first
                // swaps, and the other finds the focus already moved.
                withAnimation(.easeOut(duration: Self.jumpLead)) {
                    treeOpacity = Self.jumpLeadOpacity
                } completion: { [self] in
                    // On a turn of its own: off screen the completion runs at once, inside the update that
                    // moved the focus.
                    DispatchQueue.main.async { [self] in
                        guard hopSerial == serial, focusID != id else { return }
                        jump(to: id, from: old, to: new, spread: newSpread, offset: offset, serial: serial, reduceMotion: false)
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.jumpLead + 0.25) { [self] in
                    guard hopSerial == serial, focusID != id else { return }
                    jump(to: id, from: old, to: new, spread: newSpread, offset: offset, serial: serial, reduceMotion: false)
                }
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
        // What's on screen now, with the claim, against what's coming. Anything a hop before this one still
        // holds stays held while it's on the map, so it never pops in mid-flight.
        let shown = Self.heldKeys(current ?? old, withFocus: true)
        let coming = Self.heldKeys(new, withFocus: false)
        let arrivals = hopCard.step >= 2 ? coming.subtracting(shown) : []
        withoutAnimation { held = arrivals.union(held.intersection(coming)) }
        DispatchQueue.main.async { [self] in
            guard hopSerial == serial else { return }
            animate(to: offset, with: Motion.refocus.animation(reduceMotion: false)) {
                setFocus(id, spread: newSpread)
                world.x += p.x / zoom
                world.y += p.y / zoom
                undrawn = newEdges
            } completion: { [self] in
                guard hopSerial == serial else { return }
                withoutAnimation {
                    hopShift = .zero
                    extraContent = .zero
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.traceDelay) { [self] in
                guard hopSerial == serial else { return }
                if !held.isEmpty {
                    withAnimation(.easeOut(duration: Self.arrivalFade)) { held = [] }
                }
                trace(newEdges, in: new)
            }
        }
    }

    /// The keys `held` uses for what's in `layout`: each card's identity, each "N more" slot's, each empty
    /// side's and each ghost card's. The new focus is never held (it's the tapped card growing); the old one
    /// is a mover.
    private static func heldKeys(_ layout: MapLayout, withFocus: Bool) -> Set<String> {
        var keys = Set(layout.cards.lazy.filter { withFocus || !$0.isFocus }.map(\.id))
        keys.formUnion(layout.more.map(\.id))
        keys.formUnion(layout.empties.map(heldKey(empty:)))
        keys.formUnion(layout.suggestions.map(\.id))
        return keys
    }

    /// An empty side's key in `held`.
    static func heldKey(empty slot: MapLayout.EmptySlot) -> String {
        "empty:" + slot.id
    }

    /// A refocus that doesn't morph. Cards the two trees share would fly across the screen over the
    /// arriving ones (gate round 3: a jump across the library was a pile-up), so nothing travels.
    ///
    /// First the old tree dims to 80% over 40ms, easing out (`jumpLead`, from `refocus`), and this waits for
    /// that to be drawn: the swap below is one heavy frame (it draws both trees; about 100ms of work on the
    /// simulator) and nothing moves while it's made, so without the lead the map looked untouched for 150ms
    /// after the tap (gate final check).
    ///
    /// Then, at once and without animation, a ghost of the old tree takes its place on screen (`MapGhost`),
    /// at the lead's 80%, and under it the focus and the camera change, with the stars moved so they keep
    /// their place on screen, and the new tree is drawn at 0 (so the work of drawing it is done while the
    /// old map still shows). From the frame after the swap the ghost fades out over 120ms, easing in and out,
    /// while the new tree fades in over 240ms, starting 20ms in (at once, after a slow swap): the two trees
    /// show together for the shortest time, the brightest text stays near 40%, and the sky is never empty.
    /// Then, 200ms in as before, its lines draw on, step 1 then step 2, so the map opens outward from the
    /// focus. (The tree fades in as one layer: fading each step's cards in on its own made every card draw
    /// itself again for each step.)
    ///
    /// With Reduce Motion: a crossfade, the ghost out in 0.15s and the whole new tree in over 0.2s,
    /// overlapping by 60ms, so the sky never shows empty (gate round 3: a fade through it blinked). No card
    /// moves, no line traces.
    private func jump(
        to id: String, from old: MapLayout, to new: MapLayout, spread newSpread: MapSpread, offset: CGPoint,
        serial: Int, reduceMotion: Bool
    ) {
        let oldContent = content(for: old)
        let newOrigin = CGPoint(x: viewport.safeCenter.x - new.bounds.minX, y: viewport.safeCenter.y - new.bounds.minY)
        // A star is drawn at (its sky point − world) × zoom + the content's origin − the camera.
        let starShift = CGPoint(
            x: (newOrigin.x - offset.x - oldContent.origin.x + liveOffset.x) / zoom,
            y: (newOrigin.y - offset.y - oldContent.origin.y + liveOffset.y) / zoom
        )
        let edges = Set(new.edges.map(\.id))
        // The fade stays on where the old tree needs it while its ghost fades out over the new one.
        ghostFades = edgeState.fades
        withoutAnimation {
            ghost = MapGhost(
                id: serial, layout: old, content: oldContent, offset: liveOffset, undrawn: undrawn, held: held,
                hiddenEmpties: edgeState.hiddenEmpties, startOpacity: reduceMotion ? 1 : Self.jumpLeadOpacity,
                fade: reduceMotion ? Self.fadeOut : Self.jumpFadeOut, isJump: !reduceMotion
            )
            setFocus(id, spread: newSpread)
            world.x += starShift.x
            world.y += starShift.y
            hopShift = .zero
            extraContent = .zero
            treeOpacity = 0
            undrawn = reduceMotion ? [] : edges
            held = []
        }
        settle(at: offset)
        // The ghost fades itself from when it's first drawn (MapGhostView), and goes once it has.
        DispatchQueue.main.async { [self] in
            open(serial, reduceMotion: reduceMotion, new: new, edges: edges)
        }
    }

    /// A jump's second half: the new tree fades in (and, at full motion, its lines then draw on). This runs
    /// before the swap's frame is made, so the delays here count from then.
    ///
    /// The fade-in doesn't wait on the ghost: off screen (Show on Map from the iPhone's Library) the ghost's
    /// fade ends at once, so it had gone before this ran, and the new tree was left at 0.
    private func open(_ serial: Int, reduceMotion: Bool, new: MapLayout, edges: Set<String>) {
        if let ghost, ghost.id == serial {
            // A jump's ghost goes once it has faded (`ghostFaded`), or after this in case it never does; a
            // Reduce Motion ghost goes on this clock, as it always has.
            DispatchQueue.main.asyncAfter(deadline: .now() + ghost.fade + (reduceMotion ? 0.05 : 0.5)) { [self] in
                ghostFaded(serial)
            }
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

    /// The tree comes back into view (flown into from the sky): its fade and slots are worked out again
    /// for the viewport as it is now. While the sky showed, the tree could be laid out before the sidebar
    /// had its width, and an edge under the sidebar then went without its fade (nav gate, 2026-11-17).
    func shown() {
        updateEdges(at: edgeOffset)
    }

    /// The ghost `id` has faded out (MapGhostView): it goes. Once its fade is done rather than on a clock
    /// from `open`, which runs before the swap's frame and so came too soon after a slow one.
    func ghostFaded(_ id: Int) {
        guard ghost?.id == id else { return }
        ghost = nil
        // The old tree's fade comes off where the new one doesn't need it.
        updateEdges(at: edgeOffset)
    }

    private func setFocus(_ id: String, spread newSpread: MapSpread) {
        if let old = focusID, old != id {
            recentFoci = Array(([old] + recentFoci.filter { $0 != old && $0 != id }).prefix(2))
        }
        focusID = id
        spread = newSpread
        expanded = []
        claim = nil
        if ring != nil { ring = id }
        hoveredEdge = nil
    }

    /// Lines trace on outward, a step at a time, 50ms apart: step 1 to step 4 (`Motion.drawOn`).
    private func trace(_ ids: Set<String>, in layout: MapLayout) {
        guard !ids.isEmpty else { return }
        let steps = max(1, layout.metrics.steps)
        var byStep: [Int: Set<String>] = [:]
        for edge in layout.edges where ids.contains(edge.id) { byStep[edge.step, default: []].insert(edge.id) }
        for step in 1...steps {
            guard let batch = byStep[step] else { continue }
            withAnimation(Motion.drawOn(step: step - 1, reduceMotion: false)) {
                undrawn.subtract(batch)
            }
        }
        // Anything left (a line that moved steps) draws with the last step.
        if !undrawn.isEmpty {
            withAnimation(Motion.drawOn(step: steps - 1, reduceMotion: false)) { undrawn.removeAll() }
        }
    }

    // MARK: - Fit, zoom and expand

    /// Fit (toolbar, ⌘0, double tap on the sky).
    func fit(animated: Bool) {
        guard let focus = focusID, !viewport.isEmpty else { return }
        let fit = fitPlacement(focus: focus)
        apply(
            zoom: fit.placement.zoom, center: fit.placement.center, spread: fit.spread,
            animation: animated ? Motion.standard.current : nil
        )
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
        apply(zoom: target, center: center, spread: spread, animation: Motion.standard.current)
        framing = .moved
    }

    private func apply(zoom target: Double, center: MapPoint, spread newSpread: MapSpread, animation: Animation?) {
        guard let focus = focusID else { return }
        let new = layout(focus: focus, zoom: target, expanded: expanded, claim: nil, spread: newSpread)
        let offset = clampedOffset(scrollOffset(centering: center.scaled(target), in: new), in: new)
        guard let animation else {
            withoutAnimation {
                zoom = target
                spread = newSpread
            }
            settle(at: offset)
            return
        }
        withoutAnimation {
            extraContent = CGSize(width: liveOffset.x + viewport.size.width, height: liveOffset.y + viewport.size.height)
        }
        animate(to: offset, with: animation) {
            zoom = target
            spread = newSpread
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
            request(offset)
        }
    }

    /// "N more" expands in place; the focus stays where it is on screen.
    func expand(_ parentKey: String) {
        guard let focus = focusID else { return }
        let next = expanded.union([parentKey])
        // More cards in a column take more of the room, so the spread is worked out for them.
        let newSpread = spreadFor(focus: focus, zoom: zoom, expanded: next)
        let new = layout(focus: focus, zoom: zoom, expanded: next, claim: nil, spread: newSpread)
        userMoved()
        keepFocusOnScreen(in: new, animation: Motion.standard.current) {
            self.expanded = next
            self.spread = newSpread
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
        let fit = fitPlacement(focus: focus, show: newValue)
        let placement = fit.placement
        let new = layout(
            focus: focus, zoom: placement.zoom, expanded: expanded, claim: nil, show: newValue, spread: fit.spread
        )
        let offset = clampedOffset(scrollOffset(centering: placement.center.scaled(placement.zoom), in: new), in: new)
        withoutAnimation {
            extraContent = CGSize(width: liveOffset.x + viewport.size.width, height: liveOffset.y + viewport.size.height)
        }
        framing = .fitted
        animate(to: offset, with: Motion.standard.current) {
            show = newValue
            zoom = placement.zoom
            spread = fit.spread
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
                request(offset)
            }
            return
        }
        withoutAnimation {
            extraContent = CGSize(width: liveOffset.x + viewport.size.width, height: liveOffset.y + viewport.size.height)
        }
        animate(to: offset, with: animation, change, completion: { [self] in
            withoutAnimation { extraContent = .zero }
        })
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

    /// Scrolls just enough to bring a ringed card into view, as far as the map scrolls.
    private func reveal(_ card: MapLayout.Card, in layout: MapLayout) {
        let origin = content(for: layout).origin
        let frame = CGRect(x: card.frame.minX + origin.x, y: card.frame.minY + origin.y, width: card.frame.width, height: card.frame.height)
            .insetBy(dx: -ringMargin, dy: -ringMargin)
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
        // In the scrollable range: a card at the tree's edge asks for more than the scroll view can give,
        // which it would never report reaching.
        animate(to: clampedOffset(offset, in: layout), with: Motion.standard.current)
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}

/// Text the map's layout needs measured before it draws: whether the hero card's title takes one line or
/// two. With the same font the card uses.
@MainActor
enum MapTextFit {
    /// Lines (1 or 2) the hero card's title takes drawn at `zoom`: 17pt semibold in `width` (both at zoom
    /// 1), times the zoom. Measured at the size it's drawn at, because San Francisco spaces its letters
    /// wider as it gets smaller: "Pretty Fly (For a White Guy)" fits the Mac's hero on one line at zoom 1
    /// and needs two at 0.8.
    static func heroTitleLines(_ title: String, width: Double, zoom: Double) -> Int {
        lines(title, font: PlatformFont.systemFont(ofSize: 17 * zoom, weight: .semibold), width: width * zoom)
    }

    /// How much wider than `width` a line can measure and still count as one: the card draws a one-line
    /// title in one line, shrinking it a little if it must (`SongCard`), so a title right at the edge
    /// shrinks by 2% at most rather than leaving a second line's gap if it fits after all.
    private static let oneLineAllowance = 1.02

    private static func lines(_ text: String, font: PlatformFont, width: Double) -> Int {
        guard !text.isEmpty else { return 1 }
        return self.width(text, font: font) <= width * oneLineAllowance ? 1 : 2
    }

    private static func width(_ text: String, font: PlatformFont) -> Double {
        NSAttributedString(string: text, attributes: [.font: font])
            .boundingRect(with: CGSize(width: Double.greatestFiniteMagnitude, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil)
            .width
    }
}

/// `MapModel`'s cache of hero title lines: a title, the hero's width and the zoom it's drawn at (in
/// thousandths).
private struct HeroLineKey: Hashable {
    let text: String
    let width: Double
    let zoom: Double
}

#if canImport(UIKit)
private typealias PlatformFont = UIFont
#else
private typealias PlatformFont = NSFont
#endif

private extension MapPoint {
    init(_ point: CGPoint) {
        self.init(x: point.x, y: point.y)
    }
}

private extension CGPoint {
    init(_ point: MapPoint) {
        self.init(x: point.x, y: point.y)
    }
}
