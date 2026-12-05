import Foundation
import Observation
import StarhopCore
import StarhopStore
import SwiftUI

/// The sample sky (docs/design/sample-sky.md): the store's demo library as a whole, working Starhop, offered at first
/// launch (onboarding's page 4 and the empty Star Map's welcome), clearly a sample on every root, and gone in one
/// step (Leave the Sample) or by itself the moment the person's first song of their own lands.
///
/// **What it never touches.** The sample is its own library, in memory (`SampleSkyLibrary`, restored from the app's
/// bundle as onboarding's sky is), with its own Booth whose nights are kept only in memory. The windows show it in
/// place of the person's library (`RootView`), but everything that works on the person's library was made with
/// theirs and only ever holds theirs: sync, the preview analyzer, the Apple Music backfill, the whole-file reading,
/// Spotlight, the Try Next widget and Booth's Live Activity (`StarhopApp`). Each of them also refuses a sample
/// library if it's handed one (`LibraryModel.isSample`, `StarhopDatabase.isSampleSky`). The ways songs come in (Add
/// Songs, Jot, Paste Notes, Apple Music, files, djay) write to the person's library, never the sample.
///
/// **Its rules** are `SampleSkyState`'s (StarhopCore), tested in StarhopStoreTests' `SampleSkyTests`: it shows only
/// over an empty library, comes back at the next launch while it was showing (`SampleSkyMemory`), and goes when
/// left or when their library holds a song, the map then landing on their first song.
@Observable @MainActor
final class SampleSky {
    /// Booth and Find a Path (and a set's flow chart) work on the sample for everyone, so a free person can try
    /// the night itself on 44 songs before deciding: the art director's call, for Nick to overrule. False, and
    /// they ask the person's own plan in the sample as anywhere else (`SampleSkyGate`).
    static let unlocksProFeatures = true

    /// One showing of the sample: its library and its own Booth. Each window makes its own edits and map over it
    /// (`SampleSkyWindows`).
    @MainActor
    final class Session: Identifiable {
        let id = UUID()
        let library: LibraryModel
        let booth: BoothModel

        init(library: LibraryModel) {
            self.library = library
            booth = BoothModel(library: library)
        }
    }

    /// The sample went: left, or replaced by the person's own library, with the song the map shows.
    struct Ending: Identifiable, Equatable {
        let id = UUID()
        /// Their first song, as Show in Star Map lands on it; nil when they left (the empty welcome).
        let firstSongID: String?
    }

    /// The person's own library.
    let home: LibraryModel
    /// The sample while it shows.
    private(set) var session: Session? = nil
    /// How it last went, for every window to follow.
    private(set) var ending: Ending? = nil

    var isShowing: Bool { session != nil }

    @ObservationIgnored private var state: SampleSkyState
    @ObservationIgnored private let memory: SampleSkyMemory

    /// - Parameter home: the person's library, not yet open: a sample that was showing comes back at once and
    ///   goes again if their library turns out to hold songs (`homeChanged`).
    init(home: LibraryModel, defaults: UserDefaults = .standard) {
        self.home = home
        memory = SampleSkyMemory(defaults)
        var remembered = memory.isShowing
        #if DEBUG
        // `-StarhopSample YES`: open straight into the sample (the art director's shots). With an empty library:
        // pair it with `-StarhopReset YES`.
        if DebugFlags.bool("StarhopSample") { remembered = true }
        #endif
        state = SampleSkyState(remembered: remembered)
        if state.isShowing {
            session = Self.makeSession()
            if session == nil { forget() }
        }
    }

    /// Where the app bundles it: `Sample/sample.segue.json` and `Sample/covers/<slug>.heic`.
    private static var folder: URL? {
        Bundle.main.url(forResource: "Sample", withExtension: nil)
    }

    private static func makeSession() -> Session? {
        guard let folder,
              let database = try? SampleSkyLibrary.open(
                  file: folder.appending(path: "sample.segue.json", directoryHint: .notDirectory),
                  covers: folder.appending(path: "covers", directoryHint: .isDirectory)
              ),
              database.isSampleSky
        else { return nil }
        return Session(library: LibraryModel(database: database))
    }

