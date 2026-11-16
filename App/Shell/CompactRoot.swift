import SwiftUI

/// iPhone (docs/design/m0-screens.md, Shell): a tab bar with Map and Library, each a navigation stack that
/// pushes Song. The tab bar minimizes as you scroll down. The player rides in the tab bar's bottom
/// accessory, shown only while a preview is loaded; before iOS 26.1, which can't hide an accessory, it's a
/// glass capsule above the tab bar instead.
struct CompactRoot: View {
    /// Where a dropped file lands: the selected tab's content, between its navigation bar and the tab
    /// bar, in global coordinates. RootView draws the drop overlay over the whole window with it.
    @Binding var dropTarget: CGRect?

    @Environment(AppModel.self) private var app
    @State private var contentFrames: [AppSection: CGRect] = [:]

    var body: some View {
        @Bindable var app = app
        TabView(selection: $app.section) {
            Tab(value: AppSection.map) {
                NavigationStack(path: $app.mapPath) {
                    SectionContent(section: .map)
                        .songDestination()
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                            contentFrames[.map] = frame
                            updateDropTarget()
                        }
                }
                .modifier(CapsulePlayerFallback())
            } label: {
                Label { Text(AppSection.map.title) } icon: { Image(systemName: AppSection.map.systemImage) }
            }
            Tab(value: AppSection.library) {
                NavigationStack(path: $app.libraryPath) {
                    SectionContent(section: .library)
                        .songDestination()
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                            contentFrames[.library] = frame
                            updateDropTarget()
                        }
                }
                .modifier(CapsulePlayerFallback())
            } label: {
                Label { Text(AppSection.library.title) } icon: { Image(systemName: AppSection.library.systemImage) }
            }
        }
        #if os(iOS)
        .tabBarMinimizeBehavior(.onScrollDown)
        #endif
        .modifier(AccessoryPlayer())
        .onChange(of: app.section) {
            updateDropTarget()
        }
    }

    private func updateDropTarget() {
        let frame = contentFrames[app.section]
        if dropTarget != frame { dropTarget = frame }
    }
}

extension View {
    /// Song pushed onto an iPhone stack.
    func songDestination() -> some View {
        navigationDestination(for: SongRoute.self) { route in
            SongDetail(id: route.id, layout: .page)
        }
    }
}

/// The player in the tab bar's bottom accessory (iOS 26.1 and later).
private struct AccessoryPlayer: ViewModifier {
    @Environment(PreviewPlayer.self) private var player

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: player.isLoaded) {
                NowPlayingBar(style: .accessory)
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Before iOS 26.1, the capsule above the tab bar.
private struct CapsulePlayerFallback: ViewModifier {
    @Environment(PreviewPlayer.self) private var player

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26.1, *) {
            content
        } else {
            content.safeAreaInset(edge: .bottom) {
                if player.isLoaded {
                    NowPlayingBar(style: .capsule)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                }
            }
        }
        #else
        content
        #endif
    }
}
