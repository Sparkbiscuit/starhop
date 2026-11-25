import Foundation
import Testing
@testable import StarhopCore

/// "Check this one" flagged nearly every row of a pasted list, so the flag stopped meaning "look here" (art
/// director's first-use walk, 2026-11-24). A tracklist line puts the artist first ("FISHER - Losing It"), and
/// the matcher read the left of the dash as the title only: the right song was charged for a wrong artist,
/// lost its title bonus, and fell to 0.75 (under the 0.88 a sure match needs). These rebuild that paste with
/// Apple Music-like results, and check that a real doubt still is one.
@Suite("Catalog matching: Check this one only for a real doubt")
struct CatalogMatcherDoubtTests {
    private static func song(_ title: String, _ artist: String, _ id: String, _ seconds: Int? = nil) -> CatalogCandidate {
        CatalogCandidate(appleMusicId: id, title: title, artist: artist, durationMs: seconds.map { $0 * 1000 })
    }

    /// What a catalog search lists for each song, in the order it lists them: other releases, remixes, a song
    /// of the same title by someone else, a cover or a tribute act.
    private static let catalog: [String: [CatalogCandidate]] = [
        "strobe": [
            song("Strobe (Radio Edit)", "deadmau5", "strobe-radio", 216), song("Strobe", "deadmau5", "strobe", 637),
            song("Strobe (Club Edit)", "deadmau5", "strobe-club", 600), song("Strobe", "Strobe Lights", "strobe-other", 200),
        ],
        "opus": [
            song("Opus", "Eric Prydz", "opus", 543), song("Opus (Radio Edit)", "Eric Prydz", "opus-radio", 200),
            song("Opus (Four Tet Remix)", "Eric Prydz", "opus-remix", 500), song("Opus 1", "Ryuichi Sakamoto", "opus-1", 300),
        ],
        "losing": [
            song("Losing It", "FISHER", "losing", 247), song("Losing It (Extended Mix)", "FISHER", "losing-ext", 400),
            song("Losing It", "Rush", "losing-rush", 293),
        ],
        "music": [
            song("Music Sounds Better With You", "NEIL FRANCES", "msbwy-cover", 250),
            song("Music Sounds Better With You", "Stardust", "msbwy", 412),
            song("Music Sounds Better With You (Radio Edit)", "Stardust", "msbwy-radio", 260),
        ],
        "lucky": [
            song("Get Lucky (feat. Pharrell Williams & Nile Rodgers)", "Daft Punk", "lucky", 369),
            song("Get Lucky (Radio Edit) [feat. Pharrell Williams & Nile Rodgers]", "Daft Punk", "lucky-radio", 248),
            song("Get Lucky", "Daft Punk Tribute Band", "lucky-tribute", 250),
        ],
        "lady": [
            song("Lady (Hear Me Tonight)", "Modjo", "lady", 307), song("Lady (Hear Me Tonight) [Radio Edit]", "Modjo", "lady-radio", 220),
            song("Lady", "Kenny Rogers", "lady-other", 230),
        ],
        "cola": [
            song("Cola", "CamelPhat & Elderbrook", "cola", 400), song("Cola (Edit)", "CamelPhat & Elderbrook", "cola-edit", 200),
            song("Cola", "Lana Del Rey", "cola-other", 260),
        ],
        "blinding": [
            song("Blinding Lights", "The Weeknd", "blinding", 200), song("Blinding Lights (Chromatics Remix)", "The Weeknd", "blinding-remix", 300),
        ],
    ]

    /// A catalog that answers every search from `catalog`, by the song its text names, and counts the
    /// lookups of an artist's songs (a weak match's fallback).
    private final class Catalog: CatalogSource, @unchecked Sendable {
        private let lock = NSLock()
        private let answers: [String: [CatalogCandidate]]
        private(set) var artistLookups: [String] = []

        init(_ answers: [String: [CatalogCandidate]]) {
            self.answers = answers
        }

