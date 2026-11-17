import Foundation
import Testing
@testable import StarhopCore

/// The web's `c(title, artist)` test helper.
private func candidate(_ title: String, _ artist: String, id: String? = nil, durationMs: Int? = nil) -> CatalogCandidate {
    CatalogCandidate(appleMusicId: id ?? title + artist, title: title, artist: artist, durationMs: durationMs)
}

/// match.test.ts, case for case.
@Suite("Catalog matching: the web's cases")
struct CatalogMatcherWebTests {
    @Test("Prefers the original over a remix, even deep in an artist list")
    func prefersOriginalOverRemix() {
        var list = [candidate("brand new chanel$ (Ray Volpe Remix) [Mixed]", "Slayyyter")]
        list += (0..<30).map { candidate("Song \($0)", "Slayyyter") }
        list.append(candidate("brand new chanel$", "Slayyyter"))
        let ranked = CatalogMatcher.rank("Brand new Chanel slayyyter", list)
        #expect(ranked[0].candidate.title == "brand new chanel$")
    }

    @Test("Flags one-word titles shared by several songs")
    func flagsOneWordTitles() {
        let ranked = CatalogMatcher.rank("3am", [
            candidate("3am", "Łaszewo"), candidate("3am", "carobae"), candidate("3 am", "Matchbox Twenty"),
        ])
        #expect(CatalogMatcher.confidence(of: ranked) == .check)
    }

    @Test("Is sure about a clear match")
    func sureAboutClearMatch() {
        let ranked = CatalogMatcher.rank("Wasted tiesto", [
            candidate("Wasted (feat. Matthew Koma)", "Tiësto"),
            candidate("Wasted (feat. Matthew Koma) [R3hab Remix]", "Tiësto"),
            candidate("Wasted", "Juice WRLD"),
        ])
        #expect(ranked[0].candidate.title == "Wasted (feat. Matthew Koma)")
        #expect(CatalogMatcher.confidence(of: ranked) == .exact)
    }

    @Test("Uses the artist hint")
    func usesArtistHint() {
        let ranked = CatalogMatcher.rank(
            "Outside tourist",
            [candidate("Outside", "Calvin Harris"), candidate("Outside", "Tourist")],
            hints: .init(title: "Outside", artist: "tourist")
        )
        #expect(ranked[0].candidate.artist == "Tourist")
    }

    @Test("Avoids karaoke and covers")
    func avoidsKaraokeAndCovers() {
        let ranked = CatalogMatcher.rank("language porter robinson", [
            candidate("Language (In the Style of Porter Robinson) [Karaoke Version]", "Ameritz"),
            candidate("Language", "Porter Robinson"),
        ])
        #expect(ranked[0].candidate.artist == "Porter Robinson")
    }
}

@Suite("Catalog matching: scores")
struct CatalogMatcherScoreTests {
    @Test("A note with nothing to search for scores zero")
    func emptyQuery() {
        #expect(CatalogMatcher.score("", candidate("Wasted", "Tiësto")) == 0)
        // Only stop words.
        #expect(CatalogMatcher.score("the a and", candidate("Wasted", "Tiësto")) == 0)
    }

    @Test("A song that's the whole note, artist included, scores full marks")
    func fullMatch() {
        #expect(abs(CatalogMatcher.score("wasted tiesto", candidate("Wasted", "Tiësto")) - 1.0) < 1e-12)
    }

    @Test("Each place down the results costs 0.012, up to six places")
    func rankPenalty() {
        let song = candidate("Wasted", "Tiësto")
        let first = CatalogMatcher.score("wasted tiesto", song, rank: 0)
        #expect(abs(first - CatalogMatcher.score("wasted tiesto", song, rank: 3) - 0.036) < 1e-12)
        #expect(CatalogMatcher.score("wasted tiesto", song, rank: 6) == CatalogMatcher.score("wasted tiesto", song, rank: 40))
    }

    @Test("A version word the note doesn't have costs 0.18; a sound-alike word costs 0.4; a note that has it pays nothing")
    func versionWords() {
        let plain = CatalogMatcher.score("wasted tiesto", candidate("Wasted", "Tiësto"))
        let remix = CatalogMatcher.score("wasted tiesto", candidate("Wasted Remix", "Tiësto"))
        let karaoke = CatalogMatcher.score("wasted tiesto", candidate("Wasted Karaoke", "Tiësto"))
        let asked = CatalogMatcher.score("wasted remix tiesto", candidate("Wasted Remix", "Tiësto"))
        // "Remix" is a title word, so it also changes how much of the title the note covers.
        #expect(remix < plain - 0.18 + 1e-9)
        #expect(karaoke < remix)
        #expect(abs(asked - 1.0) < 1e-12)
    }

