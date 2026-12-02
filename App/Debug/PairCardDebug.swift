#if DEBUG
import Foundation
import StarhopCore

/// `-StarhopPairCard <png path, or a file name in the app's tmp folder>` renders the pair card the share sheet
/// sends and quits. Use `-StarhopDemoStore YES` and `-StarhopPairCardSongs "<title>|<title>"`: title fragments,
/// the first song then the second, as with `-StarhopShareCardRoute`. A saved transition between them gives
/// its card (Proven once it's been tried); otherwise the mix check's, as the Song page's Try Next row says it.
@MainActor
enum PairCardDebug {
    static var isRequested: Bool { DebugFlags.string("StarhopPairCard") != nil }

    static func run(library: LibraryModel) async {
        guard let output = DebugFlags.string("StarhopPairCard") else { return }
        let songs = DebugFlags.string("StarhopPairCardSongs").map { CardDebug.songs($0, in: library) } ?? []
        guard DebugFlags.isDemoStore, songs.count == 2,
              let card = PairCard.make(from: songs[0], to: songs[1], in: library) else {
            NSLog("StarhopPairCard: use the demo store and name two songs the mix check has words for")
            exit(1)
        }
        NSLog("StarhopPairCard: %@ / %@ / %@", card.title, card.word, card.reason)
        let start = ContinuousClock.now
        let image = await PairCardImage.render(card, in: library, locale: .current)
        CardDebug.write(image.map { RenderedCard(image: $0.image, png: $0.png) }, to: output, flag: "StarhopPairCard", since: start)
    }
}
#endif
