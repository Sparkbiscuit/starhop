import StarhopCore
import SwiftUI

/// Where Booth opens (docs/design/booth.md, Calls and Entry points): a full-screen cover on iPhone and iPad,
/// its own window on the Mac. The cover can't be swiped away, so a pocket can't end the night; End closes
/// it. Booth is Starhop Pro: each entry point asks the free plan first (`proGate`), then starts the night
/// (`BoothModel.start`) and opens Booth here.
struct BoothHost: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(BoothModel.self) private var booth
    @Environment(LibraryModel.self) private var library
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            #if os(iOS)
            .fullScreenCover(isPresented: $app.isBoothPresented) {
                BoothScreen { app.isBoothPresented = false }
                    // Booth's type is already stage-sized; past AX3 it ran wider than the phone (audit
                    // 2026-11-18 night). AX3 is still the largest type in the app.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                    .interactiveDismissDisabled()
                    // Its saves and Jot ask the free plan, over the cover.
                    .presentsPlans()
            }
            #else
            // The Mac has no cover: asking for one brings the Booth window forward.
            .onChange(of: app.isBoothPresented) { _, presented in
                guard presented else { return }
                app.isBoothPresented = false
                BoothWindow.wasAsked = true
                openWindow(id: BoothWindow.id)
            }
            #endif
            #if DEBUG
            .onAppear { BoothDebugLaunch.start(app: app, booth: booth, library: library) }
            #endif
            // The Home Screen quick action and starhop://booth (the Home Screen widget, Booth's Live
            // Activity): the window in front opens Booth, on the open night or the empty state. A window
            // behind (iPad's, the Mac's) leaves it be, and with none in front it waits for one.
            .onChange(of: BoothRequests.shared.pending, initial: true) { takeBoothRequest() }
            .onChange(of: scenePhase) { takeBoothRequest() }
            // The rating prompt (App/Model/ReviewPrompt.swift) waits for Booth to close: a night's end is one of
            // its moments. It sits here because this modifier already wraps every window.
            .modifier(ReviewPromptHost())
            // A night is open and another was asked for (a set page's Booth, Start Booth Here): the open one
            // goes to Recent Nights, and Booth says so before it happens.
            .confirmationDialog(Text(.boothReplaceTitle), isPresented: replaceQuestion, titleVisibility: .visible) {
                Button {
                    if booth.confirmPendingStart() { open() }
                } label: {
                    Text(.boothReplaceStart)
                }
                Button {
                    booth.cancelPendingStart()
                    open()
                } label: {
                    Text(.boothReplaceOpen)
                }
                Button(role: .cancel) {
                    booth.cancelPendingStart()
                }
            } message: {
                Text(.boothReplaceMessage)
            }
    }

    private func takeBoothRequest() {
        guard scenePhase == .active, BoothRequests.shared.take() else { return }
        let app = app, booth = booth
        let openBooth: PlansContinuation = {
            booth.resumeOrEmpty()
            app.isBoothPresented = true
        }
        // Booth is Pro: the plans sheet first, and Booth opens if it's bought there.
        guard app.allows(.feature(.booth), onPro: openBooth) else { return }
        openBooth()
    }

    /// The question is up in the window that asked, and only there.
    private var replaceQuestion: Binding<Bool> {
        let app = app, booth = booth
        return Binding(
            get: { booth.pendingStart?.window == ObjectIdentifier(app) },
            set: { if !$0 { booth.cancelPendingStart() } }
        )
    }

    private func open() {
        #if os(macOS)
        BoothWindow.wasAsked = true
        openWindow(id: BoothWindow.id)
        #else
        app.isBoothPresented = true
        #endif
    }
}

/// Booth asked for from outside a window (the Home Screen's quick action, starhop://booth): the window in
/// front takes each one, as Jot's requests are taken.
@MainActor @Observable
final class BoothRequests {
    static let shared = BoothRequests()
    private(set) var pending = 0

    func request() {
        pending += 1
    }

    func take() -> Bool {
        guard pending > 0 else { return false }
        pending -= 1
        return true
    }
}

/// The Mac's Booth window: its scene ID, and how to open it.
enum BoothWindow {
    static let id = "booth"

    /// Whether something asked for Booth this launch (⇧⌘B, Start Booth Here, starhop://booth). The Booth
    /// window that macOS brings back by itself at launch closes again: `.restorationBehavior(.disabled)`
    /// didn't hold after Quit and Keep Windows (usability-1, Mac 10; checked by hand 2026-11-18).
    @MainActor static var wasAsked = false
}

/// Opens Booth from a window: the cover on iPhone and iPad, the Booth window on the Mac.
@MainActor
struct OpenBooth {
    let app: AppModel
    #if os(macOS)
    let openWindow: OpenWindowAction
    #endif

