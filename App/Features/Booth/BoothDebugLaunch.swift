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

    static func run(app: AppModel, booth: BoothModel, library: LibraryModel) async {
        guard !didRun, let value = DebugFlags.string("StarhopBooth") else { return }
        didRun = true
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
        let mixes = Int(DebugFlags.string("StarhopBoothMixed") ?? "") ?? 0
        for _ in 0..<mixes {
            guard chooseFirst(booth) else { break }
            booth.mixIn()
        }
        if DebugFlags.bool("StarhopBoothUpNext") { _ = chooseFirst(booth) }
        if let title = DebugFlags.string("StarhopBoothRequest"), let song = library.song(titleContaining: title) {
            booth.request(song.id)
        }
        app.isBoothPresented = true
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
