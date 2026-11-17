import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

/// The JSON backup, field for field (docs/spec/data-model.md, Backups and imports): a whole library written by
/// `BackupExporter`, opened by `BackupImporter` in a fresh database, comes back as the same songs, transitions,
/// sets, chains, ideas and aliases. `BackupImporterTests` and `RealLibraryTests` check the file bytes of small
/// libraries; these add a library that has been lived in (sets, a chain, edits, a re-keyed song, deletions), and
/// Nick's own library under it.
///
/// Comparisons are booleans, so a failure says which part differs and never prints a song: Nick's library is
/// personal.
@Suite("JSON backup round trip")
struct BackupRoundTripTests {
    static let hasLibrary = StoreFixture.exists(StoreFixture.realLibrary)
    static let hasEnriched = StoreFixture.exists(StoreFixture.enrichedLibrary)

    let exportedAt = StoreFixture.date(500_000)
    let workedAt = StoreFixture.date(90_000)

    // MARK: - A synthetic library with everything in it

    /// 24 songs with every field filled in some of them, names that need care (accents, an emoji, quotes), and
    /// a chain of transitions through them.
    func syntheticLibrary() throws -> StarhopDatabase {
        let database = try StarhopDatabase.inMemory()
        let names = ["Łaszewo", "Tiësto & Friends", "Café del Mar", "\"Quoted\" Title", "Comma, Song", "🔥 Fire", "Plain"]
        for n in 0..<24 {
            let key = MusicalKey(tonic: n % 12, mode: n % 2 == 0 ? .major : .minor)
            var song = Song(
                id: n % 3 == 0 ? "local:song\(n)" : "am:\(1000 + n)",
                title: names[n % names.count] + " \(n)",
                artist: n % 5 == 0 ? "" : "Artist \(n % 4)",
                album: "Album \(n % 3)",
                durationMs: n % 4 == 0 ? nil : 180_000 + n * 1_000,
                durationSource: n % 3 == 0 ? nil : .appleMusic,
                isrc: n % 2 == 0 ? "USX9P24\(String(format: "%05d", n))" : nil,
                appleMusicId: n % 3 == 0 ? nil : String(1000 + n),
                artworkURL: "https://example.com/art/\(n)/{w}x{h}bb.jpg",
                previewURL: n % 2 == 0 ? "https://example.com/\(n).m4a" : nil,
                url: n % 3 == 0 ? nil : "https://music.apple.com/us/song/\(1000 + n)",
                genres: n % 2 == 0 ? ["House", "Dance"] : [],
                releaseDate: StoreFixture.date(Double(n) * 86_400),
                explicit: n % 7 == 0,
                refs: SongRefs(spotifyURI: n == 3 ? "spotify:track:abc" : nil, rekordboxTrackID: n == 4 ? "4242" : nil),
                bpm: ResolvedValue(
                    value: 120 + Double(n) / 2, source: n % 2 == 0 ? .rekordbox : .previewEstimate,
                    confidence: 0.8, candidates: [120 + Double(n) / 2, 60 + Double(n) / 4], date: StoreFixture.date(Double(n))
                ),
                key: n % 6 == 0 ? nil : ResolvedValue(value: key, source: .djay, confidence: 0.9, candidates: [key], date: StoreFixture.date(Double(n))),
                energy: n % 5 == 0 ? nil : ResolvedValue(value: 1 + n % 10, source: .previewEstimate, confidence: 0.5, date: StoreFixture.date(Double(n))),
                bpmOverride: n == 7 ? 128 : nil,
                keyOverride: n == 8 ? MusicalKey(tonic: 2, mode: .major) : nil,
                energyOverride: n == 9 ? 9 : nil,
                rating: n % 4 == 1 ? Rating(4) : nil,
                notes: n % 3 == 1 ? "Notes for \(n), with \"quotes\"\nand a second line" : "",
                tags: n % 4 == 2 ? ["opener", "vocal"] : [],
                cues: SongCues(mixIn: n % 2 == 0 ? 16 : nil, mixOut: n % 2 == 0 ? 180.5 : nil),
                origin: n % 3 == 2
                    ? SongOrigin(kind: .notes, label: "Note 1", raw: "line \(n)", confidence: .check, alternatives: [
                        CatalogCandidate(appleMusicId: "9\(n)", title: "Alt \(n)", artist: "Other", durationMs: 100_000, isrc: "ALT\(n)", genres: ["Pop"], explicit: true),
                    ])
                    : nil,
                addedAt: StoreFixture.date(Double(n)),
                updatedAt: StoreFixture.date(Double(n) + 5)
            )
            if n % 3 == 0 { song.durationSource = nil }
            try database.songs.save(song)
        }
        let ids = try database.songs.songs().map(\.id).sorted()
        for n in 0..<14 {
            try database.transitions.save(Transition(
                from: ids[n], to: ids[n + 1], kind: n == 5 ? .mashup : .transition, rating: Rating(n % 6),
                technique: n % 3 == 0 ? Technique.allCases[n % Technique.allCases.count] : nil, bars: n % 2 == 0 ? 16 : nil,
                outAt: n % 4 == 0 ? 170.5 : nil, inAt: n % 4 == 0 ? 4 : nil, notes: n % 2 == 1 ? "Notes \(n), \"quoted\"" : "",
                status: TransitionStatus.allCases[n % 4], source: TransitionSource.allCases[n % TransitionSource.allCases.count],
                starred: n % 5 == 0, createdAt: StoreFixture.date(100 + Double(n)), updatedAt: StoreFixture.date(200 + Double(n))
            ))
        }
        for n in 0..<7 {
            try database.ideas.save(Idea(
                id: "idea:\(n)", text: "Idea \(n) – dig into \"Łaszewo\"", kind: Idea.Kind.allCases[n % Idea.Kind.allCases.count],
                source: n % 2 == 0 ? "Note \(n)" : nil, createdAt: StoreFixture.date(300 + Double(n))
            ), at: StoreFixture.date(300 + Double(n)))
        }
        return database
    }

