import StarhopCore
import SwiftUI

/// Where Booth opens (docs/design/booth.md, Calls and Entry points): a full-screen cover on iPhone and iPad,
/// its own window on the Mac. The cover can't be swiped away, so a pocket can't end the night; End closes
/// it. The entry points start the night (`BoothModel.start`) and then open Booth here, so a paywall can sit
/// in front of the cover later.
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
    }

    private func takeBoothRequest() {
        guard scenePhase == .active, BoothRequests.shared.take() else { return }
        booth.resumeOrEmpty()
        app.isBoothPresented = true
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
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some View {
        Button {
            booth.start(set: setlist)
            open()
        } label: {
            Label { Text(.boothTitle) } icon: { Image(systemName: "headphones") }
        }
        .help(Text(.boothTitle))
        .accessibilityIdentifier("set.booth")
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
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some View {
        Button {
            switch start {
            case let .song(id): booth.start(song: id)
            case let .slot(setlist, slotID): booth.start(set: setlist, at: slotID)
            }
            #if os(macOS)
            OpenBooth(app: app, openWindow: openWindow)()
            #else
            OpenBooth(app: app)()
            #endif
        } label: {
            Label { Text(.boothStartHere) } icon: { Image(systemName: "headphones") }
        }
        .accessibilityIdentifier("booth.startHere")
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
    }
}
#endif
