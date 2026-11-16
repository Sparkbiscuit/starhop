import SwiftUI

/// iPad and the Mac (docs/design/m0-screens.md, Shell): a split view with Map and Library in the sidebar
/// (the Library with its count), the section in the detail, the player as a glass capsule along the
/// detail's bottom, and Song in the inspector, which never opens at launch.
struct RegularRoot: View {
    /// Where a dropped file lands: the detail column below the toolbar (and below the Library's column
    /// header), in global coordinates. RootView draws the drop overlay over the whole window with it.
    @Binding var dropTarget: CGRect?

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewPlayer.self) private var player
    @State private var detailFrame: CGRect = .zero
    @State private var dropTopInset: CGFloat = 0

    var body: some View {
        @Bindable var app = app
        NavigationSplitView {
            List(selection: sidebarSelection) {
                ForEach(AppSection.allCases) { section in
                    Label { Text(section.title) } icon: { Image(systemName: section.systemImage) }
                        .badge(section == .library && !library.isEmpty ? library.songs.count : 0)
                        #if os(macOS)
                        // The Mac keeps the user's accent colour (call 6), and gold is only for our own
                        // controls, so the sidebar's icons are monochrome rather than system blue.
                        .listItemTint(.monochrome)
                        #endif
                        .tag(section)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 240)
            #if os(iOS)
            .navigationTitle(Text(.appName))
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

    private func updateDropTarget() {
        var frame = detailFrame
        frame.origin.y += dropTopInset
        frame.size.height = max(0, frame.height - dropTopInset)
        if dropTarget != frame { dropTarget = frame }
    }

    private var sidebarSelection: Binding<AppSection?> {
        Binding(
            get: { app.section },
            set: { section in if let section { app.section = section } }
        )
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
