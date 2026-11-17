import SwiftUI

@main
struct StarhopApp: App {
    @State private var library: LibraryModel
    @State private var player = PreviewPlayer()
    /// BPM, key and energy from previews, for every window (App/Analysis).
    @State private var analysis: PreviewAnalysisQueue
    #if os(iOS)
    @UIApplicationDelegateAdaptor(StarhopAppDelegate.self) private var appDelegate
    #endif

    init() {
        #if DEBUG
        DebugLaunch.prepare()
        #endif
        let library = LibraryModel()
        _library = State(initialValue: library)
        _analysis = State(initialValue: PreviewAnalysisQueue(library: library))
    }

    var body: some Scene {
        WindowGroup {
            RootView(library: library)
                .environment(library)
                .environment(player)
                .environment(analysis)
                // Waits for the library to open, then a few seconds more, so launch never waits on it.
                .task { analysis.start() }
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
