import Foundation
import Testing
@testable import StarhopCore

/// The Library's order and Jot's Recent over a 3,000-song library (`LargeLibrary`), with ties on purpose (the
/// same title and artist, the same moment added, the same ID twice): sorting the positions gives exactly the
/// order sorting the songs did.
@Suite("Sorting a big library: the same order as sorting the songs")
struct LargeLibraryOrderTests {
    static let songs: [Song] = {
        var songs = LargeLibrary.songs(3_000)
        let moment = Date(timeIntervalSince1970: 1_750_000_000)
        for n in stride(from: 0, to: 600, by: 5) {
            var twin = songs[n]
            twin.id = "local:twin\(n)"
            songs.append(twin)
            songs[n + 1].addedAt = moment
            songs[n + 2].addedAt = moment
            songs.append(songs[n + 3])
        }
        // In title order, as the library hands them out.
        return songs.sorted { ($0.title, $0.id) < ($1.title, $1.id) }
    }()

    static let graph = TransitionGraph(LargeLibrary.transitions(among: Array(songs.prefix(2_000)), count: 900))

    static func links(_ id: String) -> Int {
        let degree = graph.degree(of: id)
        return degree.incoming + degree.outgoing
    }

    @Test("Every field, both ways", arguments: LibraryOrder.Field.allCases)
    func everyField(_ field: LibraryOrder.Field) {
        for ascending in [true, false] {
            let order = LibraryOrder(field: field, ascending: ascending)
            let sorted = order.sorted(Self.songs, links: Self.links)
            // As it was: the keys themselves, in a stable sort.
            let expected = Self.songs
                .map { (song: $0, links: Self.links($0.id)) }
                .sorted { order.compare($0.song, $1.song, linksA: $0.links, linksB: $1.links) == .orderedAscending }
                .map(\.song)
            #expect(sorted == expected, "\(field) \(ascending ? "up" : "down")")
        }
    }

    @Test("Recent: the newest first, ties in the order given, as sorting the songs by date gave")
    func recent() {
        for count in [0, 1, 14, 200, Self.songs.count + 5] {
            let expected = Array(Self.songs.sorted { $0.addedAt > $1.addedAt }.prefix(count))
            #expect(RecentSongs.newest(Self.songs, count: count) == expected, "\(count)")
        }
    }
}