    /// What a library collects from use, through the app's own editing calls: a set with notes, a venue, a date,
    /// a planned length and an energy shape, with a song in it twice; a chain; an edited transition and a new
    /// mashup; songs with the DJ's own notes; a re-keyed song (which leaves an alias); and things deleted (a
    /// song, a transition, a set and an idea), which a backup leaves out.
    @discardableResult
    func live(in database: StarhopDatabase) throws -> (deletedIDs: [String], setCount: Int) {
        let editor = database.editor
        let ids = try database.songs.songs().map(\.id).sorted()
        #expect(ids.count >= 24, "the work below needs 24 songs")

        let friday = try editor.createSetlist(name: "Friday, \"late\"", kind: .set, songIDs: Array(ids[0..<8]), at: workedAt)
        try editor.updateSetlist(id: friday.id, at: workedAt) {
            $0.notes = "Warm room\nSecond line"
            $0.venue = "The Basement"
            $0.date = StoreFixture.date(86_400 * 5)
            $0.targetMinutes = 60
            $0.energyShape = [3, 5, 7, 9, 6]
        }
        try editor.addToSetlist(id: friday.id, songIDs: [ids[0]], at: workedAt)
        let chain = try editor.createSetlist(name: "Warm up", kind: .chain, songIDs: Array(ids[8..<11]), at: workedAt)
        try editor.updateSetlist(id: chain.id, at: workedAt) { $0.notes = "Opening trio" }
        let spare = try editor.createSetlist(name: "Spare", kind: .set, songIDs: [ids[12]], at: workedAt)

        let first = try #require(try database.transitions.all().sorted { $0.id < $1.id }.first { $0.from != ids[6] })
        try editor.updateTransition(id: first.id, at: workedAt) {
            $0.rating = 5
            $0.technique = .spinback
            $0.bars = 8
            $0.outAt = 170
            $0.inAt = 4
            $0.notes = "Ride the break"
            $0.status = .played
            $0.starred = true
        }
        try editor.addTransition(
            from: ids[2], to: ids[20], kind: .mashup,
            filling: Transition(from: ids[2], to: ids[20], kind: .mashup, rating: 4, technique: .acapella, notes: "Vocal over the drop", status: .tested, createdAt: workedAt),
            at: workedAt
        )

        var song = try #require(try database.songs.song(id: ids[3]))
        song.notes = "My own notes"
        song.tags = ["closer"]
        song.bpmOverride = 127.5
        song.updatedAt = workedAt
        try database.songs.save(song)

        // A song gains a better ID: its transitions and set slots move, and an alias is left behind.
        let old = try #require(try database.songs.song(id: ids[15]))
        let better = Song(id: "isrc:USTEST0000015", title: old.title, artist: old.artist, isrc: "USTEST0000015", addedAt: workedAt)
        _ = try #require(try database.songs.replace(old.id, with: better, at: workedAt))

        // Deleted: a song with its transitions, a transition, a set and an idea.
        _ = try editor.deleteSongs(ids: [ids[22]], at: workedAt)
        let spareTransition = try #require(try database.transitions.all().first { $0.from == ids[6] && $0.to == ids[7] })
        _ = try editor.deleteTransition(id: spareTransition.id, at: workedAt)
        _ = try editor.deleteSetlist(id: spare.id, at: workedAt)
        _ = try editor.deleteIdea(id: "idea:0", at: workedAt)
        return ([ids[22], spareTransition.id, spare.id, "idea:0"], 2)
    }

