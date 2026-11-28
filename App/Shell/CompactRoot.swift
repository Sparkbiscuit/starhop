import SwiftUI

/// iPhone (docs/design/m0-screens.md, Shell): a tab bar with Map, Library and Sets, each a navigation stack
/// that pushes Song and set pages, and the Library's Ideas. A transition opens as a sheet over whichever tab
/// opened it. Ideas and Import have no tab. The tab bar minimizes as you scroll down. The player rides in
/// the tab bar's bottom accessory, shown only while a preview is loaded; before iOS 26.1, which can't hide
/// an accessory, it's a glass capsule above the tab bar instead.
struct CompactRoot: View {
    /// Where a dropped file lands: the selected tab's content, between its navigation bar and the tab
    /// bar, in global coordinates. RootView draws the drop overlay over the whole window with it.
    @Binding var dropTarget: CGRect?

    @Environment(AppModel.self) private var app
    @State private var contentFrames: [AppSection: CGRect] = [:]

    var body: some View {
        @Bindable var app = app
        TabView(selection: tabSelection) {
            Tab(value: AppSection.map) {
                tabStack(.map, path: $app.mapPath)
            } label: {
                tabLabel(.map)
            }
            Tab(value: AppSection.library) {
                tabStack(.library, path: $app.libraryPath)
            } label: {
                tabLabel(.library)
            }
            Tab(value: AppSection.sets) {
                tabStack(.sets, path: $app.setsPath)
            } label: {
                tabLabel(.sets)
            }
        }
        #if os(iOS)
        // The Star Map doesn't scroll, so nothing there could bring a minimized bar back: on its tab the bar
        // is always whole (usability-2, 3). Arriving from a scrolled Library expands it.
        .tabBarMinimizeBehavior(app.section == .map ? .never : .onScrollDown)
        #endif
        .modifier(AccessoryPlayer())
        .onChange(of: app.section) {
            updateDropTarget()
        }
        // A transition is a sheet from whichever tab opened it, since editing is a modal task.
        .sheet(item: $app.presentedTransition) { presented in
            TransitionEditor(id: presented.id, layout: .sheet)
                .presentsPlans()
        }
    }

    /// The selected tab. A window that has just gone compact on Ideas or Import (which have no tab) shows
    /// Library for the moment before `AppModel.isCompact` moves the section there.
    private var tabSelection: Binding<AppSection> {
        Binding(
            get: { app.section.isCompactTab ? app.section : .library },
            set: { app.section = $0 }
        )
    }

    private func tabStack(_ section: AppSection, path: Binding<[AppRoute]>) -> some View {
        NavigationStack(path: path) {
            SectionContent(section: section)
                // Add, top leading in every tab, so the thumb learns one place (docs/design/navigation.md).
                #if os(iOS)
                .toolbar {
                    if section != .map {
                        ToolbarItem(placement: .topBarLeading) { AddButton() }
                    }
                }
                #endif
                .routeDestinations()
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    contentFrames[section] = frame
                    updateDropTarget()
                }
        }
        .modifier(CapsulePlayerFallback())
    }

    private func tabLabel(_ section: AppSection) -> some View {
        Label { Text(section.title) } icon: { Image.symbol(section.systemImage) }
    }

    private func updateDropTarget() {
        let frame = contentFrames[app.section]
        if dropTarget != frame { dropTarget = frame }
    }
}

/// What each `AppRoute` opens when pushed onto a stack: Song, a set's page and the ideas list. Shared by
/// the iPhone's tab stacks and the Sets section's stack on iPad and the Mac.
struct RouteDestination: View {
    let route: AppRoute

    var body: some View {
        switch route {
        case let .song(id): SongDetail(id: id, layout: .page)
        case let .set(id): SetPage(id: id)
        case .ideas: IdeasScreen()
        case .addSongs: ImportScreen()
        }
    }
}

extension View {
    /// Registers `RouteDestination` for every `AppRoute` pushed onto this stack.
    func routeDestinations() -> some View {
        navigationDestination(for: AppRoute.self) { route in
            RouteDestination(route: route)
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
