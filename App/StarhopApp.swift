import SwiftUI

@main
struct StarhopApp: App {
    @State private var library: LibraryModel
    @State private var player = PreviewPlayer()
    @State private var appleMusic = AppleMusic()
    /// BPM, key and energy from previews, for every window (App/Analysis).
    @State private var analysis: PreviewAnalysisQueue
    /// Songs and transitions in Spotlight, kept in step with the library (App/Model/SpotlightIndexer.swift).
    @State private var spotlight: SpotlightIndexer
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
        _spotlight = State(initialValue: SpotlightIndexer(library: library))
    }

    /// The main window's scene ID, for New Window (⌥⌘N) on the Mac.
    static let mainWindowID = "main"

    var body: some Scene {
        WindowGroup(id: Self.mainWindowID) {
            RootView(library: library)
                .environment(library)
                .environment(player)
                .environment(appleMusic)
                .environment(analysis)
                // Waits for the library to open, then a few seconds more, so launch never waits on it.
                .task { analysis.start() }
                .task { spotlight.start() }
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
