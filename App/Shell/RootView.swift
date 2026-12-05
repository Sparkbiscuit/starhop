import CoreSpotlight
import StarhopCore
import StarhopSources
import StarhopStore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// One window: picks the compact root (iPhone tabs) or the regular root (the split view on iPad and the
/// Mac) by size class, and hosts what every screen shares: the three ways a file comes in (Import a File…,
/// a drop anywhere on the window, a file opened from another app), the import sheet and a file's review, the Song Picker
/// (`PickerHost`), and the menu commands' view of this window. The window's `AppModel` and
/// `LibraryActions` survive a size-class change; the actions register undo on the window's `UndoManager`.
struct RootView: View {
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.undoManager) private var undoManager
    @Environment(\.scenePhase) private var scenePhase
    @Environment(FullTrackQueue.self) private var fileReading: FullTrackQueue?
    /// The sample sky, shown in place of the person's library while it's up (App/Sample/SampleSky.swift).
    @Environment(SampleSky.self) private var sampleSky
    /// The person's Booth, behind the sample's.
    @Environment(BoothModel.self) private var booth
    /// The window's part of the sample: its own edits and map.
    @State private var sampleWindows = SampleSkyWindows()
    /// For the sample's plan (`ProGate` over the sample's library), on the window's plans sheet.
    private let pro: ProStore
    @State private var app: AppModel
    /// The window's Star Map, kept here so it survives the roots swapping (`WindowMap`).
    @State private var map = WindowMap()
    @State private var actions: LibraryActions
    @State private var importer: ImportModel
    /// Where a dropped file lands, in global coordinates: the tab's content on iPhone, the detail column on
    /// iPad and the Mac.
    @State private var dropTarget: CGRect?
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    #if DEBUG && os(iOS)
    /// `-StarhopFlipLayout` (App/Debug/DebugLaunch.swift): the size class the window acts as if it had, to
    /// swap the roots as a fold would where the hinge can't be moved.
    @State private var debugSizeClass: UserInterfaceSizeClass?
    #endif
    #if DEBUG && os(macOS)
    /// For `-StarhopOpenSettings` (App/Debug/DebugLaunch.swift).
    @Environment(\.openSettings) private var openSettings
    #endif

    init(library: LibraryModel, pro: ProStore) {
        self.pro = pro
        let app = AppModel()
        // The window's gate: the free plan for the menus, links and models, presenting on the window's own
        // plans sheet (App/Pro/PlansPresentation.swift). Views read the same through `proGate`.
        app.proGate = ProGate(pro: pro, library: library, present: PresentPlansAction { [plans = app.plans] reason, onPro, onFree in
            plans.topmost.present(reason, onPro: onPro, onFree: onFree)
        })
        _app = State(initialValue: app)
        _actions = State(initialValue: LibraryActions(library: library))
        let importer = ImportModel(library: library)
        importer.proGate = app.proGate
        _importer = State(initialValue: importer)
    }

    private var isCompact: Bool {
        #if os(iOS)
        windowSizeClass == .compact
        #else
        false
        #endif
    }

    #if os(iOS)
    /// The window's horizontal size class (or the debug harness's stand-in for it).
    private var windowSizeClass: UserInterfaceSizeClass? {
        #if DEBUG
        debugSizeClass ?? sizeClass
        #else
        sizeClass
        #endif
    }
    #endif

    /// The window's part of the sample while it shows.
    private var sampleWindow: SampleSkyWindows.Window? {
        sampleSky.session.map { sampleWindows.window(for: $0) }
    }

    /// The library the window's screens show: the sample's while it's up, else the person's.
    private var shownLibrary: LibraryModel {
        sampleSky.session?.library ?? library
    }

    /// The window's plan over `library`, presenting on its plans sheet.
    private func gate(over library: LibraryModel) -> ProGate {
        ProGate(pro: pro, library: library, present: PresentPlansAction { [plans = app.plans] reason, onPro, onFree in
            plans.topmost.present(reason, onPro: onPro, onFree: onFree)
        })
    }

    var body: some View {
        let sampleWindow = sampleWindow
        let shownLibrary = shownLibrary
        // The edits the menus and the keyboard make: to the sample's songs while it's up.
        let shownActions: LibraryActions = sampleWindow?.actions ?? actions
        let shown = SampleSkyShown(
            window: sampleWindow, home: SampleSkyHome(library: library, actions: actions), homeMap: map, homeBooth: booth,
            gate: sampleWindow.map { gate(over: $0.session.library) }
        )
        let following = SampleSkyFollowing(
            app: app, home: library, shownLibrary: shownLibrary, sampleSky: sampleSky, sampleWindows: sampleWindows,
            sampleWindow: sampleWindow, undoManager: undoManager, gate: gate(over:)
        )
        // One view the window's modifiers hang on, not a `Group`: a group hands each modifier to the root
        // inside it, so a root swapped for the other (an iPhone Duo folding or opening out) would take the
        // window's sheets and tasks with it. Jot's sheet, an import's review and the launch task stay put.
        ZStack {
            if isCompact {
                CompactRoot(dropTarget: $dropTarget)
            } else {
                RegularRoot(dropTarget: $dropTarget)
            }
        }
        #if DEBUG && os(iOS)
        .environment(\.horizontalSizeClass, windowSizeClass)
        .task { await flipLayoutForDebug() }
        #endif
        #if os(macOS)
        // Edit > Delete and ⌫ in a focused list: the selected set song or idea, or the Library's song (which
        // asks). The Mac's own Delete item does it, so the Edit menu doesn't list two.
        .onDeleteCommand(perform: shownActions.deletableSelection(in: app) == nil ? nil : { shownActions.deleteSelection(in: app) })
        #endif
        .modifier(PickerHost())
        #if DEBUG
        .modifier(DebugSurfaceHost())
        #endif
        .modifier(RouteHost())
        .modifier(BoothHost())
        // The screens and the hosts above show the sample while it's up; Jot and everything below keep the
        // person's library, so what they bring in is theirs (App/Sample/SampleSky.swift).
        .modifier(shown)
        .modifier(JotHost())
        // A share link's set or path (docs/design/share-links.md), over wherever the window is. Below the sample's
        // line: what it adds is the person's own, and ends the sample.
        .receivedShareSheet($app.receivedShare)
        // The plans sheet, outside the hosts above so their sheets inherit `presentPlans` (App/Pro).
        .modifier(PlansHost())
        // The first run, once per install, and the plans screen once after it (App/Onboarding).
        .modifier(OnboardingHost())
        // iCloud sync's two questions, when a pause waits on an answer (App/Sync).
        .modifier(SyncQuestionHost())
        .environment(app)
        .environment(map)
        .environment(actions)
        .environment(importer)
        #if os(iOS)
        .tint(.goldText)
        // Where the iPad menu's Open Backup…, Find… and Delete land (StarhopAppDelegate).
        .background {
            MenuCommandTargetView(
                openBackup: { importer.presentImporter() },
                find: { if !shownLibrary.isEmpty { app.find() } },
                canDelete: { shownActions.deletableSelection(in: app) != nil },
                delete: { shownActions.deleteSelection(in: app) }
            )
            .accessibilityHidden(true)
        }
        #endif
        .fileImporter(
            isPresented: $importer.isImporterPresented, allowedContentTypes: ImportFileKind.contentTypes,
            allowsMultipleSelection: true
        ) { result in
            importer.handlePicked(result)
        }
        // Locate File… for a song whose music file moved: its own picker, on a view of its own.
        .background { LocateFilePicker(app: app) }
        // A rekordbox collection, CSV playlist or music files, once read: their review.
        // Each import sheet, once gone, opens the set its Open Set asked for (`AppModel.importSheetDidDismiss`).
        .fileImportSheet($importer.review, app: app, actions: actions, onDismiss: {
            importer.sheetDidDismiss()
            app.importSheetDidDismiss()
        })
        .sheet(isPresented: sheetBinding, onDismiss: {
            importer.sheetDidDismiss()
            app.importSheetDidDismiss()
        }) {
            if let state = importer.state {
                ImportSheet(
                    state: state, origin: importer.origin, isCompact: isCompact, readProgress: importer.readProgress,
                    madeSetIDs: importer.madeSetIDs, onShowMap: showMap, onDone: importer.dismiss,
                    onChooseAnother: chooseAnother, onOpenSet: openMadeSets
                )
                .environment(app)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            // Images are screenshots to read (docs/design/screenshot-import.md); anything else is Import's.
            let images = ScreenshotFiles.images(in: urls)
            let others = urls.filter { !images.contains($0) }
            if !images.isEmpty { app.readScreenshots(ScreenshotFiles.data(images)) }
            return others.isEmpty ? !images.isEmpty : importer.importDropped(others)
        } isTargeted: { targeted in
            withAnimation(Motion.standard.current) { app.isDropTargeted = targeted || debugDropOverlay }
        }
        // The scrim covers the whole window, the sidebar and bars too; the dashed rect marks the content
        // between the bars (iPhone) or the detail column (iPad and the Mac), which the roots measure.
        .overlay {
            if app.isDropTargeted {
                DropOverlay(target: dropTarget)
            }
        }
        .onAppear {
            if debugDropOverlay { app.isDropTargeted = true }
        }
        .onOpenURL { url in
            if url.isFileURL {
                importer.importFile(at: url)
            } else if let link = StarhopLink(url: url) {
                // Jot, Booth or the Star Map from a widget (Booth from its Live Activity too); a song or
                // transition from any app; a share link.
                Task { await app.open(link, library: library) }
            }
        }
        // A Spotlight result: a song's page or a transition (SpotlightIndexer).
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let link = StarhopLink(activity: activity) else { return }
            Task { await app.open(link, library: library) }
        }
        // A universal link: a share link tapped in Messages, Mail or Safari (docs/design/share-links.md).
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            guard let link = StarhopLink(activity: activity) else { return }
            Task { await app.open(link, library: library) }
        }
        #if os(macOS)
        .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        // A touchscreen MacBook (macOS 27): the window's screen says whether a finger works it, and every
        // screen, sheet and the inspector sizes its targets for one (`isTouchScreen`).
        .modifier(TouchScreenWatch())
        #endif
        #if os(iOS)
        // From UIKit, not `.sensoryFeedback`: SwiftUI's sends its feedback from the view's place on screen,
        // read after the update, and an iPad launch crashed there reading a view the update had taken away
        // (gate, 2026-11-17).
        .onChange(of: importer.finishedCount) {
            UINotificationFeedbackGenerator().notificationOccurred(importer.lastSucceeded ? .success : .error)
        }
        #else
        .sensoryFeedback(trigger: importer.finishedCount) { _, _ in
            importer.lastSucceeded ? .success : .error
        }
        #endif
        .focusedSceneValue(app)
        // The menus edit what the window shows: the sample's songs while it's up.
        .focusedSceneValue(shownActions)
        .focusedSceneValue(importer)
        // Starhop is dark everywhere, always (Nick, 2026-11-17: the light and dark clash; he prefers dark). One
        // appearance, the night the Star Map lives in (docs/design/navigation.md, Dark).
        .preferredColorScheme(.dark)
        .onChange(of: isCompact, initial: true) { _, compact in
            app.isCompact = compact
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            app.windowWidth = width
        }
        // Jot a Transition from outside: the Home Screen's quick action, Siri, Shortcuts, the Action button,
        // the Control Center control; and a link from an intent, the Listen control. The window that's in
        // front takes each one (`takeRequestsFromOutside`).
        .onChange(of: JotRequests.shared.pending, initial: true) { takeRequestsFromOutside() }
        .onChange(of: LinkRequests.shared.pending, initial: true) { takeRequestsFromOutside() }
        .onChange(of: scenePhase) { takeRequestsFromOutside() }
        .onChange(of: undoManager, initial: true) { _, manager in
            actions.undoManager = manager
            sampleWindow?.actions.undoManager = manager
        }
        .modifier(following)
        #if DEBUG
        .takeDirector(.library, ready: app.section == .library && app.sort.key == .bpm && !library.songs.isEmpty) { action, _ in
            switch action {
            case .command(.song):
                if let song = library.song(titleContaining: "Glasshouse") { app.showSong(song.id) }
            case .command(.mixesInto):
                TakeDirector.selected?.scrollToMixesInto()
            default:
                break
            }
        }
        #endif
        .task {
            await library.open()
            app.ensureFocus(in: shownLibrary)
            sampleSky.homeChanged()
            #if DEBUG
            // The flags that show something look in the library the window shows: the sample's while it's up.
            let sampleSky = sampleSky
            let home = library
            let showing: @MainActor () -> LibraryModel = { sampleSky.session?.library ?? home }
            await DebugLaunch.run(app: app, library: library, showing: showing, importer: importer, player: player, files: fileReading)
            #if os(macOS)
            if DebugLaunch.opensSettings { openSettings() }
            if DebugLaunch.opensAboutPanel { AboutPanel.show(pro: pro, library: library) }
            #endif
            #endif
        }
    }

    #if DEBUG && os(iOS)
    /// `-StarhopFlipLayout <seconds>[,<seconds>...]`: at each time after launch the window swaps between
    /// compact and regular as an iPhone Duo folding or opening out does, for checking what survives the
    /// swap on a simulator whose hinge can't be moved. The window keeps its size, so only the roots and the
    /// sizes they read change.
    private func flipLayoutForDebug() async {
        guard let raw = DebugFlags.string("StarhopFlipLayout") else { return }
        var elapsed = 0.0
        for at in raw.split(separator: ",").compactMap({ Double($0) }) {
            try? await Task.sleep(for: .seconds(max(0, at - elapsed)))
            elapsed = at
            let current = debugSizeClass ?? sizeClass
            debugSizeClass = current == .compact ? .regular : .compact
        }
    }
    #endif

    /// Jots and links asked for from outside a window wait in `JotRequests` and `LinkRequests` for a window to
    /// take them. Every window looks, so with several (iPad's, the Mac's) the first to see one took it,
    /// whether or not it was the one the person was in: Siri's jot could open in a window behind. Only a
    /// window whose scene is active takes them now; with none active (the app opened in the background by an
    /// intent) they wait, and the window that comes to the front takes them as it does.
    private func takeRequestsFromOutside() {
        guard scenePhase == .active else { return }
        while let listening = JotRequests.shared.take() {
            app.jotFromOutside(listening: listening)
        }
        while let link = LinkRequests.shared.take() {
            Task { await app.open(link, library: library) }
        }
    }

    /// The debug harness's `-StarhopDrop` overlay. (The window is dark everywhere, `.preferredColorScheme(.dark)`
    /// above.)
    private var debugDropOverlay: Bool {
        #if DEBUG
        DebugLaunch.showsDropOverlay
        #else
        false
        #endif
    }

    private var sheetBinding: Binding<Bool> {
        Binding(
            get: { importer.isSheetPresented },
            set: { presented in if !presented { importer.dismiss() } }
        )
    }

    /// "Show Map": the start of the longest chain takes the focus, the map comes forward, fits, and draws
    /// its lines on.
    private func showMap() {
        if case let .finished(report) = importer.state {
            app.resetFocus(to: report.chainStartID ?? app.focusID)
        }
        app.mapPath.removeAll()
        app.section = .map
        app.requestMap(.reveal)
        importer.dismiss()
    }

    /// "Open Set": the page of the set the backup brought (the first, with several), as an import's done pages open it.
    private func openMadeSets() {
        app.openMadeSets(importer.madeSetIDs)
        importer.dismiss()
    }

    private func chooseAnother() {
        importer.dismiss()
        Task {
            // Let the sheet go before the picker comes up.
            try? await Task.sleep(for: .milliseconds(350))
            importer.presentImporter()
        }
    }
}