        func search(_ term: String, limit: Int) async throws -> [CatalogCandidate] {
            let text = term.lowercased()
            return answers.first { text.contains($0.key) }?.value ?? []
        }

        func songs(isrc: String) async throws -> [CatalogCandidate] { [] }

        func songs(byArtist phrase: String) async throws -> [CatalogCandidate] {
            lock.withLock { artistLookups.append(phrase) }
            return []
        }
    }

    private func resolve(_ paste: String, catalog: [String: [CatalogCandidate]] = catalog) async -> [CatalogResolution] {
        let source = Catalog(catalog)
        let resolver = CatalogResolver(source: source)
        var resolutions: [CatalogResolution] = []
        for reference in NotesParser.parse(paste).refs {
            resolutions.append(await resolver.resolve(reference))
        }
        return resolutions
    }

    private func resolve(line: String, catalog: [String: [CatalogCandidate]] = catalog) async -> CatalogResolution {
        await resolve(line, catalog: catalog)[0]
    }

    // MARK: - Sure matches aren't flagged

    @Test("A tracklist pasted artist first: every row is the original and none is Check this one (was 7 of 7)")
    func artistFirstTracklist() async {
        let paste = """
        Friday
        deadmau5 - Strobe
        Eric Prydz - Opus
        FISHER - Losing It
        Stardust - Music Sounds Better With You
        Daft Punk - Get Lucky
        Modjo - Lady (Hear Me Tonight)
        CamelPhat & Elderbrook - Cola
        """
        let resolutions = await resolve(paste)
        #expect(resolutions.count == 7)
        #expect(resolutions.map { $0.choice?.appleMusicId } == ["strobe", "opus", "losing", "msbwy", "lucky", "lady", "cola"])
        for resolution in resolutions {
            #expect(resolution.confidence == .exact, "\(resolution.reference.raw)")
            #expect(resolution.doubt == nil, "\(resolution.reference.raw)")
        }
    }

    @Test("The same list title first, or with no dash, is just as sure")
    func titleFirstAndPlain() async {
        let titleFirst = await resolve("""
        Friday
        Strobe - deadmau5
        Opus - Eric Prydz
        Losing It - FISHER
        Music Sounds Better With You - Stardust
        Get Lucky - Daft Punk
        Lady (Hear Me Tonight) - Modjo
        Cola - CamelPhat & Elderbrook
        """)
        let plain = await resolve("""
        Friday
        Strobe deadmau5
        Opus Eric Prydz
        Losing It FISHER
        Music Sounds Better With You Stardust
        Get Lucky Daft Punk
        Lady Hear Me Tonight Modjo
        Cola CamelPhat
        """)
        for resolution in titleFirst + plain {
            #expect(resolution.confidence == .exact, "\(resolution.reference.raw)")
        }
        #expect(plain.map { $0.choice?.appleMusicId } == ["strobe", "opus", "losing", "msbwy", "lucky", "lady", "cola"])
    }

    @Test("An artist that names a featured act the catalog keeps in the title, or starts with The, is the artist")
    func featuredAndTheArtists() async {
        let featured = await resolve(line: "Get Lucky - Daft Punk feat. Pharrell Williams")
        #expect(featured.choice?.appleMusicId == "lucky")
        #expect(featured.confidence == .exact)
        let the = await resolve(line: "Blinding Lights - The Weeknd")
        #expect(the.choice?.appleMusicId == "blinding")
        #expect(the.confidence == .exact)
        let comma = CatalogMatcher.namesArtist("CamelPhat, Elderbrook", artistWords: ["camelphat"])
        #expect(comma)
        // A different act whose name is one word of the note's isn't it.
        #expect(!CatalogMatcher.namesArtist("Eric Prydz", artistWords: ["eric"]))
        #expect(!CatalogMatcher.namesArtist("Daft Punk", artistWords: ["pharrell", "williams"]))
    }

