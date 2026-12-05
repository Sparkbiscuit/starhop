import StarhopCore
import SwiftUI
import TipKit

/// When onboarding shows, and how it ends (docs/design/onboarding.md, When it shows and How it ends). On every
/// window's root (`RootView`), outside the plans host's reach of its cover: one window shows it.
///
/// - **Shows** on the first launch with an empty library, once per install (`OnboardingState.doneKey`). A
///   launch onto a library that has songs (an update) marks it done and never shows it. Help ▸ Show Welcome on
///   the Mac and the Library's More menu, Show Welcome, open it again (`AppModel.showsWelcome`); it then ends
///   without the plans screen.
/// - **Ends** the moment page 4 is left, by a way in, Not Now or Esc. A way in opens once the cover has gone
///   (iPhone and iPad: 0.35s; the Mac's sheet the same), over the Star Map. Cancelling it leaves the empty map.
/// - **The plans screen comes once** (`OnboardingState.plansPendingKey`): 1.2s after the first songs are on
///   screen with nothing over them, on the Star Map or on the page of a set an import made (its done page's Open
///   Set, 1.1.1), so it follows the payoff and never covers an import's sheet. Not Now waits for the first songs
///   as a way in does (1.1.1; it had come right away, over the empty map). It's `.bigImport(n)` when the library
///   holds more than 20 transitions on the free plan, else `.onboarding`. Pending survives a quit, so a DJ who
///   quits mid-import sees it on the next launch once songs are in, never in the middle of a review. Another plans
///   sheet coming up first (the import's own "Keep all n") takes its place. A Pro DJ never gets it.
/// - **Debug builds** under the UI tests and shots (any `-Starhop…` flag) never show it unless
///   `-StarhopOnboarding YES` (shown whatever the library, and with `-StarhopOnboardingPage N` on that page,
///   settled) or `auto` (the real rules).
struct OnboardingHost: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(ImportModel.self) private var importer
    @Environment(ProStore.self) private var pro
    @Environment(SampleSky.self) private var sampleSky: SampleSky?
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(OnboardingState.doneKey) private var isDone = false
    @AppStorage(OnboardingState.plansPendingKey) private var plansPending = false
    @State private var isPresented = false
    /// Show Welcome: it ends without the plans screen.
    @State private var isReplay = false
    /// The way in to open once the cover has gone.
    @State private var wayIn: OnboardingWayIn?

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            .onChange(of: library.phase == .ready && app.receivedShare == nil, initial: true) { _, ready in
                guard ready else { return }
                decide()
            }
            .onChange(of: app.showsWelcome) { _, shows in
                guard shows else { return }
                app.showsWelcome = false
                guard !isPresented, !OnboardingState.isOnScreen else { return }
                isReplay = true
                present()
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $isPresented, onDismiss: didDismiss) {
                onboarding
            }
            #else
            .sheet(isPresented: $isPresented, onDismiss: didDismiss) {
                onboarding
            }
            #endif
            // A plans sheet that comes up for another reason while the onboarding one waits takes its place.
            .onChange(of: app.plans.request?.id) { _, id in
                if id != nil, plansPending, !isPresented { plansPending = false }
                if id == nil, !plansPending { StarMapTip.waitsForPlans = false }
            }
            // The Star Map's tip waits while the plans screen is owed and while it's up: its popover would
            // otherwise come up with the first songs, just before the sheet.
            .onChange(of: plansPending, initial: true) { _, pending in
                if pending {
                    StarMapTip.waitsForPlans = true
                } else if app.plans.request == nil {
                    StarMapTip.waitsForPlans = false
                }
            }
            .task(id: plansMoment) {
                await showPlansWhenTheMomentComes()
            }
    }

    private var onboarding: some View {
        // Explore a Sample Sky only when it can come in: Show Welcome over a library with songs leaves it off.
        OnboardingView(
            startPage: OnboardingState.debugStartPage ?? .map, opensSettled: OnboardingState.debugStartPage != nil,
            offersSample: sampleSky?.canExplore ?? false
        ) { exit in
            end(exit)
        }
        .interactiveDismissDisabled()
        .onAppear { OnboardingState.isOnScreen = true }
        .onDisappear { OnboardingState.isOnScreen = false }
    }

    // MARK: - Showing

    /// The library is open: show onboarding if this is the first run. One window shows it.
    private func decide() {
        guard !isPresented, !OnboardingState.isOnScreen, !OnboardingState.didDecide else { return }
        OnboardingState.didDecide = true
        switch OnboardingState.mode {
        case .off:
            return
        case .forced:
            present()
        case .normal:
            guard !isDone else { return }
            if library.isEmpty {
                present()
            } else {
                // An update onto a library that has songs: nothing to teach.
                isDone = true
            }
        }
    }

    private func present() {
        OnboardingState.isOnScreen = true
        // The first launch opens straight onto it; the cover's rise would show the empty map first.
        var transaction = Transaction()
        transaction.disablesAnimations = !isReplay
        withTransaction(transaction) { isPresented = true }
    }

    // MARK: - Ending

    private func end(_ exit: OnboardingExit) {
        isDone = true
        if !isReplay, !pro.isPro {
            plansPending = true
        }
        // Not Now lands on the empty Star Map, and the plans wait for the first songs there, as after a way in.
        if case let .bring(way) = exit { wayIn = way }
        isPresented = false
    }

    /// The cover has gone: the way in opens over the Star Map.
    private func didDismiss() {
        OnboardingState.isOnScreen = false
        isReplay = false
        app.mapPath.removeAll()
        app.section = .map
        guard let way = wayIn else { return }
        wayIn = nil
        switch way {
        case .jot: app.jot()
        case .appleMusic: app.isPlaylistImportPresented = true
        case .pasteNotes: app.isPasteNotesPresented = true
        case .screenshots: app.isScreenshotPickerPresented = true
        case .file: importer.presentImporter()
        case .djay:
            #if os(macOS)
            importer.importFromDjay()
            #endif
        case .sample:
            // The sample comes in over the empty map; the plans wait for their own first songs, as after any way in:
            // the sample isn't theirs (this host's library is the person's).
            sampleSky?.explore()
        }
    }

    // MARK: - The plans, once

    /// What the plans' moment waits on: a new value starts the wait again.
    private struct PlansMoment: Hashable {
        var pending: Bool
        var clear: Bool
        var songs: Bool
        var transitions: Int
    }

    private var plansMoment: PlansMoment {
        PlansMoment(pending: plansPending && OnboardingState.mode != .off, clear: isClear, songs: !library.isEmpty, transitions: library.transitions.count)
    }

    /// Nothing over the payoff: the Star Map at its root, or a set's page (where an import's Open Set lands), with no
    /// onboarding, import, review, picker, Jot, Paste Notes, playlist, Booth or plans sheet over it, and the app in
    /// front.
    private var isClear: Bool {
        !isPresented && !OnboardingState.isOnScreen && wayIn == nil && scenePhase == .active
            && library.phase == .ready && isOnThePayoff
            && !importer.isSheetPresented && importer.review == nil && !importer.isImporterPresented && !importer.isBusy
            && app.jotRequest == nil && !app.isPasteNotesPresented && !app.isPlaylistImportPresented
            && !app.isScreenshotPickerPresented && app.receivedShare == nil
            && !app.isBoothPresented && app.pickerIntent == nil && app.plans.request == nil && app.routeRequest == nil
    }

    /// The Star Map at its root, or a set's page on top of Sets (`currentSetID`; on iPad and the Mac, once the page
    /// is pushed, 150ms after Open Set changes the section). Not the map under an import's sheet while it leaves with
    /// a set to open (`AppModel.setAfterSheet`): the plans would come up there and lose the set page behind them.
    private var isOnThePayoff: Bool {
        guard app.setAfterSheet == nil else { return false }
        return (app.section == .map && app.mapPath.isEmpty) || app.currentSetID != nil
    }

    private func showPlansWhenTheMomentComes() async {
        let moment = plansMoment
        guard moment.pending, moment.clear else { return }
        // The plans wait for the first songs, after a way in and after Not Now alike (a cancelled import, or none,
        // leaves the empty map quiet), and come once the payoff has had a moment on screen.
        guard moment.songs else { return }
        try? await Task.sleep(for: .milliseconds(1200))
        guard !Task.isCancelled, plansPending, isClear else { return }
        plansPending = false
        guard !pro.isPro else { return }
        let transitions = library.transitions.count
        app.presentPlans(transitions > FreePlan.transitionLimit ? .bigImport(transitions: transitions) : .onboarding)
    }
}

