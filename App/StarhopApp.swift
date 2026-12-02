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
    /// Starhop Pro: the products and the entitlement, listening for transactions from launch (App/Pro).
    @State private var pro: ProStore
    /// The sample sky (App/Sample/SampleSky.swift): a library of its own, in memory, that the windows show in place
    /// of the person's while it's up. Everything above and below works on the person's library alone.
    @State private var sampleSky: SampleSky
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
        // First, so StoreKit's transactions are heard from the start of the launch.
        let pro = ProStore()
        _pro = State(initialValue: pro)
        let library = LibraryModel()
        _library = State(initialValue: library)
        _sampleSky = State(initialValue: SampleSky(home: library))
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
    /// EditingTests.testUndoPutsARemovedSongBackInTheSet). Nor on the demo store (`-StarhopDemoStore YES`,
    /// App/Debug/DemoStore.swift): its made-up songs have no Apple IDs and nothing may go looking for them.
    private var runsBackgroundWork: Bool {
        #if DEBUG
        !SoakDriver.isActive && !DebugFlags.bool("StarhopNoBackground") && !DebugFlags.isDemoStore
        #else
        true
        #endif
    }

    /// The main window's scene ID, for New Window (⌥⌘N) on the Mac.
    static let mainWindowID = "main"

    var body: some Scene {
        WindowGroup(id: Self.mainWindowID) {
            RootView(library: library, pro: pro)
                .environment(library)
                .environment(sampleSky)
                .environment(pro)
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
                // After the library opens and StoreKit has said whether this is Pro (sync is Pro); nothing
                // waits on it. Off on simulators and with -StarhopSyncOff.
                .task {
                    await pro.ready()
                    await sync.proChanged(pro.status)
                    await sync.start(library: library)
                }
                // Pro bought, restored or lapsed: sync starts, or pauses with its changes kept on the device.
                .onChange(of: pro.status) { _, status in
                    Task {
                        await sync.proChanged(status)
                        await sync.start(library: library)
                    }
                }
                // Back in front: a full iCloud tries again, and the status is read afresh.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        // A subscription can end, renew or be refunded while the app is away.
                        Task { await pro.refresh() }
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
            // The menus act on what the windows show: the sample's library and Booth while it's up.
            StarhopCommands(
                library: sampleSky.session?.library ?? library, player: player, booth: sampleSky.session?.booth ?? booth,
                fileReading: fileReading, pro: pro, sampleSky: sampleSky
            )
            NetworkCommands()
            #if os(macOS)
            // Starhop > About Starhop: the system panel with the links and the non-affiliation line (App/About).
            AboutCommands(pro: pro, library: library)
            #endif
        }
        #if os(macOS)
        // Booth on the Mac: its own window, which can go full screen (docs/design/booth.md, Calls).
        Window(Text(.boothTitle), id: BoothWindow.id) {
            // The sample's own Booth while the sample shows (its nights are kept only in memory); made again when the
            // sample comes or goes, and closed when it goes.
            BoothWindowRoot(library: sampleSky.session?.library ?? library)
                .id(sampleSky.session?.id)
                .modifier(BoothWindowClosesWithSample())
                .environment(sampleSky.session?.library ?? library)
                .environment(sampleSky)
                .environment(\.isSampleSky, sampleSky.isShowing)
                .environment(pro)
                .environment(player)
                .environment(appleMusic)
                .environment(sampleSky.session?.booth ?? booth)
        }
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
        // The title bar hidden: Booth's black runs to the top, with 40pt over End for the window's buttons
        // (docs/design/booth.md, iPad and the Mac window).
        .windowStyle(.hiddenTitleBar)
        // Booth opens when asked (⇧⌘B, Start Booth Here), never by itself at launch in front of the main
        // window: the night is kept, so asking again picks it up where it was.
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(.suppressed)
        // Starhop > Settings… (⌘,): General (iCloud sync's status, the tempo range) and About (App/About).
        Settings {
            StarhopSettingsView()
                .environment(sync)
                .environment(library)
                .environment(pro)
                .preferredColorScheme(.dark)
        }
        #endif
    }
}
