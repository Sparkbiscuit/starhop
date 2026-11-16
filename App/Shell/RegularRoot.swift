import SwiftUI

/// iPad and the Mac (docs/design/m0-screens.md, Shell): a split view with Map and Library in the sidebar
/// (the Library with its count), the section in the detail, the player as a glass capsule along the
/// detail's bottom, and Song in the inspector, which never opens at launch.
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
                ForEach(AppSection.allCases) { section in
                    SidebarRow(section: section, count: section == .library && !library.isEmpty ? library.songs.count : nil)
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
            NavigationStack {
                SectionContent(section: app.section)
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
            .inspector(isPresented: $app.isInspectorPresented) {
                SongInspector()
                    .inspectorColumnWidth(min: 320, ideal: 360, max: 440)
            }
        }
        .navigationSplitViewStyle(.balanced)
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

    private var sidebarSelection: Binding<AppSection?> {
        Binding(
            get: { app.section },
            set: { section in if let section { app.section = section } }
        )
    }
}

/// A sidebar row: the section, and the Library's song count. The Mac shows the count as the system's badge.
/// On iPad the count is drawn in `ink2` beside the label, since the system's badge is the tint at low
/// opacity (3.1:1 on the dark selection, 1.9:1 on the light; gate round 3); at accessibility sizes it's
/// left out so the words keep whole in the column, and the Library's own title still says how many.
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

/// The inspector's content: Song for the selected or inspected song. On iPad a hairline runs down its
/// leading edge, so the map's washed sky (or the table) meets it at an edge rather than stopping dead
/// against the flat night. The Mac's split view draws its own divider there.
private struct SongInspector: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            if let id = app.inspectorSongID {
                SongDetail(id: id, layout: .inspector)
                    .id(id)
            } else {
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
