import Foundation
import Testing
@testable import StarhopCore

/// A stand-in catalog: invented results, in the order a search might give them.
private func result(_ title: String, _ artist: String, _ genres: [String]) -> CatalogCandidate {
    CatalogCandidate(appleMusicId: "\(title)|\(artist)", title: title, artist: artist, genres: genres)
}

private func song(_ title: String, genres: [String] = [], tags: [String] = []) -> Song {
    Song(id: "id-\(title)", title: title, artist: "Someone", genres: genres, tags: tags)
}

@Suite("Genre families")
struct GenreFamilyTests {
    @Test("Apple's genre names land in their broad family")
    func names() {
        #expect(GenreFamily.families(of: "Progressive House") == [.dance])
        #expect(GenreFamily.families(of: "Dance") == [.dance])
        #expect(GenreFamily.families(of: "Drum & Bass") == [.dance])
        #expect(GenreFamily.families(of: "Drum'n'Bass") == [.dance])
        #expect(GenreFamily.families(of: "Hip-Hop/Rap") == [.hipHop])
        #expect(GenreFamily.families(of: "R&B/Soul") == [.hipHop])
        #expect(GenreFamily.families(of: "Deutschrap") == [.hipHop])
        #expect(GenreFamily.families(of: "Classical") == [.classical])
        #expect(GenreFamily.families(of: "Romantic Era") == [.classical])
        #expect(GenreFamily.families(of: "Reggaetón") == [.latin])
        #expect(GenreFamily.families(of: "Dancehall") == [.reggae], "dancehall is not dance")
        #expect(GenreFamily.families(of: "Singer/Songwriter") == [.country])
    }

    @Test("A name can be in two families, and one the table doesn't know is in none")
    func twoAndNone() {
        #expect(GenreFamily.families(of: "Pop/Rock") == [.pop, .rock])
        #expect(GenreFamily.families(of: "Dance Pop") == [.dance, .pop])
        #expect(GenreFamily.families(of: "Comedy").isEmpty)
        #expect(GenreFamily.families(of: "Children's Music").isEmpty)
        #expect(GenreFamily.families(of: "").isEmpty)
    }

    @Test("The From song's genres and tags say its families; with none, its linked songs' do")
    func context() {
        #expect(IntoContext(from: song("Opus", genres: ["Progressive House", "Electronic"])).families == [.dance])
        #expect(IntoContext(from: song("Ritual", tags: ["German party rap"])).families == [.hipHop])
        let bare = song("Typed")
        #expect(IntoContext(from: bare).isEmpty)
        #expect(IntoContext(from: bare, linked: [song("Linked", genres: ["Techno"])]).families == [.dance])
        // Its own genres win over the links'.
        #expect(IntoContext(from: song("Pop", genres: ["Pop"]), linked: [song("Linked", genres: ["Techno"])]).families == [.pop])
    }
}

@Suite("Into's Apple Music results, ranked by the From song")
struct IntoRankingTests {
    /// Typing "Opus" while mixing out of a progressive house track: four classical Opuses, then the dance one.
    let opus = [
        result("Opus 23", "Dave Grusin Orchestra", ["Classical"]),
        result("Opus", "The Chamber Players", ["Classical"]),
        result("Opus 1", "Mark Isham", ["Classical", "Soundtrack"]),
        result("Opus No. 4", "String Quartet Nine", ["Classical"]),
        result("Opus", "Eric Prydz", ["Progressive House", "Dance"]),
    ]

    @Test("From a progressive house track, the dance Opus comes first")
    func opusFromHouse() {
        let context = IntoContext(from: song("Pjanoo", genres: ["Progressive House", "Dance"]))
        let ranked = CatalogMatcher.rank("Opus", opus, context: context)
        #expect(ranked[0].candidate.artist == "Eric Prydz")
        // The rest keep the matcher's order among themselves: the exact title first.
        #expect(ranked[1].candidate.artist == "The Chamber Players")
    }

    @Test("From a classical piece, the classical exact title stays first")
    func opusFromClassical() {
        let context = IntoContext(from: song("Clair de Lune", genres: ["Classical"]))
        let ranked = CatalogMatcher.rank("Opus", opus, context: context)
        #expect(ranked[0].candidate.artist == "The Chamber Players")
        #expect(ranked.last?.candidate.artist == "Eric Prydz")
    }

    @Test("With no context, the order is the matcher's alone")
    func noContext() {
        let plain = CatalogMatcher.rank("Opus", opus).map(\.candidate)
        let empty = CatalogMatcher.rank("Opus", opus, context: IntoContext(families: [])).map(\.candidate)
        #expect(plain == empty)
        #expect(plain[0].artist == "The Chamber Players")
    }

    @Test("An exact title wins within the family")
    func exactWinsWithinFamily() {
        let results = [
            result("Levels (Remix)", "Someone Else", ["Dance"]),
            result("Levels Of Love", "A Band", ["Rock"]),
            result("Levels", "Avicii", ["Dance"]),
        ]
        let context = IntoContext(from: song("Seek Bromance", genres: ["Dance"]))
        let ranked = CatalogMatcher.rank("Levels", results, context: context).map(\.candidate.title)
        #expect(ranked == ["Levels", "Levels (Remix)", "Levels Of Love"])
    }

    @Test("A result whose genre says nothing sits between the family and the rest")
    func unknownInTheMiddle() {
        let results = [
            result("Halo", "Choir of Somewhere", ["Classical"]),
            result("Halo", "Unknown Act", []),
            result("Halo", "Club Act", ["House"]),
        ]
        let context = IntoContext(from: song("Show Me Love", genres: ["House"]))
        let ranked = CatalogMatcher.rank("Halo", results, context: context).map(\.candidate.artist)
        #expect(ranked == ["Club Act", "Unknown Act", "Choir of Somewhere"])
    }

    @Test("The family never lifts a song that doesn't match what was typed")
    func familyNeverLiftsANonMatch() {
        let results = [
            result("Wasted", "Juice WRLD", ["Hip-Hop/Rap"]),
            result("Something Else Entirely", "DJ Nobody", ["Techno"]),
        ]
        let context = IntoContext(from: song("Reload", genres: ["Techno"]))
        let ranked = CatalogMatcher.rank("Wasted", results, context: context)
        #expect(ranked[0].candidate.title == "Wasted")
        #expect(ranked[1].score < 0.5)
    }

    @Test("Repeats are still dropped")
    func repeatsDropped() {
        let results = [
            result("Opus", "Eric Prydz", ["Dance"]),
            result("Opus", "Eric Prydz", ["Dance"]),
            result("Opus", "The Chamber Players", ["Classical"]),
        ]
        let context = IntoContext(families: [.dance])
        #expect(CatalogMatcher.rank("Opus", results, context: context).count == 2)
    }
}
