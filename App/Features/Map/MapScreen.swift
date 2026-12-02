import StarhopCore
import SwiftUI
import TipKit
#if os(iOS)
import UIKit
#endif

/// The Star Map: one map you can look at three ways, far to near (docs/design/usability-1.md, 1), switched by
/// one text-labelled segmented control, Keys · Links · One Song (`MapViewKind`):
/// - **Keys** and **Links** are the sky, the whole library as a star chart (`NetworkLayer`), arranged on the
///   Wheel or in Constellations.
/// - **One Song** is the tree: the focus song in the middle, what leads into it on one side and where it goes
///   on the other, four steps each way. It follows the window's `AppModel.focusID` and animates every change
///   of focus as a hop. It opens on the star selected in the sky, else the last focus.
///
/// The control sits bottom centre in glass on iPhone, above the tab bar, and in the toolbar's principal place
/// on iPad and the Mac; the View menu has the three on ⌥⌘1 to ⌥⌘3, with ⌘↓ and ⌘↑ as extra shortcuts in and
/// out. The view is remembered per window (Keys the first time). Switching between the sky and the tree
/// crossfades: the tree stays in the window, faded out and asleep to touch and VoiceOver, so it comes back as
/// it was.
///
/// Toolbar (docs/design/navigation.md): on iPhone, the pencil (Jot) leading, the plain title "Star Map", and
/// Go to Song's magnifier then More trailing; no Back, since on the map's root there's none. On iPad and the
/// Mac, Back and Forward through One Song's songs (One Song only), the view control, then More, and Add, Go
/// to Song and the inspector. More holds Find a Path, then how the view is shown: Show Unlinked Songs, Fit
/// Map and Tidy Up in the sky; Before and After and Fit Map in One Song. In the sample sky, where the bar is short of
/// room, Go to Song, "Star Map", "Sample sky" and then (iPad) the inspector give way in that order, each whole; the
/// view control, Use My Songs, Jot and More never do (`sampleGivesWay`).
struct MapScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    /// The sample sky shows: "Sample sky" under the title, Use My Songs in the bar, Leave the Sample in More.
    @Environment(\.isSampleSky) private var isSampleSky
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.displayScale) private var displayScale
    @AppStorage("mapShow") private var showStorage = MapTree.Show.both.rawValue
    /// The sky or a song's tree, per window; a new window opens on the sky. With `arrangement` it makes the
    /// view the control shows (`view`): Keys the first time.
    @SceneStorage("starMapDepth") private var mode: MapMode = .network
    /// The sky's arrangement, per window: the Wheel (Keys) the first time, and the last sky view while One
    /// Song shows (⌘↑ goes back to it).
    @SceneStorage("starMapArrangement") private var arrangement: NetworkArrangement = .wheel
    /// The window's own pick of Keys or Links (the control, the View menu): until it makes one, the sky opens
    /// on Links while no song has a key (`openOnLinksWhileNoKeys`).
    @SceneStorage("starMapArrangementPicked") private var arrangementPicked = false
    /// The Network's Show, per window: every song by default (docs/design/usability-1.md, 2). A new key, so
    /// windows that remembered Linked Songs show every song once after the update; Show Unlinked Songs in
    /// More still turns them off.
    @SceneStorage("starMapShow") private var networkShow: NetworkShow = .all
    /// The window's tree and sky (`WindowMap`): they outlive this screen, so the map stays as it was when
    /// the window folds, opens out or comes back to the Map.
    @Environment(WindowMap.self) private var map
    /// The sizes this window's map takes: the iPhone's while it's compact, the iPad's while it's regular.
    @WindowDevice private var device
    /// A touchscreen MacBook: the sky takes a finger's taps and long presses.
    @Environment(\.isTouchScreen) private var isTouchScreen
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

    private var model: MapModel { map.tree }
    private var network: NetworkModel { map.sky }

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

    /// The visible area or the window's sizes changed (the bars settling, the inspector, a rotation, an
    /// iPhone Duo folding or opening out). The models keep the last area they were given, so a screen made
    /// again for the same window (the other root after a fold, the Map section coming back) starts from it
    /// rather than from nothing: the camera keeps its framing instead of fitting afresh. A screen that hasn't
    /// measured itself yet has nothing to give.
    private func stageChanged(to stage: MapStage) {
        // Nor does a probe: the Mac's split view lays the column out at 100x52 for a moment while the window
        // resizes, and taken as the map's area that refitted the camera to it and back (2026-11-29).
        guard !stage.viewport.isEmpty, !stage.viewport.isProbe else { return }
        let previous = model.viewport
        if previous != stage.viewport || model.device != stage.device || network.device != stage.device {
            model.setDevice(stage.device)
            network.device = stage.device
            model.viewport = stage.viewport
            model.viewportChanged(from: previous, focus: app.focusID)
            if !model.isPlaced { model.place(focus: app.focusID) }
            networkViewportChanged(to: stage.viewport)
        }
        handlePendingRequest()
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
                            model: network, arrangement: $arrangement, route: app.skyRoute,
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
            .modifier(MapOverlays(
                mode: mode, isNetworkPresent: isNetworkPresent, view: viewBinding, network: network, show: $networkShow
            ))
            #if os(macOS)
            .background { MapViewShortcuts(isOneSong: mode == .tree, skyView: skyView, show: switchView) }
            #else
            .background {
                if !app.isCompact { MapViewShortcuts(isOneSong: mode == .tree, skyView: skyView, show: switchView) }
            }
            #endif
            // Off screen (iPhone: the other tab, a Song page pushed over the map) the camera holds what
            // it's owed, and asks again once the map is back.
            .onAppear {
                model.appeared()
                if mode == .network { network.appeared() }
                // The window's map outlives this screen (`WindowMap`): a focus that moved while it was away
                // (Show in Star Map from another section) is placed as a first look would be.
                if model.isPlaced, app.focusID != model.focusID { model.place(focus: app.focusID) }
                // Show in Star Map made while the Map wasn't there (another tab or section): the sky takes it
                // now. Only the sky's: the tree's requests wait for its camera (`viewport`).
                if case .showStar = app.mapRequest?.kind { handlePendingRequest() }
            }
            .onDisappear {
                model.disappeared()
                if mode == .network { network.disappeared() }
            }
            .onChange(of: MapStage(viewport: viewport, device: device), initial: true) { _, stage in
                stageChanged(to: stage)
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
        .modifier(MapTitle(isCompact: app.isCompact, isSample: isSampleSky, subtitle: shownTitle.subtitle, hidesTitle: !shownTitle.title))
        .toolbar { toolbar }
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
            // A first song in an empty sky: it opens on Links if none has a key yet.
            if mode == .network, network.layout?.stars.isEmpty ?? true { openOnLinksWhileNoKeys() }
            model.setLibrary(graph: library.graph, titles: titles, songs: library.songs, mixContext: library.mixContext)
            network.setLibrary(
                songs: library.songs, transitions: networkTransitions, titles: titles, graph: library.graph,
                aliases: library.aliases
            )
        }
        .onChange(of: app.focusID) { _, id in
            model.refocus(to: id, reduceMotion: reduceMotion)
            if mode == .network { network.focusChanged(to: id) }
        }
        #if DEBUG
        .takeDirector(.map, ready: mode == .network && arrangement == .constellations && network.isPlaced && !library.songs.isEmpty) { action, _ in
            performTake(action)
        }
        #endif
        .onChange(of: mode, initial: true) { old, new in
            modeChanged(from: old, to: new)
        }
        .modifier(SkyState(mode: $mode, selection: network.selection))
        .modifier(SkyLibraryWork(network: network))
        .onChange(of: networkShow, initial: true) { _, show in
            network.setShow(show)
        }
        .onChange(of: isTouchScreen, initial: true) { _, touch in
            network.isTouchScreen = touch
        }
        .focusedSceneValue(\.mapView, viewBinding)
        .focusedSceneValue(\.networkShow, $networkShow)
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

    /// Plays the map takes through the same selection, card and view controls as a tap (video.md).
    private func performTake(_ action: TakeDirector.Action) {
        switch action {
        case .command(.intro):
            network.playIntro()
        case .command(.oneSong):
            if let id = library.song(titleContaining: "Say It Slower")?.id {
                network.select(id)
                showInTree(id)
            }
        case .command(.cherryLightsCard):
            if let song = library.song(titleContaining: "Cherry Lights"),
               let card = model.current?.cards.first(where: { $0.songID == song.id && $0.step == 1 }) {
                model.tap(card, app: app)
            }
        case .command(.route):
            let titles = ["Velvet Static", "Last Tram Home", "Low Orbit", "Glasshouse", "Tidewater"]
            let ids = titles.compactMap { library.song(titleContaining: $0)?.id }
            guard ids.count == titles.count else { return }
            app.skyRoute = ids
            network.setRoute(ids)
        case .command(.velvetStatic):
            network.select(library.song(titleContaining: "Velvet Static")?.id)
        case .command(.keys):
            switchView(to: .keys)
        case .command(.cherryLights):
            network.select(library.song(titleContaining: "Cherry Lights")?.id)
        default:
            break
        }
    }

    /// `-StarhopMapMode keys|links|onesong` (and the old `network` and `tree`) and `-StarhopNetworkShow
    /// linked|all` (Debug builds, for the shots): the window opens in that view and Show, whatever it
    /// remembered. `-StarhopNetworkNoLinks YES` draws the Network as if the library had no transitions, for
    /// its empty state (`SkyNoLinksLine`: the line under Links, and Show All Songs under Linked Songs).
    private func applyDebugMode() {
        // Once a launch: not again each time the Map comes back.
        guard !Self.didApplyDebugMode else { return }
        Self.didApplyDebugMode = true
        if let value = DebugFlags.string("StarhopMapMode"), let debug = MapViewKind.debugValue(value) {
            if let debugArrangement = debug.arrangement {
                arrangement = debugArrangement
                arrangementPicked = true
            }
            mode = debug.mode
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
            if old == new, network.isEntered {
                // The window's sky is already up (`WindowMap`), made again for the other root or the Map
                // section coming back: it shows as it was, its camera and selection kept.
                treeOpacity = 0
                isNetworkPresent = true
                return
            }
            if old == new { openOnLinksWhileNoKeys() }
            // The arrangement the window chose while the sky was away (Keys or Links, Show in Star Map):
            // the sky opens in it rather than morphing there.
            network.setArrangement(arrangement, animated: false)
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

    /// A star shown in One Song (a double tap, Return, the star's menu, its VoiceOver action, One Song with
    /// a star selected): it takes the focus, the sky fades out, and the tree fits round it with its lines
    /// drawing on.
    private func showInTree(_ id: String) {
        app.focus(on: id)
        app.requestMap(.reveal)
        mode = .tree
    }

    /// Keys is the sky's first view, but a window that hasn't picked one opens the sky on Links while no song
    /// has a key yet: in Keys a first jot's two songs waited in the "No key yet" cluster, too close together for
    /// the line between them, until their keys came (first-use walk, 2026-11-24). Only as the window opens on
    /// the sky or while the sky has no stars up, so the view never changes under you, and never back to Keys on
    /// its own.
    private func openOnLinksWhileNoKeys() {
        guard !arrangementPicked, arrangement == .wheel, !library.songs.isEmpty,
              !library.songs.contains(where: { $0.effectiveKey != nil }) else { return }
        arrangement = .constellations
        network.setArrangement(.constellations, animated: false)
    }

    /// The view the control shows: Keys, Links or One Song.
    private var view: MapViewKind {
        MapViewKind(mode: mode, arrangement: arrangement)
    }

    /// The sky view the window last used, Keys or Links: where ⌘↑ goes back to from One Song.
    private var skyView: MapViewKind {
        MapViewKind(mode: .network, arrangement: arrangement)
    }

    /// The control, the View menu and the debug flag set the view through this.
    private var viewBinding: Binding<MapViewKind> {
        Binding(get: { view }, set: { switchView(to: $0) })
    }

    /// Goes to a view. Keys and Links are the sky's two arrangements (switching between them morphs); One
    /// Song opens on the star selected in the sky, else on the last focus.
    private func switchView(to kind: MapViewKind) {
        guard kind != view else { return }
        if let target = kind.arrangement {
            arrangementPicked = true
            arrangement = target
            mode = .network
            return
        }
        if mode == .network, let id = network.selection, library.song(id) != nil {
            showInTree(id)
        } else {
            mode = .tree
        }
    }

    /// Show in Star Map and Go to Song in the sky (docs/design/usability-1.md, 3): the sky, in Keys or Links as
    /// the window last had it (Links from One Song); unlinked songs shown if this one is unlinked and they
    /// were hidden; and the star selected, its nameplate up, the camera on it, once the sky has placed it.
    private func showStar(_ id: String) {
        if networkShow == .linked, isUnlinked(id) { networkShow = .all }
        if mode == .tree {
            arrangement = .constellations
            mode = .network
        }
        network.showStar(id)
    }

    /// A song with no transitions in or out: the sky's Linked Songs leaves it out.
    private func isUnlinked(_ id: String) -> Bool {
        let degree = library.graph.degree(of: id)
        return degree.outgoing + degree.incoming == 0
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

    /// iPad and the Mac: the focus song's artists under its title, or the Network's counts. In the sample sky, on
    /// every device, "Sample sky" in their place.
    private var subtitle: String? {
        if isSampleSky { return String(localized: .sampleSubtitle) }
        if app.isCompact { return nil }
        return mode == .network ? networkCounts : focusSong?.display.artists
    }

    /// The title and subtitle where the toolbar has room for them on one line each beside its items, and
    /// nothing rather than a cut one (docs/design/m1-network.md, the title and subtitle): "Ne…" in iPad
    /// portrait read as a mistake.
    private var shownTitle: (title: Bool, subtitle: String?) {
        #if os(iOS)
        // The sample sky, on iPhone and iPad: the title and "Sample sky" until the bar's room says otherwise, in the
        // order `sampleGivesWay` keeps. Once "Star Map" leaves, "Sample sky" alone is an item of its own
        // (`sampleSkyLine`), since the bar's subtitle goes with its title.
        if isSampleSky { return sampleGivesWay < .starMap ? (true, subtitle) : (false, nil) }
        #endif
        guard !app.isCompact, !viewport.isEmpty else { return (true, subtitle) }
        let room = MapToolbarRoom.starMapTitleRoom(
            barWidth: toolbarWidth, hasHistory: mode == .tree,
            viewTitles: MapViewKind.allCases.map { String(localized: $0.title) },
            trailingWord: isSampleSky ? String(localized: .sampleUseMine) : nil
        )
        guard MapToolbarRoom.fits(title: navigationTitle, in: room) else { return (false, nil) }
        return (true, subtitle.flatMap { MapToolbarRoom.fits($0, in: room) ? $0 : nil })
    }

    /// In the sample sky, what has left the bar for room, on iPhone and iPad alike (docs/design/sample-sky.md, the bar
    /// when it's short of room): Go to Song, then "Star Map", then "Sample sky", then on iPad the inspector, each
    /// whole. The view control, Use My Songs, Jot and More never leave, and nothing is cut with "…" (N4, N8, N15).
    /// iOS 26 leaves the title out before any item, or cuts it on iPhone, so the app decides by the bar's room
    /// (`MapToolbarRoom`); on iOS 27 `visibilityPriority` sends Go to Song and the inspector to the bar's overflow
    /// menu in the same order, should that misjudge (`givesWay`). Outside the sample, and on the Mac, nothing.
    private var sampleGivesWay: MapToolbarRoom.SampleGivesWay {
        #if os(iOS)
        guard isSampleSky else { return .nothing }
        let measured: MapToolbarRoom.SampleGivesWay
        let word = String(localized: .sampleUseMine)
        let textScale = MapToolbarRoom.barTextScale(dynamicTypeSize)
        if app.isCompact {
            guard app.windowWidth > 0 else { return .nothing }
            measured = MapToolbarRoom.samplePhoneGivesWay(
                barWidth: app.windowWidth, trailingWord: word, textScale: textScale, title: navigationTitle,
                subtitle: String(localized: .sampleSubtitle)
            )
        } else {
            guard !viewport.isEmpty else { return .nothing }
            // The bar runs from the sidebar's edge (or the window's, with Show Sidebar, while the sidebar is away) to
            // the window's trailing edge, over the inspector too: 920 on the 11-inch in landscape beside the sidebar
            // and the inspector, where `toolbarWidth` counts only the map's 560.
            let leading = max(0, safeFrame.minX)
            let barWidth = app.windowWidth > leading ? app.windowWidth - leading : toolbarWidth
            measured = MapToolbarRoom.sampleGivesWay(
                barWidth: barWidth, showsSidebarButton: leading < 1, hasHistory: mode == .tree && showsHistoryButtons,
                viewTitles: MapViewKind.allCases.map { String(localized: $0.title) }, trailingWord: word,
                textScale: textScale, title: navigationTitle, subtitle: String(localized: .sampleSubtitle)
            )
        }
        #if DEBUG
        // `-StarhopSampleGivesWay goToSong|starMap|sampleSky|inspector`: at least that far, for the gate's shots of
        // the steps a simulator's bar doesn't reach by itself.
        if let least = Self.debugSampleGivesWay, least > measured {
            return app.isCompact && least == .inspector ? .sampleSky : least
        }
        #endif
        return measured
        #else
        return .nothing
        #endif
    }

    #if DEBUG
    private static let debugSampleGivesWay: MapToolbarRoom.SampleGivesWay? = DebugFlags.string("StarhopSampleGivesWay")
        .flatMap { name in MapToolbarRoom.SampleGivesWay.allCases.first { "\($0)".lowercased() == name.lowercased() } }
    #endif

    /// Go to Song in the bar: everywhere but a sample sky's bar short of room, where More holds it.
    private var barHoldsGoToSong: Bool { sampleGivesWay < .goToSong }

    /// "Sample sky" alone, where "Star Map" has left the sample sky's bar and it hasn't yet.
    private var barHoldsSampleSkyAlone: Bool { sampleGivesWay == .starMap }

    /// The inspector button in the bar: everywhere but the sample sky's iPad bar at its shortest, where More holds
    /// it as Show Inspector or Hide Inspector.
    private var barHoldsInspector: Bool { sampleGivesWay < .inspector }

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
            get: { !app.isCompact && app.isGoToSongPresented && app.section == .map && barHoldsGoToSong },
            set: { if !$0 { app.isGoToSongPresented = false } }
        )
    }

    /// Go to Song's popover from More, while the sample sky's narrow iPad bar has put its button away.
    private var goToSongOverMore: Binding<Bool> {
        Binding(
            get: { !app.isCompact && app.isGoToSongPresented && app.section == .map && !barHoldsGoToSong },
            set: { if !$0 { app.isGoToSongPresented = false } }
        )
    }

    // MARK: - Requests

    /// Fit and zoom from the View menu and More, One Song's reveal, and Show in Star Map. In the sky, zoom and
    /// Fit move the chart; a reveal (a star shown in One Song) brings the tree in; Show in Star Map goes to
    /// the sky and its star from any view.
    private func handlePendingRequest() {
        guard let request = app.mapRequest else { return }
        #if DEBUG
        // The view -StarhopMapMode opens the window in comes first: a Show in Star Map made from another section
        // is taken by whichever of this screen's first hooks runs first, and the mode set after it put One Song
        // over the sky it had just landed in (ShowOnMapTests.testInspectorWhilePlaying, iPad, 2026-11-29).
        applyDebugMode()
        #endif
        if case let .showStar(id) = request.kind {
            app.mapRequest = nil
            showStar(id)
            return
        }
        if mode == .network, request.kind == .reveal {
            mode = .tree
        }
        if mode == .network {
            guard network.isPlaced else { return }
            app.mapRequest = nil
            switch request.kind {
            case .zoomIn: network.zoom(by: NetworkCamera.zoomStep)
            case .zoomOut: network.zoom(by: 1 / NetworkCamera.zoomStep)
            case .fit, .reveal, .showStar: network.fit(animated: true)
            }
            return
        }
        guard model.isPlaced else { return }
        // Zoom and Fit wait for a hop in flight; a reveal places the new focus itself.
        if request.kind != .reveal, app.focusID != model.focusID { return }
        app.mapRequest = nil
        switch request.kind {
        case .zoomIn: model.zoom(by: 1.25)
        case .zoomOut: model.zoom(by: 1 / 1.25)
        case .fit, .showStar: model.fit(animated: true)
        case .reveal:
            if app.focusID != model.focusID { model.place(focus: app.focusID) }
            model.reveal(reduceMotion: reduceMotion)
        }
    }

    /// A song picked in Go to Song, once the sheet or popover has gone, so the move is seen. It lands as Show
    /// in Star Map does: in the sky its star is selected and centred; in One Song it takes the focus. In the sky
    /// One Song's focus and history stay as they were: One Song takes the star when it opens on it.
    private func goTo(_ id: String) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(app.isCompact ? 320 : 120))
            if mode == .network {
                showStar(id)
            } else {
                app.focus(on: id)
            }
        }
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
            // Leading: the pencil, Jot a Transition, as in every tab. No Back: on the map's root there's
            // none, and in One Song the song you came from is a neighbour card (navigation.md, The rules).
            ToolbarItem(placement: .navigation) {
                AddButton()
                    .goldToolbarTint()
            }
            // In the sample sky, "Sample sky" alone where "Star Map" has left the title for room.
            #if os(iOS)
            if barHoldsSampleSkyAlone {
                sampleSkyLine(placement: .navigation)
            }
            #endif
            // In the sample sky, its one gold word first.
            if isSampleSky {
                ToolbarItem(placement: .primaryAction) {
                    SampleUseMineButton()
                }
                .sharedBackgroundVisibility(.hidden)
            }
            // Trailing: Go to Song, then More. The title, "Star Map", is the bar's own. In a sample sky's bar short
            // of room, Go to Song is More's first item (`sampleGivesWay`).
            // Each item takes the tint itself: on the grouped capsule a tint on the group drew both glyphs
            // white, unlike every other bar (audit 2026-11-18 night).
            ToolbarItemGroup(placement: .primaryAction) {
                if barHoldsGoToSong {
                    goToSongButton
                        .goldToolbarTint()
                }
                moreMenu
                    .goldToolbarTint()
            }
        } else {
            // Back and forward only in One Song, where there's song history, at the bar's leading edge.
            if mode == .tree, showsHistoryButtons {
                ToolbarItemGroup(placement: Self.historyPlacement) {
                    Group {
                        backButton
                        forwardButton
                    }
                    .goldToolbarTint()
                }
            }
            // In the sample sky, "Sample sky" alone where "Star Map" has left the title for room, at the title's place.
            #if os(iOS)
            if barHoldsSampleSkyAlone {
                sampleSkyLine(placement: .topBarLeading)
            }
            #endif
            // The view control in the middle of the bar. On the Mac that's the principal place; on iPad the
            // editor role puts a principal item where the title goes (it took the title's place, and pushed
            // Back and Forward to the trailing side), and puts secondary actions in the middle.
            // The control brings its own glass, a capsule round a capsule (`StarMapViewControl`), so the bar's
            // shared glass stays off: around it, the two shapes didn't line up (Nick, 2026-11-29).
            // It never leaves the bar (N15); in the sample sky, on iOS 27, everything else overflows first.
            ToolbarItem(placement: Self.viewControlPlacement) {
                StarMapViewControl(view: viewBinding, inToolbar: true)
            }
            .sharedBackgroundVisibility(.hidden)
            .givesWay(isSampleSky ? .never : .automatic)
            // In the sample sky, its one gold word before the glyphs.
            if isSampleSky {
                ToolbarItem(placement: .primaryAction) {
                    SampleUseMineButton()
                }
                .sharedBackgroundVisibility(.hidden)
                .givesWay(.never)
            }
            // More is the place's own button, alone; then Add, Search and the inspector, in the order every
            // place keeps (navigation.md, the toolbar).
            ToolbarItem(placement: .primaryAction) {
                moreMenu
                    .goldToolbarTint()
                    // Go to Song from More (and ⌘K, ⌘F) while the sample sky's narrow bar has put its button away.
                    .popover(isPresented: goToSongOverMore, arrowEdge: .bottom) {
                        GoToSongView(style: .popover, onPick: goTo)
                    }
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            #if os(iOS)
            if isSampleSky {
                // In the sample sky Go to Song and the inspector are items of their own, so each can give way: Go to
                // Song first, the inspector last, by the bar's room (`sampleGivesWay`, into More), and on iOS 27 to the
                // bar's overflow menu too. The three still share one capsule (art director's gate, 2026-12-02).
                ToolbarItem(placement: .primaryAction) {
                    AddButton()
                        .goldToolbarTint()
                }
                if barHoldsGoToSong {
                    ToolbarItem(placement: .primaryAction) {
                        regularGoToSongButton
                            .goldToolbarTint()
                    }
                    .givesWay(.first)
                }
                if barHoldsInspector {
                    ToolbarItem(placement: .primaryAction) {
                        InspectorToolbarButton()
                            .goldToolbarTint()
                    }
                    .givesWay(.second)
                }
            } else {
                trailingGroup
            }
            #else
            trailingGroup
            #endif
        }
    }

    /// Add, Search and the inspector, in one capsule.
    private var trailingGroup: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Group {
                AddButton()
                regularGoToSongButton
                InspectorToolbarButton()
            }
            .goldToolbarTint()
        }
    }

    #if os(iOS)
    /// "Sample sky" as the bar's one line, where "Star Map" has left the sample sky's title for room: at the title's
    /// place (on iPhone after Jot, which `.topBarLeading` put it before; on iPad after Back and Forward), in the bar's
    /// subtitle style (`ink2`, and 12 pt, which keeps its size as the bar's subtitle does: on iOS
    /// 26.5 the bar draws "Sample sky" 62 pt wide, where 12 pt measures 64.6 and 13 pt about 70).
    private func sampleSkyLine(placement: ToolbarItemPlacement) -> some ToolbarContent {
        ToolbarItem(placement: placement) {
            Text(.sampleSubtitle)
                .font(.system(size: 12))
                .foregroundStyle(Color.ink2)
                .lineLimit(1)
                .fixedSize()
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("sample.barLine")
        }
        .sharedBackgroundVisibility(.hidden)
    }
    #endif

    /// Go to Song on iPad and the Mac, with its popover.
    private var regularGoToSongButton: some View {
        goToSongButton
            .popover(isPresented: regularGoToSong, arrowEdge: .bottom) {
                GoToSongView(style: .popover, onPick: goTo)
            }
    }

    /// Back and Forward give way first in a narrow bar (iPad upright beside the floating sidebar, ~514pt), so
    /// the view control is never folded into the bar's overflow (usability-2 re-gate). More takes them then,
    /// and ⌘[ ⌘] still go back and forward. The Mac's bar keeps them.
    private var showsHistoryButtons: Bool {
        #if os(macOS)
        true
        #else
        viewport.isEmpty || toolbarWidth >= 700
        #endif
    }

    /// Back and Forward on iPad and the Mac: leading. On iPad, beside the middle's secondary actions, the
    /// navigation placement went to the trailing side, by More.
    private static var historyPlacement: ToolbarItemPlacement {
        #if os(macOS)
        .navigation
        #else
        .topBarLeading
        #endif
    }

    /// Where the view control goes on iPad and the Mac: the middle of the bar.
    private static var viewControlPlacement: ToolbarItemPlacement {
        #if os(macOS)
        .principal
        #else
        .secondaryAction
        #endif
    }

    /// Go to Song: a search over the map you're on (a sheet on iPhone, a popover elsewhere).
    private var goToSongButton: some View {
        Button {
            app.isGoToSongPresented = true
        } label: {
            Label { Text(.mapGoToTitle) } icon: { Image(systemName: "magnifyingglass") }
        }
        .help(Text(.mapGoToTitle))
        .accessibilityIdentifier("map.goToSong")
    }

    /// More: Find a Path first, then how this view is shown.
    private var moreMenu: some View {
        Menu {
            moreItems
        } label: {
            Label { Text(.mapMenuMore) } icon: { Image(systemName: "ellipsis") }
        }
        .accessibilityIdentifier("map.more")
    }

    /// Back through the songs One Song has shown (iPad and the Mac): "Back to Wasted" as its tooltip.
    private var backButton: some View {
        Button {
            app.goBack()
        } label: {
            Label { Text(.commandBack) } icon: { Image(systemName: "chevron.backward") }
        }
        .disabled(!app.canGoBack)
        .help(historyHelp(app.backHistory.last, named: { .commandBackTo($0) }, otherwise: .commandBack))
    }

    private var forwardButton: some View {
        Button {
            app.goForward()
        } label: {
            Label { Text(.commandForward) } icon: { Image(systemName: "chevron.forward") }
        }
        .disabled(!app.canGoForward)
        .help(historyHelp(app.forwardHistory.last, named: { .commandForwardTo($0) }, otherwise: .commandForward))
    }

    /// "Back to Wasted", or plain "Back" with no song to name.
    private func historyHelp(
        _ id: String?, named: (String) -> LocalizedStringResource, otherwise: LocalizedStringResource
    ) -> Text {
        guard let title = id.flatMap({ library.song($0)?.display.title }) else { return Text(otherwise) }
        return Text(named(title))
    }

    /// More, on every device: Find a Path first, then in the sky Show Unlinked Songs, Fit Map and Tidy Up
    /// (Links, with stars placed by hand); in One Song, Before and After and Fit Map.
    @ViewBuilder
    private var moreItems: some View {
        // Go to Song, here while a sample sky's bar short of room has put its button away (`sampleGivesWay`), on
        // iPhone and iPad. As a menu item it opens a search, so it reads as the command does, "Go to Song…" (the
        // popover keeps its title).
        if !barHoldsGoToSong {
            Button {
                app.isGoToSongPresented = true
            } label: {
                Label { Text(.commandGoToSong) } icon: { Image(systemName: "magnifyingglass") }
            }
            .accessibilityIdentifier("map.goToSong")
        }
        // The inspector's button, here while the sample sky's iPad bar at its shortest has put it away.
        if !barHoldsInspector {
            Button {
                app.toggleInspector()
            } label: {
                Label {
                    Text(app.isInspectorPresented ? .commandHideInspector : .commandShowInspector)
                } icon: {
                    Image(systemName: "sidebar.trailing")
                }
            }
            .accessibilityIdentifier("map.inspector")
        }
        Button {
            app.findPath(from: mode == .network ? network.selection : app.focusID)
        } label: {
            Label { Text(.commandFindPath) } icon: { Image(systemName: "point.topleft.down.to.point.bottomright.curvepath") }
        }
        .disabled(library.isEmpty)
        Divider()
        if mode == .network {
            Toggle(isOn: showsUnlinked) {
                Text(.starMapShowUnlinked)
            }
            fitButton
            if arrangement == .constellations, network.hasPins {
                Button {
                    network.tidyUp()
                } label: {
                    Label { Text(.starMapTidyUp) } icon: { Image(systemName: "circle.grid.cross") }
                }
            }
        } else {
            // Back and Forward, here while the narrow bar has put its buttons away.
            if !showsHistoryButtons, !app.isCompact {
                backButton
                forwardButton
                Divider()
            }
            showPicker
                .pickerStyle(.inline)
            Divider()
            fitButton
        }
        if isSampleSky {
            Divider()
            SampleLeaveButton()
        }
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

/// How soon a toolbar item gives way to the bar's overflow menu when the bar is full: iOS 27's
/// `visibilityPriority`. Before iOS 27, and on the Mac, the system's own order.
enum ToolbarGiveWay {
    /// The system's own order.
    case automatic
    /// Into the overflow menu first.
    case first
    /// After `first`, before the rest.
    case second
    /// Last of all: it stays in the bar (the sample sky's view control and Use My Songs).
    case never
}

extension ToolbarContent {
    @ToolbarContentBuilder
    func givesWay(_ order: ToolbarGiveWay) -> some ToolbarContent {
        #if os(iOS)
        if #available(iOS 27, *) {
            visibilityPriority(order.priority)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

#if os(iOS)
@available(iOS 27, *)
private extension ToolbarGiveWay {
    var priority: ToolbarItemVisibilityPriority {
        let second = ToolbarItemVisibilityPriority(lowerThan: .automatic)
        switch self {
        case .automatic: return .automatic
        case .first: return ToolbarItemVisibilityPriority(lowerThan: second)
        case .second: return second
        case .never: return .high
        }
    }
}
#endif

/// The song's artists or the Network's counts under the title on iPad and the Mac (empty where they don't
/// fit), and the title left out of the bar where there's no room for it whole; it stays the window's name.
/// The same views whatever fits, so the map under them is never made again when the room changes. iPhone
/// has neither: its bar shows the plain title, "Star Map", and in the sample sky "Sample sky" under it, both left
/// out where the bar is short of room (`sampleGivesWay`).
private struct MapTitle: ViewModifier {
    let isCompact: Bool
    /// The sample sky: its subtitle in ink2, on iPhone too.
    let isSample: Bool
    let subtitle: String?
    let hidesTitle: Bool

    func body(content: Content) -> some View {
        if isCompact {
            if isSample {
                // While the sample shows, the same views whatever fits, as on iPad.
                content
                    .navigationSubtitle(subtitle != nil ? Text(.sampleSubtitle).foregroundStyle(Color.ink2) : Text(verbatim: ""))
                    .toolbar(removing: hidesTitle ? .title : nil)
            } else {
                content
            }
        } else {
            content
                .navigationSubtitle(isSample && subtitle != nil ? Text(.sampleSubtitle).foregroundStyle(Color.ink2) : Text(verbatim: subtitle ?? ""))
                .toolbar(removing: hidesTitle ? .title : nil)
        }
    }
}

extension MapDevice {
    /// The sizes a window gets, from the room it has rather than the hardware: on iOS, `.pad` while it's
    /// regular across and `.phone` while it's compact, so an iPhone Duo opened out gets the iPad's map, an
    /// iPad in a narrow split gets the iPhone's, and either changes as the window does. Always `.mac` on the
    /// Mac. Views read it with `@WindowDevice`.
    static func window(regularWidth: Bool) -> MapDevice {
        #if os(macOS)
        .mac
        #else
        regularWidth ? .pad : .phone
        #endif
    }
}

/// What the map is laid out for: the visible area and the window's sizes, which change together when a
/// window folds or opens out.
private struct MapStage: Equatable {
    let viewport: MapViewport
    let device: MapDevice
}

/// The window's `MapDevice` for a view, from its horizontal size class, so it follows a fold, a split or a
/// resize as the rest of the layout does.
@propertyWrapper
struct WindowDevice: DynamicProperty {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var wrappedValue: MapDevice {
        #if os(iOS)
        MapDevice.window(regularWidth: sizeClass == .regular)
        #else
        MapDevice.window(regularWidth: true)
        #endif
    }
}

/// The view control (docs/design/usability-1.md, 1): Keys · Links · One Song, a text-labelled segmented
/// control. In the toolbar's principal place on iPad and the Mac; on iPhone `MapOverlays` puts it bottom
/// centre in glass. "starMap.view" for the tests and the concept tip's anchor.
struct StarMapViewControl: View {
    @Binding var view: MapViewKind
    /// In the iPad and Mac toolbar, where its item hides the bar's shared glass: the control wears its own,
    /// the same distance out all round, as the iPhone's does at the bottom (`MapOverlays`).
    var inToolbar = false
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var body: some View {
        control
        // As the bar's own items do: the words stop growing at xxxLarge, so the three always fit across an
        // iPhone, and a long press shows them larger.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityIdentifier("starMap.view")
        // The app's one tip, what the map means (usability-1, 6): above the control on iPhone, below it in
        // the iPad and Mac toolbar.
        #if os(iOS)
        .popoverTip(StarMapTip(), arrowEdge: sizeClass == .compact ? .bottom : .top)
        #else
        .popoverTip(StarMapTip(), arrowEdge: .top)
        #endif
    }

    @ViewBuilder
    private var control: some View {
        #if os(macOS)
        // The night's own segments, not the person's system accent (`NightSegmented`).
        NightSegmented(
            options: MapViewKind.allCases.map { (value: $0, title: Text($0.title)) },
            selection: $view,
            label: Text(.starMapView),
            glass: inToolbar
        )
        #else
        Picker(selection: $view) {
            ForEach(MapViewKind.allCases) { kind in
                Text(kind.title)
                    .tag(kind)
            }
        } label: {
            Text(.starMapView)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .modifier(ToolbarControlGlass(isOn: inToolbar))
        #endif
    }
}


#if os(iOS)
/// The iPad toolbar's view control in its own glass capsule, the segmented control's own capsule, so the
/// chosen segment sits concentric in it and the control stands 44pt, as the bar's buttons do (the bar's
/// shared glass, which hadn't lined up with it, is hidden).
private struct ToolbarControlGlass: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn {
            content
                .glassEffect(.regular, in: Capsule())
        } else {
            content
        }
    }
}
#endif

/// ⌘↓ and ⌘↑, the view control's extra shortcuts (docs/design/usability-1.md, 8): ⌘↓ is One Song on the
/// selected star, ⌘↑ the sky view the window last used. A menu item holds one shortcut, and the View menu's
/// three hold ⌥⌘1 to ⌥⌘3, so these are buttons the window keeps out of sight (iPad's keyboard list shows
/// their names). Mac, and iPad with a keyboard.
private struct MapViewShortcuts: View {
    let isOneSong: Bool
    let skyView: MapViewKind
    let show: (MapViewKind) -> Void

    var body: some View {
        ZStack {
            Button {
                show(.oneSong)
            } label: {
                Text(MapViewKind.oneSong.title)
            }
            .keyboardShortcut(.downArrow, modifiers: .command)
            .disabled(isOneSong)
            Button {
                show(skyView)
            } label: {
                Text(skyView.title)
            }
            .keyboardShortcut(.upArrow, modifiers: .command)
            .disabled(!isOneSong)
        }
        .buttonStyle(.plain)
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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

/// Over the map: on iPhone the view control, bottom centre in glass above the tab bar, in all three views;
/// and over the sky, the path it's showing, if any (top).
private struct MapOverlays: ViewModifier {
    let mode: MapMode
    let isNetworkPresent: Bool
    let view: Binding<MapViewKind>
    /// For the sky's line about keys, which tells it how much room it takes.
    let network: NetworkModel
    /// The sky's Show, for the line about links' Show All Songs.
    @Binding var show: NetworkShow

    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                VStack(spacing: 8) {
                    // "No links yet. Jot a transition and its two stars join." under a sky with nothing linked
                    // (the app audit, 2026-11-28, finding 15), where the line about keys sits.
                    if mode == .network, isNetworkPresent, SkyNoLinksLine.applies(to: network) {
                        SkyNoLinksLine(network: network, show: $show, below: app.isCompact ? 0 : 20)
                            .transition(.opacity)
                    }
                    // "Reading BPM and key, 37 of 240" in the sky, just over the view control on iPhone, and
                    // at the bottom centre on iPad and the Mac, whose control is in the toolbar (KeyFinding.swift).
                    if mode == .network, isNetworkPresent {
                        SkyKeyFindingLine(network: network, below: app.isCompact ? 0 : 20)
                            .transition(.opacity)
                    }
                    if app.isCompact {
                        StarMapViewControl(view: Binding(
                            get: { view.wrappedValue },
                            set: { new in
                                guard new != view.wrappedValue else { return }
                                view.wrappedValue = new
                                Haptics.selection()
                            }
                        ))
                        // Large, so each segment is a 44pt target for a thumb. The glass goes on the control
                        // itself, with no padding, as the iPad toolbar's does (`ToolbarControlGlass`): one
                        // surface, not the segmented track in a capsule of its own (2026-11-29).
                        .controlSize(.large)
                        .glassEffect(.regular, in: Capsule())
                        // The sky keeps its nameplate and framing clear of it: its height and the 12pt under it.
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                            network.viewControlHeight = height + 12
                        }
                    }
                }
                .padding(.bottom, app.isCompact ? 12 : 20)
                .animation(Motion.standard, value: SkyNoLinksLine.applies(to: network))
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
    @Environment(LibraryModel.self) private var library

    func body(content: Content) -> some View {
        content
            .onChange(of: mode, initial: true) { _, new in
                app.isSkyShowing = new == .network
            }
            .onChange(of: selection, initial: true) { _, id in
                app.skySelectionID = id
                // A tap on a star is the tip's lesson learned.
                if id != nil { Task { await StarMapTip.starTapped.donate() } }
            }
            // The tip waits for a sky worth explaining: three stars or more.
            .task(id: library.songs.count) {
                if library.songs.count >= 3 { StarMapTip.hasThreeStars = true }
            }
            .onChange(of: app.skyRoute) { _, route in
                if route != nil, mode != .network { mode = .network }
            }
    }
}