    @Test("Only one version word is charged, the first in the list's order")
    func firstVersionWordOnly() {
        // "remix" comes before "live" in the list, so "Wasted Live Remix" pays for "remix" (0.18), not twice.
        // Both titles' cores cover the note the same way, so the two scores differ by the extra word's share.
        let remix = CatalogMatcher.score("wasted tiesto", candidate("Wasted Remix", "Tiësto"))
        let liveRemix = CatalogMatcher.score("wasted tiesto", candidate("Wasted Live Remix", "Tiësto"))
        let live = CatalogMatcher.score("wasted tiesto", candidate("Wasted Live", "Tiësto"))
        #expect(abs(live - remix) < 1e-12)
        #expect(liveRemix < live)
        // Not 0.36 lower: a second charge would take a flat 0.18 more.
        #expect(live - liveRemix < 0.18)
    }

    @Test("A title in brackets or after a dash is version info, not the core title")
    func coreTitle() {
        let withDash = CatalogMatcher.score("wasted tiesto", candidate("Wasted - Radio Edit", "Tiësto"))
        let withBrackets = CatalogMatcher.score("wasted tiesto", candidate("Wasted (feat. Matthew Koma)", "Tiësto"))
        // Both cores are "wasted", fully covered; only the version word differs.
        #expect(abs(withBrackets - 1.0) < 1e-12)
        #expect(abs(withDash - 0.82) < 1e-12)
    }

    @Test("A wrong artist hint costs 0.25 and a right one earns 0.1")
    func artistHint() {
        let song = candidate("Outside", "Tourist")
        let none = CatalogMatcher.score("outside tourist", song)
        let right = CatalogMatcher.score("outside tourist", song, hints: .init(artist: "Tourist"))
        let wrong = CatalogMatcher.score("outside tourist", song, hints: .init(artist: "Calvin Harris"))
        #expect(abs(right - none - 0.1) < 1e-12)
        #expect(abs(wrong - none + 0.25) < 1e-12)
    }

    @Test("A title hint equal to the title earns 0.08")
    func titleHint() {
        let song = candidate("Outside (Live)", "Tourist")
        let plain = CatalogMatcher.score("outside tourist", song)
        let hinted = CatalogMatcher.score("outside tourist", song, hints: .init(title: "Outside"))
        #expect(abs(hinted - plain - 0.08) < 1e-12)
    }

    @Test("A song whose artist is the whole note is probably an artist bookmark")
    func artistBookmark() {
        // The title adds nothing the note says, so the artist-only match loses 0.3.
        let bookmark = CatalogMatcher.score("ski aggu", candidate("Intro", "Ski Aggu"))
        #expect(bookmark < 0.3)
    }

    @Test("Accents, case and punctuation don't matter: Tiësto is tiesto, BRAND NEW CHANEL$ is brand new chanel")
    func normalizing() {
        #expect(CatalogMatcher.score("TIESTO WASTED!!", candidate("Wasted", "Tiësto")) > 0.99)
        #expect(CatalogMatcher.score("brand new chanel", candidate("BRAND NEW CHANEL$", "Slayyyter")) > 0.7)
    }

    @Test("A typo, or a prefix of four or more letters, still counts")
    func looseWords() {
        #expect(MatchText.tokenMatch("kuduuro", "kuduro"))
        #expect(MatchText.tokenMatch("dummo", "dummoloop"))
        #expect(MatchText.tokenMatch("ritual", "rituals"))
        #expect(!MatchText.tokenMatch("cat", "car"))
        // Under five letters a typo isn't forgiven, and under four a prefix isn't either.
        #expect(!MatchText.tokenMatch("lake", "lace"))
        #expect(!MatchText.tokenMatch("the", "then"))
        // Eight letters or more forgive two typos.
        #expect(MatchText.tokenMatch("hellraiser", "helraiser"))
        #expect(MatchText.tokenMatch("language", "langage1"))
        #expect(!MatchText.tokenMatch("language", "lingoage9"))
    }
}

@Suite("Catalog matching: ranking and confidence")
struct CatalogMatcherRankTests {
    @Test("The same recording listed twice appears once; a different length is a different recording")
    func dropsRepeats() {
        let ranked = CatalogMatcher.rank("wasted tiesto", [
            candidate("Wasted", "Tiësto", id: "1", durationMs: 200_000),
            candidate("Wasted", "Tiësto", id: "2", durationMs: 201_000),
            candidate("Wasted", "Tiësto", id: "3", durationMs: 260_000),
        ])
        #expect(ranked.map(\.candidate.appleMusicId) == ["1", "3"])
    }

    @Test("Equal scores keep the catalog's order")
    func stableOrder() {
        let ranked = CatalogMatcher.rank("zzz", [candidate("A", "B", id: "1"), candidate("C", "D", id: "2")])
        #expect(ranked.map(\.candidate.appleMusicId) == ["1", "2"])
    }

    @Test("No candidates, or only poor ones, is no match")
    func noMatch() {
        #expect(CatalogMatcher.confidence(of: []) == nil)
        let ranked = CatalogMatcher.rank("wasted tiesto", [candidate("Something Else", "Someone Else")])
        #expect(CatalogMatcher.confidence(of: ranked) == nil)
    }

