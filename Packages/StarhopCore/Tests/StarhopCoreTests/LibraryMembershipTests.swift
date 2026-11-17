import Foundation
import Testing
@testable import StarhopCore

@Suite("Library membership")
struct LibraryMembershipTests {
    private func song(_ title: String, _ artist: String, id: String? = nil, apple: String? = nil, isrc: String? = nil, deleted: Bool = false) -> Song {
        Song(
            id: id ?? SongID.preferred(appleMusicId: apple, isrc: isrc, fileFingerprint: nil), title: title, artist: artist,
            isrc: isrc, appleMusicId: apple, deletedAt: deleted ? Date() : nil
        )
    }

    private func candidate(_ title: String, _ artist: String, apple: String = "", isrc: String? = nil) -> CatalogCandidate {
        CatalogCandidate(appleMusicId: apple, title: title, artist: artist, isrc: isrc)
    }

    @Test("The same Apple Music ID is the same song, whatever its name")
    func appleID() {
        let membership = LibraryMembership(songs: [song("Wasted", "Tiësto", apple: "1")])
        #expect(membership.contains(candidate("Wasted (Radio Edit)", "Tiesto", apple: "1")))
        #expect(membership.song(for: candidate("x", "y", apple: "1"))?.title == "Wasted")
    }

    @Test("The same ISRC is the same song")
    func isrc() {
        let membership = LibraryMembership(songs: [song("Ritual", "Tiësto", apple: "10", isrc: "NLZ541900123")])
        #expect(membership.contains(candidate("Ritual", "Tiësto", apple: "11", isrc: "nl-z54-19-00123")))
    }

    @Test("The same title and artist is the same song when no ID says otherwise")
    func name() {
        let membership = LibraryMembership(songs: [song("Wasted", "Tiësto", apple: "1"), song("Brand new chanel$", "Slayyyter", id: "local:x")])
        #expect(membership.contains(candidate("WASTED", "tiesto")))
        #expect(membership.contains(candidate("Brand New Chanel", "slayyyter", apple: "5")))
        // A different catalog song with the same name is another recording.
        #expect(!membership.contains(candidate("Wasted", "Tiësto", apple: "2")))
        #expect(!membership.contains(candidate("Wasted", "Juice WRLD")))
    }

    @Test("A song the user deleted isn't a member")
    func deleted() {
        let membership = LibraryMembership(songs: [song("Wasted", "Tiësto", apple: "1", deleted: true)])
        #expect(!membership.contains(candidate("Wasted", "Tiësto", apple: "1")))
    }

    @Test("A candidate with nothing to go by isn't a member")
    func nothing() {
        let membership = LibraryMembership(songs: [song("Wasted", "Tiësto", apple: "1")])
        #expect(!membership.contains(candidate("", "")))
        #expect(!LibraryMembership(songs: []).contains(candidate("Wasted", "Tiësto", apple: "1")))
    }
}
