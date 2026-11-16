import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The Map (docs/design/m0-screens.md, Map): the focus song in the middle, what leads into it on one side
/// and where it goes on the other, two steps each way. Always night, in light mode too.
///
/// It follows the window's `AppModel.focusID` (a tapped card, back and forward, Go to Song, Show on Map)
/// and animates every change of focus as a hop. Toolbar: on iPhone, the focus picker, back once there's
/// history, and a menu with Show and Fit; on iPad and the Mac, back and forward, the song as title and
/// subtitle, Show, Fit and Go to Song (the shell adds Open Backup and the inspector toggle).
struct MapScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.displayScale) private var displayScale
    @AppStorage("mapShow") private var showStorage = MapTree.Show.both.rawValue
    @State private var model = MapModel(device: .current)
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

    private var focusSong: Song? {
        model.focusID.flatMap { library.song($0) }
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
                    ArtworkWash(song: focusSong)
                    if model.isPlaced, let layout = model.current {
                        MapCanvas(model: model, layout: layout)
                    }
                }
                .ignoresSafeArea()
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                safeFrame = frame
            }
            .onChange(of: viewport) { old, new in
                model.viewport = new
                model.viewportChanged(from: old, focus: app.focusID)
                if !model.isPlaced { model.place(focus: app.focusID) }
                handlePendingRequest()
            }
        .environment(\.colorScheme, .dark)
        .navigationTitle(Text(verbatim: navigationTitle))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        // iPad: the song's title and artists sit leading, after back and forward, clear of the buttons.
        .toolbarRole(app.isCompact ? .navigationStack : .editor)
        #endif
        .modifier(MapSubtitle(subtitle: app.isCompact ? nil : focusSong?.display.artists))
        .toolbar { toolbar }
        .sheet(isPresented: compactGoToSong) {
            GoToSongView(style: .sheet, onPick: goTo)
        }
        .sensoryFeedback(.selection, trigger: model.focusID)
        .onChange(of: library.revision, initial: true) {
            model.setLibrary(graph: library.graph, titles: titles)
        }
        .onChange(of: app.focusID) { _, id in
            model.refocus(to: id, reduceMotion: reduceMotion)
        }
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
        }
        .task(id: model.focusID) {
            prefetchArtwork()
        }
    }

    private var navigationTitle: String {
        app.isCompact ? String(localized: .sectionMap) : (focusSong?.display.title ?? String(localized: .sectionMap))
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

    /// Fit, zoom and reveal from the View menu, the toolbar and the import sheet's "Show Map".
    private func handlePendingRequest() {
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

    /// The focus card's cover for every card a tap could turn into the focus, and the sky's copy.
    private func prefetchArtwork() {
        guard let layout = model.current else { return }
        let songs = layout.cards.compactMap { library.song($0.songID) }
        MapArtwork.prefetch(songs, points: model.baseMetrics.focusArt * layout.metrics.zoom, scale: displayScale)
        MapArtwork.prefetch(songs, points: 60, scale: 1)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if app.isCompact {
            ToolbarItem(placement: .principal) {
                focusPicker
            }
            if app.canGoBack {
                ToolbarItem(placement: .navigation) {
                    Button {
                        app.goBack()
                    } label: {
                        Label { Text(.commandBack) } icon: { Image(systemName: "chevron.backward") }
                    }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    showPicker
                    fitButton
                } label: {
                    Label { Text(.mapMenuMore) } icon: { Image(systemName: "ellipsis") }
                }
            }
        } else {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    app.goBack()
                } label: {
                    Label { Text(.commandBack) } icon: { Image(systemName: "chevron.backward") }
                }
                .disabled(!app.canGoBack)
                .help(Text(.commandBack))
                Button {
                    app.goForward()
                } label: {
                    Label { Text(.commandForward) } icon: { Image(systemName: "chevron.forward") }
                }
                .disabled(!app.canGoForward)
                .help(Text(.commandForward))
            }
            ToolbarItem(placement: .primaryAction) {
                showPicker
                    .help(Text(.mapShow))
            }
            ToolbarItem(placement: .primaryAction) {
                fitButton
                    .help(Text(.mapFit))
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    app.isGoToSongPresented = true
                } label: {
                    Label { Text(.mapGoToTitle) } icon: { Image(systemName: "magnifyingglass") }
                }
                .help(Text(.mapGoToTitle))
                .popover(isPresented: regularGoToSong, arrowEdge: .bottom) {
                    GoToSongView(style: .popover, onPick: goTo)
                }
            }
            // The shell's two, after the Map's own (the shell leaves them out while the Map shows).
            ToolbarItem(placement: .primaryAction) {
                OpenBackupToolbarButton()
            }
            ToolbarItem(placement: .primaryAction) {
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
            model.fit(animated: true)
        } label: {
            Label { Text(.mapFit) } icon: { Image(systemName: "scope") }
        }
    }

    /// iPhone's principal item: the focus song's art, its title and a chevron; opens Go to Song.
    @ViewBuilder
    private var focusPicker: some View {
        if let song = focusSong {
            Button {
                app.isGoToSongPresented = true
            } label: {
                HStack(spacing: 8) {
                    MapArtwork(song: song, size: 22, requestSize: 22, cornerRadius: 5)
                    Text(verbatim: song.display.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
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