    @Test("A close second keeps a good match at check")
    func closeSecond() {
        let ranked = CatalogMatcher.rank("wasted", [candidate("Wasted", "Tiësto", id: "1"), candidate("Wasted", "Juice WRLD", id: "2")])
        #expect(CatalogMatcher.confidence(of: ranked) == .check)
    }

    @Test("A score of 0.95 or more with a distant second is exact even without an 0.08 gap")
    func topScoreRule() {
        let scored = [
            CatalogMatcher.Scored(candidate: candidate("A", "B"), score: 0.96),
            CatalogMatcher.Scored(candidate: candidate("C", "D"), score: 0.85),
        ]
        #expect(CatalogMatcher.confidence(of: scored) == .exact)
        let tight = [scored[0], CatalogMatcher.Scored(candidate: candidate("C", "D"), score: 0.92)]
        #expect(CatalogMatcher.confidence(of: tight) == .check)
        let low = [CatalogMatcher.Scored(candidate: candidate("A", "B"), score: 0.49)]
        #expect(CatalogMatcher.confidence(of: low) == nil)
    }
}

@Suite("Catalog matching: notes that name an artist")
struct CatalogMatcherArtistTests {
    @Test("Several songs by one artist and none with the name in the title is an artist")
    func artistNote() {
        let results = [
            candidate("Jim Beam", "Ikkimel"), candidate("Keta und Krone", "Ikkimel"), candidate("Kein Date", "Ikkimel feat. X"),
        ]
        #expect(CatalogMatcher.artistName(inQuery: "Ikkimel", among: results) == "Ikkimel")
    }

    @Test("A song title with the name in it is a song")
    func songNote() {
        let results = [candidate("Spring", "Mr. Polska"), candidate("Spring (Remix)", "Mr. Polska"), candidate("Winter", "Mr. Polska")]
        #expect(CatalogMatcher.artistName(inQuery: "spring", among: results) == nil)
    }

    @Test("One song by the artist isn't enough")
    func oneIsNotEnough() {
        #expect(CatalogMatcher.artistName(inQuery: "Ikkimel", among: [candidate("Jim Beam", "Ikkimel")]) == nil)
    }

    @Test("With no exact artist, the first name of the credit")
    func firstOfCredit() {
        let results = [candidate("One", "Ski Aggu, Joost"), candidate("Two", "Ski Aggu & Friends"), candidate("Three", "Ski Aggu")]
        // "Ski Aggu" is a whole artist here, so it's returned as it is.
        #expect(CatalogMatcher.artistName(inQuery: "ski aggu", among: results) == "Ski Aggu")
        let credits = [candidate("One", "Ski Aggu, Joost"), candidate("Two", "Ski Aggu & Friends")]
        #expect(CatalogMatcher.artistName(inQuery: "ski aggu", among: credits) == "Ski Aggu")
    }
}

@Suite("Catalog matching: text")
struct MatchTextTests {
    @Test("Normalizing is the web's")
    func normalize() {
        #expect(MatchText.normalize("Tiësto") == "tiesto")
        #expect(MatchText.normalize("BRAND NEW CHANEL$") == "brand new chanel")
        #expect(MatchText.normalize("Łaszewo") == "laszewo")
        #expect(MatchText.tokens("Rock & Roll") == ["rock", "and", "roll"])
    }

    @Test("Text in another script keeps its letters, where the web's normalize would drop them all")
    func otherScripts() {
        #expect(TextNormalizer.normalize("米津玄師") == "")
        #expect(MatchText.normalize("米津玄師") == "米津玄師")
        #expect(MatchText.tokens("Лев Хайдамак - Песня") == ["лев", "хаидамак", "песня"])
        // Accents fold in every script, so "й" is "и" here as "ë" is "e".
        // Latin text, accents and all, is the web's answer, not the wider one.
        #expect(MatchText.normalize("Björk") == "bjork")
    }

    @Test("A note in Cyrillic finds its song")
    func cyrillicMatch() {
        let score = CatalogMatcher.score("кино группа крови", candidate("Группа крови", "Кино"))
        #expect(score > 0.9)
    }

    @Test("Edit distance")
    func editDistance() {
        #expect(MatchText.editDistance("kitten", "sitting", max: 3) == 3)
        #expect(MatchText.editDistance("abc", "abc") == 0)
        #expect(MatchText.editDistance("abc", "abcdefg", max: 2) == 3)
        #expect(MatchText.editDistance("", "ab") == 2)
    }

    @Test("Brackets and dashes come off a title")
    func removing() {
        #expect(MatchText.removingBrackets("Wasted (feat. Matthew Koma) [R3hab Remix]") == "Wasted    ")
        #expect(MatchText.removingBrackets("Odd (open") == "Odd (open")
        #expect(MatchText.removingBrackets("a (b] c") == "a   c")
        #expect(MatchText.removingDashSuffix("Wasted - Radio Edit") == "Wasted")
        #expect(MatchText.removingDashSuffix("Jay-Z") == "Jay-Z")
        #expect(MatchText.removingDashSuffix("A - B - C") == "A")
    }
}
