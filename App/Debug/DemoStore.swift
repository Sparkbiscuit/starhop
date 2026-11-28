#if DEBUG
import Foundation
import StarhopCore

/// The demo store (Debug builds only): `-StarhopDemoStore YES` opens a scratch library, `Demo.sqlite`, that is
/// emptied at every launch and filled from the store screenshots' demo library (docs/marketing/store/visual-system.md,
/// The demo library): 44 made-up songs, their transitions, the set "Friday at Kiln" and two ideas
/// (`Tools/storeshots/demo/make_demo.py`), each song wearing its generated cover as its artwork
/// (`make_covers.swift`).
///
/// What it keeps out of reach, because those songs have no Apple IDs and must never match a real one:
/// - the real library: `LibraryModel.databaseURL` answers `Demo.sqlite` (`DebugFlags.isScratch`), and `prepare`
///   clears that file only;
/// - the analyzer, the Apple Music backfill, Spotlight, the whole-file reading and the Try Next widget: they don't
///   start (`StarhopApp.runsBackgroundWork`);
/// - the catalog: `AppleMusic` answers every search and lookup with nothing, so Jot, Paste Notes, Booth's request
///   and the pickers only ever find the demo songs;
/// - iCloud: sync stays off (`SyncModel.launchDecision`).
///
/// Where the library comes from: a folder holding `Starhop Demo.segue.json` and `covers/<slug>.png`. The Mac app is
/// sandboxed and can't read the checkout, so `Tools/storeshots/capture.sh` copies the folder into the app's tmp
/// folder (`StarhopDemo`), where this looks first; `-StarhopDemoStoreDir <path>` names another. The loader points
/// each song's `artwork` at its cover's file URL before importing, so `ArtworkLoader` fetches it like any cover.
@MainActor
enum DemoStore {
    static let libraryFileName = "Starhop Demo.segue.json"

    /// The folder holding the demo library and its covers.
    static var folder: URL {
        if let path = DebugFlags.string("StarhopDemoStoreDir") { return URL(fileURLWithPath: path, isDirectory: true) }
        return FileManager.default.temporaryDirectory.appending(path: "StarhopDemo", directoryHint: .isDirectory)
    }

    /// Imports the demo library into the (empty) demo database and waits for the screens' library to hold it.
    /// Says why on the log when the folder isn't there; the library then stays empty and a shot of it shows.
    static func load(app: AppModel, library: LibraryModel, importer: ImportModel) async {
        let folder = folder
        let source = folder.appending(path: libraryFileName)
        guard let data = try? Data(contentsOf: source),
              var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              var tracks = root["tracks"] as? [[String: Any]]
        else {
            NSLog("StarhopDemoStore: no demo library at %@ (Tools/storeshots/capture.sh copies it in)", source.path)
            return
        }
        // Each cover as its song's artwork, by slug: the song `demo:<slug>` shows `covers/<slug>.png`.
        let covers = folder.appending(path: "covers", directoryHint: .isDirectory)
        for index in tracks.indices {
            guard let id = tracks[index]["id"] as? String, id.hasPrefix("demo:") else { continue }
            let cover = covers.appending(path: String(id.dropFirst("demo:".count)) + ".png", directoryHint: .notDirectory)
            if FileManager.default.fileExists(atPath: cover.path) {
                tracks[index]["artwork"] = cover.absoluteString
            }
        }
        root["tracks"] = tracks
        let loaded = FileManager.default.temporaryDirectory.appending(path: "Starhop Demo (loaded).segue.json", directoryHint: .notDirectory)
        guard let out = try? JSONSerialization.data(withJSONObject: root), (try? out.write(to: loaded)) != nil else {
            NSLog("StarhopDemoStore: couldn't write %@", loaded.path)
            return
        }
        let report = await importer.run(loaded, showSheet: false)
        for _ in 0..<250 where library.songs.count < tracks.count {
            try? await Task.sleep(for: .milliseconds(40))
        }
        // A web backup records no source for a song's length, so the Song page would credit it "From your backup". An
        // ordinary analyzed library read its lengths from files, and the page says "From your files".
        if let database = library.database {
            for var song in library.songs where song.durationMs != nil && song.durationSource == nil {
                song.durationSource = .file
                try? database.songs.save(song)
            }
        }
        if let start = report?.chainStartID { app.resetFocus(to: start) }
        if library.songs.count < tracks.count {
            NSLog("StarhopDemoStore: only %d of %d songs came in", library.songs.count, tracks.count)
        }
    }
}
#endif
