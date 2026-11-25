import Foundation
import Testing
@testable import StarhopCore

/// A big import no longer waits for matching (Nick pass, 2026-11-25: a folder of 150 music files sat at
/// "Matching 0 of 150"): the songs it brings in unmatched are found in Apple Music by the backfill, and a
/// lookup that never answers can't hold the rest.
@Suite("Catalog backfill: songs an import brought in unmatched")
struct CatalogBackfillImportedTests {
    /// A song as a music file's import makes one: its own title, artist, ISRC and length, nothing from Apple Music.
    private func imported(
        _ id: String, kind: SongOrigin.Kind = .file, confidence: SongOrigin.MatchConfidence? = nil, isrc: String? = nil
    ) -> Song {
        Song(
            id: id, title: "Crate Track \(id)", artist: "Crate Artist \(id)", durationMs: 200_000, durationSource: .file, isrc: isrc,
            origin: SongOrigin(kind: kind, label: "Crate", confidence: confidence), addedAt: Date(timeIntervalSince1970: 1_000)
        )
    }

    @Test("A file or CSV song the import never asked the catalog about is looked up by title and artist, ISRC first")
    func unmatchedImportsAreLookedUp() throws {
        for kind in [SongOrigin.Kind.file, .csv] {
            let plan = try #require(CatalogBackfill.plan(for: imported("1", kind: kind, isrc: "QZABC2600001")))
            guard case let .byName(reference, isrc) = plan else { Issue.record("expected byName"); return }
            #expect(reference.query == "Crate Track 1 Crate Artist 1")
            #expect(isrc == "QZABC2600001")
        }
    }

    @Test("One the review asked the catalog about, or the person chose for, is left as it is: a late match never replaces a choice")
    func choicesAreLeftAlone() {
        for kind in [SongOrigin.Kind.file, .csv] {
            // Matched sure, matched with doubt, or typed as the file has it after nothing was found.
            #expect(CatalogBackfill.plan(for: imported("1", kind: kind, confidence: .exact)) == nil)
            #expect(CatalogBackfill.plan(for: imported("2", kind: kind, confidence: .check)) == nil)
        }
    }

    @Test("A rekordbox song, from the file the way it's always been, is still never matched by name")
    func rekordboxIsNot() {
        #expect(CatalogBackfill.plan(for: imported("1", kind: .rekordbox)) == nil)
        #expect(CatalogBackfill.plan(for: imported("1", kind: .djay)) == nil)
    }

    @Test("A song the catalog had no sure match for is marked asked, as an import marks its unmatched rows")
    func notFoundIsMarked() throws {
        for kind in [SongOrigin.Kind.file, .csv] {
            let song = imported("1", kind: kind)
            let marked = try #require(song.markedCatalogNotFound())
            #expect(marked.origin?.confidence == .check)
            #expect(marked.origin?.kind == kind)
            #expect(marked.origin?.label == "Crate")
            #expect(marked.title == song.title)
            // Marked, it is no longer planned: the next launch asks nothing.
            #expect(CatalogBackfill.plan(for: marked) == nil)
            #expect(!CatalogBackfill.isUnmatchedImport(marked))
        }
    }

    @Test("Only an unmatched import is marked: a chosen song, an Apple Music one and a deleted one are not")
    func onlyUnmatchedImportsAreMarked() {
        #expect(imported("1", confidence: .exact).markedCatalogNotFound() == nil)
        #expect(imported("2", confidence: .check).markedCatalogNotFound() == nil)
        #expect(imported("3", kind: .rekordbox).markedCatalogNotFound() == nil)
        #expect(imported("4", kind: .applePlaylist).markedCatalogNotFound() == nil)
        var deleted = imported("5")
        deleted.deletedAt = Date(timeIntervalSince1970: 2_000)
        #expect(deleted.markedCatalogNotFound() == nil)
        var bare = imported("6")
        bare.origin = nil
        #expect(bare.markedCatalogNotFound() == nil)
    }