/// What a section shows: a spinner while the library opens (after 300ms), the failure, the empty state,
/// or the screen itself. Sets, Ideas and Import show their own screens with no songs too (Import is how
/// the first ones arrive), and each handles its own empty state.
struct SectionContent: View {
    let section: AppSection
    @Environment(LibraryModel.self) private var library

    /// Keyed by the library it shows, so the sample sky coming or going crossfades the page (0.6s, `Motion.wash`,
    /// in `SampleSky`'s transaction) rather than turning one library's page into the other's.
    var body: some View {
        ZStack {
            content
                .id(ObjectIdentifier(library))
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch library.phase {
        case .loading:
            DelayedProgressView()
                .background(Color.nightNavy)
                .forcingDarkScheme(section == .map)
        case .failed:
            LibraryFailedState()
        case .ready where library.isEmpty && section == .map:
            MapEmptyState()
        case .ready where library.isEmpty && section == .library:
            LibraryEmptyState()
        case .ready:
            switch section {
            case .map: MapScreen()
            case .library: LibraryScreen()
            case .sets: SetsScreen()
            case .ideas: IdeasScreen()
            case .importing: ImportScreen()
            }
        }
    }
}

private extension View {
    /// The map is always night; everything else follows the system.
    @ViewBuilder
    func forcingDarkScheme(_ dark: Bool) -> some View {
        if dark {
            environment(\.colorScheme, .dark)
        } else {
            self
        }
    }
}

/// The library a window shows and how far it's changed, for following it across the sample sky coming or going
/// (two libraries can be at the same revision).
private struct ShownLibrary: Equatable {
    let id: ObjectIdentifier
    let revision: Int