    @Test("A sure artist-first match doesn't ask for the songs of an artist named after the title")
    func noArtistFallbackForArtistFirst() async {
        let source = Catalog(Self.catalog)
        let reference = NotesParser.parse("FISHER - Losing It").refs[0]
        let resolution = await CatalogResolver(source: source).resolve(reference)
        #expect(resolution.confidence == .exact)
        #expect(source.artistLookups.isEmpty)
    }

    @Test("Read artist first, the right artist wins over the catalog's first song of that title")
    func artistFirstPicksTheArtist() {
        let reference = NotesParser.parse("Calvin Harris - Outside").refs[0]
        let ranked = CatalogMatcher.rank(reference.query, [
            Self.song("Outside", "Tourist", "tourist"), Self.song("Outside (feat. Ellie Goulding)", "Calvin Harris", "calvin"),
        ], hints: .init(reference))
        #expect(ranked[0].candidate.appleMusicId == "calvin")
        #expect(CatalogMatcher.confidence(of: ranked, query: reference.query) == .exact)
    }

    // MARK: - Real doubts still are

    @Test("A note without the artist, when another act has a song of that title, is still checked: same title")
    func sameTitle() async {
        let cover = await resolve(line: "Music Sounds Better With You")
        #expect(cover.confidence == .check)
        #expect(cover.doubt == .sameTitle)
        let losing = await resolve(line: "Losing It")
        #expect(losing.confidence == .check)
        #expect(losing.doubt == .sameTitle)
    }

    @Test("A cover the note didn't ask for is still checked: cover")
    func cover() async {
        let catalog = ["music": [Self.song("Music Sounds Better With You (Acoustic Cover)", "Juno Park", "cover")]]
        let resolution = await resolve(line: "Music Sounds Better With You", catalog: catalog)
        #expect(resolution.confidence == .check)
        #expect(resolution.doubt == .cover)
        // Named with another act, it isn't the song at all.
        let named = await resolve(line: "Stardust - Music Sounds Better With You", catalog: catalog)
        #expect(named.choice == nil)
    }

    @Test("A live recording, when the catalog has no studio one, is still checked: live; with the studio one, it's sure")
    func live() async {
        let liveOnly = ["opus": [Self.song("Opus (Live)", "Eric Prydz", "opus-live"), Self.song("Opus 1", "Ryuichi Sakamoto", "opus-1")]]
        for line in ["Eric Prydz - Opus", "Opus - Eric Prydz", "Opus Eric Prydz"] {
            let resolution = await resolve(line: line, catalog: liveOnly)
            #expect(resolution.choice?.appleMusicId == "opus-live", "\(line)")
            #expect(resolution.confidence == .check, "\(line)")
            #expect(resolution.doubt == .live, "\(line)")
        }
        // Asked for, it's what the note means.
        let asked = await resolve(line: "Opus live - Eric Prydz", catalog: liveOnly)
        #expect(asked.confidence == .exact)
        // With the studio recording there, that's the match, and it's sure.
        let both = ["opus": [Self.song("Opus (Live)", "Eric Prydz", "opus-live")] + Self.catalog["opus"]!]
        let studio = await resolve(line: "Eric Prydz - Opus", catalog: both)
        #expect(studio.choice?.appleMusicId == "opus")
        #expect(studio.confidence == .exact)
    }

    @Test("A karaoke or tribute act, when it's all the catalog has, is still checked: sound-alike")
    func soundAlike() async {
        let tributeOnly = ["lucky": [Self.song("Get Lucky", "Daft Punk Tribute Band", "tribute")]]
        let tribute = await resolve(line: "Daft Punk - Get Lucky", catalog: tributeOnly)
        #expect(tribute.choice?.appleMusicId == "tribute")
        #expect(tribute.confidence == .check)
        #expect(tribute.doubt == .soundAlike)
        let karaokeOnly = ["lucky": [Self.song("Get Lucky (Karaoke Version)", "Daft Punk", "karaoke")]]
        let karaoke = await resolve(line: "Get Lucky - Daft Punk", catalog: karaokeOnly)
        #expect(karaoke.confidence == .check)
        #expect(karaoke.doubt == .soundAlike)
    }

