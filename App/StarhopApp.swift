import SwiftUI

@main
struct StarhopApp: App {
    @State private var library: LibraryModel
    @State private var player = PreviewPlayer()

    init() {
        #if DEBUG
        DebugLaunch.prepare()
        #endif
        _library = State(initialValue: LibraryModel())
    }

    var body: some Scene {
        WindowGroup {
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
        }
    }
}
