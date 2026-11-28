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
    /// Reads, at launch, the files a quit left unread or the analyzer has improved on (App/Analysis).
    @State private var fileReadingLaunch: FullTrackLaunch
    /// Previews, artwork and catalog IDs for songs that came in without them (App/Music).
    @State private var backfill: CatalogBackfillQueue
    /// Booth's night, for every window and the Mac's Booth window.
    @State private var booth: BoothModel
    /// Songs and transitions in Spotlight, kept in step with the library (App/Model/SpotlightIndexer.swift).
    @State private var spotlight: SpotlightIndexer
    /// iCloud sync: one engine for every window, started once the library opens (App/Sync).
    @State private var sync = SyncModel.shared
    @Environment(\.scenePhase) private var scenePhase
    /// The Try Next widget's pairs, kept in step with the library (App/Model/TryNextWriter.swift).
    @State private var tryNext: TryNextWriter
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
        let analysis = PreviewAnalysisQueue(library: library)
        _analysis = State(initialValue: analysis)
        let fileReading = FullTrackQueue.app()
        _fileReading = State(initialValue: fileReading)
        _fileReadingConditions = State(initialValue: FullTrackConditions(queue: fileReading, previews: analysis))
        _fileReadingLaunch = State(initialValue: FullTrackLaunch(queue: fileReading))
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
        _tryNext = State(initialValue: TryNextWriter(library: library))
    }

    /// Whether the analyzer, the Apple Music backfill, Spotlight, the whole-file reading and the Try Next
    /// widget start. Not on a sync soak launch (`-StarhopSoak`, App/Debug/SoakDriver.swift): their automatic
    /// edits would sync too and blur what each soak line checks, and Spotlight and the widget would show
    /// the scratch library on Nick's devices. Nor with `-StarhopNoBackground YES`, so a test that watches
    /// what a screen does after one edit sees no other library write (the set page's undo,
    /// EditingTests.testUndoPutsARemovedSongBackInTheSet).
    private var runsBackgroundWork: Bool {
        #if DEBUG
        !SoakDriver.isActive && !DebugFlags.bool("StarhopNoBackground")
        #else
        true
        #endif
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
                .task { if runsBackgroundWork { analysis.start() } }
                .task { if runsBackgroundWork { backfill.start() } }
                .task { if runsBackgroundWork { spotlight.start() } }
                .task { if runsBackgroundWork { fileReadingConditions.start() } }
                // After the library opens, and a few seconds more: each file's state, then the look at them.
                .task { if runsBackgroundWork { await fileReadingLaunch.start(library: library) } }
                // Share and export files older than a day, left in the temporary folder (a backup each).
                .task { await ExportFileWriter.sweepOldFolders() }
                // After the library opens; nothing waits on it. Off on simulators and with -StarhopSyncOff.
                .task { await sync.start(library: library) }
                // Back in front: a full iCloud tries again, and the status is read afresh.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        sync.appBecameActive(library: library)
                        // A file that was missing or in iCloud may be back.
                        fileReadingLaunch.appBecameActive(library: library)
                        // Apple Music allowed (or turned off) in Settings takes effect now, without a
                        // relaunch; and the catalog lookups that couldn't ask while the app was away get
                        // another go.
                        appleMusic.refreshStatus()
                        backfill.appBecameActive()
                    }
                    // iPhone and iPad: the whole-file reading stops in the background and goes on in front.
                    fileReadingConditions.scenePhaseChanged(phase)
                }
                .task { if runsBackgroundWork { tryNext.start() } }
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
            StarhopCommands(library: library, player: player, booth: booth, fileReading: fileReading)
            NetworkCommands()
            #if os(macOS)
            // Starhop > About Starhop: the system panel with the links and the non-affiliation line (App/About).
            AboutCommands()
            #endif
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
        // Starhop > Settings… (⌘,): General (iCloud sync's status, the tempo range) and About (App/About).
        Settings {
            StarhopSettingsView()
                .environment(sync)
                .environment(library)
                .preferredColorScheme(.dark)
        }
        #endif
    }
}
