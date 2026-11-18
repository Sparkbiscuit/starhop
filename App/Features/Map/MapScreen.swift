import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The Map (docs/design/m0-screens.md, Map): the focus song in the middle, what leads into it on one side
/// and where it goes on the other, four steps each way. Always night, in light mode too.
///
/// It follows the window's `AppModel.focusID` (a tapped card, back and forward, Go to Song, Show on Map)
/// and animates every change of focus as a hop. Toolbar: on iPhone, the focus picker (centred), back once
/// there's history, and the switch and More in one group; on iPad and the Mac, back and forward, the song as
/// title and subtitle, then the Tree and Network switch, Show in a capsule of its own, and Fit Map, Go to
/// Song and the inspector toggle. Open Backup… isn't in the Map's toolbar (the Import row, File > Open
/// Backup…, the Library's toolbar and the empty state have it).
///
/// The Map has two views (docs/design/m1-network.md): the tree, and the Network, the whole library as a star
/// chart (`NetworkLayer`). The switch is a button beside More on iPhone and a Tree and Network segmented
/// control, the first trailing item, on iPad and the Mac; in Network the Show slot holds Linked Songs and
/// All Songs, and Back and Forward stay, disabled. The view is remembered per window. Switching crossfades:
/// the tree stays in the window, faded out and asleep to touch and VoiceOver, so it comes back as it was.
struct MapScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.displayScale) private var displayScale
    @AppStorage("mapShow") private var showStorage = MapTree.Show.both.rawValue
    /// The sky or a song's tree, per window; a new window opens on the sky (docs/design/navigation.md: the
    /// Star Map is one place with two depths). A new key, so windows that remembered the tree open on the sky
    /// once after the update.
    @SceneStorage("starMapDepth") private var mode: MapMode = .network
    /// Constellations or the Wheel, per window; the Wheel the first time (star-map.md).
    @SceneStorage("starMapArrangement") private var arrangement: NetworkArrangement = .wheel
    /// The Network's Show, per window: every song by default (docs/design/usability-1.md, 2). A new key, so
    /// windows that remembered Linked Songs show every song once after the update; Show Unlinked Songs in
    /// More still turns them off.
    @SceneStorage("starMapShow") private var networkShow: NetworkShow = .all
    @State private var model = MapModel(device: .current)
    @State private var network = NetworkModel(device: .current)
    /// The Network is in the window: while it shows, and as it fades in or out.
    @State private var isNetworkPresent = false
    /// The tree's opacity: 0 while the Network shows.
    @State private var treeOpacity: Double = 1
    /// The tree's scale: it settles from 0.94 as you fly in, and shrinks back as you fly out
    /// (docs/design/navigation.md, Flying in and out).
    @State private var treeScale: CGFloat = 1
    /// Where the sky grows from and shrinks to: the star you're flying into or out of.
    @State private var skyAnchor: UnitPoint = .center
    @State private var safeFrame: CGRect = .zero
    @State private var fullFrame: CGRect = .zero

    /// The full-bleed canvas and the bars' insets, from the two frames.
    private var viewport: MapViewport {
        guard fullFrame.width > 0, safeFrame.width > 0 else { return MapViewport() }
        return MapViewport(
            size: fullFrame.size,
            insets: EdgeInsets(
                top: max(0, safeFrame.minY - fullFrame.minY), leading: max(0, safeFrame.minX - fullFrame.minX),
                bottom: max(0, fullFrame.maxY - safeFrame.maxY), trailing: max(0, fullFrame.maxX - safeFrame.maxX)
            )
        )
    }

    /// The visible area changed: the Network takes the same one as the tree's camera and the edge fade
    /// (`MapViewport`, the bars' and the floating sidebar's insets) and frames its sky in it.
    private func networkViewportChanged(to new: MapViewport) {
        network.viewport = new
        if mode == .network { network.viewportChanged(ring: network.ring(focus: app.focusID)) }
    }

    private var focusSong: Song? {
        model.focusID.flatMap { library.song($0) }
    }

    /// Where the edge fade's leading and trailing edges sit, in from the canvas's: on iPad and the Mac, the
    /// edges of the visible map, the rect the camera frames in (`MapViewport`). iPadOS 26 lays the canvas out
    /// under its floating sidebar, which is a leading inset of the sidebar's width (230 on an 11-inch iPad),
    /// so the fade starts at the sidebar's edge; beside a panel that isn't over the canvas (the inspector's
    /// column) the inset is 0 and the canvas's own edge is the panel's. In portrait the iPad's inspector
    /// covers the dimmed map as an overlay and isn't in the insets. On iPhone, the screen's edges.
    private var fadeInsets: (leading: CGFloat, trailing: CGFloat) {
        guard model.device != .phone else { return (0, 0) }
        return (model.viewport.insets.leading, model.viewport.insets.trailing)
    }

    var body: some View {
        // The screen's own frame is the part the bars leave uncovered; the map draws full bleed under them.
        Color.clear
            .overlay {
                ZStack {
                    Color.nightNavy
                        .onGeometryChange(for: CGRect.self) { proxy in
                            proxy.frame(in: .global)
                        } action: { frame in
                            fullFrame = frame
                        }
                    // The Network has no focus card for the wash to belong to: it fades out there.
                    ArtworkWash(song: mode == .network ? nil : focusSong)
                    if model.isPlaced, let layout = model.current {
                        ZStack {
                            // "Add Next…" and "Add Before…" on an empty side: the Song Picker.
                            MapCanvas(model: model, layout: layout, onAdd: { songID, side in
                                app.requestPicker(side == .before ? .before(to: songID) : .next(from: songID))
                            }, isShown: mode == .tree)
                            // The old tree, fading out over the new one after a jump or a Reduce Motion
                            // refocus.
                            if let ghost = model.ghost {
                                // Each ghost fades from whole, even one replacing another mid-fade.
                                MapGhostView(model: model, ghost: ghost)
                                    .id(ghost.id)
                            }
                        }
                        // In Network the tree stays, faded out and asleep, so it comes back as it was.
                        .scaleEffect(treeScale)
                        .opacity(treeOpacity)
                        .allowsHitTesting(mode == .tree)
                        .accessibilityHidden(mode == .network)
                        // The map's edges fade into the night where the tree runs on past them
                        // (m1-screens.md, the edge fade; MapTreeFade): a long tree trails off rather than
                        // being cut, and one that fits is crisp. The navy and the wash run on underneath.
                        .mask {
                            MapTreeFade(model: model)
                        }
                    }
                    // The Network (docs/design/m1-network.md), over the faded tree, with its own mask on the same
                    // visible rect.
                    if isNetworkPresent {
                        NetworkLayer(
                            model: network, show: $networkShow, arrangement: $arrangement, route: app.skyRoute,
                            onShowInTree: showInTree,
                            onPathTo: { from, to in app.findPath(from: from, to: to) }
                        )
                            .mask {
                                NetworkEdgeFade(
                                    leading: fadeInsets.leading, trailing: fadeInsets.trailing,
                                    width: model.device.edgeFade
                                )
                            }
                            // Flying in, the sky grows past you around the star; flying out, it settles back.
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .opacity.combined(with: .scale(scale: 1.4, anchor: skyAnchor))
                            )
                    }
                }
                .ignoresSafeArea()
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                safeFrame = frame
            }
            .modifier(SkyOverlays(mode: mode, isNetworkPresent: isNetworkPresent, arrangement: $arrangement))
            // "Reading BPM and key, 37 of 240", over the view control while the library works (KeyFinding.swift).
            .modifier(SkyKeyFindingOverlay(isShown: mode == .network && isNetworkPresent, network: network, isCompact: app.isCompact))
            // Off screen (iPhone: the other tab, a Song page pushed over the map) the camera holds what
            // it's owed, and asks again once the map is back.
            .onAppear {
                model.appeared()
                if mode == .network { network.appeared() }
            }
            .onDisappear {
                model.disappeared()
                if mode == .network { network.disappeared() }
            }
            .onChange(of: viewport) { old, new in
                model.viewport = new
                model.viewportChanged(from: old, focus: app.focusID)
                if !model.isPlaced { model.place(focus: app.focusID) }
                networkViewportChanged(to: new)
                handlePendingRequest()
            }
        .environment(\.colorScheme, .dark)
        .navigationTitle(Text(verbatim: navigationTitle))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        // iPad: the song's title and artists sit leading, after back and forward, clear of the buttons.
        .toolbarRole(app.isCompact ? .navigationStack : .editor)
        #else
        .mapWindowToolbar()
        #endif
        .modifier(MapTitle(isCompact: app.isCompact, subtitle: shownTitle.subtitle, hidesTitle: !shownTitle.title))
        .toolbar { toolbar }
        // How what's on screen is shown, in the title's menu rather than the toolbar, so the toolbar keeps
        // only actions (docs/design/navigation.md, Which toggles become what). iPad and the Mac only: on
        // iPhone the capsule is the title and More holds these, and an empty title menu still drew its
        // chevron beside the capsule (nav gate, 2026-11-17).
        .modifier(StarMapTitleMenu(isShown: !app.isCompact) { viewOptions })
        .sheet(isPresented: compactGoToSong) {
            GoToSongView(style: .sheet, onPick: goTo)
        }
        #if os(iOS)
        // From UIKit, not `.sensoryFeedback`: SwiftUI's sends its feedback from the view's place on screen,
        // read after the update, and an iPad launch crashed there reading a view the update had taken away
        // (gate, 2026-11-17, Increase Contrast).
        .onChange(of: model.focusID) {
            UISelectionFeedbackGenerator().selectionChanged()
        }
        #else
        .sensoryFeedback(.selection, trigger: model.focusID)
        #endif
        .onChange(of: library.revision, initial: true) {
            let titles = titles
            model.setLibrary(graph: library.graph, titles: titles)
            network.setLibrary(songs: library.songs, transitions: networkTransitions, titles: titles, graph: library.graph)
        }
        .onChange(of: app.focusID) { _, id in
            model.refocus(to: id, reduceMotion: reduceMotion)
            if mode == .network { network.focusChanged(to: id) }
        }
        .onChange(of: mode, initial: true) { old, new in
            modeChanged(from: old, to: new)
        }
        .modifier(SkyState(mode: $mode, selection: network.selection))
        .onChange(of: networkShow, initial: true) { _, show in
            network.setShow(show)
        }
        .focusedSceneValue(\.mapMode, $mode)
        .focusedSceneValue(\.networkShow, $networkShow)
        .focusedSceneValue(\.networkShowInTree, networkShowInTreeCommand)
        .onChange(of: app.mapRequest) {
            handlePendingRequest()
        }
        .onChange(of: model.focusID) {
            handlePendingRequest()
        }
        .onChange(of: showStorage, initial: true) { _, raw in
            model.setShow(MapTree.Show(rawValue: raw) ?? .both, animated: model.isPlaced)
        }
        .onChange(of: dynamicTypeSize.isAccessibilitySize, initial: true) { _, large in
            model.accessibilitySize = large
            network.accessibilitySize = large
        }
        .task(id: model.focusID) {
            prefetchArtwork()
        }
        #if DEBUG
        .task {
            await applyDebugZoom()
        }
        .onAppear(perform: applyDebugMode)
        #endif
    }

    #if DEBUG
    /// `-StarhopMapZoom <zoom>` (Debug builds, for the shots): two seconds in, once `-StarhopFocus` has
    /// fitted, the map zooms to that (0.6 to 1.6), as ⌘+ and ⌘− do.
    private func applyDebugZoom() async {
        guard let target = DebugFlags.double("StarhopMapZoom") else { return }
        try? await Task.sleep(for: .seconds(2))
        // In Network the chart zooms instead (0.2 to 2.5).
        if mode == .network {
            network.zoom(by: target / network.zoom)
            return
        }
        model.zoom(by: target / model.zoom)
    }

    @MainActor private static var didApplyDebugMode = false

    /// `-StarhopMapMode network|tree` and `-StarhopNetworkShow linked|all` (Debug builds, for the shots):
    /// the window opens in that view and Show, whatever it remembered. `-StarhopNetworkNoLinks YES` draws
    /// the Network as if the library had no transitions, for its empty state.
    private func applyDebugMode() {
        // Once a launch: not again each time the Map comes back.
        guard !Self.didApplyDebugMode else { return }
        Self.didApplyDebugMode = true
        if let value = DebugFlags.string("StarhopMapMode"), let debugMode = MapMode(rawValue: value.lowercased()) {
            mode = debugMode
        }
        if let value = DebugFlags.string("StarhopNetworkShow"), let show = NetworkShow(rawValue: value.lowercased()) {
            networkShow = show
        }
    }
    #endif

    /// The transitions the Network draws: all of them, or none with `-StarhopNetworkNoLinks` (Debug).
    private var networkTransitions: [StarhopCore.Transition] {
        #if DEBUG
        if DebugFlags.bool("StarhopNetworkNoLinks") { return [] }
        #endif
        return library.transitions
    }

    // MARK: - Tree and Network

    /// The switch was flipped (the toolbar, the View menu, a star shown in the tree): the tree fades out
    /// over 0.15s as the Network fades in over 0.25s from 0.1s, or the reverse; with Reduce Motion, a 0.2s
    /// crossfade. The Network opens on the whole sky.
    private func modeChanged(from old: MapMode, to new: MapMode) {
        let crossfade: Animation = .easeInOut(duration: 0.2)
        switch new {
        case .network:
            guard !isNetworkPresent else { return }
            network.enter()
            if old == new {
                // The window opened on the sky.
                treeOpacity = 0
                isNetworkPresent = true
                return
            }
            // Out: the tree shrinks to 0.94 and fades (0.25s); the sky settles from 1.4 around the star you
            // were on.
            skyAnchor = starAnchor(for: app.focusID)
            withAnimation(reduceMotion ? crossfade : .easeOut(duration: 0.25)) {
                treeOpacity = 0
                if !reduceMotion { treeScale = 0.94 }
            }
            withAnimation(reduceMotion ? crossfade : Motion.refocus.animation(reduceMotion: false).delay(0.1)) {
                isNetworkPresent = true
            }
        case .tree:
            guard isNetworkPresent else { return }
            // In: the sky grows past you around the star (0.35s) as the tree settles in from 0.94, its lines
            // drawing on.
            skyAnchor = starAnchor(for: network.ring(focus: app.focusID) ?? app.focusID)
            network.leave()
            model.shown()
            if !reduceMotion { treeScale = 0.94 }
            withAnimation(reduceMotion ? crossfade : .easeIn(duration: 0.35)) {
                isNetworkPresent = false
            }
            withAnimation(reduceMotion ? crossfade : Motion.refocus.animation(reduceMotion: false).delay(0.15)) {
                treeOpacity = 1
                treeScale = 1
            }
            if app.mapRingSongID != nil { app.mapRingSongID = nil }
        }
    }

    /// Where a star sits in the window, as a unit point, for the sky to grow from: the centre until the
    /// Star Map says where its stars are.
    private func starAnchor(for id: String?) -> UnitPoint {
        guard let id, let point = network.screenPoint(of: id), fullFrame.width > 0, fullFrame.height > 0 else {
            return .center
        }
        return UnitPoint(x: point.x / fullFrame.width, y: point.y / fullFrame.height)
    }

    /// A star shown in the tree (a tap on touch, a double click or Return on the Mac, the star's menu, its
    /// VoiceOver action): it takes the focus, the Network fades out, and the tree fits round it with its
    /// lines drawing on, as Show Map does.
    private func showInTree(_ id: String) {
        app.focus(on: id)
        app.requestMap(.reveal)
        mode = .tree
    }

    /// Song > Show in Tree, while the Network shows a ringed star.
    private var networkShowInTreeCommand: NetworkShowInTree? {
        guard mode == .network, isNetworkPresent, let ring = network.ring(focus: app.focusID) else { return nil }
        return NetworkShowInTree(songID: ring) { showInTree(ring) }
    }

    /// "23 songs, 14 transitions": what the Network shows.
    private var networkCounts: String {
        if let layout = network.layout { return NetworkText.counts(layout) }
        // Every song by default, as the Library counts them.
        let songs = networkShow == .all ? library.songs.count : library.graph.nodes.count
        return NetworkText.counts(songs: songs, transitions: library.transitions.count { !$0.isDeleted })
    }

    private var navigationTitle: String {
        if app.isCompact { return String(localized: .sectionMap) }
        if mode == .network { return String(localized: .networkViewNetwork) }
        return focusSong?.display.title ?? String(localized: .sectionMap)
    }

    /// iPad and the Mac: the focus song's artists under its title, or the Network's counts.
    private var subtitle: String? {
        if app.isCompact { return nil }
        return mode == .network ? networkCounts : focusSong?.display.artists
    }

    /// The title and subtitle where the toolbar has room for them on one line each beside its items, and
    /// nothing rather than a cut one (docs/design/m1-network.md, the title and subtitle): "Ne…" in iPad
    /// portrait read as a mistake.
    private var shownTitle: (title: Bool, subtitle: String?) {
        guard !app.isCompact, !viewport.isEmpty else { return (true, subtitle) }
        let room = MapToolbarRoom.starMapTitleRoom(barWidth: toolbarWidth, hasHistory: mode == .tree)
        guard MapToolbarRoom.fits(title: navigationTitle, in: room) else { return (false, nil) }
        return (true, subtitle.flatMap { MapToolbarRoom.fits($0, in: room) ? $0 : nil })
    }

    /// The toolbar's width on iPad and the Mac: the detail column's, and the inspector's too while it's open
    /// beside the canvas (the canvas is then narrower than the window), since the bar runs on over it. In iPad
    /// portrait the inspector covers the dimmed map instead, and the bar keeps the detail column's width.
    private var toolbarWidth: CGFloat {
        let besideInspector = app.isInspectorPresented && viewport.size.width < app.windowWidth - 1
        return viewport.safeSize.width + (besideInspector ? MapToolbarRoom.inspectorWidth : 0)
    }

    private var titles: [String: String] {
        Dictionary(library.songs.map { ($0.id, $0.display.title) }, uniquingKeysWith: { first, _ in first })
    }

    private var show: Binding<MapTree.Show> {
        Binding(
            get: { MapTree.Show(rawValue: showStorage) ?? .both },
            set: { showStorage = $0.rawValue }
        )
    }

    private var compactGoToSong: Binding<Bool> {
        Binding(
            get: { app.isCompact && app.isGoToSongPresented && app.section == .map },
            set: { if !$0 { app.isGoToSongPresented = false } }
        )
    }

    private var regularGoToSong: Binding<Bool> {
        Binding(
            get: { !app.isCompact && app.isGoToSongPresented && app.section == .map },
            set: { if !$0 { app.isGoToSongPresented = false } }
        )
    }

    // MARK: - Requests

    /// Fit, zoom and reveal from the View menu, the toolbar and the import sheet's "Show Map". In Network,
    /// zoom and Fit move the chart; "Show Map" brings the tree back and reveals it, as a star's Show in
    /// Tree does (before, it revealed the tree under a Network that stayed on top).
    private func handlePendingRequest() {
        if mode == .network, app.mapRequest?.kind == .reveal {
            mode = .tree
        }
        if mode == .network, let request = app.mapRequest, request.kind != .reveal {
            guard network.isPlaced else { return }
            app.mapRequest = nil
            switch request.kind {
            case .zoomIn: network.zoom(by: NetworkCamera.zoomStep)
            case .zoomOut: network.zoom(by: 1 / NetworkCamera.zoomStep)
            case .fit, .reveal: network.fit(animated: true)
            }
            return
        }
        guard let request = app.mapRequest, model.isPlaced else { return }
        // Zoom and Fit wait for a hop in flight; Show Map places the new focus itself.
        if request.kind != .reveal, app.focusID != model.focusID { return }
        app.mapRequest = nil
        switch request.kind {
        case .zoomIn: model.zoom(by: 1.25)
        case .zoomOut: model.zoom(by: 1 / 1.25)
        case .fit: model.fit(animated: true)
        case .reveal:
            if app.focusID != model.focusID { model.place(focus: app.focusID) }
            model.reveal(reduceMotion: reduceMotion)
        }
    }

    /// A song picked in Go to Song takes the focus once the sheet or popover has gone, so the hop is seen.
    private func goTo(_ id: String) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(app.isCompact ? 320 : 120))
            app.focus(on: id)
            // In the sky, Go to Song selects the star where it shines, rather than leaving for the tree.
            if mode == .network { network.select(id) }
        }
    }

    /// The song the iPhone's capsule names: the selected star in the sky (or the song you were last on),
    /// the focus in the tree.
    private var capsuleSong: Song? {
        if mode == .network, let id = network.selection, let song = library.song(id) { return song }
        return focusSong
    }

    /// The focus card's cover for every card a hop could grow into the focus (steps 1 and 2; a tap further
    /// out crossfades, and a four-step map has up to about 120 cards, too many focus-size covers to hold),
    /// and the sky's small copy for every card.
    private func prefetchArtwork() {
        guard let layout = model.current else { return }
        let songs = layout.cards.compactMap { library.song($0.songID) }
        let near = layout.cards.filter { $0.step <= MapModel.morphSteps }.compactMap { library.song($0.songID) }
        MapArtwork.prefetch(near, points: model.baseMetrics.focusArt * layout.metrics.zoom, scale: displayScale)
        MapArtwork.prefetch(songs, points: 60, scale: 1)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if app.isCompact {
            ToolbarItem(placement: .principal) {
                focusPicker
            }
            // Leading: Back (in the tree, with history), then Add, as in every tab (navigation.md, iPhone).
            ToolbarItemGroup(placement: .navigation) {
                Group {
                    if app.canGoBack && mode == .tree {
                        backButton
                    }
                    AddButton()
                }
                .goldToolbarTint()
            }
            // Trailing: the star button, then More.
            ToolbarItemGroup(placement: .primaryAction) {
                Group {
                    starButton
                    Menu {
                        viewOptions
                    } label: {
                        Label { Text(.mapMenuMore) } icon: { Image(systemName: "ellipsis") }
                    }
                }
                .goldToolbarTint()
            }
        } else {
            // Back and forward only in the tree, where there's song history.
            if mode == .tree {
                ToolbarItemGroup(placement: .navigation) {
                    Group {
                        backButton
                        Button {
                            app.goForward()
                        } label: {
                            Label { Text(.commandForward) } icon: { Image(systemName: "chevron.forward") }
                        }
                        .disabled(!app.canGoForward)
                        .help(Text(.commandForward))
                    }
                    .goldToolbarTint()
                }
            }
            // The place's own button, the star, alone; then Add, Search and the inspector, in the order every
            // place keeps (navigation.md, the toolbar).
            ToolbarItem(placement: .primaryAction) {
                starButton
                    .goldToolbarTint()
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItemGroup(placement: .primaryAction) {
                Group {
                    AddButton()
                    Button {
                        app.isGoToSongPresented = true
                    } label: {
                        Label { Text(.mapGoToTitle) } icon: { Image(systemName: "magnifyingglass") }
                    }
                    .help(Text(.mapGoToTitle))
                    .popover(isPresented: regularGoToSong, arrowEdge: .bottom) {
                        GoToSongView(style: .popover, onPick: goTo)
                    }
                    InspectorToolbarButton()
                }
                .goldToolbarTint()
            }
        }
    }

    private var backButton: some View {
        Button {
            app.goBack()
        } label: {
            Label { Text(.commandBack) } icon: { Image(systemName: "chevron.backward") }
        }
        .disabled(!app.canGoBack)
        .help(Text(.commandBack))
    }

    /// How the Star Map is shown: the title menu on iPad and the Mac, More on iPhone. In the tree, Before
    /// and After and Fit; in the sky, Show Unlinked Songs and Fit.
    @ViewBuilder
    private var viewOptions: some View {
        if mode == .network {
            Picker(selection: $arrangement) {
                Label { Text(.starMapConstellations) } icon: { Image.symbol(Image.hopSymbolName) }
                    .tag(NetworkArrangement.constellations)
                Label { Text(.starMapWheel) } icon: { Image(systemName: "circle.circle") }
                    .tag(NetworkArrangement.wheel)
            } label: {
                Text(.starMapArrangement)
            }
            .pickerStyle(.inline)
            Toggle(isOn: showsUnlinked) {
                Text(.starMapShowUnlinked)
            }
            if network.hasPins {
                Button {
                    network.tidyUp()
                } label: {
                    Label { Text(.starMapTidyUp) } icon: { Image(systemName: "wand.and.stars") }
                }
            }
        } else {
            showPicker
                .pickerStyle(.inline)
        }
        Divider()
        fitButton
        Divider()
        Button {
            app.findPath(from: app.focusID)
        } label: {
            Label { Text(.commandFindPath) } icon: { Image(systemName: "point.topleft.down.to.point.bottomright.curvepath") }
        }
        .disabled(library.isEmpty)
    }

    /// Show Unlinked Songs: the sky's All Songs, as a checked item.
    private var showsUnlinked: Binding<Bool> {
        Binding(
            get: { networkShow == .all },
            set: { networkShow = $0 ? .all : .linked }
        )
    }

    private var showTitle: LocalizedStringResource {
        switch MapTree.Show(rawValue: showStorage) ?? .both {
        case .both: .mapShowBoth
        case .before: .mapShowBefore
        case .after: .mapShowAfter
        }
    }

    private var showPicker: some View {
        Picker(selection: show) {
            Text(.mapShowBoth).tag(MapTree.Show.both)
            Text(.mapShowBefore).tag(MapTree.Show.before)
            Text(.mapShowAfter).tag(MapTree.Show.after)
        } label: {
            Text(.mapShow)
        }
        .pickerStyle(.menu)
    }

    private var fitButton: some View {
        Button {
            if mode == .network {
                network.fit(animated: true)
            } else {
                model.fit(animated: true)
            }
        } label: {
            Label { Text(.mapFit) } icon: { Image(systemName: "scope") }
        }
    }

    // MARK: - The star button

    /// The star button (navigation.md, The star button), on every device: in the tree it shows the hop
    /// and goes out to the sky; in the sky it shows the tree's glyph and goes into the selected star, or the
    /// song you were last on. One width for both symbols, so nothing beside it moves.
    private var starButton: some View {
        Button {
            mode = mode.other
        } label: {
            Label {
                Text(mode == .tree ? .networkViewShowNetwork : .networkViewShowTree)
            } icon: {
                Image.symbol(Self.symbol(mode.other))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: mode)
                    .frame(width: 30)
            }
        }
        .disabled(library.isEmpty)
        .help(Text(mode == .tree ? .networkViewShowNetwork : .networkViewShowTree))
        .accessibilityIdentifier("map.starButton")
    }

    /// The hop (the Starhop mark's own glyph) for the sky; the tree's own glyph for a song's tree.
    private static func symbol(_ mode: MapMode) -> String {
        mode == .tree ? "point.3.connected.trianglepath.dotted" : Image.hopSymbolName
    }

    /// The capsule's widest on iPhone: as wide as it can be (up to 220pt) and still sit in the middle of the
    /// bar, clear of the switch and More (one 104pt glass group, 16pt from the edge) by 14pt. The bar centres
    /// a title only with more than about 12pt to spare; with less it puts it at the leading edge, as the gate
    /// found (2026-11-17), so 134pt on a 402pt iPhone. Below that the capsule takes its song's own width, as
    /// in M0, so a short title is never cut (a fixed 130 clipped "Wasted": AuditTests.testMapWithWasted). The
    /// back button, 44pt at the other side, comes and goes without moving it.
    private var capsuleWidth: CGFloat {
        let width = viewport.isEmpty ? 402 : viewport.size.width
        return min(220, max(120, width - 2 * (16 + 104 + 14)))
    }

    /// iPhone's principal item, centred: the focus song's art, its title and a chevron; opens Go to Song.
    @ViewBuilder
    private var focusPicker: some View {
        if let song = capsuleSong {
            Button {
                app.isGoToSongPresented = true
            } label: {
                HStack(spacing: 8) {
                    FocusPickerSong(song: song)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.ink2)
                }
                .padding(.leading, 6)
                .padding(.trailing, 10)
                .frame(maxWidth: capsuleWidth)
                .frame(height: 36)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            // As the bar's own titles do: the text stops growing at xxxLarge, and a long press at the
            // accessibility sizes shows the whole title in the Large Content Viewer.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityShowsLargeContentViewer {
                Text(verbatim: song.display.title)
            }
            .accessibilityLabel(Text(verbatim: song.display.title))
            .accessibilityHint(Text(.mapGoToTitle))
        }
    }
}

