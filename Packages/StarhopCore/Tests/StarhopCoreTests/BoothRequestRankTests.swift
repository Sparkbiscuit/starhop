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

private func hit(_ title: String, _ artist: String, _ genres: [String]) -> CatalogCandidate {
    CatalogCandidate(appleMusicId: "\(title)|\(artist)", title: title, artist: artist, genres: genres)
}

@Suite("Booth Request ranking, Apple Music")
struct BoothRequestCatalogRankTests {
    private func titles(_ scored: [CatalogMatcher.Scored]) -> [String] { scored.map(\.candidate.title) }
    private func scored(_ candidate: CatalogCandidate, _ score: Double) -> CatalogMatcher.Scored {
        .init(candidate: candidate, score: score)
    }

    @Test("the original leads whatever is on Now, not a tribute or a remix in Now's genre")
    func brightside() {
        let found = [
            hit("Mr. Brightside (Tribute)", "Tribute Band", ["House"]),
            hit("Mr. Brightside (Remix)", "Someone", ["Dance"]),
            hit("Mr. Brightside", "The Killers", ["Rock"]),
        ]
        let ranked = CatalogMatcher.rank("mr brightside", found)
        for context in [house, IntoContext(families: [.rock]), IntoContext(families: [.classical])] {
            #expect(titles(BoothRequestRank.rerank(ranked, context: context)).first == "Mr. Brightside")
        }
    }

    @Test("two results scoring about the same swap by Now's genre")
    func nearEqual() {
        let ranked = [
            scored(hit("Opus", "Some Orchestra", ["Classical"]), 0.95),
            scored(hit("Opus", "Eric Prydz", ["Progressive House"]), 0.94),
            scored(hit("Opus Two", "Far Below", ["House"]), 0.80),
        ]
        #expect(titles(BoothRequestRank.rerank(ranked, context: house)).prefix(2).map { $0 } == ["Opus", "Opus"])
        #expect(BoothRequestRank.rerank(ranked, context: house).map(\.candidate.artist)
            == ["Eric Prydz", "Some Orchestra", "Far Below"])
    }

    @Test("a sound-alike never rises above a result that isn't one")
    func soundAlike() {
        let ranked = [
            scored(hit("Opus", "Some Orchestra", ["Classical"]), 0.95),
            scored(hit("Opus (Karaoke)", "Eric Prydz", ["House"]), 0.95),
            scored(hit("Opus", "Prydz Tribute Band", ["House"]), 0.94),
        ]
        let out = BoothRequestRank.rerank(ranked, context: house).map(\.candidate.artist)
        #expect(out.first == "Some Orchestra")
    }

    @Test("no context, or a non-match, is left where it was")
    func untouched() {
        let ranked = [
            scored(hit("A", "x", ["Classical"]), 0.9),
            scored(hit("B", "y", ["House"]), 0.9),
            scored(hit("C", "z", ["House"]), 0.3),
        ]
        #expect(BoothRequestRank.rerank(ranked, context: IntoContext(families: [])) == ranked)
        #expect(BoothRequestRank.rerank(ranked, context: house).last?.candidate.title == "C")
    }
}
