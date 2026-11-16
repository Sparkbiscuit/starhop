import SwiftUI

/// iPad and the Mac (docs/design/m0-screens.md, Shell): a split view with Map and Library in the sidebar
/// (the Library with its count), the section in the detail, the player as a glass capsule along the
/// detail's bottom, and Song in the inspector, which never opens at launch.
struct RegularRoot: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewPlayer.self) private var player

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
                    .toolbar {
                        // The Map puts these two after its own Show, Fit and Go to Song.
                        if !library.isEmpty && app.section != .map {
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

    private var sidebarSelection: Binding<AppSection?> {
        Binding(
            get: { app.section },
            set: { section in if let section { app.section = section } }
        )
    }
}

/// The inspector's content: Song for the selected or inspected song.
private struct SongInspector: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let id = app.inspectorSongID {
            SongDetail(id: id, layout: .inspector)
                .id(id)
        } else {
            Color.clear
        }
    }
}
