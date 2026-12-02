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
        let image = await ShareCardImage.render(card, in: library, notation: notation, locale: .current)
        CardDebug.write(image.map { RenderedCard(image: $0.image, png: $0.png) }, to: output, flag: "StarhopShareCard", since: start)
    }

    private static func card(in library: LibraryModel) -> ShareCard? {
        switch (DebugFlags.string("StarhopShareCardRoute"), DebugFlags.string("StarhopShareCardSet")) {
        case let (route?, nil):
            return ShareCard(path: CardDebug.songs(route, in: library))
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

/// What the card flags share (`ShareCardDebug`, `PairCardDebug`).
@MainActor
enum CardDebug {
    /// The songs `fragments` names, "<title>|<title>|...", in order, as with `-StarhopSkyBannerRoute`.
    static func songs(_ fragments: String, in library: LibraryModel) -> [Song] {
        let titles = Dictionary(library.songs.map { ($0.id, $0.display.title) }, uniquingKeysWith: { first, _ in first })
        let ids = titles.keys.sorted()
        let parts: [Substring] = fragments.split(separator: "|")
        return parts.compactMap { part in
            let id = NetworkModel.songID(matching: String(part), sortedIDs: ids, titles: titles)
            return id.flatMap { library.song($0) }
        }
    }

    /// Writes the card to `output` (a path, or a file name in the app's tmp folder) and quits, as SkyBanner does.
    static func write(_ card: RenderedCard?, to output: String, flag: String, since start: ContinuousClock.Instant) -> Never {
        guard let card else {
            NSLog("%@: nothing rendered", flag)
            exit(1)
        }
        let elapsed = ContinuousClock.now - start
        let url = output.hasPrefix("/")
            ? URL(fileURLWithPath: output)
            : FileManager.default.temporaryDirectory.appending(path: output, directoryHint: .notDirectory)
        do {
            try card.png.write(to: url, options: .atomic)
            NSLog("%@: wrote %@ (%dx%d), image ready in %@", flag, url.path, card.image.width, card.image.height, String(describing: elapsed))
            exit(0)
        } catch {
            NSLog("%@: could not write %@: %@", flag, url.path, error.localizedDescription)
            exit(1)
        }
    }
}
#endif