    @Test("A second launch asks nothing: what the first one found no match for is marked, and is left out")
    func secondLaunchAsksNothing() async throws {
        let source = RecordingSource()
        let launch1 = (1...5).map { imported(String($0), kind: $0 % 2 == 0 ? .csv : .file) }
        let results = Results()
        await CatalogBackfill.lookUp(launch1, in: source) { id, result in results.set(id, result) }
        #expect(source.asked.count == 5)
        for song in launch1 { #expect(results.value(song.id) == .notFound) }

        // The queue writes what `.notFound` meant (SongRepository.markCatalogNotFound does it in the database).
        let launch2 = try launch1.map { try #require($0.markedCatalogNotFound()) }
        let again = RecordingSource()
        let asked = Results()
        await CatalogBackfill.lookUp(launch2, in: again) { id, result in asked.set(id, result) }
        #expect(again.asked.isEmpty)
        #expect(asked.count == 0)
    }

    @Test("A song the import never asked about is looked up in one request, no look through the artist's songs; an Apple Music one keeps it")
    func importsSkipTheArtistFallback() async {
        let source = RecordingSource()
        let songs = [
            imported("1", kind: .file), imported("2", kind: .csv),
            Song(id: "local:3", title: "Crate Track 3", artist: "Crate Artist 3", origin: SongOrigin(kind: .applePlaylist), addedAt: Date(timeIntervalSince1970: 1_000)),
        ]
        await CatalogBackfill.lookUp(songs, in: source) { _, _ in }
        let fallbacks = Dictionary(uniqueKeysWithValues: source.asked.map { ($0.title, $0.artistFallback) })
        #expect(fallbacks["Crate Track 1"] == false)
        #expect(fallbacks["Crate Track 2"] == false)
        #expect(fallbacks["Crate Track 3"] == true)
    }

    private final class RecordingSource: CatalogBackfillSource, @unchecked Sendable {
        struct Ask: Sendable { var title: String; var artistFallback: Bool }
        private let lock = NSLock()
        private var stored: [Ask] = []
        var asked: [Ask] { lock.withLock { stored } }

        func lookUp(ids: [String]) async -> CatalogLookup { CatalogLookup() }

        func resolve(_ reference: ParsedNotes.Reference, isrc: String?, artistFallback: Bool) async -> CatalogResolution {
            lock.withLock { stored.append(Ask(title: reference.titleHint ?? "", artistFallback: artistFallback)) }
            return CatalogResolution(reference: reference)
        }
    }

    @Test("A lookup that never answers is given up on, and the songs after it are still looked up")
    func hungLookupDoesNotHoldTheRest() async {
        let source = HangingSource(hangingTitles: ["Crate Track 3", "Crate Track 6", "Crate Track 9"])
        let songs = (1...12).map { imported(String($0)) }
        let results = Results()
        let clock = ContinuousClock()
        let started = clock.now
        await CatalogBackfill.lookUp(songs, in: source, concurrency: 2, timeLimit: .milliseconds(200)) { id, result in
            results.set(id, result)
        }
        #expect(results.count == 12)
        for hung in ["3", "6", "9"] { #expect(results.value(hung) == .failed, "\(hung)") }
        for fine in ["1", "2", "4", "5", "7", "8", "10", "11", "12"] { #expect(results.value(fine) == .notFound, "\(fine)") }
        #expect(clock.now - started < .seconds(30), "took \(clock.now - started)")
    }

    @Test("A batch lookup by ID that never answers fails its songs at the limit instead of holding the run")
    func hungBatchFails() async {
        let source = HangingSource(hangingTitles: [], hangsOnIDs: true)
        let songs = ["111", "222"].map { (id: String) in
            Song(id: "am:" + id, title: "Song \(id)", artist: "A", appleMusicId: id, addedAt: Date(timeIntervalSince1970: 1_000))
        }
        let results = Results()
        await CatalogBackfill.lookUp(songs, in: source, timeLimit: .milliseconds(200)) { id, result in results.set(id, result) }
        #expect(results.value("am:111") == .failed)
        #expect(results.value("am:222") == .failed)
    }

    private final class Results: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [String: CatalogBackfill.Result] = [:]

        func set(_ id: String, _ result: CatalogBackfill.Result) {
            lock.withLock { stored[id] = result }
        }

        func value(_ id: String) -> CatalogBackfill.Result? {
            lock.withLock { stored[id] }
        }

        var count: Int { lock.withLock { stored.count } }
    }

    private struct HangingSource: CatalogBackfillSource {
        var hangingTitles: Set<String>
        var hangsOnIDs = false

        func lookUp(ids: [String]) async -> CatalogLookup {
            if hangsOnIDs { await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in } }
            return CatalogLookup()
        }

        func resolve(_ reference: ParsedNotes.Reference, isrc: String?, artistFallback: Bool) async -> CatalogResolution {
            if hangingTitles.contains(reference.titleHint ?? "") {
                // Never answers, and never looks at cancellation.
                await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
            }
            return CatalogResolution(reference: reference)
        }
    }
}
