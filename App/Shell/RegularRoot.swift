import SwiftUI

/// iPad and the Mac (docs/design/m0-screens.md, Shell): a split view with the sections in the sidebar
/// (`AppSection.sidebar`; Library, Sets and Ideas with their counts), the section in the detail, the player
/// as a glass capsule along the detail's bottom, and a song or a transition in the inspector, which never
/// opens at launch. The detail's stack holds a set's page while Sets shows (`AppModel.setsPath`).
struct RegularRoot: View {
    /// Where a dropped file lands: the detail column below the toolbar (on the Library, from its column
    /// header's rule), in global coordinates. RootView draws the drop overlay over the whole window with it.
    @Binding var dropTarget: CGRect?

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var detailFrame: CGRect = .zero
    @State private var dropTopInset: CGFloat = 0

    var body: some View {
        @Bindable var app = app
        NavigationSplitView {
            List(selection: sidebarSelection) {
                ForEach(AppSection.sidebar) { section in
                    SidebarRow(section: section, count: sidebarCount(for: section))
                        .tag(section)
                }
            }
            // At accessibility sizes the column widens, so "Map" and "Library" stay whole words.
            .navigationSplitViewColumnWidth(
                min: 200, ideal: dynamicTypeSize.isAccessibilitySize ? 320 : 220,
                max: dynamicTypeSize.isAccessibilitySize ? 360 : 240
            )
            #if os(iOS)
            .navigationTitle(Text(.appName))
            // The selected row's label: goldText was 4.0:1 on iPadOS's light selection.
            .tint(.sidebarGold)
            #endif
        } detail: {
            NavigationStack(path: detailPath) {
                SectionContent(section: app.section)
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) { AddButton() }
                    }
                    .navigationDestination(for: AppRoute.self) { route in
                        RouteDestination(route: route)
                            .modifier(PlayerCapsuleInset())
                            .modifier(PushedPageInspector())
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if player.isLoaded {
                            NowPlayingBar(style: .capsule)
                                .padding(.horizontal, 20)
                                .padding(.bottom, 12)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .animation(Motion.standard, value: player.isLoaded)
                    // The column inside its toolbar, for the drop overlay's dashed rect.
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                        detailFrame = frame
                        updateDropTarget()
                    }
                    .onPreferenceChange(DropOverlay.TopInsetKey.self) { inset in
                        dropTopInset = inset
                        updateDropTarget()
                    }
            }
            // On the stack, not inside it: inside, iPadOS keeps the screens' titles, search fields and
            // toolbar items out of the navigation bar.
            .inspector(isPresented: app.inspectorShown) {
                RegularInspector()
                    .inspectorColumnWidth(min: 320, ideal: 360, max: 440)
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    /// The detail stack's path: the set pages while Sets shows, and nothing for the other sections, which
    /// open songs and transitions in the inspector instead.
    private var detailPath: Binding<[AppRoute]> {
        Binding(
            get: { app.section == .sets ? app.setsPath : [] },
            set: { path in if app.section == .sets { app.setsPath = path } }
        )
    }

    /// Below a column header, the dashed rect's top edge lies along the header's bottom rule: 16pt lower,
    /// as on its other sides, it struck through the first row's title (gate round 3). The overlay insets
    /// the target by 16 all round, so the target starts that much above the rule.
    private func updateDropTarget() {
        var frame = detailFrame
        if dropTopInset > 0 {
            let top = dropTopInset - DropOverlay.inset - DropOverlay.lineWidth / 2
            frame.origin.y += top
            frame.size.height = max(0, frame.height - top)
        }
        if dropTarget != frame { dropTarget = frame }
    }

    /// A row's count: songs, sets and chains together, ideas. None on Map or Import, and none at 0.
    private func sidebarCount(for section: AppSection) -> Int? {
        let count = switch section {
        case .library: library.songs.count
        case .sets: library.setlists.count
        case .ideas: library.ideas.count
        case .map, .importing: 0
        }
        return count > 0 ? count : nil
    }

    private var sidebarSelection: Binding<AppSection?> {
        Binding(
            get: { app.section },
            set: { section in if let section { app.section = section } }
        )
    }
}

/// A sidebar row: the section, and a count (Library songs, sets and chains, ideas). The Mac shows the
/// count as the system's badge. On iPad the count is drawn in `ink2` beside the label, since the system's
/// badge is the tint at low opacity (3.1:1 on the dark selection, 1.9:1 on the light; gate round 3); at
/// accessibility sizes it's left out so the words keep whole in the column, and each screen's own
/// subtitle still says how many.
private struct SidebarRow: View {
    let section: AppSection
    let count: Int?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        #if os(macOS)
        label
            .badge(count ?? 0)
            // The Mac keeps the user's accent colour (call 6), and gold is only for our own controls, so
            // the sidebar's icons are monochrome rather than system blue.
            .listItemTint(.monochrome)
        #else
        HStack(spacing: 8) {
            label
            Spacer(minLength: 0)
            if let count, !dynamicTypeSize.isAccessibilitySize {
                Text(count, format: .number)
                    .monospacedDigit()
                    .foregroundStyle(Color.ink2)
            }
        }
        #endif
    }

    private var label: some View {
        Label { Text(section.title) } icon: { Image(systemName: section.systemImage) }
    }
}

/// The inspector on a page pushed onto the detail stack (a set's page): the stack's own inspector shows
/// only over the stack's root, so on a set page a song or a transition opened nothing (the M1 gate's
/// EditingTests.testTappingABetweenLineOpensItsTransition, on iPad). The Mac gets the same, since it's the
/// same SwiftUI; it wasn't seen on the Mac (its screen was locked), so check it there by hand.
private struct PushedPageInspector: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            .inspector(isPresented: app.inspectorShown) {
                RegularInspector()
                    .inspectorColumnWidth(min: 320, ideal: 360, max: 440)
            }
    }
}

/// What a pushed page on the detail stack carries that its root content does too: the player's glass
/// capsule along the bottom (the root's own is in `RegularRoot`, left as it was).
private struct PlayerCapsuleInset: ViewModifier {
    @Environment(PreviewPlayer.self) private var player

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if player.isLoaded {
                    NowPlayingBar(style: .capsule)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(Motion.standard, value: player.isLoaded)
    }
}

/// The inspector's content: Song for the selected or inspected song, or the transition editor for the
/// transition `editTransition` opened. On iPad a hairline runs down its leading edge, so the map's washed
/// sky (or the table) meets it at an edge rather than stopping dead against the flat night. The Mac's
/// split view draws its own divider there.
private struct RegularInspector: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            switch app.inspectorItem {
            case let .song(id):
                SongDetail(id: id, layout: .inspector)
                    .id(id)
            case let .transition(id):
                TransitionEditor(id: id, layout: .inspector)
                    .id(id)
            case nil:
                Color.clear
            }
        }
        #if os(iOS)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(Color.hairline)
                .frame(width: 1)
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
        #endif
    }
}

extension AppModel {
    /// The inspector, presented: as the user left it, but never beside Ideas or Import, which have nothing to
    /// show in it (on the Mac an empty column stood open beside the Import page, 2026-11-17).
    var inspectorShown: Binding<Bool> {
        Binding(
            get: { self.isInspectorPresented && self.section.hasInspector },
            set: { shown in if self.section.hasInspector { self.isInspectorPresented = shown } }
        )
    }
}
