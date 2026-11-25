import Foundation
import Testing
@testable import StarhopCore

// The 2026-11-18 import bug and its repair: on the Mac a playlist's songs came in with no catalog ID, preview
// or art, and one failed batch could throw away what the others found.

private struct Boom: Error {}

private func candidate(_ id: String, _ title: String = "Song", artist: String = "Artist", durationMs: Int? = nil) -> CatalogCandidate {
    CatalogCandidate(
        appleMusicId: id, title: title, artist: artist, album: "Album \(id)",
        artworkURL: "https://is1.mzstatic.com/\(id)/{w}x{h}bb.jpg", durationMs: durationMs,
        previewURL: "https://audio-ssl.itunes.apple.com/\(id).m4a", url: "https://music.apple.com/us/song/\(id)",
        isrc: "USRC1\(id.suffix(7))", genres: ["House"], releaseDate: Date(timeIntervalSince1970: 1_700_000_000)
    )
}

/// A song as the Mac's playlist import made one: the library's own title, artist and length, nothing else.
private func bareSong(
    id: String = "local:1", appleMusicId: String? = nil, title: String = "All I Need", artist: String = "RICHIE ROZEX",
    durationMs: Int? = 180_000, origin: SongOrigin.Kind? = .applePlaylist
) -> Song {
    Song(
        id: id, title: title, artist: artist, durationMs: durationMs, durationSource: .appleMusic,
        appleMusicId: appleMusicId, origin: origin.map { SongOrigin(kind: $0, label: "House") },
        addedAt: Date(timeIntervalSince1970: 1_000)
    )
}

@Suite("Catalog lookups keep what they find")
struct CatalogLookupTests {
    @Test("A failed batch keeps the batches that answered, and names its IDs")
    func partialBatches() async {
        let ids = (1...250).map(String.init)
        let lookup = await CatalogLookup.collect(ids: ids, batchSize: 100) { batch in
            if batch.first == "101" { throw Boom() }
            return batch.map { candidate($0) }
        }
        #expect(lookup.found.count == 150)
        #expect(lookup.failedIDs == (101...200).map(String.init))
        #expect(lookup.error is Boom)
        #expect(!lookup.didFail)
        #expect(lookup.unanswered(of: ["1", "150", "999"]) == ["150", "999"])
    }

    @Test("Every batch failing is a failed lookup")
    func allFail() async {
        let lookup = await CatalogLookup.collect(ids: ["1", "2"], batchSize: 1) { _ in throw Boom() }
        #expect(lookup.didFail)
        #expect(lookup.failedIDs == ["1", "2"])
    }

    @Test("A Mac library ID, an iPhone library ID and a repeat are never sent")
    func onlyCatalogIDs() async {
        let sent = Box<[[String]]>([])
        _ = await CatalogLookup.collect(
            ids: ["1440818797", "-1269548172834888142", "2705067781991102266", "i.PkdZbQXsPJZvN", "1440818797", "", "0"],
            batchSize: 100
        ) { batch in
            sent.mutate { $0.append(batch) }
            return []
        }
        #expect(sent.value == [["1440818797"]])
    }

    @Test("Catalog IDs are 1 to 12 digits")
    func catalogIDs() {
        #expect(SongID.isCatalogID("1440818797"))
        #expect(SongID.isCatalogID("42"))
        #expect(!SongID.isCatalogID("2705067781991102266"))
        #expect(!SongID.isCatalogID("-1269548172834888142"))
        #expect(!SongID.isCatalogID("i.PkdZbQXsPJZvN"))
        #expect(!SongID.isCatalogID(""))
        #expect(!SongID.isCatalogID("000"))
        #expect(!SongID.isCatalogID("１２３"))
    }

    @Test("The iTunes client keeps the requests that answered when one fails")
    func itunesPartial() async throws {
        let first = Data("""
        { "results": [ { "wrapperType": "track", "kind": "song", "trackId": 1, "trackName": "One", "artistName": "A" } ] }
        """.utf8)
        let network = ScriptedNetwork([(200, first), (500, Data())])
        let client = ITunesClient(
            throttle: RequestThrottle(burst: 50, refillEvery: .milliseconds(5)),
            cooldownStep: .milliseconds(5), badAnswerCooldown: .milliseconds(5), fetch: network.fetch
        )
        let ids = (1...200).map(String.init)
        let lookup = await client.lookUp(ids: ids)
        #expect(lookup.found.map(\.title) == ["One"])
        #expect(lookup.failedIDs == (151...200).map(String.init))
        #expect(network.count == 2)
        // The throwing call returns what answered too, rather than throwing it away.
        let again = await client.lookUp(ids: ["999"])
        #expect(again.didFail)
        await #expect(throws: ITunesClient.Failure.status(500)) { try await client.songs(ids: ["999"]) }
    }
}

