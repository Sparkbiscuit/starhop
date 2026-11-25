import Foundation
import Testing
@testable import StarhopCore

private func song(_ title: String, _ artist: String, genres: [String] = []) -> Song {
    Song(id: "\(title)|\(artist)", title: title, artist: artist, genres: genres)
}

private let house = IntoContext(families: [.dance])

@Suite("Booth Request ranking")
struct BoothRequestRankTests {
    private func ids(_ songs: [Song]) -> [String] { songs.map(\.id) }

    @Test("typing Opus on a house Now puts the house Opus above a classical one")
    func opus() {
        let library = [
            song("Opus", "Some Orchestra", genres: ["Classical"]),
            song("Opus", "Eric Prydz", genres: ["Progressive House"]),
        ]
        let found = GoToSongSearch.results(library, query: "Opus")
        #expect(ids(found).first == "Opus|Some Orchestra")
        let ranked = BoothRequestRank.rerank(found, query: "Opus", context: house)
        #expect(ids(ranked) == ["Opus|Eric Prydz", "Opus|Some Orchestra"])
    }

    @Test("an exact title leads whatever its genre")
    func exactTitleFirst() {
        let library = [
            song("Opus Magnum", "A", genres: ["House"]),
            song("Opus", "B", genres: ["Classical"]),
        ]
        let ranked = BoothRequestRank.rerank(GoToSongSearch.results(library, query: "Opus"), query: "Opus", context: house)
        #expect(ids(ranked) == ["Opus|B", "Opus Magnum|A"])
    }

    @Test("with no Now, or a Now with no genre, the order is the search's")
    func noContext() {
        let library = [
            song("Opus", "Some Orchestra", genres: ["Classical"]),
            song("Opus", "Eric Prydz", genres: ["Progressive House"]),
        ]
        let found = GoToSongSearch.results(library, query: "Opus")
        #expect(BoothRequestRank.rerank(found, query: "Opus", context: IntoContext(families: [])) == found)
        #expect(BoothRequestRank.rerank(found, query: "Opus", context: IntoContext(from: song("Now", "X"))) == found)
    }

    @Test("a song with no known genre sorts between Now's family and the others, not last")
    func unknownIsNeutral() {
        let library = [
            song("Opus", "Other", genres: ["Classical"]),
            song("Opus", "Unknown"),
            song("Opus", "Same", genres: ["House"]),
        ]
        let ranked = BoothRequestRank.rerank(GoToSongSearch.results(library, query: "Opus"), query: "Opus", context: house)
        #expect(ids(ranked) == ["Opus|Same", "Opus|Unknown", "Opus|Other"])
    }

    @Test("a key or a tempo typed leaves the order alone")
    func keyAndTempo() {
        let library = [song("A", "X", genres: ["Classical"]), song("B", "Y", genres: ["House"])]
        #expect(BoothRequestRank.rerank(library, query: "124", context: house) == library)
        #expect(BoothRequestRank.rerank(library, query: "8A", context: house) == library)
    }
}