/// The focus picker's art and title, changing together on a refocus, on one 240ms timeline: the old pair
/// fades out in the first 50ms, the picker then takes the new title's width over 60ms while it's empty, and
/// the new pair fades in over the last 130ms, so the title never runs over the chevron (gate round 3: the art
/// flipped on the first frame while the old title stayed, then the two titles overlapped for 150ms; gate
/// final check: the new title faded in at the old width, over the chevron, for 90ms). One animated value
/// drives all three steps: chained completions came about 100ms late while the hop was drawing.
private struct FocusPickerSong: View {
    let song: Song

    /// The song on its way out, and the one coming in: the picker takes up a new song only here, so the
    /// update that brings it (inside the hop's spring) changes nothing it draws.
    @State private var outgoing: Song?
    @State private var incoming: Song?
    /// Each change runs `value` the other way, 1 to 0 then 0 to 1, so a change never has to reset it
    /// first, and one that overtakes another carries on from where that one had got to.
    @State private var changes = 0
    @State private var value: Double = 1

    private static let duration: Double = 0.24

    var body: some View {
        FocusPickerSwap(
            outgoing: outgoing, incoming: incoming ?? song, value: value, runsDown: changes % 2 == 1
        )
        .onChange(of: song) { previous, new in
            // What the picker shows: the song it last took up, or the one it started with.
            let old = incoming ?? previous
            guard old.id != new.id else {
                // The same song, edited: shown as it is now.
                incoming = new
                return
            }
            let swap: Transaction = {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                return transaction
            }()
            withTransaction(swap) {
                outgoing = old
                incoming = new
                changes += 1
            }
            let target: Double = changes % 2 == 1 ? 0 : 1
            let change = changes
            withAnimation(.linear(duration: Self.duration)) {
                value = target
            } completion: {
                // Done: the old pair leaves the picker altogether (at 0 it still read as clipped text).
                guard changes == change else { return }
                withTransaction(swap) { outgoing = nil }
            }
        }
    }
}

