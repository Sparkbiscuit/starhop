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

    private static var didRun = false

    /// The flags that act on a window, in the order they need: import first, then where to look.
    static let windowFlags = [
        "StarhopImport", "StarhopSection", "StarhopFocus", "StarhopSort", "StarhopSearch", "StarhopSong", "StarhopPlay",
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
            if let song = library.song(titleContaining: value) { app.resetFocus(to: song.id) }
        case "StarhopSort":
            if let sort = SongSort(storageValue: value) { app.sort = sort }
        case "StarhopSearch":
            app.searchText = value
        case "StarhopSong":
            if let song = library.song(titleContaining: value) { app.showSong(song.id) }
        case "StarhopPlay":
            if let song = library.song(titleContaining: value) { player.play(song) }
        default:
            break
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