    // MARK: - What a round trip has to keep

    /// Exports `database`, opens the file in a fresh database, and checks the two hold the same library.
    /// Returns the file's bytes.
    @discardableResult
    func roundTrip(_ database: StarhopDatabase, fileName: String = "Starhop backup 2026-11-17.starhop.json") throws -> Data {
        let data = try database.exporter.exportData(exportedAt: exportedAt)
        let before = try database.exporter.snapshot()

        let restored = try StarhopDatabase.inMemory()
        let summary = try restored.importer.importData(data, fileName: fileName, at: StoreFixture.date(600_000))
        let after = try restored.exporter.snapshot()

        let sameSongs = before.songs == after.songs
        let sameTransitions = before.transitions == after.transitions
        let sameSets = before.setlists == after.setlists
        let sameIdeas = before.ideas == after.ideas
        let sameAliases = before.aliases == after.aliases
        #expect(sameSongs, "songs come back field for field")
        #expect(sameTransitions, "transitions come back field for field")
        #expect(sameSets, "sets and chains come back field for field")
        #expect(sameIdeas, "ideas come back field for field")
        #expect(sameAliases, "aliases come back")

        #expect(summary.songs.added == before.songs.count && summary.songs.updated == 0 && summary.songs.unchanged == 0)
        #expect(summary.transitions.added == before.transitions.count)
        #expect(summary.setlists.added == before.setlists.count)
        #expect(summary.ideas.added == before.ideas.count)
        #expect(summary.skippedTransitions == 0 && summary.rekeyedSongs == 0)

        let sameBytes = try restored.exporter.exportData(exportedAt: exportedAt) == data
        #expect(sameBytes, "the restored library writes the same file")
        return data
    }