@Suite("Catalog backfill: which songs")
struct CatalogBackfillPlanTests {
    @Test("A song with a catalog ID is looked up by it, whatever its origin")
    func byID() {
        #expect(CatalogBackfill.plan(for: bareSong(id: "am:1440818797", appleMusicId: "1440818797", origin: .djay)) == .byID("1440818797"))
    }

    @Test("A playlist song with no catalog ID is looked up by title and artist")
    func byName() throws {
        let plan = try #require(CatalogBackfill.plan(for: bareSong()))
        guard case let .byName(reference, isrc) = plan else { Issue.record("expected byName"); return }
        #expect(reference.query == "All I Need RICHIE ROZEX")
        #expect(reference.titleHint == "All I Need")
        #expect(reference.artistHint == "RICHIE ROZEX")
        #expect(isrc == nil)
    }

    @Test("A Mac library ID that looks like a catalog ID is looked up by name instead")
    func bogusID() throws {
        let song = bareSong(id: "am:2705067781991102266", appleMusicId: "2705067781991102266", title: "1992 (Sped Up Mix)", artist: "No_4mat")
        guard case .byName = try #require(CatalogBackfill.plan(for: song)) else { Issue.record("expected byName"); return }
    }

    @Test("Songs from djay or notes aren't matched by name, nor songs with nothing to add")
    func skipped() {
        #expect(CatalogBackfill.plan(for: bareSong(origin: .djay)) == nil)
        #expect(CatalogBackfill.plan(for: bareSong(origin: .notes)) == nil)
        #expect(CatalogBackfill.plan(for: bareSong(origin: nil)) == nil)
        #expect(CatalogBackfill.plan(for: bareSong(artist: " ")) == nil)
        let complete = Song(candidate: candidate("1440818797"), origin: SongOrigin(kind: .applePlaylist))
        #expect(!complete.wantsCatalogDetails)
        #expect(CatalogBackfill.plan(for: complete) == nil)
        var deleted = bareSong()
        deleted.deletedAt = Date()
        #expect(CatalogBackfill.plan(for: deleted) == nil)
    }

    @Test("Missing art alone is reason enough, and library art (not a web URL) counts as missing")
    func artOnly() {
        var song = Song(candidate: candidate("1440818797"), origin: SongOrigin(kind: .search))
        song.artworkURL = "musickit://artwork/library/123"
        #expect(song.wantsCatalogDetails)
        #expect(CatalogBackfill.plan(for: song) == .byID("1440818797"))
    }
}

@Suite("Catalog backfill: what counts and what's written")
struct CatalogBackfillMergeTests {
    private func resolution(_ choice: CatalogCandidate?, _ confidence: SongOrigin.MatchConfidence?, didFail: Bool = false) -> CatalogResolution {
        let reference = CatalogBackfill.reference(title: "All I Need", artist: "RICHIE ROZEX", id: "r0")
        return CatalogResolution(reference: reference, choice: choice, confidence: confidence, alternatives: choice.map { [$0] } ?? [], didFail: didFail)
    }

    @Test("Only an exact match of about the same length counts")
    func accepted() {
        let song = bareSong(durationMs: 180_000)
        #expect(CatalogBackfill.acceptedMatch(for: song, in: resolution(candidate("111", durationMs: 182_000), .exact))?.appleMusicId == "111")
        #expect(CatalogBackfill.acceptedMatch(for: song, in: resolution(candidate("111", durationMs: 182_000), .check)) == nil)
        // A sped-up mix is another recording.
        #expect(CatalogBackfill.acceptedMatch(for: song, in: resolution(candidate("111", durationMs: 150_000), .exact)) == nil)
        // A length on one side only can't disagree.
        #expect(CatalogBackfill.acceptedMatch(for: bareSong(durationMs: nil), in: resolution(candidate("111", durationMs: 150_000), .exact)) != nil)
        #expect(CatalogBackfill.acceptedMatch(for: song, in: resolution(nil, nil)) == nil)
    }