/// Onboarding's stored state and the launch's view of it.
@MainActor
enum OnboardingState {
    /// Set once onboarding has been seen and left, or skipped by an update onto a library with songs.
    static let doneKey = "onboarding.done"
    /// The plans screen is owed once, from onboarding's end.
    static let plansPendingKey = "onboarding.plansPending"

    /// One window shows it: a second Mac window or iPad scene opened meanwhile shows the app.
    static var isOnScreen = false
    /// The first window to open its library decided for the launch.
    static var didDecide = false

    enum Mode {
        /// The real rules: the first launch with an empty library.
        case normal
        /// Shown at launch whatever the library (`-StarhopOnboarding YES`).
        case forced
        /// Never at launch (UI tests and shots without the flag).
        case off
    }

    static var mode: Mode {
        #if DEBUG
        // The store shots' demo library: its frames never show onboarding or the plans screen it leaves owed.
        if DebugFlags.bool("StarhopDemoStore") { return .off }
        switch DebugFlags.string("StarhopOnboarding")?.lowercased() {
        case "yes", "1", "true": return .forced
        case "auto": return .normal
        case "no", "0", "false": return .off
        default:
            // A launch with any -Starhop flag is a UI test, a shot or a soak: onboarding stays out of its way.
            return ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("-Starhop") } ? .off : .normal
        }
        #else
        return .normal
        #endif
    }

    /// `-StarhopOnboardingPage N`: open on page N (1 to 4) with its sky settled, for the shots.
    static var debugStartPage: OnboardingPage? {
        #if DEBUG
        DebugFlags.double("StarhopOnboardingPage").flatMap { OnboardingPage(rawValue: Int($0)) }
        #else
        nil
        #endif
    }
}
