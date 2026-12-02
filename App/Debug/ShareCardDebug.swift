#if DEBUG
import Foundation
import StarhopCore

/// `-StarhopShareCard <png path, or a file name in the app's tmp folder>` renders the same image as the
/// share sheet and quits. Use `-StarhopDemoStore YES` and one of:
/// - `-StarhopShareCardRoute "<title>|<title>|..."`: title fragments in order, as with `-StarhopSkyBannerRoute`.
/// - `-StarhopShareCardSet "<set or chain name>"`: the named demo set or chain, in its saved running order.
@MainActor
enum ShareCardDebug {
    static var isRequested: Bool { DebugFlags.string("StarhopShareCard") != nil }

    static func run(library: LibraryModel) async {
        guard let output = DebugFlags.string("StarhopShareCard") else { return }
        guard DebugFlags.isDemoStore, let card = card(in: library) else {
            NSLog("StarhopShareCard: use the demo store and name a route or set with at least two songs")
            exit(1)
        }
        let notation = (try? library.database?.settings.settings().keyNotation) ?? .camelot
        let start = ContinuousClock.now
        guard let image = await ShareCardImage.render(card, in: library, notation: notation, locale: .current) else {
            NSLog("StarhopShareCard: nothing rendered")
            exit(1)
        }
        let elapsed = ContinuousClock.now - start
        let url = output.hasPrefix("/")
            ? URL(fileURLWithPath: output)
            : FileManager.default.temporaryDirectory.appending(path: output, directoryHint: .notDirectory)
        do {
            try image.png.write(to: url, options: .atomic)
            NSLog("StarhopShareCard: wrote %@ (%dx%d), image ready in %@", url.path, image.image.width, image.image.height, String(describing: elapsed))
            exit(0)
        } catch {
            NSLog("StarhopShareCard: could not write %@: %@", url.path, error.localizedDescription)
            exit(1)
        }
    }

    private static func card(in library: LibraryModel) -> ShareCard? {
        switch (DebugFlags.string("StarhopShareCardRoute"), DebugFlags.string("StarhopShareCardSet")) {
        case let (route?, nil):
            let titles = Dictionary(library.songs.map { ($0.id, $0.display.title) }, uniquingKeysWith: { first, _ in first })
            let ids = titles.keys.sorted()
            let parts: [Substring] = route.split(separator: "|")
            let stops = parts.compactMap { part in
                let id = NetworkModel.songID(matching: String(part), sortedIDs: ids, titles: titles)
                return id.flatMap { library.song($0) }
            }
            return ShareCard(path: stops)
        case let (nil, name?):
            // The set observation can arrive after the song observation that the demo import waits for.
            let sets = (try? library.database?.setlists.all()) ?? library.setlists
            guard let set = sets.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return nil }
            return ShareCard(setlist: set, songs: set.items.compactMap { library.song($0.songID) })
        default:
            return nil
        }
    }
}
#endif