/// The picker's pair, and during a change the old one too: the old pair fading out, the width going from
/// the old pair's to the new one's, then the new pair fading in, all along `progress` (`FocusPickerSong`).
/// The old pair is hidden from VoiceOver, and gone once the change is done.
private struct FocusPickerSwap: View, Animatable {
    let outgoing: Song?
    let incoming: Song
    /// Animates; `progress` is this, or 1 minus it when the change runs it down.
    var value: Double
    let runsDown: Bool

    nonisolated var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    /// Where the old pair has gone (50ms of 240) and where the width has arrived (110ms).
    private static let outEnd = 0.21
    private static let resizeEnd = 0.46

    /// 0 as the change starts, 1 once it's done.
    private var progress: Double { runsDown ? 1 - value : value }

    private func ramp(_ from: Double, _ to: Double) -> Double {
        min(max((progress - from) / (to - from), 0), 1)
    }

    var body: some View {
        let out = ramp(0, Self.outEnd)
        let resize = ramp(Self.outEnd, Self.resizeEnd)
        let arrive = ramp(Self.resizeEnd, 1)
        FocusPickerSwapLayout(resize: resize * resize * (3 - 2 * resize)) {
            if let outgoing {
                FocusPickerPair(song: outgoing)
                    .opacity(1 - out * out)
                    .accessibilityHidden(true)
            }
            FocusPickerPair(song: incoming)
                .opacity(outgoing == nil ? 1 : 1 - (1 - arrive) * (1 - arrive))
        }
        // The focus changes inside the hop's spring: none of it reaches the pairs, which follow `progress`
        // alone (with it, the new title crossfaded with the old one and the pairs' opacities sprang).
        .animation(nil, value: incoming.id)
    }
}

