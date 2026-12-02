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
    /// `-StarhopBoothHistory <n>`: how many past nights to seed.
    private static let history = Int(DebugFlags.string("StarhopBoothHistory") ?? "") ?? 0
    /// `-StarhopBoothReplace YES`: ask the replace-night question once the night is set up.
    private static let replace = DebugFlags.bool("StarhopBoothReplace")

    static func start(app: AppModel, booth: BoothModel, library: LibraryModel) {
        guard !didRun, DebugFlags.string("StarhopBooth") != nil || history > 0 || replace else { return }
        didRun = true
        Task { @MainActor in await run(app: app, booth: booth, library: library) }
    }

    private static func run(app: AppModel, booth: BoothModel, library: LibraryModel) async {
        // The import and the demo set arrive by observation, a moment after they commit.
        for _ in 0..<150 where library.songs.isEmpty {
            try? await Task.sleep(for: .milliseconds(40))
        }
        if DebugFlags.bool("StarhopDemoSet") {
            for _ in 0..<100 where library.setlists.isEmpty {
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
        if history > 0 {
            seedHistory(history, booth: booth, library: library)
        }
        // History alone seeds and leaves Booth closed; the replace question alone starts on the first set (or
        // the first song with a key).
        guard let value = DebugFlags.string("StarhopBooth") ?? (replace ? "" : nil) else { return }
        if value.lowercased() == "empty" {
            booth.debugReplace(BoothNight())
        } else if !value.isEmpty, let setlist = library.setlists.first(where: { $0.name.localizedStandardContains(value) }) {
            booth.debugReplace(.set(setlist, date: Date()))
        } else if !value.isEmpty, let song = library.song(titleContaining: value) {
            booth.debugReplace(.song(song.id, at: Date()))
        } else if value.isEmpty {
            if let setlist = library.setlists.first {
                booth.debugReplace(.set(setlist, date: Date()))
            } else if let song = library.songs.first(where: { $0.effectiveKey != nil }) {
                booth.debugReplace(.song(song.id, at: Date()))
            }
        }
        if DebugFlags.bool("StarhopBoothDemo"), let nowID = booth.night?.nowID {
            await addDemoLinks(from: nowID, booth: booth, library: library)
        }
        let mixes = Int(DebugFlags.string("StarhopBoothMixed") ?? "") ?? 0
        for _ in 0..<mixes {
            guard chooseFirst(booth) else { break }
            booth.mixIn()
        }
        if replace {
            await askToReplace(app: app, booth: booth, library: library)
            return
        }
        // `after`: the demo links go out of the Now the mixes leave, so Up Next's cues sit under a running
        // position (the Live Activity's shots). YES put them out of the night's first song, above.
        if DebugFlags.string("StarhopBoothDemo")?.lowercased() == "after", let nowID = booth.night?.nowID {
            await addDemoLinks(from: nowID, booth: booth, library: library)
        }
        let upNext = DebugFlags.string("StarhopBoothUpNext")
        switch upNext?.lowercased() {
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
        case nil, "", "no", "0", "false":
            break
        default:
            if let title = upNext, let song = library.songs.first(where: {
                $0.title.localizedStandardCompare(title) == .orderedSame
            }) {
                let plan = booth.plan
                if let next = plan.setNext, next.songID == song.id {
                    booth.choose(song.id, slotID: next.item.itemID, source: .set)
                } else {
                    let source: BoothNight.Source = plan.proven.contains { $0.songID == song.id } ? .proven : .picked
                    booth.choose(song.id, source: source)
                }
            }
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
            guard !booth.isShowing else { break }
            app.isBoothPresented = false
            try? await Task.sleep(for: .milliseconds(300))
            app.isBoothPresented = true
        }
        // `-StarhopBoothPickAfter <seconds>`: the first option picked that long after Booth shows, so a pick can be
        // recorded frame by frame (art-gaps 17's order, for a pick).
        if let delay = Double(DebugFlags.string("StarhopBoothPickAfter") ?? ""), booth.isShowing {
            try? await Task.sleep(for: .seconds(delay))
            _ = chooseFirst(booth)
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

    /// `-StarhopBoothReplace YES`: the question Booth asks when it's started while a night is open (a set
    /// page's Booth, Start Booth Here), asked over the window with Booth closed, as it is then. The open night
    /// gets a song mixed in first if it has none, since a night with nothing mixed in is replaced without
    /// asking.
    private static func askToReplace(app: AppModel, booth: BoothModel, library: LibraryModel) async {
        if booth.night?.hasMixedIn != true, chooseFirst(booth) {
            booth.mixIn()
        }
        let played = booth.night?.playedIDs ?? []
        guard let other = library.songs.first(where: { !played.contains($0.id) && $0.effectiveKey != nil }) else { return }
        // After the launch's other flags have moved the window, as Booth's own cover waits.
        try? await Task.sleep(for: .milliseconds(800))
        booth.begin(.song(other.id), from: app)
    }

    /// `-StarhopBoothHistory <n>`: n nights ended in the last week, each on songs from the library (the demo
    /// store's in the shots), on an evening at a plausible time, 7 to 18 songs three to four and a half
    /// minutes apart, the newest last night. All within the seven days Booth keeps.
    private static func seedHistory(_ count: Int, booth: BoothModel, library: LibraryModel) {
        let songs = library.songs.filter { $0.effectiveKey != nil }
        guard songs.count >= 4 else { return }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let evenings = [(21, 40), (22, 15), (23, 5), (20, 50), (21, 20), (22, 45)]
        let lengths = [14, 9, 18, 7, 12, 10]
        var ended: [BoothStore.Ended] = []
        for night in 0..<count {
            let daysBack = count <= 6 ? night + 1 : 1 + Int(Double(night) * 5 / Double(count - 1))
            let (hour, minute) = evenings[night % evenings.count]
            guard let day = calendar.date(byAdding: .day, value: -daysBack, to: today),
                  let start = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) else { continue }
            let length = min(lengths[night % lengths.count], songs.count)
            let picked = (0..<length).map { songs[(night * 5 + $0) % songs.count] }
            var played = BoothNight.song(picked[0].id, at: start)
            var time = start
            for (index, song) in picked.dropFirst().enumerated() {
                time += 180 + Double((index * 37 + night * 23) % 90)
                played.choose(song.id, source: .proven)
                played.mixIn(at: time, in: nil)
            }
            ended.append(BoothStore.Ended(night: played, endedAt: time + 200))
        }
        booth.debugSeedHistory(ended)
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