    /// Whether Explore a Sample Sky can bring the sample in now, as `explore()` asks: the person's library is open
    /// and empty, and the sample isn't showing already. Onboarding's page 4 offers it only then, so Show Welcome over
    /// a library with songs doesn't list a row that does nothing.
    var canExplore: Bool {
        home.phase == .ready && home.isEmpty && !isShowing && !state.isShowing
    }

    /// Explore a Sample Sky: the sample comes in over the empty library. Returns whether it did.
    @discardableResult
    func explore() -> Bool {
        let homeIsEmpty = home.phase == .ready && home.isEmpty
        var next = state
        guard next.explore(homeIsEmpty: homeIsEmpty) != nil, let session = Self.makeSession() else { return false }
        state = next
        memory.isShowing = true
        withAnimation(Motion.wash.current) {
            self.session = session
        }
        return true
    }

    /// Leave the Sample: at once, with no question (nothing of theirs is in it), back to the empty Star Map's
    /// welcome, the map crossfading to the empty night (`Motion.wash`).
    func leave() {
        guard state.leave() != nil else { return }
        end(firstSongID: nil)
    }

    /// The person's library changed (every window calls it, and the launch): their first song of their own, by any
    /// way in, ends the sample, and their library takes its place.
    func homeChanged() {
        guard home.phase == .ready, case let .replaced(first)? = state.homeChanged(songs: home.songs, graph: home.graph)
        else { return }
        end(firstSongID: first)
    }

    private func end(firstSongID: String?) {
        forget()
        withAnimation(Motion.wash.current) {
            session = nil
            ending = Ending(firstSongID: firstSongID)
        }
    }

    /// Not showing at the next launch, and the focus the sample left in the defaults let go.
    private func forget() {
        state = SampleSkyState()
        memory.isShowing = false
        if UserDefaults.standard.string(forKey: AppModel.lastFocusKey)?.hasPrefix(SampleSky.songPrefix) == true {
            UserDefaults.standard.removeObject(forKey: AppModel.lastFocusKey)
        }
    }

    /// The sample's song IDs all start so (`demo:tidewater`).
    static let songPrefix = "demo:"

    /// The free plan in the sample: Booth and Find a Path for everyone (`unlocksProFeatures`), no limits of its
    /// own, and never an export or sync. `freePlan` asks the person's own plan, as on an empty library.
    static func allowance(isPro: Bool) -> PlanAllowance {
        PlanAllowance(isPro: isPro || unlocksProFeatures, transitionCount: 0, setCount: 0)
    }
}

/// One window's part of the sample: its own edits (on the window's undo manager) and its own Star Map, so the
/// sample's map crossfades to the person's rather than turning into it, and nothing of the sample's camera,
/// selection or pins is left on theirs. Kept by the window (`RootView`) for the session it shows.
@MainActor
final class SampleSkyWindows {
    struct Window {
        let session: SampleSky.Session
        let actions: LibraryActions
        let map: WindowMap
    }

    private var window: Window?

    /// The window's part of `session`, made the first time it's asked for.
    func window(for session: SampleSky.Session) -> Window {
        if let window, window.session === session { return window }
        let made = Window(session: session, actions: LibraryActions(library: session.library), map: WindowMap(isSample: true))
        window = made
        return made
    }

    /// The sample went: its undo steps go with it.
    func close(undoManager: UndoManager?) {
        if let actions = window?.actions { undoManager?.removeAllActions(withTarget: actions) }
        window = nil
    }
}

extension EnvironmentValues {
    /// The window is showing the sample sky: every root says so ("Sample sky", Use My Songs), nothing shares or
    /// exports, and a song that can't play draws no play button (docs/design/sample-sky.md, How it's marked).
    @Entry var isSampleSky = false
    /// While the sample shows: the person's own library and the window's edits to it, for what brings their songs
    /// in from inside the sample (the Library's Apple Music results). Nil otherwise.
    @Entry var sampleSkyHome: SampleSkyHome?
}

/// The person's library and the window's edits to it, behind the sample.
struct SampleSkyHome {
    let library: LibraryModel
    let actions: LibraryActions
}