    @Test("A version word in the song's own name isn't another version; in its brackets or after its dash, it is")
    func versionWordInTheName() {
        #expect(CatalogMatcher.unaskedVersion(Self.song("Live Your Life (feat. Rihanna)", "T.I.", "a"), query: "your life") == nil)
        #expect(CatalogMatcher.unaskedVersion(Self.song("Piano Man", "Billy Joel", "b"), query: "billy joel") == nil)
        #expect(CatalogMatcher.unaskedVersion(Self.song("Opus (Live)", "Eric Prydz", "c"), query: "opus") == .live)
        #expect(CatalogMatcher.unaskedVersion(Self.song("Opus - Live", "Eric Prydz", "d"), query: "opus") == .live)
        #expect(CatalogMatcher.unaskedVersion(Self.song("Opus (Four Tet Remix)", "Eric Prydz", "e"), query: "opus") == .otherVersion)
        #expect(CatalogMatcher.unaskedVersion(Self.song("Opus (Original Mix)", "Eric Prydz", "f"), query: "opus") == nil)
    }

    @Test("A sure match has no doubt, and a doubtful one always has one")
    func doubtFollowsConfidence() {
        for (query, candidates) in [
            ("losing it fisher", Self.catalog["losing"]!), ("losing it", Self.catalog["losing"]!), ("opus", Self.catalog["opus"]!),
            ("music sounds better with you", Self.catalog["music"]!), ("get lucky", Self.catalog["lucky"]!),
        ] {
            let ranked = CatalogMatcher.rank(query, candidates)
            let confidence = CatalogMatcher.confidence(of: ranked, query: query)
            let doubt = CatalogMatcher.doubt(of: ranked, query: query)
            #expect((confidence == .check) == (doubt != nil), "\(query)")
        }
    }
}

/// Reading a typed line reversed made sure matches of wrong songs: a band's self-titled song for a line that
/// names the band and another act, and a pure swap from a file's tags; and it lifted lines that matched
/// nothing to a wrong song (code review of a0d69a9). The reversed reading now counts only when both halves
/// fit, and only for a typed line.
@Suite("Catalog matching: a line is read reversed only when it's typed and both halves fit")
struct CatalogMatcherReversedTests {
    private func song(_ title: String, _ artist: String, _ id: String) -> CatalogCandidate {
        CatalogCandidate(appleMusicId: id, title: title, artist: artist)
    }

    /// A line typed or pasted as notes.
    private func typed(_ line: String) -> ParsedNotes.Reference {
        NotesParser.parse(line).refs[0]
    }

    /// A reference made from known fields, as files, CSV rows, the backfill and Listen make them.
    private func fields(title: String, artist: String) -> ParsedNotes.Reference {
        ParsedNotes.Reference(
            id: "f0", raw: "\(title) - \(artist)", query: "\(title) \(artist)", titleHint: title, artistHint: artist, note: 0, line: 0
        )
    }

    private func outcome(
        _ reference: ParsedNotes.Reference, _ candidates: [CatalogCandidate]
    ) -> (top: String?, score: Double?, confidence: SongOrigin.MatchConfidence?) {
        let ranked = CatalogMatcher.rank(reference.query, candidates, hints: .init(reference))
        return (ranked.first?.candidate.appleMusicId, ranked.first?.score, CatalogMatcher.confidence(of: ranked, query: reference.query))
    }

    @Test("Only a typed dash line may be read reversed")
    func whoMayBeReversed() {
        #expect(typed("FISHER - Losing It").hintsMayBeReversed)
        #expect(CatalogMatcher.Hints(typed("FISHER - Losing It")).mayBeReversed)
        #expect(!typed("Losing It FISHER").hintsMayBeReversed)
        #expect(!fields(title: "Losing It", artist: "FISHER").hintsMayBeReversed)
        #expect(!CatalogMatcher.Hints(title: "FISHER", artist: "Losing It").mayBeReversed)
    }