    @MainActor
    init(_ library: LibraryModel) {
        id = ObjectIdentifier(library)
        revision = library.revision
    }
}

/// A window following the sample sky (App/Sample/SampleSky.swift): its focus on whichever library it shows, its
/// plan over that library, the sample ending when their own first song lands, and what the window held of the
/// sample going with it.
private struct SampleSkyFollowing: ViewModifier {
    let app: AppModel
    /// The person's library.
    let home: LibraryModel
    let shownLibrary: LibraryModel
    let sampleSky: SampleSky
    let sampleWindows: SampleSkyWindows
    let sampleWindow: SampleSkyWindows.Window?
    let undoManager: UndoManager?
    let gate: @MainActor (LibraryModel) -> ProGate

    func body(content: Content) -> some View {
        content
            .onChange(of: ShownLibrary(shownLibrary)) {
                app.ensureFocus(in: shownLibrary)
            }
            // Their own first song, by any way in, ends the sample.
            .onChange(of: home.revision) {
                sampleSky.homeChanged()
            }
            // The sample came or went: the window's plan follows it, and its edits take the window's undo.
            .onChange(of: sampleSky.session?.id, initial: true) {
                app.proGate = gate(shownLibrary)
                sampleWindow?.actions.undoManager = undoManager
            }
            // It went: what the window held of it goes (its undo steps too), and the map shows the empty welcome,
            // or their first song as Show in Star Map does.
            .onChange(of: sampleSky.ending?.id) {
                sampleWindows.close(undoManager: undoManager)
                app.sampleWent()
                if let first = sampleSky.ending?.firstSongID {
                    app.showOnMap(first)
                }
            }
    }
}