/// The picker's art and title.
private struct FocusPickerPair: View {
    let song: Song

    var body: some View {
        HStack(spacing: 8) {
            MapArtwork(song: song, size: 22, requestSize: 22, cornerRadius: 5)
            Text(verbatim: song.display.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .contentTransition(.identity)
        }
    }
}

/// The pairs at the leading edge, one over the other: during a change, as wide as the old pair at `resize`
/// 0 and the new one at 1; otherwise as wide as the one pair (each as wide as it needs, up to what's
/// offered, past which its title truncates).
private struct FocusPickerSwapLayout: Layout {
    let resize: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let last = subviews.last else { return .zero }
        let b = fitted(last, proposal)
        guard subviews.count == 2 else { return b }
        let a = fitted(subviews[0], proposal)
        return CGSize(width: a.width + (b.width - a.width) * resize, height: max(a.height, b.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let size = fitted(subview, proposal)
            subview.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(size))
        }
    }

    private func fitted(_ subview: LayoutSubview, _ proposal: ProposedViewSize) -> CGSize {
        let ideal = subview.sizeThatFits(.unspecified)
        guard let width = proposal.width, width < ideal.width else { return ideal }
        return subview.sizeThatFits(ProposedViewSize(width: width, height: proposal.height))
    }
}

/// The inspector toggle, last in the toolbar on iPad and the Mac.
struct InspectorToolbarButton: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Button {
            app.toggleInspector()
        } label: {
            Label {
                Text(app.isInspectorPresented ? .commandHideInspector : .commandShowInspector)
            } icon: {
                Image(systemName: "sidebar.trailing")
            }
        }
        .help(Text(app.isInspectorPresented ? .commandHideInspector : .commandShowInspector))
    }
}

