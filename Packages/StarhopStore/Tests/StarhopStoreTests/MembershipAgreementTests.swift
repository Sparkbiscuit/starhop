import Foundation
import StarhopCore
import Testing
@testable import StarhopStore

private func date(_ seconds: Double) -> Date {
    StoreFixture.date(seconds)
}

/// The "In library" mark (`LibraryMembership`, Core) and the import that follows it (`LibrarySongIndex`) must
/// give the same answer for a catalog song: the library song it merges into, or none.
@Suite("The In library mark and the import agree")
struct MembershipAgreementTests {
    func agree(_ library: [Song], _ candidates: [CatalogCandidate], sourceLocation: SourceLocation = #_sourceLocation) {
        let membership = LibraryMembership(songs: library)
        let index = LibrarySongIndex(library, aliases: SongAliasMap([]))
        for candidate in candidates {
            let marked = membership.song(for: candidate)?.id
            let imported = index.match(Song(candidate: candidate, at: date(1))).map(\.id)
            #expect(marked == imported, "\(candidate.title) by \(candidate.artist)", sourceLocation: sourceLocation)
        }
    }

    @Test("Two live songs with one loose title and artist: neither is a guess, for the mark or the import")
    func sharedName() {
        let library = [
            Song(id: "local:a", title: "Ritual", artist: "Tiësto", addedAt: date(0)),
            Song(id: "local:b", title: "RITUAL", artist: "Tiesto", addedAt: date(0)),
            Song(id: "local:c", title: "Saving Up", artist: "Dom Dolla", addedAt: date(0)),
        ]
        let ritual = CatalogCandidate(appleMusicId: "1", title: "Ritual", artist: "Tiësto")
        #expect(LibraryMembership(songs: library).song(for: ritual) == nil)
        agree(library, [ritual, CatalogCandidate(appleMusicId: "2", title: "Saving Up!", artist: "Dom Dolla")])
    }

    @Test("Punctuation and case meet the same way in every script")
    func punctuation() {
        let library = [
            Song(id: "local:kino", title: "Группа крови", artist: "Кино", addedAt: date(0)),
            Song(id: "local:utada", title: "First Love", artist: "宇多田ヒカル", addedAt: date(0)),
            Song(id: "local:ae", title: "Ærger & Glück", artist: "Ærø", addedAt: date(0)),
            Song(id: "local:dj", title: "Don't Stop Me Now!", artist: "Queen", addedAt: date(0)),
        ]
        let candidates = [
            CatalogCandidate(appleMusicId: "10", title: "ГРУППА КРОВИ!", artist: "Кино."),
            CatalogCandidate(appleMusicId: "11", title: "First Love.", artist: "宇多田ヒカル!"),
            CatalogCandidate(appleMusicId: "12", title: "ÆRGER AND GLUCK", artist: "Ærø"),
            CatalogCandidate(appleMusicId: "13", title: "Dont Stop Me Now", artist: "QUEEN"),
        ]
        #expect(candidates.allSatisfy { LibraryMembership(songs: library).song(for: $0) != nil })
        agree(library, candidates)
    }

    @Test("IDs first, the same song for both when two share one, and a deleted song is in neither")
    func ids() {
        var deleted = Song(id: "am:7", title: "Gone", artist: "X", appleMusicId: "7", addedAt: date(0))
        deleted.deletedAt = date(1)
        let library = [
            Song(id: "isrc:b", title: "Twin", artist: "X", isrc: "USX9P2400001", addedAt: date(0)),
            Song(id: "isrc:a", title: "Twin (copy)", artist: "X", isrc: "USX9P2400001", addedAt: date(0)),
            Song(id: "am:5", title: "Five", artist: "X", appleMusicId: "5", addedAt: date(0)),
            deleted,
        ]
        let candidates = [
            CatalogCandidate(appleMusicId: "5", title: "Renamed", artist: "Y"),
            CatalogCandidate(appleMusicId: "6", title: "Twin", artist: "X", isrc: "usx9p2400001"),
            CatalogCandidate(appleMusicId: "8", title: "Five", artist: "X", isrc: "GBAAA0000001"),
        ]
        agree(library, candidates)
        #expect(LibraryMembership(songs: library).song(for: CatalogCandidate(appleMusicId: "7", title: "Gone", artist: "X")) == nil)
    }
}