    @Test("A band's self-titled song isn't a sure match for a line naming the band and another act")
    func selfTitledSongs() {
        for (line, band) in [("Iron Maiden - Metallica", "Iron Maiden"), ("Bad Company - FFDP", "Bad Company")] {
            let result = outcome(typed(line), [song(band, band, "self-titled")])
            #expect(result.confidence != .exact, "\(line): \(result.score ?? 0)")
        }
    }

    @Test("A pure swap from known fields isn't sure; typed, it leads with the order written and neither is sure")
    func pureSwap() {
        let swapped = song("Tiesto", "Wasted Penguinz", "swapped")
        let wasted = song("Wasted (feat. Matthew Koma)", "Tiësto", "wasted")
        // A file tagged "Wasted" by "Tiesto", when the catalog lists only the swap.
        let swapOnly = outcome(fields(title: "Wasted", artist: "Tiesto"), [swapped])
        #expect(swapOnly.confidence != .exact, "\(swapOnly.score ?? 0)")
        // With the right song there too, it's the right song, and sure.
        let fromFields = outcome(fields(title: "Wasted", artist: "Tiesto"), [swapped, wasted])
        #expect(fromFields.top == "wasted")
        #expect(fromFields.confidence == .exact)
        // Typed, the line fits both: the order it was written in leads, and it's one to check.
        let typedLine = outcome(typed("Wasted - Tiesto"), [swapped, wasted])
        #expect(typedLine.top == "wasted")
        #expect(typedLine.confidence == .check)
    }

    @Test("A line that matched nothing still matches nothing when only its title side fits reversed")
    func noMatchStaysNoMatch() {
        let cases: [(String, CatalogCandidate)] = [
            ("Disclosure - Latch", song("Latch", "Sam Smith", "latch")),
            ("Calvin Harris & Dua Lipa - One Kiss", song("One Kiss", "Calvin", "one-kiss")),
            ("Swedish House Mafia - Greyhound", song("Greyhound", "Swedish", "greyhound")),
        ]
        for (line, candidate) in cases {
            let result = outcome(typed(line), [candidate])
            #expect(result.confidence == nil, "\(line): \(result.score ?? 0)")
        }
        // The real credit, read reversed, is the song.
        let real = outcome(typed("Calvin Harris & Dua Lipa - One Kiss"), [song("One Kiss", "Calvin Harris & Dua Lipa", "real")])
        #expect(real.top == "real")
        #expect(real.confidence == .exact)
    }

    @Test("An act named after the title gains nothing from the reversed reading unless the other side is its title")
    func halfFitLiftsNothing() {
        let reference = typed("Strobe - deadmau5")
        let act = song("Strobe", "Strobe Lights", "act")
        let hints = CatalogMatcher.Hints(reference)
        #expect(hints.mayBeReversed)
        let reversedAllowed = CatalogMatcher.score(reference.query, act, hints: hints)
        let asWrittenOnly = CatalogMatcher.score(reference.query, act, hints: .init(title: hints.title, artist: hints.artist))
        #expect(reversedAllowed == asWrittenOnly)
    }

    @Test("A credit bracket is names, not a version: (feat. Live) isn't live")
    func creditBrackets() {
        #expect(CatalogMatcher.unaskedVersion(song("Opus (feat. Live)", "Eric Prydz", "a"), query: "opus eric prydz") == nil)
        #expect(CatalogMatcher.unaskedVersion(song("Opus [with Live]", "Eric Prydz", "b"), query: "opus eric prydz") == nil)
        #expect(CatalogMatcher.unaskedVersion(song("Opus (feat. Live) [Live]", "Eric Prydz", "c"), query: "opus eric prydz") == .live)
    }
}
