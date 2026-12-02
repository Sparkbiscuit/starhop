import CoreSpotlight
import Foundation
import Observation
import StarhopCore

/// Following a `StarhopLink` into a window: a `starhop://` URL (a widget's, Booth's Live Activity's, or any
/// app's) or a Spotlight result. `RootView` hands both here, and so does the debug harness's
/// `-StarhopSpotlight`.
extension StarhopLink {
    /// The link a Spotlight result carries: its item's identifier, which `SpotlightIndexer` sets to the
    /// link's URL; or a universal link's page (a share link opened from Messages, Mail or Safari). Nil for any
    /// other activity.
    init?(activity: NSUserActivity) {
        if activity.activityType == NSUserActivityTypeBrowsingWeb {
            guard let url = activity.webpageURL else { return nil }
            self.init(url: url)
            return
        }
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
        requestJot(JotRequest(fromSongID: nil, listens: listening))
    }

    /// Opens what the link names: Jot, empty or with Try Next's pair filled; Booth, on the night in
    /// progress or its empty state (the cover on iPhone and iPad, the Booth window on the Mac); the Star Map
    /// as it was left (on iPhone, the Map tab at its root); Add Songs; a song's page (pushed on iPhone, the
    /// inspector on iPad and the Mac), or a transition's editor (a sheet on iPhone, the inspector
    /// elsewhere). A song or transition waits for the library to open, and one that's gone since Spotlight
    /// indexed it opens nothing. Listen opens Jot with From already listening. Plans puts the plans sheet up. A
    /// share link opens the shared sheet over wherever the window is, never moving it (docs/design/share-links.md).
    func open(_ link: StarhopLink, library: LibraryModel) async {
        switch link {
        case .jot:
            jotFromOutside()
        case let .jotPair(from, into):
            // As a Try Next row on the Song page does, but a jot already open keeps what was typed. A song
            // that's gone since the widget's snapshot leaves Jot empty.
            guard jotRequest == nil else { return }
            guard await Self.waitForReady(library), library.song(from) != nil, library.song(into) != nil else {
                jotFromOutside()
                return
            }
            guard jotRequest == nil else { return }
            requestJot(JotRequest(fromSongID: from, toSongID: into))
        case .booth:
            // As the Home Screen's quick action does: `BoothHost` resumes the night or opens the empty
            // state, and on the Mac marks Booth as asked for before it opens the Booth window.
            BoothRequests.shared.request()
        case .map:
            mapPath.removeAll()
            section = .map
        case .listen:
            jotFromOutside(listening: true)
        case .addSongs:
            showAddSongs()
        case .plans:
            // Over whatever is open in the window, as Starhop Pro… in the menu does.
            presentPlans(.upgrade)
        case let .song(id):
            guard await Self.waitForReady(library), library.song(id) != nil else { return }
            showSong(id)
        case let .transition(id):
            guard await Self.waitForReady(library), library.transition(id) != nil else { return }
            editTransition(id)
        case let .shared(url):
            // The same link twice (a universal link arrives as a URL and as an activity) opens one sheet.
            guard receivedShare?.url != url, let reading = SharedLink.read(url) else { return }
            receivedShare = ReceivedShare(url: url, reading: reading)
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

/// Links asked for by an intent rather than a URL (the Listen control's `OpenListenIntent`): the first
/// window to look opens each one, as `RootView` opens a URL.
@MainActor @Observable
final class LinkRequests {
    static let shared = LinkRequests()
    private(set) var pending: [StarhopLink] = []

    func request(_ link: StarhopLink) {
        pending.append(link)
    }

    func take() -> StarhopLink? {
        pending.isEmpty ? nil : pending.removeFirst()
    }
}
