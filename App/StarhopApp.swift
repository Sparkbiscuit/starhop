import SwiftUI

@main
struct StarhopApp: App {
    @State private var library: LibraryModel
    @State private var player = PreviewPlayer()
    @State private var appleMusic: AppleMusic
    /// BPM, key and energy from previews, for every window (App/Analysis).
    @State private var analysis: PreviewAnalysisQueue
    /// Previews, artwork and catalog IDs for songs that came in without them (App/Music).
    @State private var backfill: CatalogBackfillQueue
    /// Booth's night, for every window and the Mac's Booth window.
    @State private var booth: BoothModel
    /// Songs and transitions in Spotlight, kept in step with the library (App/Model/SpotlightIndexer.swift).
    @State private var spotlight: SpotlightIndexer
    #if os(iOS)
    /// Booth's night on the Lock Screen and in the Dynamic Island (App/Features/Booth/BoothLiveActivity.swift).
    @State private var liveActivity: BoothLiveActivity
    @UIApplicationDelegateAdaptor(StarhopAppDelegate.self) private var appDelegate
    #endif

    init() {
        #if DEBUG
        DebugLaunch.prepare()
        #endif
        StarhopTips.configure()
        let library = LibraryModel()
        _library = State(initialValue: library)
        let appleMusic = AppleMusic()
        _appleMusic = State(initialValue: appleMusic)
        _analysis = State(initialValue: PreviewAnalysisQueue(library: library))
        _backfill = State(initialValue: CatalogBackfillQueue(library: library, music: appleMusic))
        let booth = BoothModel(library: library)
        _booth = State(initialValue: booth)
        #if os(iOS)
        // Started here, not from a window: a press on the island can launch the app in the background with
        // no window, and the activity has to follow the night then too.
        let liveActivity = BoothLiveActivity(booth: booth)
        _liveActivity = State(initialValue: liveActivity)
        BoothActivityPresses.booth = booth
        BoothActivityPresses.liveActivity = liveActivity
        liveActivity.start()
        #endif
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
                .environment(backfill)
                .environment(booth)
                // Waits for the library to open, then a few seconds more, so launch never waits on it.
                .task { analysis.start() }
                .task { backfill.start() }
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
            StarhopCommands(library: library, player: player, booth: booth)
            NetworkCommands()
        }
        #if os(macOS)
        // Booth on the Mac: its own window, which can go full screen (docs/design/booth.md, Calls).
        Window(Text(.boothTitle), id: BoothWindow.id) {
            BoothWindowRoot(library: library)
                .environment(library)
                .environment(player)
                .environment(appleMusic)
                .environment(booth)
        }
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
        // Booth opens when asked (⇧⌘B, Start Booth Here), never by itself at launch in front of the main
        // window: the night is kept, so asking again picks it up where it was.
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(.suppressed)
        #endif
    }
}