extension View {
    /// The Mac's window toolbar over the night sky (the Map and its empty state): no background of its own,
    /// so the sky runs on under the bar and its glass controls float on it, as on the iPad. The Mac drew a
    /// flat grey band with a rule under it there, and the sky began below the rule (Mac gate).
    @ViewBuilder
    func mapWindowToolbar() -> some View {
        #if os(macOS)
        toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        #else
        self
        #endif
    }

    /// Toolbar glyphs in `goldText` on iPhone and iPad, whatever path built the bar (the root's tint didn't
    /// always reach the Map's items). The Mac keeps the system's.
    func goldToolbarTint() -> some View {
        #if os(iOS)
        tint(Color.goldText)
        #else
        self
        #endif
    }
}

/// The song's artists or the Network's counts under the title on iPad and the Mac (empty where they don't
/// fit), and the title left out of the bar where there's no room for it whole; it stays the window's name.
/// The same views whatever fits, so the map under them is never made again when the room changes. iPhone
/// has neither: its capsule is the title.
private struct MapTitle: ViewModifier {
    let isCompact: Bool
    let subtitle: String?
    let hidesTitle: Bool

    func body(content: Content) -> some View {
        if isCompact {
            content
        } else {
            content
                .navigationSubtitle(Text(verbatim: subtitle ?? ""))
                .toolbar(removing: hidesTitle ? .title : nil)
        }
    }
}