    @Test("A doubtful match counts when a pick has the song's own title, artist and length")
    func sameRecording() {
        // "Cola": eight versions by the same artists, so the matcher wants a look; only one is 3:44.
        let song = bareSong(title: "Cola", artist: "CamelPhat & Elderbrook", durationMs: 223_900)
        let original = candidate("1", "Cola", artist: "CamelPhat & Elderbrook", durationMs: 223_869)
        let clubMix = candidate("2", "Cola (Club Mix)", artist: "CamelPhat & Elderbrook", durationMs: 415_652)
        let otherArtists = candidate("3", "Cola", artist: "CamelPhat, Elderbrook & ARTBAT", durationMs: 223_000)
        func doubtful(_ picks: [CatalogCandidate]) -> CatalogResolution {
            CatalogResolution(
                reference: CatalogBackfill.reference(title: "Cola", artist: "CamelPhat & Elderbrook", id: "r0"),
                choice: picks.first, confidence: .check, alternatives: picks
            )
        }
        #expect(CatalogBackfill.acceptedMatch(for: song, in: doubtful([clubMix, original]))?.appleMusicId == "1")
        #expect(CatalogBackfill.acceptedMatch(for: song, in: doubtful([clubMix, otherArtists])) == nil)
        // Off by more than two seconds: another edit.
        var shorter = song
        shorter.durationMs = 219_000
        #expect(CatalogBackfill.acceptedMatch(for: shorter, in: doubtful([original])) == nil)
        // With no length of its own, a doubt stays a doubt.
        var noLength = song
        noLength.durationMs = nil
        #expect(CatalogBackfill.acceptedMatch(for: noLength, in: doubtful([original])) == nil)
        // A lookup that failed never counts.
        var failed = doubtful([original])
        failed.didFail = true
        #expect(CatalogBackfill.acceptedMatch(for: song, in: failed) == nil)
    }

    @Test("Gaps fill; nothing the user set changes")
    func fillsGapsOnly() {
        var song = bareSong(id: "am:1440818797", appleMusicId: "1440818797")
        song.title = "All I Need (my edit)"
        song.notes = "Opener"
        song.bpmOverride = 124
        song.genres = ["Tech House"]
        let filled = song.fillingCatalogGaps(from: candidate("1440818797", "All I Need", durationMs: 200_000))
        #expect(filled.title == "All I Need (my edit)")
        #expect(filled.artist == "RICHIE ROZEX")
        #expect(filled.notes == "Opener")
        #expect(filled.bpmOverride == 124)
        #expect(filled.genres == ["Tech House"])
        #expect(filled.durationMs == 180_000)
        #expect(filled.previewURL == "https://audio-ssl.itunes.apple.com/1440818797.m4a")
        #expect(filled.artworkURL == "https://is1.mzstatic.com/1440818797/{w}x{h}bb.jpg")
        #expect(filled.url == "https://music.apple.com/us/song/1440818797")
        #expect(filled.isrc == "USRC10818797")
        #expect(filled.album == "Album 1440818797")
        #expect(filled.releaseDate == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(filled.id == song.id)
        #expect(filled.updatedAt == song.updatedAt)
    }

    @Test("A preview or art already there stays")
    func keepsExisting() {
        var song = bareSong(id: "am:1440818797", appleMusicId: "1440818797")
        song.previewURL = "https://example.com/mine.m4a"
        let filled = song.fillingCatalogGaps(from: candidate("1440818797"))
        #expect(filled.previewURL == "https://example.com/mine.m4a")
        #expect(filled.artworkURL != nil)
    }

    @Test("Another catalog song changes nothing")
    func otherSong() {
        let song = bareSong(id: "am:1440818797", appleMusicId: "1440818797")
        #expect(song.fillingCatalogGaps(from: candidate("222")) == song)
    }

    @Test("A Mac library ID and its link give way to the real ones")
    func replacesBogusID() {
        var song = bareSong(id: "am:2705067781991102266", appleMusicId: "2705067781991102266")
        song.url = "https://music.apple.com/us/song/2705067781991102266"
        let filled = song.fillingCatalogGaps(from: candidate("1440818797"))
        #expect(filled.appleMusicId == "1440818797")
        #expect(filled.url == "https://music.apple.com/us/song/1440818797")
    }

    @Test("A placeholder or a Mac library ID moves to the am: ID; a real one stays")
    func rekeys() {
        let match = candidate("1440818797")
        #expect(bareSong(id: "local:1").catalogRekeyID(for: match) == "am:1440818797")
        #expect(bareSong(id: "isrc:USRC10818797").catalogRekeyID(for: match) == "am:1440818797")
        #expect(bareSong(id: "am:2705067781991102266").catalogRekeyID(for: match) == "am:1440818797")
        #expect(bareSong(id: "am:1440818797").catalogRekeyID(for: match) == nil)
        #expect(bareSong(id: "am:999").catalogRekeyID(for: match) == nil)
    }
}

