import Foundation
import Testing
@testable import StarhopCore

private func candidate(_ title: String, _ artist: String, id: String? = nil, isrc: String? = nil, durationMs: Int? = nil) -> CatalogCandidate {
    CatalogCandidate(appleMusicId: id ?? title + artist, title: title, artist: artist, durationMs: durationMs, isrc: isrc)
}

private func reference(
    _ query: String, id: String = "r0", titleHint: String? = nil, artistHint: String? = nil
) -> ParsedNotes.Reference {
    ParsedNotes.Reference(id: id, raw: query, query: query, titleHint: titleHint, artistHint: artistHint, note: 0, line: 0)
}

/// A catalog that answers from lists, and counts what it was asked.
private final class FakeCatalog: CatalogSource, @unchecked Sendable {
    private let lock = NSLock()
    var searches: [String: [CatalogCandidate]] = [:]
    var isrcs: [String: [CatalogCandidate]] = [:]
    var artists: [String: [CatalogCandidate]] = [:]
    var failsSearch = false
    private(set) var searched: [String] = []
    private(set) var artistLookups: [String] = []
    private(set) var isrcLookups: [String] = []

    func search(_ term: String, limit: Int) async throws -> [CatalogCandidate] {
        lock.withLock { searched.append(term) }
        if failsSearch { throw URLError(.notConnectedToInternet) }
        return searches[term] ?? []
    }

    func songs(isrc: String) async throws -> [CatalogCandidate] {
        lock.withLock { isrcLookups.append(isrc) }
        return isrcs[isrc] ?? []
    }

    func songs(byArtist phrase: String) async throws -> [CatalogCandidate] {
        lock.withLock { artistLookups.append(phrase) }
        return artists[phrase] ?? []
    }
}

@Suite("Catalog resolver")
struct CatalogResolverTests {
    @Test("A clear match is exact, with the choice first among the alternatives")
    func clearMatch() async {
        let catalog = FakeCatalog()
        let wasted = candidate("Wasted (feat. Matthew Koma)", "Tiësto", id: "1")
        catalog.searches["wasted tiesto"] = [
            wasted, candidate("Wasted (feat. Matthew Koma) [R3hab Remix]", "Tiësto", id: "2"), candidate("Wasted", "Juice WRLD", id: "3"),
        ]
        let resolution = await CatalogResolver(source: catalog).resolve(reference("wasted tiesto"))
        #expect(resolution.choice == wasted)
        #expect(resolution.confidence == .exact)
        #expect(resolution.alternatives.first == wasted)
        #expect(resolution.alternatives.count == 3)
        #expect(resolution.artist == nil)
        #expect(!resolution.didFail)
        // A strong match never asks for the artist's songs.
        #expect(catalog.artistLookups.isEmpty)
    }

    @Test("A doubtful match is check, and the alternatives are kept for the song page")
    func doubtfulMatch() async {
        let catalog = FakeCatalog()
        catalog.searches["3am"] = [candidate("3am", "Łaszewo", id: "1"), candidate("3am", "carobae", id: "2"), candidate("3 am", "Matchbox Twenty", id: "3")]
        let resolution = await CatalogResolver(source: catalog).resolve(reference("3am"))
        #expect(resolution.choice != nil)
        #expect(resolution.confidence == .check)
        #expect(resolution.alternatives.count == 3)
    }

    @Test("Nothing in the catalog leaves no choice")
    func noMatch() async {
        let catalog = FakeCatalog()
        catalog.searches["qwerty zxcvb"] = [candidate("Something Else", "Someone Else")]
        let resolution = await CatalogResolver(source: catalog).resolve(reference("qwerty zxcvb"))
        #expect(resolution.choice == nil)
        #expect(resolution.confidence == nil)
        #expect(!resolution.didFail)
        #expect(resolution.origin().confidence == .check)
    }

    @Test("A note that names an artist leaves no choice and says who")
    func artistNote() async {
        let catalog = FakeCatalog()
        catalog.searches["Ikkimel"] = [candidate("Jim Beam", "Ikkimel", id: "1"), candidate("Keta und Krone", "Ikkimel", id: "2"), candidate("Kein Date", "Ikkimel", id: "3")]
        let resolution = await CatalogResolver(source: catalog).resolve(reference("Ikkimel"))
        #expect(resolution.choice == nil)
        #expect(resolution.artist == "Ikkimel")
    }

    @Test("A weak match looks up the artist's songs, for releases the search hasn't indexed")
    func artistFallback() async {
        let catalog = FakeCatalog()
        catalog.searches["dummo loop wavedash"] = [candidate("Loop", "Someone", id: "1")]
        let dummo = candidate("Dummo Loop", "Wavedash", id: "9")
        catalog.artists["wavedash"] = [dummo]
        let resolution = await CatalogResolver(source: catalog).resolve(reference("dummo loop wavedash"))
        #expect(resolution.choice == dummo)
        #expect(catalog.artistLookups.first == "wavedash")
    }