    func callAsFunction() {
        #if os(macOS)
        BoothWindow.wasAsked = true
        openWindow(id: BoothWindow.id)
        #else
        app.isBoothPresented = true
        #endif
    }
}

/// "Booth", `headphones`: the set page's toolbar button. It starts at the set's first song (or resumes the
/// night already playing this set).
struct BoothToolbarButton: View {
    let setlist: Setlist

    @Environment(AppModel.self) private var app
    @Environment(BoothModel.self) private var booth
    @Environment(\.proGate) private var proGate
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some View {
        Button {
            // Booth is Pro: the plans sheet first, and Booth opens if it's bought there.
            guard proGate(.feature(.booth), onPro: start) else { return }
            start()
        } label: {
            Label { Text(.boothTitle) } icon: { Image(systemName: "headphones") }
        }
        .help(Text(.boothTitle))
        .accessibilityIdentifier("set.booth")
    }

    private func start() {
        if booth.begin(.set(setlist, slotID: nil), from: app) { open() }
    }

    private func open() {
        #if os(macOS)
        OpenBooth(app: app, openWindow: openWindow)()
        #else
        OpenBooth(app: app)()
        #endif
    }
}

/// "Start Booth Here": a set row's context menu (that slot of the set), and the Song page's and the Star
/// Map's More menus (that song, no set).
struct StartBoothHereButton: View {
    enum Start {
        case song(String)
        case slot(Setlist, String)
    }

    let start: Start

    @Environment(AppModel.self) private var app
    @Environment(BoothModel.self) private var booth
    @Environment(\.proGate) private var proGate
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some View {
        Button {
            // Booth is Pro: the plans sheet first, and Booth opens if it's bought there.
            guard proGate(.feature(.booth), onPro: begin) else { return }
            begin()
        } label: {
            Label { Text(.boothStartHere) } icon: { Image(systemName: "headphones") }
        }
        .accessibilityIdentifier("booth.startHere")
    }

    private func begin() {
        let wanted: BoothModel.Start = switch start {
        case let .song(id): .song(id)
        case let .slot(setlist, slotID): .set(setlist, slotID: slotID)
        }
        // A question first when it would put away an open night (`BoothHost` asks).
        guard booth.begin(wanted, from: app) else { return }
        #if os(macOS)
        OpenBooth(app: app, openWindow: openWindow)()
        #else
        OpenBooth(app: app)()
        #endif
    }
}

/// The iPhone Song page's More menu (its toolbar's trailing ellipsis): Add to Set ▸, then Start Booth Here.
struct BoothSongMoreMenu<Leading: View>: View {
    let songID: String
    /// What comes first in the menu: the Song page puts Add to Set ▸ here.
    @ViewBuilder var leading: Leading

    var body: some View {
        Menu {
            leading
            StartBoothHereButton(start: .song(songID))
        } label: {
            Label { Text(.mapMenuMore) } icon: { Image(systemName: "ellipsis") }
        }
        .accessibilityIdentifier("song.more")
    }
}

#if os(macOS)
/// The Mac's Booth window (a single `Window` scene, which can go full screen): Booth, with its own
/// `LibraryActions` on the window's undo manager for End's saves. Opening it with no night open shows the
/// empty state. Closing the window leaves the night open, to resume.
struct BoothWindowRoot: View {
    @Environment(BoothModel.self) private var booth
    @Environment(LibraryModel.self) private var library
    @Environment(\.undoManager) private var undoManager
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var actions: LibraryActions

    init(library: LibraryModel) {
        _actions = State(initialValue: LibraryActions(library: library))
    }

    var body: some View {
        BoothScreen { dismissWindow(id: BoothWindow.id) }
            .environment(actions)
            // A touchscreen MacBook: Booth's targets are a finger's.
            .modifier(TouchScreenWatch())
            .frame(minWidth: 640, minHeight: 560)
            .background(Color.boothBlack)
            .onAppear {
                // Brought back by macOS at launch, not asked for: close it again.
                guard BoothWindow.wasAsked else {
                    dismissWindow(id: BoothWindow.id)
                    return
                }
                booth.resumeOrEmpty()
            }
            .onChange(of: undoManager, initial: true) { _, manager in
                actions.undoManager = manager
            }
            .task { await library.open() }
            // Its saves ask the free plan, on this window.
            .presentsPlans()
            // The Mac's Booth is a window of its own and `isBoothPresented` resets at once, so the main window's
            // host can't see it: the prompt is held while this window is up, and may come once it closes.
            .holdsReviewPrompt(.booth)
    }
}
#endif