extension MapDevice {
    /// The kind of screen this runs on.
    @MainActor static var current: MapDevice {
        #if os(macOS)
        .mac
        #else
        UIDevice.current.userInterfaceIdiom == .pad ? .pad : .phone
        #endif
    }
}

/// The Star Map's title menu, on iPad and the Mac only.
private struct StarMapTitleMenu<Items: View>: ViewModifier {
    let isShown: Bool
    @ViewBuilder let items: () -> Items

    func body(content: Content) -> some View {
        if isShown {
            content.toolbarTitleMenu { items() }
        } else {
            content
        }
    }
}

/// How the sky is arranged (docs/design/navigation.md, The arrangement control): a floating glass capsule,
/// bottom centre, with Constellations and the Wheel as two icon segments. The chosen one is a lifted pill
/// with a gold glyph; VoiceOver and the tooltips say their names.
private struct StarMapArrangementControl: View {
    @Binding var arrangement: NetworkArrangement
    @Namespace private var pill

    var body: some View {
        GlassEffectContainer(spacing: 0) {
            HStack(spacing: 0) {
                segment(.constellations, symbol: Image.hopSymbolName, title: .starMapConstellations)
                segment(.wheel, symbol: "circle.circle", title: .starMapWheel)
            }
            .padding(3)
            .glassEffect(.regular, in: Capsule())
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(.starMapArrangement))
    }

