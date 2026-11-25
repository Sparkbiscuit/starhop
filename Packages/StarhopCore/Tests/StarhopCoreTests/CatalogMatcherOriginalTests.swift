import Foundation
import Testing
@testable import StarhopCore

/// An Apple Music match picked a well-known song's cover over the original, and most rows of an import said
/// "Check this one" on exact title and artist matches (art director's walk, 2026-11-24). Invented names.
@Suite("Catalog matching: the original, its releases, and sound-alikes")
struct CatalogMatcherOriginalTests {
    private func catalog(_ title: String, _ artist: String, id: String, durationMs: Int? = nil) -> CatalogCandidate {
        CatalogCandidate(appleMusicId: id, title: title, artist: artist, durationMs: durationMs)
    }

    private func hints(_ title: String, _ artist: String) -> CatalogMatcher.Hints {
        .init(title: title, artist: artist)
    }

    @Test("An exact title and artist match ranks first and isn't asked to be checked, though the catalog lists it more than once")
    func exactMatchWithOtherReleases() {
        let ranked = CatalogMatcher.rank("Lantern Road Mira Vale", [
            catalog("Lantern Road (Karaoke Version)", "Sunfly Karaoke Stars", id: "1"),
            catalog("Lantern Road", "Mira Vale", id: "single", durationMs: 214_000),
            catalog("Lantern Road", "Odd Harbour", id: "cover"),
            catalog("Lantern Road", "Mira Vale", id: "album", durationMs: 219_000),
            catalog("Lantern Road (Extended Mix)", "Mira Vale", id: "extended", durationMs: 301_000),
            catalog("Lantern Road", "Mira Vale", id: "deluxe", durationMs: 224_000),
        ], hints: hints("Lantern Road", "Mira Vale"))
        #expect(ranked[0].candidate.artist == "Mira Vale")
        #expect(ranked[0].candidate.title == "Lantern Road")
        #expect(CatalogMatcher.confidence(of: ranked) == .exact)
    }

    @Test("Without the artist hint, a note that names the artist is just as sure")
    func exactFromTheNoteAlone() {
        let ranked = CatalogMatcher.rank("lantern road mira vale", [
            catalog("Lantern Road", "Mira Vale", id: "single", durationMs: 214_000),
            catalog("Lantern Road", "Mira Vale", id: "album", durationMs: 219_000),
            catalog("Lantern Road", "Odd Harbour", id: "cover"),
        ])
        #expect(ranked[0].candidate.artist == "Mira Vale")
        #expect(CatalogMatcher.confidence(of: ranked) == .exact)
    }

    @Test("A different song by another artist still makes the match one to check")
    func aRivalStillMakesItCheck() {
        let ranked = CatalogMatcher.rank("paper comets", [
            catalog("Paper Comets", "Odd Harbour", id: "single", durationMs: 198_000),
            catalog("Paper Comets", "Odd Harbour", id: "album", durationMs: 203_000),
            catalog("Paper Comets", "Juno Park", id: "other"),
        ])
        #expect(CatalogMatcher.confidence(of: ranked) == .check)
    }

    @Test("The original beats a cover that the catalog lists first, when the file names the artist")
    func originalOverCover() {
        let ranked = CatalogMatcher.rank("Paper Comets Odd Harbour", [
            catalog("Paper Comets", "Juno Park", id: "cover"),
            catalog("Paper Comets", "Odd Harbour", id: "original"),
        ], hints: hints("Paper Comets", "Odd Harbour"))
        #expect(ranked[0].candidate.appleMusicId == "original")
        #expect(CatalogMatcher.confidence(of: ranked) == .exact)
    }

    @Test("A karaoke, tribute or lullaby act loses to the original even when it keeps the title and comes first")
    func soundAlikeActs() {
        for act in ["Sunfly Karaoke Stars", "Piano Tribute Players", "Lullaby Renditions", "Karaoke Hits Band", "Rockabye Lullabies"] {
            let ranked = CatalogMatcher.rank("paper comets", [
                catalog("Paper Comets", act, id: "alike"),
                catalog("Paper Comets", "Odd Harbour", id: "original"),
            ])
            #expect(ranked[0].candidate.appleMusicId == "original", "\(act)")
        }
        // A note that asks for one gets it: the words cost nothing then.
        let wanted = CatalogMatcher.score("paper comets karaoke", catalog("Paper Comets", "Sunfly Karaoke Stars", id: "alike"))
        let other = CatalogMatcher.score("paper comets karaoke", catalog("Paper Comets", "Odd Harbour", id: "original"))
        #expect(wanted > other)
    }

    @Test("A name that merely contains a sound-alike word's letters isn't one")
    func partialWords() {
        let plain = CatalogMatcher.score("paper comets", catalog("Paper Comets", "Odd Harbour", id: "a"))
        let lookalike = CatalogMatcher.score("paper comets", catalog("Paper Comets", "Tributary Falls", id: "b"))
        #expect(plain == lookalike)
    }

    @Test("Original Mix and Original Version name the song as released: the mix and version in them cost nothing")
    func originalMix() {
        let query = "lantern road mira vale"
        let plain = CatalogMatcher.score(query, catalog("Lantern Road", "Mira Vale", id: "a"))
        #expect(CatalogMatcher.score(query, catalog("Lantern Road (Original Mix)", "Mira Vale", id: "b")) == plain)
        #expect(CatalogMatcher.score(query, catalog("Lantern Road (Original Version)", "Mira Vale", id: "c")) == plain)
        // Another mix still costs 0.18, and so does an edit.
        #expect(abs(CatalogMatcher.score(query, catalog("Lantern Road (Club Mix)", "Mira Vale", id: "d")) - (plain - 0.18)) < 1e-9)
        #expect(abs(CatalogMatcher.score(query, catalog("Lantern Road (Original Edit)", "Mira Vale", id: "e")) - (plain - 0.18)) < 1e-9)
    }

    @Test("Releases of one song are one song: same title and artist, or one artist among another's credit")
    func sameSong() {
        func song(_ title: String, _ artist: String) -> CatalogCandidate {
            CatalogCandidate(appleMusicId: title + artist, title: title, artist: artist)
        }
        #expect(CatalogMatcher.isSameSong(song("Lantern Road", "Mira Vale"), song("Lantern Road", "mira vale")))
        #expect(CatalogMatcher.isSameSong(song("Lantern Road", "Mira Vale"), song("Lantern Road (Extended Mix)", "Mira Vale")))
        #expect(CatalogMatcher.isSameSong(song("Lantern Road", "Mira Vale"), song("Lantern Road - Radio Edit", "Mira Vale, Odd Harbour")))
        #expect(!CatalogMatcher.isSameSong(song("Lantern Road", "Mira Vale"), song("Lantern Road", "Odd Harbour")))
        #expect(!CatalogMatcher.isSameSong(song("Lantern Road", "Mira Vale"), song("Paper Comets", "Mira Vale")))
    }
}
