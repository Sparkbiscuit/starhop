import SwiftUI

@main
struct StarhopApp: App {
    @State private var library: LibraryModel
    @State private var player = PreviewPlayer()
    #if os(iOS)
    @UIApplicationDelegateAdaptor(StarhopAppDelegate.self) private var appDelegate
    #endif

    init() {
        #if DEBUG
        DebugLaunch.prepare()
        #endif
        _library = State(initialValue: LibraryModel())
    }

    /// The main window's scene ID, for New Window (⌥⌘N) on the Mac.
    static let mainWindowID = "main"

    var body: some Scene {
        WindowGroup(id: Self.mainWindowID) {
            RootView(library: library)
                .environment(library)
                .environment(player)
                #if os(macOS)
                .frame(minWidth: 900, minHeight: 600)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1280, height: 800)
        .windowToolbarStyle(.unified)
        .windowResizability(.contentMinSize)
        #endif
        .commands {
            StarhopCommands(library: library, player: player)
            NetworkCommands()
        }
    }
}