    @Test("The artist after a dash is looked up first, and only two phrases are tried")
    func artistFallbackPhrases() async {
        let catalog = FakeCatalog()
        let resolution = await CatalogResolver(source: catalog).resolve(
            reference("Dummo Loop Wavedash", titleHint: "Dummo Loop", artistHint: "Wavedash")
        )
        #expect(resolution.choice == nil)
        // The hint, then the note's last word, which is the hint again: one phrase; then the last two words.
        #expect(catalog.artistLookups == ["Wavedash", "Loop Wavedash"])
    }

    @Test("A phrase under four letters is never looked up")
    func shortPhrases() async {
        let catalog = FakeCatalog()
        _ = await CatalogResolver(source: catalog).resolve(reference("ab c"))
        #expect(catalog.artistLookups.isEmpty)
    }

    @Test("An ISRC is asked for first, and a hit is exact with the other versions as alternatives")
    func isrcFirst() async {
        let catalog = FakeCatalog()
        let single = candidate("Ritual", "Tiësto", id: "10", isrc: "NLZ541900123")
        let album = candidate("Ritual", "Tiësto", id: "11", isrc: "NLZ541900123")
        catalog.isrcs["NLZ541900123"] = [album, single]
        let resolution = await CatalogResolver(source: catalog).resolve(reference("ritual tiesto"), isrc: "nl-z54-19-00123")
        #expect(resolution.choice == album)
        #expect(resolution.confidence == .exact)
        #expect(resolution.alternatives == [album, single])
        #expect(catalog.searched.isEmpty)
    }

    @Test("An ISRC the catalog doesn't know falls back to searching the note")
    func isrcMiss() async {
        let catalog = FakeCatalog()
        catalog.searches["ritual tiesto"] = [candidate("Ritual", "Tiësto", id: "10")]
        let resolution = await CatalogResolver(source: catalog).resolve(reference("ritual tiesto"), isrc: "NLZ541900123")
        #expect(catalog.isrcLookups == ["NLZ541900123"])
        #expect(resolution.choice?.appleMusicId == "10")
    }

    @Test("A search that fails is didFail, not no match")
    func failure() async {
        let catalog = FakeCatalog()
        catalog.failsSearch = true
        let resolution = await CatalogResolver(source: catalog).resolve(reference("wasted tiesto"))
        #expect(resolution.didFail)
        #expect(resolution.choice == nil)
        #expect(resolution.alternatives.isEmpty)
    }

    @Test("The origin records the note, how sure the match is, and at most six alternatives")
    func origin() async {
        let catalog = FakeCatalog()
        catalog.searches["wasted tiesto"] = (0..<8).map { candidate("Wasted \($0)", "Tiësto", id: "\($0)") }
        let resolution = await CatalogResolver(source: catalog).resolve(reference("wasted tiesto"))
        #expect(resolution.alternatives.count == 8)
        let origin = resolution.origin(label: "Friday")
        #expect(origin.kind == .notes)
        #expect(origin.raw == "wasted tiesto")
        #expect(origin.label == "Friday")
        #expect(origin.alternatives.count == SongOrigin.maxAlternatives)
    }

    @Test("Every note in a list is resolved, each reported with its place")
    func resolveAll() async {
        let catalog = FakeCatalog()
        catalog.searches["wasted tiesto"] = [candidate("Wasted", "Tiësto", id: "1")]
        catalog.searches["ritual tiesto"] = [candidate("Ritual", "Tiësto", id: "2")]
        catalog.searches["saving up dom dolla"] = [candidate("Saving Up", "Dom Dolla", id: "3")]
        let notes = [reference("wasted tiesto", id: "r0"), reference("ritual tiesto", id: "r1"), reference("saving up dom dolla", id: "r2"), reference("nothing here", id: "r3")]
        let results = Collector()
        await CatalogResolver(source: catalog).resolve(notes, concurrency: 2) { index, resolution in
            await results.add(index, resolution)
        }
        let all = await results.all
        #expect(all.keys.sorted() == [0, 1, 2, 3])
        #expect(all[0]?.choice?.appleMusicId == "1")
        #expect(all[1]?.choice?.appleMusicId == "2")
        #expect(all[2]?.choice?.appleMusicId == "3")
        #expect(all[3]?.choice == nil)
        #expect(all[2]?.reference.id == "r2")
    }
}

private actor Collector {
    private(set) var all: [Int: CatalogResolution] = [:]

    func add(_ index: Int, _ resolution: CatalogResolution) {
        all[index] = resolution
    }
}