    private func segment(_ value: NetworkArrangement, symbol: String, title: LocalizedStringResource) -> some View {
        let isOn = arrangement == value
        return Button {
            withAnimation(Motion.standard.current) { arrangement = value }
            Haptics.selection()
        } label: {
            Image.symbol(symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(isOn ? Color.goldText : Color.ink2)
                .frame(width: 52, height: 36)
                .background {
                    if isOn {
                        Capsule()
                            .fill(Color.surface3.opacity(0.9))
                            .matchedGeometryEffect(id: "pill", in: pill)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(Text(title))
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("starMap.arrangement.\(value.rawValue)")
    }
}

/// The path the sky is showing (Find a Path's Show in the Sky): its two ends and how many songs between, with
/// a way to clear it.
private struct SkyRouteChip: View {
    let route: [String]
    let onClear: () -> Void

    @Environment(LibraryModel.self) private var library

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                .foregroundStyle(.goldText)
                .accessibilityHidden(true)
            Text(.routeChainName(title(route.first), title(route.last)))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Button(action: onClear) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.ink3)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(.routeClear))
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: Capsule())
    }

    private func title(_ id: String?) -> String {
        id.flatMap { library.song($0)?.display.title } ?? ""
    }
}

/// Over the sky: how it's arranged (bottom centre) and the path it's showing, if any (top).
private struct SkyOverlays: ViewModifier {
    let mode: MapMode
    let isNetworkPresent: Bool
    @Binding var arrangement: NetworkArrangement

    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if mode == .network && isNetworkPresent {
                    StarMapArrangementControl(arrangement: $arrangement)
                        .padding(.bottom, app.isCompact ? 12 : 20)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .top) {
                if mode == .network, isNetworkPresent, let route = app.skyRoute, route.count > 1 {
                    SkyRouteChip(route: route) {
                        withAnimation(Motion.standard.current) { app.skyRoute = nil }
                    }
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(Motion.standard, value: app.skyRoute)
    }
}

/// Keeps the window's model told what the Star Map shows (the sky, and its selected star), so Jot and Find a
/// Path start from that star; and goes out to the sky when Find a Path shows a path there.
private struct SkyState: ViewModifier {
    @Binding var mode: MapMode
    let selection: String?

    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content
            .onChange(of: mode, initial: true) { _, new in
                app.isSkyShowing = new == .network
            }
            .onChange(of: selection, initial: true) { _, id in
                app.skySelectionID = id
            }
            .onChange(of: app.skyRoute) { _, route in
                if route != nil, mode != .network { mode = .network }
            }
    }
}
