#if DEBUG
import Foundation
import StarhopCore
import SwiftUI

/// The debug harness's launch flags (Debug builds only), applied once to the first window after the
/// library opens. Tools/shots/shoot.sh drives the app with these. To add one, add a case to `apply` and a
/// line to the list below.
///
/// - `-StarhopReset YES`: start from an empty database, with the default Library sort.
/// - `-StarhopImport <path, or a file name in the app's tmp folder>`: import at launch, no sheet...
/// - `-StarhopShowImportSheet YES`: ...unless this asks for the done sheet.
/// - `-StarhopSection map|library`
/// - `-StarhopFocus <title text>`: that song in the map's focus.
/// - `-StarhopSong <title text>`: open Song (pushed on iPhone, the inspector on iPad and the Mac).
/// - `-StarhopSearch <text>`, `-StarhopSort <key>` (a `SongSort` value: title, bpm-desc, ...).
/// - `-StarhopPlay <title text>`: start that preview. `-StarhopMute YES` keeps it silent.
/// - `-StarhopSongScroll sections`: the Song page scrolls down to its Mixes into and Comes from sections
///   (read by `SongDetail`).
/// - `-StarhopDrop YES`: show the drop overlay.
/// - `-StarhopAppearance dark|light`
/// - `-StarhopDemoLinks <title text>`: add made-up transitions around that song (and a step further), so
///   the map has a focus with many neighbours. Only in the debug database the shots reset.
/// - `-StarhopHop <title text>`: refocus the map on that song `-StarhopHopDelay` seconds (2.5) after
///   launch, as a tap on its card would, for recording the hop.
/// - `-StarhopGoToSong YES`: open Go to Song; `-StarhopGoToQuery <text>` types into it.
/// - Mac only: `-StarhopWindowSize WxH`, `-StarhopSnapshot <png>`, `-StarhopSnapshotDelay <seconds>`
///   (see `WindowSnapshot`).
@MainActor
enum DebugLaunch {
    /// Before anything opens the database: `-StarhopReset`.
    static func prepare() {
        if DebugFlags.bool("StarhopReset") {
            LibraryModel.deleteDefaultDatabase()
            UserDefaults.standard.removeObject(forKey: AppModel.lastFocusKey)
            UserDefaults.standard.removeObject(forKey: AppModel.sortKey)
        }
        #if os(macOS)
        WindowSnapshot.scheduleIfRequested()
        #endif
    }