    /// The file says what it is, in the words `BackupFile.read` checks.
    func checkHeader(_ data: Data, songs: Int, transitions: Int, sets: Int, ideas: Int) throws {
        let file = try BackupFile.read(data)
        guard case let .native(backup) = file else {
            Issue.record("the export isn't a native backup")
            return
        }
        #expect(backup.app == "starhop" && backup.version == 2)
        #expect(backup.songs.count == songs && backup.transitions.count == transitions)
        #expect(backup.sets.count == sets && backup.ideas.count == ideas)

        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["app"] as? String == "starhop")
        #expect(object["version"] as? Int == 2)
        #expect(object["exportedAt"] as? Int64 == EpochMilliseconds.milliseconds(exportedAt), "dates are epoch milliseconds, as in the web bundle")
        #expect(Set(object.keys) == ["app", "version", "exportedAt", "songs", "transitions", "sets", "ideas", "aliases"])
        #expect(StarhopStore.bundleAppNames.contains("starhop"))
    }

    // MARK: - The tests

    @Test("A library with every field set comes back the same, in a fresh database")
    func syntheticLibraryRoundTrips() throws {
        let database = try syntheticLibrary()
        #expect(try database.songs.count() == 24 && database.transitions.count() == 14 && database.ideas.count() == 7)
        let data = try roundTrip(database)
        try checkHeader(data, songs: 24, transitions: 14, sets: 0, ideas: 7)
    }

    @Test("A library that's been lived in comes back the same: sets, a chain, edits, an alias; deletions stay out")
    func livedInLibraryRoundTrips() throws {
        let database = try syntheticLibrary()
        let deleted = try live(in: database)
        let snapshot = try database.exporter.snapshot()
        #expect(snapshot.setlists.count == deleted.setCount)
        #expect(snapshot.setlists.map(\.kind).sorted { $0.rawValue < $1.rawValue } == [.chain, .set])
        #expect(snapshot.aliases.count == 1)
        #expect(snapshot.ideas.count == 6 && snapshot.songs.count == 23)

        let data = try roundTrip(database)
        try checkHeader(data, songs: snapshot.songs.count, transitions: snapshot.transitions.count, sets: 2, ideas: 6)

        // Nothing deleted is in the file, and what the set holds is what the DJ built.
        let text = String(decoding: data, as: UTF8.self)
        for id in deleted.deletedIDs {
            #expect(!text.contains("\"\(id)\""), "a deleted record stays out of the backup")
        }
        let restored = try StarhopDatabase.inMemory()
        try restored.importer.importData(data, at: StoreFixture.date(600_000))
        let friday = try #require(try restored.setlists.all().first { $0.kind == .set })
        #expect(friday.items.count == 9 && friday.songIDs.first == friday.songIDs.last, "a song in the set twice is in the backup twice")
        #expect(friday.venue == "The Basement" && friday.targetMinutes == 60 && friday.energyShape == [3, 5, 7, 9, 6])
        #expect(friday.date == StoreFixture.date(86_400 * 5))
        #expect(friday.notes == "Warm room\nSecond line" && friday.name == "Friday, \"late\"")
    }

    @Test("Opening a backup in the library it came from changes nothing")
    func reopeningChangesNothing() throws {
        let database = try syntheticLibrary()
        try live(in: database)
        let data = try database.exporter.exportData(exportedAt: exportedAt)
        let before = try database.exporter.snapshot()
        let summary = try database.importer.importData(data, at: StoreFixture.date(700_000))
        #expect(summary.songs.added == 0 && summary.songs.updated == 0)
        #expect(summary.transitions.added == 0 && summary.transitions.updated == 0)
        #expect(summary.setlists.added == 0 && summary.setlists.updated == 0)
        #expect(summary.ideas.added == 0 && summary.ideas.updated == 0)
        let same = try database.exporter.snapshot() == before
        #expect(same)
    }

    @Test("An empty library exports a valid, empty backup that opens")
    func emptyLibrary() throws {
        let database = try StarhopDatabase.inMemory()
        let data = try roundTrip(database)
        try checkHeader(data, songs: 0, transitions: 0, sets: 0, ideas: 0)
    }

    @Test("Nick's library, with sets and edits added, round trips", .enabled(if: hasLibrary))
    func nicksLibrary() throws {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importFile(at: StoreFixture.realLibrary)
        #expect(try database.songs.count() == 32 && database.transitions.count() == 14 && database.ideas.count() == 7)

        // As imported: 32 songs, 14 transitions, 7 ideas, no sets.
        let plain = try roundTrip(database)
        try checkHeader(plain, songs: 32, transitions: 14, sets: 0, ideas: 7)

        // After some use: a set, a chain, an edit, a new transition, a deletion.
        try addUse(to: database)
        let snapshot = try database.exporter.snapshot()
        let used = try roundTrip(database)
        try checkHeader(used, songs: snapshot.songs.count, transitions: snapshot.transitions.count, sets: 2, ideas: 6)
        #expect(snapshot.songs.count == 31 && snapshot.setlists.count == 2 && snapshot.ideas.count == 6)
    }

    @Test("Nick's enriched library keeps its preview estimates through a backup", .enabled(if: hasEnriched))
    func nicksEnrichedLibrary() throws {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importFile(at: StoreFixture.enrichedLibrary)
        let estimated = try database.songs.songs().filter { $0.bpm?.source == .previewEstimate }.count
        #expect(estimated > 0)

        let data = try roundTrip(database)
        try checkHeader(data, songs: 32, transitions: 14, sets: 0, ideas: 7)

        // The backup's own name doesn't say ".enriched.", and the sources still come back as they were: a native
        // backup carries each value's source, so only a web bundle's file name matters.
        let restored = try StarhopDatabase.inMemory()
        try restored.importer.importData(data, fileName: "Starhop backup 2026-11-17.starhop.json", at: StoreFixture.date(600_000))
        let kept = try restored.songs.songs().filter { $0.bpm?.source == .previewEstimate }.count
        #expect(kept == estimated)
        #expect(try restored.songs.songs().filter { $0.key?.source == .previewEstimate }.count == database.songs.songs().filter { $0.key?.source == .previewEstimate }.count)
    }

    /// Use on top of a real library of 32 songs: the same kinds of change `live(in:)` makes, on whatever songs
    /// it has.
    private func addUse(to database: StarhopDatabase) throws {
        let editor = database.editor
        let ids = try database.songs.songs().map(\.id).sorted()
        let friday = try editor.createSetlist(name: "Friday", kind: .set, songIDs: Array(ids[0..<8]), at: workedAt)
        try editor.updateSetlist(id: friday.id, at: workedAt) {
            $0.notes = "Warm room"
            $0.venue = "The Basement"
            $0.date = StoreFixture.date(86_400 * 5)
            $0.targetMinutes = 60
        }
        try editor.addToSetlist(id: friday.id, songIDs: [ids[0]], at: workedAt)
        try editor.createSetlist(name: "Warm up", kind: .chain, songIDs: Array(ids[8..<11]), at: workedAt)

        let first = try #require(try database.transitions.all().sorted { $0.id < $1.id }.first)
        try editor.updateTransition(id: first.id, at: workedAt) {
            $0.rating = 5
            $0.technique = .echo
            $0.notes = "Ride the break"
            $0.status = .played
            $0.starred = true
        }
        try editor.addTransition(from: ids[2], to: ids[20], kind: .mashup, at: workedAt)
        _ = try editor.deleteSongs(ids: [ids[30]], at: workedAt)
        _ = try editor.deleteIdea(id: try #require(try database.ideas.all().first).id, at: workedAt)
    }
}
