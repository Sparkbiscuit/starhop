import StarhopStore
import SwiftUI

@main
struct StarhopApp: App {
    @State private var library: LibraryModel
    @State private var player = PreviewPlayer()
    @State private var appleMusic: AppleMusic
    /// BPM, key and energy from previews, for every window (App/Analysis).
    @State private var analysis: PreviewAnalysisQueue
    /// BPM, key and energy read from whole music files after an import, for every window (App/Analysis).
    @State private var fileReading: FullTrackQueue
    @State private var fileReadingConditions: FullTrackConditions
    /// Previews, artwork and catalog IDs for songs that came in without them (App/Music).
    @State private var backfill: CatalogBackfillQueue
    /// Booth's night, for every window and the Mac's Booth window.
    @State private var booth: BoothModel
    /// Songs and transitions in Spotlight, kept in step with the library (App/Model/SpotlightIndexer.swift).
    @State private var spotlight: SpotlightIndexer
    /// iCloud sync: one engine for every window, started once the library opens (App/Sync).
    @State private var sync = SyncModel.shared
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    /// Booth's night on the Lock Screen and in the Dynamic Island (App/Features/Booth/BoothLiveActivity.swift).
    @State private var liveActivity: BoothLiveActivity
    @UIApplicationDelegateAdaptor(StarhopAppDelegate.self) private var appDelegate
    #else
    /// Registers for CloudKit's pushes and hands them to sync.
    @NSApplicationDelegateAdaptor(StarhopMacAppDelegate.self) private var appDelegate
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
        let fileReading = FullTrackQueue.app()
        _fileReading = State(initialValue: fileReading)
        _fileReadingConditions = State(initialValue: FullTrackConditions(queue: fileReading))
        _backfill = State(initialValue: CatalogBackfillQueue(library: library, music: appleMusic))
        let booth = BoothModel(library: library)
        _booth = State(initialValue: booth)
        #if os(iOS)
        _liveActivity = State(initialValue: BoothLiveActivity(booth: booth))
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
                .environment(fileReading)
                .environment(backfill)
                .environment(booth)
                .environment(sync)
                // Waits for the library to open, then a few seconds more, so launch never waits on it.
                .task { analysis.start() }
                .task { backfill.start() }
                .task { spotlight.start() }
                .task { fileReadingConditions.start() }
                #if os(iOS)
                // Once, for the app: it watches the night whatever the windows show.
                .task { liveActivity.start() }
                #endif
                // After the library opens; nothing waits on it. Off on simulators and with -StarhopSyncOff.
                .task { await sync.start(library: library) }
                // Back in front: a full iCloud tries again, and the status is read afresh.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { sync.appBecameActive(library: library) }
                    // iPhone and iPad: the whole-file reading stops in the background and goes on in front.
                    fileReadingConditions.scenePhaseChanged(phase)
                }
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
        // Starhop > Settings… (⌘,): iCloud sync's status.
        Settings {
            SyncSettingsView()
                .environment(sync)
                .preferredColorScheme(.dark)
        }
        #endif
    }
}