@Suite("Catalog backfill: asking")
struct CatalogBackfillLookUpTests {
    @Test("Songs with IDs go in one lookup; a failed batch fails only its songs")
    func byIDBatch() async {
        let source = FakeCatalog(lookUp: { ids in
            CatalogLookup(found: [candidate("111")], failedIDs: ids.filter { $0 == "333" }, error: Boom())
        })
        let songs = ["111", "222", "333"].map { (id: String) in bareSong(id: "am:" + id, appleMusicId: id) }
        let results = await collect(songs, source)
        #expect(results["am:111"] == .found(candidate("111")))
        #expect(results["am:222"] == .notFound)
        #expect(results["am:333"] == .failed)
        #expect(source.lookUps.value == [["111", "222", "333"]])
        #expect(source.resolved.value.isEmpty)
    }

    @Test("Songs without go by name, and only a sure match counts")
    func byName() async {
        let source = FakeCatalog(resolve: { reference in
            switch reference.titleHint {
            case "Sure": CatalogResolution(reference: reference, choice: candidate("111", durationMs: 180_000), confidence: .exact)
            case "Doubtful": CatalogResolution(reference: reference, choice: candidate("222"), confidence: .check)
            default: CatalogResolution(reference: reference, didFail: true)
            }
        })
        let songs = [
            bareSong(id: "local:a", title: "Sure"), bareSong(id: "local:b", title: "Doubtful"), bareSong(id: "local:c", title: "Offline"),
            bareSong(id: "local:d", title: "From djay", origin: .djay),
        ]
        let results = await collect(songs, source)
        #expect(results["local:a"] == .found(candidate("111", durationMs: 180_000)))
        #expect(results["local:b"] == .notFound)
        #expect(results["local:c"] == .failed)
        #expect(results["local:d"] == nil)
        #expect(source.resolved.value.sorted() == ["Doubtful", "Offline", "Sure"])
        #expect(source.lookUps.value.isEmpty)
    }

    private func collect(_ songs: [Song], _ source: FakeCatalog) async -> [String: CatalogBackfill.Result] {
        let results = Box<[String: CatalogBackfill.Result]>([:])
        await CatalogBackfill.lookUp(songs, in: source) { id, result in results.mutate { $0[id] = result } }
        return results.value
    }
}

/// A catalog that answers from closures and records what it was asked.
private final class FakeCatalog: CatalogBackfillSource, @unchecked Sendable {
    let lookUps = Box<[[String]]>([])
    let resolved = Box<[String]>([])
    private let lookUpAnswer: @Sendable ([String]) -> CatalogLookup
    private let resolveAnswer: @Sendable (ParsedNotes.Reference) -> CatalogResolution

    init(
        lookUp: @escaping @Sendable ([String]) -> CatalogLookup = { _ in CatalogLookup() },
        resolve: @escaping @Sendable (ParsedNotes.Reference) -> CatalogResolution = { CatalogResolution(reference: $0) }
    ) {
        lookUpAnswer = lookUp
        resolveAnswer = resolve
    }

    func lookUp(ids: [String]) async -> CatalogLookup {
        lookUps.mutate { $0.append(ids) }
        return lookUpAnswer(ids)
    }

    func resolve(_ reference: ParsedNotes.Reference, isrc: String?, artistFallback: Bool) async -> CatalogResolution {
        resolved.mutate { $0.append(reference.titleHint ?? "") }
        return resolveAnswer(reference)
    }
}

/// A value several tasks may write, behind a lock.
private final class Box<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value

    init(_ value: Value) {
        stored = value
    }

    var value: Value {
        lock.withLock { stored }
    }

    func mutate(_ change: (inout Value) -> Void) {
        lock.withLock { change(&stored) }
    }
}

/// Answers each request from a script, as the iTunes client tests do.
private final class ScriptedNetwork: @unchecked Sendable {
    typealias Answer = (status: Int, body: Data)
    private let lock = NSLock()
    private var script: [Answer]
    private var asked = 0

    init(_ script: [Answer]) {
        self.script = script
    }

    var fetch: ITunesClient.Fetch {
        { [self] url in
            let answer = lock.withLock { () -> Answer in
                asked += 1
                return script.count > 1 ? script.removeFirst() : script[0]
            }
            return (answer.body, HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: nil)!)
        }
    }

    var count: Int { lock.withLock { asked } }
}