    static var appearance: ColorScheme? {
        switch DebugFlags.string("StarhopAppearance")?.lowercased() {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }

    static let showsDropOverlay = DebugFlags.bool("StarhopDrop")

    /// `-StarhopSongScroll sections`: the Song page starts scrolled to its sections.
    static let songScrollsToSections = DebugFlags.string("StarhopSongScroll")?.lowercased() == "sections"

    /// What `-StarhopGoToQuery` types into Go to Song.
    static let goToSongQuery = DebugFlags.string("StarhopGoToQuery")

    private static var didRun = false

    /// The flags that act on a window, in the order they need: import first, then where to look.
    static let windowFlags = [
        "StarhopImport", "StarhopDemoLinks", "StarhopSection", "StarhopFocus", "StarhopSort", "StarhopSearch",
        "StarhopSong", "StarhopPlay", "StarhopGoToSong", "StarhopHop",
    ]

    static func run(app: AppModel, library: LibraryModel, importer: ImportModel, player: PreviewPlayer) async {
        guard !didRun else { return }
        didRun = true
        if DebugFlags.bool("StarhopMute") { player.isMuted = true }
        for flag in windowFlags {
            guard let value = DebugFlags.string(flag) else { continue }
            await apply(flag, value: value, app: app, library: library, importer: importer, player: player)
        }
    }

    private static func apply(
        _ flag: String, value: String,
        app: AppModel, library: LibraryModel, importer: ImportModel, player: PreviewPlayer
    ) async {
        switch flag {
        case "StarhopImport":
            let url = value.hasPrefix("/")
                ? URL(fileURLWithPath: value)
                : FileManager.default.temporaryDirectory.appending(path: value, directoryHint: .notDirectory)
            let report = await importer.run(url, showSheet: DebugFlags.bool("StarhopShowImportSheet"))
            await waitForLibrary(library, songs: 1)
            if let start = report?.chainStartID { app.resetFocus(to: start) }
        case "StarhopSection":
            if let section = AppSection(rawValue: value.lowercased()) { app.section = section }
        case "StarhopFocus":
            if let song = library.song(titleContaining: value) {
                app.resetFocus(to: song.id)
                // As if the map had opened on it: Fit once the hop there has landed.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(900))
                    app.requestMap(.fit)
                }
            }
        case "StarhopSort":
            if let sort = SongSort(storageValue: value) { app.sort = sort }
        case "StarhopSearch":
            app.searchText = value
        case "StarhopSong":
            if let song = library.song(titleContaining: value) { app.showSong(song.id) }
        case "StarhopPlay":
            if let song = library.song(titleContaining: value) { player.play(song) }
        case "StarhopDemoLinks":
            await addDemoLinks(around: value, library: library)
        case "StarhopGoToSong":
            if DebugFlags.bool("StarhopGoToSong") {
                app.section = .map
                try? await Task.sleep(for: .milliseconds(600))
                app.isGoToSongPresented = true
            }
        case "StarhopHop":
            if let song = library.song(titleContaining: value) {
                let delay = DebugFlags.double("StarhopHopDelay") ?? 2.5
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(delay))
                    app.focus(on: song.id)
                }
            }
        default:
            break
        }
    }

    /// `-StarhopDemoLinks`: made-up transitions around one song, between songs of the library, so the map
    /// shows a busy focus: five after it, four into it, and a few one step further, with mixed ratings and
    /// statuses. Debug builds only, in the database the shots start from scratch.
    private static func addDemoLinks(around title: String, library: LibraryModel) async {
        guard let center = library.song(titleContaining: title), let database = library.database else { return }
        // Songs with no transitions first, then the rest, so the made-up links read as new neighbours.
        let unlinked = library.songs.filter { song in
            song.id != center.id && library.graph.outEdges(song.id).isEmpty && library.graph.inEdges(song.id).isEmpty
        }
        let linked = library.songs.filter { song in song.id != center.id && !unlinked.contains { $0.id == song.id } }
        let others = unlinked + linked
        guard others.count >= 12 else { return }
        let after = Array(others.prefix(5)), before = Array(others.dropFirst(5).prefix(4))
        let further = Array(others.dropFirst(9))
        let statuses: [TransitionStatus] = [.played, .tested, .idea, .heard, .tested]
        var links: [StarhopCore.Transition] = []
        for (i, song) in after.enumerated() {
            links.append(StarhopCore.Transition(from: center.id, to: song.id, rating: Rating([4, 3, 0, 0, 2][i]), status: statuses[i]))
        }
        for (i, song) in before.enumerated() {
            links.append(StarhopCore.Transition(from: song.id, to: center.id, rating: Rating([5, 0, 2, 0][i]), status: statuses[(i + 1) % 5]))
        }
        links.append(StarhopCore.Transition(from: after[0].id, to: further[0].id, rating: 3, status: .tested))
        links.append(StarhopCore.Transition(from: after[0].id, to: further[1].id, status: .idea))
        links.append(StarhopCore.Transition(from: after[1].id, to: further[2].id, kind: .mashup, status: .idea))
        links.append(StarhopCore.Transition(from: further[0].id, to: before[0].id, rating: 1, status: .tested))
        let count = library.transitions.count
        for link in links { try? database.transitions.save(link) }
        for _ in 0..<50 where library.transitions.count < count + links.count {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// The observation delivers an import a moment after it commits.
    private static func waitForLibrary(_ library: LibraryModel, songs: Int) async {
        for _ in 0..<50 where library.songs.count < songs {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }
}
#endif
