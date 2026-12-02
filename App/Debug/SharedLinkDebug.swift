#if DEBUG
import Foundation
import StarhopCore

/// `-StarhopOpenShare <link or name>` opens the shared sheet once the library is in, as a tapped share link
/// does (`AppModel.open`; docs/design/share-links.md). A whole `https://christoforakis.com/starhop/s#v1...` link
/// opens as it is. A name makes one from the library (the demo store's Friday at Kiln, else the first set, else
/// the first songs), and then no catalog is asked: a made-up song with an Apple Music ID is found as the link
/// has it (New), one without isn't (Not in Apple Music), so the sheet's three states show with no network.
/// - `set`: the set as its share card sends it, rendered, so the stars sit where the card puts them. Every song
///   is in the library. With `-StarhopPro free` and a set already there, Add goes through the plans sheet
///   ("Make your second set."), with Continue Free.
///
/// `-StarhopOpenShareAdd YES` taps Add once, after the songs have matched: `-StarhopOpenShare set -StarhopPro free
/// -StarhopOpenShareAdd YES` lands on that plans sheet.
/// - `path`: the set's first four songs as Find a Path's card sends them.
/// - `mix`: up to four library songs, two New and two Not in Apple Music, in turn: "Late at Harbour".
/// - `new`: eight songs, all New.
/// - `long`: 120 songs, so the link carries the first 100 and says 20 more.
/// - `broken`: a link cut short. `newer`: a `v2.` link.
@MainActor
enum SharedLinkDebug {
    /// A name made the link: the shared sheet asks no catalog (`ReceivedShareModel.match`).
    static private(set) var isMadeUp = false
    /// `-StarhopOpenShareAdd`'s one tap has been taken.
    private static var didTapAdd = false

    /// `-StarhopOpenShareAdd YES`, and its tap not taken yet.
    static var wantsAddTap: Bool {
        !didTapAdd && DebugFlags.bool("StarhopOpenShareAdd")
    }

    /// Takes the one tap: true the first time `wantsAddTap` holds, never again this launch.
    static func takeAddTap() -> Bool {
        guard wantsAddTap else { return false }
        didTapAdd = true
        return true
    }

    static func url(for value: String, library: LibraryModel) async -> URL? {
        if value.lowercased().hasPrefix("http") { return URL(string: value) }
        let base = "https://\(SharedLink.host)\(SharedLink.path)#"
        switch value.lowercased() {
        case "broken":
            let whole = SharedLink.fragment(for: SharedSelection.running(kind: .set, name: "Cut short", songs: madeUp(4, ids: true)))
            return URL(string: base + whole.prefix(whole.count / 2))
        case "newer":
            return URL(string: base + "v2.AAAA")
        default:
            break
        }
        isMadeUp = true
        let sets = (try? library.database?.setlists.all()) ?? library.setlists
        let set = sets.first { $0.name.localizedCaseInsensitiveContains("Friday at Kiln") } ?? sets.first
        let setSongs = set?.items.compactMap { library.song($0.songID) } ?? []
        let songs = setSongs.isEmpty ? Array(library.songs.sorted { $0.title < $1.title }.prefix(12)) : setSongs
        switch value.lowercased() {
        case "set":
            let card = set.flatMap { ShareCard(setlist: $0, songs: songs) }
            guard let card else { return nil }
            return await rendered(card, library: library)
        case "path":
            guard let card = ShareCard(path: Array(songs.prefix(4))) else { return nil }
            return await rendered(card, library: library)
        case "mix":
            let mine = songs.prefix(4).map { $0.shared() }
            let found = madeUp(2, ids: true)
            let missing = Array(madeUp(4, ids: false).suffix(2))
            var mixed: [SharedSelection.Song] = []
            for (index, song) in [found[0], missing[0], found[1], missing[1]].enumerated() {
                if index < mine.count { mixed.append(mine[index]) }
                mixed.append(song)
            }
            mixed += mine.dropFirst(4)
            return link(SharedSelection.running(kind: .set, name: "Late at Harbour", songs: mixed) { from, _ in from == 0 ? .blend : nil })
        case "new":
            return link(SharedSelection.running(kind: .set, name: "Saturday Roof", songs: madeUp(8, ids: true)))
        case "long":
            let songs = library.songs.map { $0.shared() } + madeUp(max(0, 120 - library.songs.count), ids: true)
            return link(SharedSelection.running(kind: .set, name: "All Night Long", songs: songs))
        default:
            NSLog("StarhopOpenShare: unknown name %@", value)
            return nil
        }
    }

    /// The card's own link, from its render; laid out from its songs if the render fails.
    private static func rendered(_ card: ShareCard, library: LibraryModel) async -> URL {
        let image = await ShareCardImage.render(card, in: library, notation: .camelot, locale: .current)
        return image?.link ?? card.link(in: library)
    }

    private static func link(_ selection: SharedSelection) -> URL {
        SharedLink.url(for: selection.placed())
    }

    /// Made-up songs nobody has, with made-up Apple Music IDs when `ids`.
    private static func madeUp(_ count: Int, ids: Bool) -> [SharedSelection.Song] {
        // No word in common with the demo or made-up libraries, so none of them matches a song there.
        let titles = [
            "Quillon Bay", "Juniper Arcade", "Halcyon Kettle", "Umber Sleet", "Wexford Fizz", "Yarrow Gate",
            "Brindle Quay", "Saffron Wicket", "Thistle Dynamo", "Okra Parade", "Fennel Comet", "Kestrel Yard",
        ]
        let artists = ["Mirela Voss", "Plover Ensemble", "Odile Brenner", "Quorra Lynd", "Basalt Ferns", "Tamsin Okoro"]
        return (0..<count).map { index in
            let round = index / titles.count
            return SharedSelection.Song(
                title: titles[index % titles.count] + (round > 0 ? " \(round + 1)" : ""),
                artist: artists[index % artists.count],
                key: CamelotKey(number: (index * 5) % 12 + 1, letter: index % 3 == 0 ? .b : .a),
                bpm: 118 + Double((index * 3) % 12),
                appleMusicID: ids ? String(1_790_000_001 + index) : nil
            )
        }
    }
}
#endif
