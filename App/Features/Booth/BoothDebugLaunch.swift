#if DEBUG
import Foundation
import StarhopCore

/// Booth's debug launch flags (listed with the rest in `DebugLaunch`): open Booth on a set or a song from
/// Nick's seed library, some way into the night, so it can be shot directly.
@MainActor
enum BoothDebugLaunch {
    private static var didRun = false

    /// The sheet `-StarhopBoothSheet` asks `BoothScreen` to open: end, night or request.
    static let sheet = DebugFlags.string("StarhopBoothSheet")?.lowercased()

    /// Starts the launch once, in a task of its own: a view's `.task` is cancelled when the view goes, and a
    /// cancelled sleep returns at once, so the cover was asked for before the window was ready and never
    /// showed (BoothTests' empty state).
    static func start(app: AppModel, booth: BoothModel, library: LibraryModel) {
        guard !didRun, DebugFlags.string("StarhopBooth") != nil else { return }
        didRun = true
        Task { @MainActor in await run(app: app, booth: booth, library: library) }
    }

    private static func run(app: AppModel, booth: BoothModel, library: LibraryModel) async {
        guard let value = DebugFlags.string("StarhopBooth") else { return }
        // The import and the demo set arrive by observation, a moment after they commit.
        for _ in 0..<150 where library.songs.isEmpty {
            try? await Task.sleep(for: .milliseconds(40))
        }
        if DebugFlags.bool("StarhopDemoSet") {
            for _ in 0..<100 where library.setlists.isEmpty {
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
        if value.lowercased() == "empty" {
            booth.debugReplace(BoothNight())
        } else if let setlist = library.setlists.first(where: { $0.name.localizedStandardContains(value) }) {
            booth.debugReplace(.set(setlist, date: Date()))
        } else if let song = library.song(titleContaining: value) {
            booth.debugReplace(.song(song.id, at: Date()))
        }
        if DebugFlags.bool("StarhopBoothDemo"), let nowID = booth.night?.nowID {
            await addDemoLinks(from: nowID, booth: booth, library: library)
        }
        let mixes = Int(DebugFlags.string("StarhopBoothMixed") ?? "") ?? 0
        for _ in 0..<mixes {
            guard chooseFirst(booth) else { break }
            booth.mixIn()
        }
        // `after`: the demo links go out of the Now the mixes leave, so Up Next's cues sit under a running
        // position (the Live Activity's shots). YES put them out of the night's first song, above.
        if DebugFlags.string("StarhopBoothDemo")?.lowercased() == "after", let nowID = booth.night?.nowID {
            await addDemoLinks(from: nowID, booth: booth, library: library)
        }
        switch DebugFlags.string("StarhopBoothUpNext")?.lowercased() {
        case "proven":
            if let link = booth.plan.proven.first { booth.choose(link.songID, source: .proven) }
        case "predicted":
            // Could Work's first pick, Needs a trick if there is one (its line leads with the trick).
            let picks = booth.couldWork(booth.plan)
            if let pick = picks.first(where: { $0.bandColor == .trick }) ?? picks.first {
                booth.choose(pick.songID, source: .predicted)
            }
        case "yes", "1", "true":
            _ = chooseFirst(booth)
        default:
            break
        }
        if let title = DebugFlags.string("StarhopBoothRequest"), let song = library.song(titleContaining: title) {
            booth.request(song.id)
        }
        // After the launch's other flags have moved the window (a section, a pushed page): a cover asked for
        // in the same moment as a tab changes never showed (BoothTests' empty state). Asked again if not.
        try? await Task.sleep(for: .milliseconds(800))
        app.isBoothPresented = true
        for _ in 0..<3 {
            try? await Task.sleep(for: .milliseconds(1000))
            guard !booth.isShowing else { return }
            app.isBoothPresented = false
            try? await Task.sleep(for: .milliseconds(300))
            app.isBoothPresented = true
        }
    }

    /// `-StarhopBoothDemo YES`: made-up transitions out of Now, so Proven has several cards and the best has
    /// cues, a technique, bars, a played key and a note, as the gate's first shot asks. Nick's library has a
    /// link or so per song and no cues. Debug builds only, in the database the shots reset.
    private static func addDemoLinks(from nowID: String, booth: BoothModel, library: LibraryModel) async {
        guard let database = library.database else { return }
        let taken = Set(library.graph.outEdges(nowID).map(\.to)).union([nowID]).union(booth.plan.setNext.map { [$0.songID] } ?? [])
        var targets = Array(library.songs.filter { !taken.contains($0.id) && $0.effectiveKey != nil }.prefix(3))
        // `-StarhopBoothDemoSongs "<title>|<title>|<title>"` picks the three (the store screenshots'), instead.
        if let titles = DebugFlags.string("StarhopBoothDemoSongs") {
            let picked = titles.split(separator: "|").compactMap { library.song(titleContaining: String($0)) }
            if picked.count == 3 { targets = picked }
        }
        guard targets.count == 3 else { return }
        let ids = targets.map(\.id)
        let links = [
            StarhopCore.Transition(
                from: nowID, to: ids[0], rating: 4, technique: .echo, bars: 8, outAt: 192, inAt: 32,
                notes: "drop the vocal before the hook, then ride the filter out for the last eight bars",
                // `-StarhopBoothDemoPlayedKey YES`: played a semitone up, so Up Next shows the key it's played in (and a
                // trick). Without it the link is played in the song's own key, which is what a compatible mix is.
                toKey: DebugFlags.bool("StarhopBoothDemoPlayedKey")
                    ? ids.first.flatMap { library.song($0)?.effectiveKey }.map { MusicalKey(tonic: ($0.tonic + 1) % 12, mode: $0.mode) }
                    : nil,
                status: .played, starred: true
            ),
            StarhopCore.Transition(from: nowID, to: ids[1], rating: 2, outAt: 201, status: .tested),
            StarhopCore.Transition(from: nowID, to: ids[2], rating: 1, status: .idea),
        ]
        let count = library.transitions.count
        for link in links { try? database.transitions.save(link) }
        for _ in 0..<50 where library.transitions.count < count + links.count {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// The first option: In the Set, else the best proven link.
    private static func chooseFirst(_ booth: BoothModel) -> Bool {
        let plan = booth.plan
        if let next = plan.setNext {
            booth.choose(next.songID, slotID: next.item.itemID, source: .set)
        } else if let link = plan.proven.first(where: { !$0.wasPlayed }) ?? plan.proven.first {
            booth.choose(link.songID, source: .proven)
        } else {
            return false
        }
        return true
    }
}
#endif
