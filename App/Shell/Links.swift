import CoreSpotlight
import Foundation
import StarhopCore

/// Following a `StarhopLink` into a window: a `starhop://` URL (a widget's, Booth's Live Activity's, or any
/// app's) or a Spotlight result. `RootView` hands both here, and so does the debug harness's
/// `-StarhopSpotlight`.
extension StarhopLink {
    /// The link a Spotlight result carries: its item's identifier, which `SpotlightIndexer` sets to the
    /// link's URL. Nil for any other activity.
    init?(activity: NSUserActivity) {
        guard activity.activityType == CSSearchableItemActionType,
              let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return nil }
        self.init(string: identifier)
    }
}

extension AppModel {
    /// Jot a Transition, asked for from outside the window (the intent, the quick action, the widget's
    /// link). It starts empty, since the song on screen isn't what was heard; `listening` starts From
    /// listening (`starhop://listen`). A jot already open stays as it is, with whatever was typed, and
    /// listens in its first empty field when asked to.
    func jotFromOutside(listening: Bool = false) {
        guard jotRequest == nil else {
            // Already open: Listen starts there, in its first empty field.
            if listening { jotListenNudge = UUID() }
            return
        }
        jotRequest = JotRequest(fromSongID: nil, listens: listening)
    }

    /// Opens what the link names: Jot; Booth, on the night in progress or its empty state (the cover on
    /// iPhone and iPad, the Booth window on the Mac); the Star Map as it was left (on iPhone, the Map tab at
    /// its root); a song's page (pushed on iPhone, the inspector on iPad and the Mac), or a transition's
    /// editor (a sheet on iPhone, the inspector elsewhere). A song or transition waits for the library to
    /// open, and one that's gone since Spotlight indexed it opens nothing.
    func open(_ link: StarhopLink, library: LibraryModel) async {
        switch link {
        case .jot:
            jotFromOutside()
        case .booth:
            // As the Home Screen's quick action does: `BoothHost` resumes the night or opens the empty
            // state, and on the Mac marks Booth as asked for before it opens the Booth window.
            BoothRequests.shared.request()
        case .map:
            mapPath.removeAll()
            section = .map
        case .listen:
            jotFromOutside(listening: true)
        case let .song(id):
            guard await Self.waitForReady(library), library.song(id) != nil else { return }
            showSong(id)
        case let .transition(id):
            guard await Self.waitForReady(library), library.transition(id) != nil else { return }
            editTransition(id)
        }
    }

    /// Waits for the library's first read after it opens (a link can arrive with the launch), up to ten
    /// seconds. False if it failed or is still loading.
    private static func waitForReady(_ library: LibraryModel) async -> Bool {
        await library.open()
        for _ in 0..<200 where library.phase == .loading {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return library.phase == .ready
    }
}
