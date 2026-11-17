import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The Map (docs/design/m0-screens.md, Map): the focus song in the middle, what leads into it on one side
/// and where it goes on the other, four steps each way. Always night, in light mode too.
///
/// It follows the window's `AppModel.focusID` (a tapped card, back and forward, Go to Song, Show on Map)
/// and animates every change of focus as a hop. Toolbar: on iPhone, the focus picker, back once there's
/// history, and a menu with Show and Fit Map; on iPad and the Mac, back and forward, the song as title and
/// subtitle, then Show in a capsule of its own, and Fit Map, Go to Song, Open Backup and the inspector toggle.
///
/// The Map has two views (docs/design/m1-network.md): the tree, and the Network, the whole library as a star
/// chart (`NetworkLayer`). The switch is a button beside More on iPhone and a Tree and Network segmented
/// control in the middle of the toolbar on iPad and the Mac; in Network the Show slot holds Linked Songs and
/// All Songs, and Back and Forward stay, disabled. The view is remembered per window. Switching crossfades:
/// the tree stays in the window, faded out and asleep to touch and VoiceOver, so it comes back as it was.
struct MapScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.displayScale) private var displayScale
    @AppStorage("mapShow") private var showStorage = MapTree.Show.both.rawValue
    /// Tree or Network, per window; a new window opens in Tree.
    @SceneStorage("mapMode") private var mode: MapMode = .tree
    /// The Network's Show, per window.
    @SceneStorage("networkShow") private var networkShow: NetworkShow = .linked
    @State private var model = MapModel(device: .current)
    @State private var network = NetworkModel(device: .current)
    /// The Network is in the window: while it shows, and as it fades in or out.
    @State private var isNetworkPresent = false
    /// The tree's opacity: 0 while the Network shows.
    @State private var treeOpacity: Double = 1
    @State private var safeFrame: CGRect = .zero
    @State private var fullFrame: CGRect = .zero
    /// The canvas in its window, from UIKit or AppKit: in a split view `.global` is the column's own space,
    /// so it can't say whether the map starts at the screen's edge or beside the sidebar.
    @State private var placement = WindowPlacement()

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

    private var focusSong: Song? {
        model.focusID.flatMap { library.song($0) }
    }

    /// How far in from the canvas's leading edge a panel (the sidebar) ends, when one is there: the sidebar
    /// floats over the canvas (an inset) or sits beside it (the canvas starts right of the window's edge).
    /// Nil on iPhone and with nothing there.
    private var leadingPanelEdge: CGFloat? {
        guard model.device != .phone else { return nil }
        let inset = model.viewport.insets.leading
        return inset > 0 || placement.beginsInside ? inset : nil
    }

    /// How far in from the canvas's trailing edge a panel (the inspector) starts, when one is there.
    private var trailingPanelEdge: CGFloat? {
        guard model.device != .phone else { return nil }
        let inset = model.viewport.insets.trailing
        return inset > 0 || placement.endsInside ? inset : nil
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
                        .background {
                            if model.device != .phone {
                                WindowPlacementReader { placement = $0 }
                            }
                        }
                    // The Network has no focus card for the wash to belong to: it fades out there.
                    ArtworkWash(song: mode == .network ? nil : focusSong)
                    if model.isPlaced, let layout = model.current {
                        ZStack {
                            // "Add Next…" and "Add Before…" on an empty side: the Song Picker.
                            MapCanvas(model: model, layout: layout, onAdd: { songID, side in
                                app.requestPicker(side == .before ? .before(to: songID) : .next(from: songID))
                            })
                            // The old tree, fading out over the new one after a jump or a Reduce Motion
                            // refocus.
                            if let ghost = model.ghost {
                                // Each ghost fades from whole, even one replacing another mid-fade.
                                MapGhostView(model: model, ghost: ghost)
                                    .id(ghost.id)
                            }
                        }
                        // In Network the tree stays, faded out and asleep, so it comes back as it was.
                        .opacity(treeOpacity)
                        .allowsHitTesting(mode == .tree)
                        .accessibilityHidden(mode == .network)
                        // The map's edges fade into the night (m1-screens.md, the edge fade): the stars,
                        // lines and cards fade out over the last 24pt on iPhone and 40pt on iPad and the
                        // Mac at the leading, trailing and bottom edges, so a long tree trails off rather
                        // than being cut. Beside the sidebar or the inspector the fade sits at the panel's
                        // edge and nothing shows under the panel, so no sliver of a card peeks past a
                        // floating sidebar. The navy and the wash run on underneath. The top has the
                        // toolbar's own scroll edge effect.
                        .mask {
                            EdgeFade(
                                leading: leadingPanelEdge, trailing: trailingPanelEdge,
                                width: model.device == .phone ? 24 : 40
                            )
                        }
                    }
                    // The Network (docs/design/m1-network.md), over the faded tree, with the same edge fade.
                    if isNetworkPresent {
                        NetworkLayer(model: network, show: $networkShow, onShowInTree: showInTree)
                            .mask {
                                EdgeFade(
                                    leading: leadingPanelEdge, trailing: trailingPanelEdge,
                                    width: model.device == .phone ? 24 : 40
                                )
                            }
                            .transition(.opacity)
                    }
                }
                .ignoresSafeArea()
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                safeFrame = frame
            }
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
                network.viewport = new
                if mode == .network { network.viewportChanged() }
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
        .modifier(MapSubtitle(subtitle: subtitle))
        .toolbar { toolbar }
        .sheet(isPresented: compactGoToSong) {
            GoToSongView(style: .sheet, onPick: goTo)
        }
        .sensoryFeedback(.selection, trigger: model.focusID)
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
        .onChange(of: networkShow, initial: true) { _, show in
            network.setShow(show)
        }
        .focusedSceneValue(\.mapMode, $mode)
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
        // In Network the chart zooms instead (0.3 to 2.5).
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
        let fadeOut: Animation = reduceMotion ? .easeInOut(duration: 0.2) : .easeOut(duration: 0.15)
        let fadeIn: Animation = reduceMotion ? .easeInOut(duration: 0.2) : .easeOut(duration: 0.25).delay(0.1)
        switch new {
        case .network:
            guard !isNetworkPresent else { return }
            network.enter()
            if old == new {
                // The window opened on the Network.
                treeOpacity = 0
                isNetworkPresent = true
                return
            }
            withAnimation(fadeOut) { treeOpacity = 0 }
            withAnimation(fadeIn) { isNetworkPresent = true }
        case .tree:
            guard isNetworkPresent else { return }
            network.leave()
            withAnimation(fadeOut) { isNetworkPresent = false }
            withAnimation(fadeIn) { treeOpacity = 1 }
            if app.mapRingSongID != nil { app.mapRingSongID = nil }
        }
    }

    /// A star shown in the tree (a tap on touch, a double click or Return on the Mac, the star's menu, its
    /// VoiceOver action): it takes the focus, the Network fades out, and the tree fits round it with its
    /// lines drawing on, as Show Map does.
    private func showInTree(_ id: String) {
        app.focus(on: id)
        app.requestMap(.reveal)
        mode = .tree
    }

    /// "23 songs, 14 transitions": what the Network shows.
    private var networkCounts: String {
        if let layout = network.layout { return NetworkText.counts(layout) }
        return NetworkText.counts(songs: library.graph.nodes.count, transitions: library.transitions.count { !$0.isDeleted })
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
    /// zoom and Fit move the chart; "Show Map" reveals the tree as ever.
    private func handlePendingRequest() {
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
            ToolbarItem(placement: .principal) {
                focusPicker
            }
            // Hidden in Network; the capsule stays centred.
            if app.canGoBack && mode == .tree {
                ToolbarItem(placement: .navigation) {
                    Button {
                        app.goBack()
                    } label: {
                        Label { Text(.commandBack) } icon: { Image(systemName: "chevron.backward") }
                    }
                    .goldToolbarTint()
                }
            }
            // One glass group: the switch, then More.
            ToolbarItemGroup(placement: .primaryAction) {
                Group {
                    compactSwitch
                    Menu {
                        if mode == .network {
                            networkShowPicker
                        } else {
                            showPicker
                        }
                        fitButton
                    } label: {
                        Label { Text(.mapMenuMore) } icon: { Image(systemName: "ellipsis") }
                    }
                }
                .goldToolbarTint()
            }
        } else {
            ToolbarItem(placement: .principal) {
                regularSwitch
            }
            ToolbarItemGroup(placement: .navigation) {
                Group {
                    Button {
                        app.goBack()
                    } label: {
                        Label { Text(.commandBack) } icon: { Image(systemName: "chevron.backward") }
                    }
                    .disabled(!app.canGoBack || mode == .network)
                    .help(Text(.commandBack))
                    Button {
                        app.goForward()
                    } label: {
                        Label { Text(.commandForward) } icon: { Image(systemName: "chevron.forward") }
                    }
                    .disabled(!app.canGoForward || mode == .network)
                    .help(Text(.commandForward))
                }
                .goldToolbarTint()
            }
            // Show in a capsule of its own, reading what it shows, apart from the icons. In Network it holds
            // Linked Songs and All Songs, in the same place.
            ToolbarItem(placement: .primaryAction) {
                Group {
                    if mode == .network {
                        networkShowMenu
                    } else {
                        showMenu
                    }
                }
                .help(Text(.mapShow))
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItemGroup(placement: .primaryAction) {
                Group {
                    fitButton
                        .help(Text(.mapFit))
                    Button {
                        app.isGoToSongPresented = true
                    } label: {
                        Label { Text(.mapGoToTitle) } icon: { Image(systemName: "magnifyingglass") }
                    }
                    .help(Text(.mapGoToTitle))
                    .popover(isPresented: regularGoToSong, arrowEdge: .bottom) {
                        GoToSongView(style: .popover, onPick: goTo)
                    }
                    // The shell's two, after the Map's own; the inspector toggle last, as everywhere.
                    OpenBackupToolbarButton()
                    InspectorToolbarButton()
                }
                .goldToolbarTint()
            }
        }
    }

    /// iPad and the Mac: Show as a menu reading the current choice, with the up and down chevrons of a
    /// pop-up button. The Mac's own pop-up button is already that.
    @ViewBuilder
    private var showMenu: some View {
        #if os(macOS)
        // The pop-up button's own name was its symbol's, "chevron.popup" (Mac gate): it says Show, and
        // what it shows, as the iPad's menu does.
        showPicker
            .fixedSize()
            .accessibilityLabel(Text(.mapShow))
            .accessibilityValue(Text(showTitle))
        #else
        Menu {
            showPicker
                .pickerStyle(.inline)
        } label: {
            HStack(spacing: 6) {
                Text(showTitle)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
            }
            .fixedSize()
        }
        .goldToolbarTint()
        .accessibilityLabel(Text(.mapShow))
        .accessibilityValue(Text(showTitle))
        #endif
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

    // MARK: - The switch, and Show in Network

    /// iPhone: one button beside More, showing the view it goes to, as Maps' 2D and 3D button does.
    private var compactSwitch: some View {
        Button {
            mode = mode.other
        } label: {
            Label {
                Text(mode == .tree ? .networkViewShowNetwork : .networkViewShowTree)
            } icon: {
                Image(systemName: Self.symbol(mode.other))
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .help(Text(mode == .tree ? .networkViewShowNetwork : .networkViewShowTree))
    }

    /// iPad and the Mac: Tree and Network, segmented, in the middle of the toolbar. On an iPad detail
    /// column narrower than 700pt (the inspector open) the segments show their symbols alone; VoiceOver
    /// keeps the words.
    private var regularSwitch: some View {
        let symbolsOnly = model.device == .pad && !viewport.isEmpty && viewport.safeSize.width < 700
        return Picker(selection: $mode) {
            ForEach(MapMode.allCases, id: \.self) { option in
                Group {
                    if symbolsOnly {
                        Image(systemName: Self.symbol(option))
                            .accessibilityLabel(Text(Self.title(option)))
                    } else {
                        Text(Self.title(option))
                    }
                }
                .tag(option)
            }
        } label: {
            Text(Self.title(mode))
        }
        .pickerStyle(.segmented)
        .fixedSize()
        .labelsHidden()
    }

    private static func symbol(_ mode: MapMode) -> String {
        mode == .tree ? "point.3.connected.trianglepath.dotted" : "network"
    }

    private static func title(_ mode: MapMode) -> LocalizedStringResource {
        mode == .tree ? .networkViewTree : .networkViewNetwork
    }

    private var networkShowPicker: some View {
        Picker(selection: $networkShow) {
            Text(.networkShowLinked).tag(NetworkShow.linked)
            Text(.networkShowAll).tag(NetworkShow.all)
        } label: {
            Text(.mapShow)
        }
        .pickerStyle(.menu)
    }

    private var networkShowTitle: LocalizedStringResource {
        networkShow == .all ? .networkShowAll : .networkShowLinked
    }

    /// iPad and the Mac, in Network: the Show slot, styled as the tree's.
    @ViewBuilder
    private var networkShowMenu: some View {
        #if os(macOS)
        networkShowPicker
            .fixedSize()
            .accessibilityLabel(Text(.mapShow))
            .accessibilityValue(Text(networkShowTitle))
        #else
        Menu {
            networkShowPicker
                .pickerStyle(.inline)
        } label: {
            HStack(spacing: 6) {
                Text(networkShowTitle)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
            }
            .fixedSize()
        }
        .goldToolbarTint()
        .accessibilityLabel(Text(.mapShow))
        .accessibilityValue(Text(networkShowTitle))
        #endif
    }

    /// iPhone's principal item: the focus song's art, its title and a chevron; opens Go to Song.
    @ViewBuilder
    private var focusPicker: some View {
        if let song = focusSong {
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
                .frame(maxWidth: 220)
                .frame(height: 36)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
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

/// The canvas's mask (m1-screens.md, the edge fade): its content fades to nothing over `width` at the
/// leading, trailing and bottom edges. `leading` and `trailing` say how far in from the canvas's edges a
/// panel reaches (nil where there's none): there nothing shows under the panel, and the fade starts 4pt
/// under it, so a card dissolves at the panel's edge rather than being sliced by it.
private struct EdgeFade: View {
    let leading: CGFloat?
    let trailing: CGFloat?
    /// 24 on iPhone, 40 on iPad and the Mac.
    let width: CGFloat

    private static let under: CGFloat = 4

    var body: some View {
        HStack(spacing: 0) {
            if let leading {
                Color.clear
                    .frame(width: max(0, leading - Self.under))
            }
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: width)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: width)
            if let trailing {
                Color.clear
                    .frame(width: max(0, trailing - Self.under))
            }
        }
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: width)
            }
        }
    }
}

/// Where the canvas sits across its window: whether a panel (the sidebar, the inspector) is beside it
/// rather than the window's edge.
struct WindowPlacement: Equatable {
    var beginsInside = false
    var endsInside = false
}

/// Reports `WindowPlacement` from the platform view under the canvas, whenever its frame in the window or
/// the window's width changes.
private struct WindowPlacementReader {
    let onChange: @MainActor @Sendable (WindowPlacement) -> Void
}

#if os(iOS)
extension WindowPlacementReader: UIViewRepresentable {
    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
        view.report()
    }

    final class ProbeView: UIView {
        var onChange: (@MainActor @Sendable (WindowPlacement) -> Void)?
        private var last: WindowPlacement?

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        func report() {
            guard let window else { return }
            let frame = convert(bounds, to: window)
            let placement = WindowPlacement(
                beginsInside: frame.minX > 0.5, endsInside: frame.maxX < window.bounds.width - 0.5
            )
            guard placement != last, let onChange else { return }
            last = placement
            // After this layout pass, not inside it.
            Task { @MainActor in onChange(placement) }
        }
    }
}
#else
extension WindowPlacementReader: NSViewRepresentable {
    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
        view.report()
    }

    final class ProbeView: NSView {
        var onChange: (@MainActor @Sendable (WindowPlacement) -> Void)?
        private var last: WindowPlacement?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            report()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            report()
        }

        func report() {
            guard let window, let content = window.contentView else { return }
            let frame = convert(bounds, to: nil)
            let placement = WindowPlacement(
                beginsInside: frame.minX > 0.5, endsInside: frame.maxX < content.bounds.width - 0.5
            )
            guard placement != last, let onChange else { return }
            last = placement
            Task { @MainActor in onChange(placement) }
        }
    }
}
#endif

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

/// The song's artists under the title on iPad and the Mac.
private struct MapSubtitle: ViewModifier {
    let subtitle: String?

    func body(content: Content) -> some View {
        if let subtitle {
            content.navigationSubtitle(Text(verbatim: subtitle))
        } else {
            content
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
