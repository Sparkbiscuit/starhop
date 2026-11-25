import Foundation
import GRDB
import StarhopCore
import StarhopSources
import Testing
@testable import StarhopStore

/// A made-up djay library going into the store through `SourceImporter`, as the Mac's Import from djay
/// does: matched by Apple Music ID or ISRC, then title and artist; gaps filled, the user's values kept.
@Suite("Importing from djay")
struct DjayImportTests {
    static let importDate = StoreFixture.importDate
    static let laterDate = StoreFixture.date(2 * 86_400)

    static func titleID(_ n: Int) -> String {
        String(format: "%032x", n + 0xD1A000)
    }

    static func key(_ index: Int) -> MusicalKey? {
        DjayKeyMapping.provisional.key(forIndex: index)
    }

    /// Five songs, shaped to meet the fixture backup (StoreFixture.bundle()) in each way a song can.
    static let djay = DjayLibrary(songs: [
        // The backup's am:101, by its catalog ID.
        DjaySong(titleID: titleID(1), title: "Night Drive", artist: "Glass Harbor", duration: 201.2, isrc: "USX9P2400101",
                 appleMusicCatalogID: "101", bpm: 124, keyIndex: 1, key: key(1)),
        // The backup's am:202, by title and artist: djay knows it only from the Apple Music library.
        DjaySong(titleID: titleID(2), title: "Low Tide", artist: "Glass Harbor", duration: 180,
                 bpm: 125.9, keyIndex: 19, key: key(19)),
        // The backup's local:abc, a placeholder with no artist.
        DjaySong(titleID: titleID(3), title: "Warehouse Edit", artist: "", duration: 330, bpm: 130, keyIndex: 0, key: key(0)),
        // New: on Apple Music.
        DjaySong(titleID: titleID(4), title: "Fresh", artist: "New Artist", duration: 190, appleMusicCatalogID: "404",
                 bpm: 128, keyIndex: 2, key: key(2)),
        // New: an ISRC and nothing else.
        DjaySong(titleID: titleID(5), title: "Label Cut", artist: "Label", duration: 240, isrc: "XXA012600005",
                 bpm: 100, keyIndex: 3, key: key(3)),
        // New: no IDs and no analysis.
        DjaySong(titleID: titleID(6), title: "Bare", artist: "Nobody"),
    ])

    static func database(withBackup: Bool = true) throws -> StarhopDatabase {
        let database = try StarhopDatabase.inMemory()
        if withBackup {
            try database.importer.importData(StoreFixture.data(), at: StoreFixture.importDate)
        }
        return database
    }

    @discardableResult
    static func importDjay(
        _ library: DjayLibrary = djay,
        into database: StarhopDatabase,
        confirming suggestions: [DjaySuggestedTransition] = [],
        at date: Date = importDate
    ) throws -> SourceImportReport {
        try database.sourceImporter.importSongs(
            library.songsForImport(at: date),
            transitions: library.transitions(for: suggestions, at: date),
            at: date
        )
    }

    // MARK: - Into an empty library

    @Test("Into an empty library: every song added under its best ID, with djay's values at tier 1")
    func emptyLibrary() throws {
        let database = try Self.database(withBackup: false)
        let report = try Self.importDjay(into: database)
        #expect(report.summary.songs == ImportSummary.Counts(added: 6))
        #expect(report.matches.isEmpty)
        #expect(report.songsWithBPMAndKey == 5)

        let night = try #require(try database.songs.song(id: "am:101"))
        #expect(night.bpm == ResolvedValue(value: 124, source: .djay, confidence: 1, date: Self.importDate))
        #expect(night.key?.value == MusicalKey(tonic: 9, mode: .minor) && night.key?.source == .djay)
        #expect(night.durationMs == 201_200 && night.durationSource == .djay)
        #expect(night.isrc == "USX9P2400101" && night.appleMusicId == "101")
        #expect(night.refs.djayTitleID == Self.titleID(1))
        #expect(night.origin?.kind == .djay)
        #expect(night.addedAt == Self.importDate)

        #expect(try database.songs.song(id: "isrc:XXA012600005")?.title == "Label Cut")
        let localID = SongID.local(try #require(UUID(uuidString: "00000000-0000-0000-0000-000000d1a006")))
        let bare = try #require(try database.songs.song(id: localID))
        #expect(bare.bpm == nil && bare.key == nil && bare.durationMs == nil)
        #expect(report.songIDs[localID] == localID)
    }

    @Test("Importing the same library again changes nothing")
    func reimport() throws {
        let database = try Self.database(withBackup: false)
        try Self.importDjay(into: database)
        let before = try database.songs.songs()
        let again = try Self.importDjay(into: database, at: Self.laterDate)
        #expect(again.summary.songs == ImportSummary.Counts(unchanged: 6))
        #expect(again.matches[.songID] == 6)
        #expect(again.openingReport(named: "djay").isNothingNew)
        #expect(try database.songs.songs() == before, "not even updatedAt moves")
    }

    // MARK: - Onto songs the library has

    @Test("Matched by catalog ID: djay's BPM and key replace the backup's, and nothing of the user's moves")
    func matchedByCatalogID() throws {
        let database = try Self.database()
        let before = try #require(try database.songs.song(id: "am:101"))
        #expect(before.bpm?.source == .previewEstimate)
        let report = try Self.importDjay(into: database)
        #expect(report.songIDs["am:101"] == "am:101")

        let after = try #require(try database.songs.song(id: "am:101"))
        #expect(after.bpm?.value == 124 && after.bpm?.source == .djay, "tier 1 replaces the web's preview estimate")
        #expect(after.key?.source == .djay)
        #expect(after.title == before.title && after.artist == before.artist && after.album == before.album)
        #expect(after.notes == before.notes && after.tags == before.tags && after.rating == before.rating)
        #expect(after.cues == before.cues && after.origin == before.origin)
        #expect(after.durationMs == before.durationMs && after.durationSource == before.durationSource, "the backup's length stays")
        #expect(after.refs.djayTitleID == Self.titleID(1))
        #expect(after.addedAt == before.addedAt)
        #expect(after.updatedAt == Self.importDate)
    }

    @Test("Matched by title and artist: the user's overrides and DJ-software values stay")
    func matchedByName() throws {
        let database = try Self.database()
        let before = try #require(try database.songs.song(id: "am:202"))
        #expect(before.bpmOverride == 126 && before.bpm?.source == .rekordbox)
        let report = try Self.importDjay(into: database)
        #expect(report.songIDs[SongID.local(try #require(UUID(uuidString: "00000000-0000-0000-0000-000000d1a002")))] == "am:202")

        let after = try #require(try database.songs.song(id: "am:202"))
        #expect(after.bpmOverride == 126 && after.keyOverride == before.keyOverride, "the user's own values win, always")
        #expect(after.bpm == before.bpm, "rekordbox is tier 1 too, and a different source: kept")
        #expect(after.key == before.key)
        #expect(after.effectiveBPM == 126)
        #expect(after.refs.djayTitleID == Self.titleID(2))
        #expect(after.durationMs == 180_000 && after.durationSource == .djay, "a gap, filled")
        #expect(try database.songs.count() == 6, "no duplicate")
    }

    @Test("A placeholder with no artist is met by title, and gains djay's values")
    func placeholder() throws {
        let database = try Self.database()
        try Self.importDjay(into: database)
        let warehouse = try #require(try database.songs.song(id: "local:abc"))
        #expect(warehouse.bpm?.value == 130 && warehouse.bpm?.source == .djay)
        #expect(warehouse.key?.value == MusicalKey(tonic: 0, mode: .major))
        #expect(warehouse.notes == "Find the vinyl rip")
    }

    @Test("Every way a song is found is counted")
    func matchCounts() throws {
        let database = try Self.database()
        let report = try Self.importDjay(into: database)
        #expect(report.matches == [.songID: 1, .titleAndArtist: 2])
        #expect(report.summary.songs == ImportSummary.Counts(added: 3, updated: 3))
        #expect(report.songsWithBPMAndKey == 5)
        #expect(report.keptDeleted == 0)
        #expect(report.chainStartID != nil)
        #expect(try database.transitions.count() == 3, "history is never saved on its own")
    }

    @Test("Matched by ISRC when the catalog ID differs, as a single and its album track do")
    func matchedByISRC() throws {
        let database = try Self.database()
        let single = DjayLibrary(songs: [
            DjaySong(titleID: Self.titleID(9), title: "Night Drive (Single)", artist: "Glass Harbor", isrc: "usx9p2400101",
                     appleMusicCatalogID: "999", bpm: 123.5, keyIndex: 1, key: Self.key(1)),
        ])
        let report = try Self.importDjay(single, into: database)
        #expect(report.matches == [.isrc: 1])
        #expect(report.songIDs["am:999"] == "am:101")
        #expect(try database.songs.song(id: "am:999") == nil)
        #expect(try database.songs.song(id: "am:101")?.appleMusicId == "101", "the library's catalog ID stays")
    }

    @Test("Matched by djay title ID on a later import, wherever the song went")
    func matchedByTitleID() throws {
        let database = try Self.database(withBackup: false)
        try Self.importDjay(into: database)
        // djay later learns the bare song's ISRC: its best ID changes, but it's the same djay title.
        var later = Self.djay
        later.songs[5].isrc = "XXA012600006"
        let report = try Self.importDjay(later, into: database, at: Self.laterDate)
        #expect(report.matches[.djayTitleID] == 1)
        #expect(report.summary.songs.added == 0)
        let bare = try #require(try database.songs.songs().first { $0.title == "Bare" })
        #expect(bare.isrc == "XXA012600006", "a gap, filled")
    }

    // MARK: - When not to match

    @Test("The same title and artist under another catalog ID is another recording: added, not merged")
    func differentRecording() throws {
        let database = try Self.database()
        let remaster = DjayLibrary(songs: [
            DjaySong(titleID: Self.titleID(7), title: "Night Drive", artist: "Glass Harbor", appleMusicCatalogID: "555", bpm: 90, keyIndex: 4, key: Self.key(4)),
        ])
        let report = try Self.importDjay(remaster, into: database)
        #expect(report.summary.songs.added == 1)
        #expect(try database.songs.song(id: "am:555") != nil)
        #expect(try database.songs.song(id: "am:101")?.bpm?.source == .previewEstimate, "untouched")
    }

    @Test("Two library songs with the same name and no IDs: no guess, the song is added")
    func ambiguousName() throws {
        let database = try Self.database(withBackup: false)
        for n in 1...2 {
            try database.songs.save(Song(id: "local:twin\(n)", title: "Twin", artist: "Pair", addedAt: StoreFixture.date(0)))
        }
        let report = try Self.importDjay(DjayLibrary(songs: [DjaySong(titleID: Self.titleID(8), title: "Twin", artist: "Pair", bpm: 120)]), into: database)
        #expect(report.matches.isEmpty)
        #expect(report.summary.songs.added == 1)
        #expect(try database.songs.count() == 3)
    }

    @Test("Names in other scripts are compared as written, never as empty")
    func otherScripts() throws {
        let database = try Self.database(withBackup: false)
        try database.songs.save(Song(id: "am:1", title: "Love", artist: "宇多田ヒカル", appleMusicId: "1", addedAt: StoreFixture.date(0)))
        let library = DjayLibrary(songs: [
            DjaySong(titleID: Self.titleID(21), title: "Love", artist: "少女時代", bpm: 120),
            DjaySong(titleID: Self.titleID(22), title: "Love", artist: "宇多田ヒカル", bpm: 98),
        ])
        let report = try Self.importDjay(library, into: database)
        #expect(report.matches == [.titleAndArtist: 1])
        #expect(report.summary.songs == ImportSummary.Counts(added: 1, updated: 1))
        #expect(try database.songs.song(id: "am:1")?.bpm?.value == 98)

        #expect(LibrarySongIndex.nameKey("Tiësto") == LibrarySongIndex.nameKey("TIESTO"))
        // TextNormalizer would drop the Æ, so the key keeps the text, folded.
        #expect(LibrarySongIndex.nameKey("Ærger & Glück") == LibrarySongIndex.nameKey("ÆRGER & GLUCK"))
        #expect(LibrarySongIndex.nameKey("Ærger & Glück") != LibrarySongIndex.nameKey("Rger & Glück"))
        #expect(LibrarySongIndex.nameKey("Straße") == "strasse", "ß is one TextNormalizer knows")
        #expect(LibrarySongIndex.nameKey("少女時代") != LibrarySongIndex.nameKey("宇多田ヒカル"))
        #expect(!LibrarySongIndex.nameKey("Кино").isEmpty)
        #expect(LibrarySongIndex.nameKey("Кино") == LibrarySongIndex.nameKey("КИНО"))
        #expect(LibrarySongIndex.nameKey("") == "" && LibrarySongIndex.nameKey(" - ") == "")
    }

    @Test("Two djay titles on one library song: the first one's values hold, and a re-import is nothing new")
    func twoTitlesOneSong() throws {
        let database = try Self.database(withBackup: false)
        let library = DjayLibrary(songs: [
            DjaySong(titleID: Self.titleID(31), title: "Stream", artist: "A", appleMusicCatalogID: "31", bpm: 120, keyIndex: 0, key: Self.key(0)),
            DjaySong(titleID: Self.titleID(32), title: "Stream (file)", artist: "A", appleMusicCatalogID: "31", bpm: 121, keyIndex: 2, key: Self.key(2)),
        ])
        let first = try Self.importDjay(library, into: database)
        #expect(first.summary.songs == ImportSummary.Counts(added: 1, unchanged: 1))
        let song = try #require(try database.songs.song(id: "am:31"))
        #expect(song.bpm?.value == 120 && song.refs.djayTitleID == Self.titleID(31))

        let again = try Self.importDjay(library, into: database, at: Self.laterDate)
        #expect(again.openingReport(named: "djay").isNothingNew)
        #expect(try database.songs.song(id: "am:31") == song)
    }

    @Test("A deleted song under the same ID doesn't hide the live one this djay title already landed on")
    func liveMatchBeatsDeleted() throws {
        let database = try Self.database(withBackup: false)
        // The first import: no catalog ID yet, so a local ID from the title.
        var song = DjaySong(titleID: Self.titleID(41), title: "Later Linked", artist: "B", bpm: 110, keyIndex: 4, key: Self.key(4))
        try Self.importDjay(DjayLibrary(songs: [song]), into: database)
        let localID = song.preferredSongID
        // A duplicate am:41 the user added and deleted.
        try database.songs.save(Song(id: "am:41", title: "Later Linked", artist: "B", appleMusicId: "41", addedAt: StoreFixture.date(10)))
        try database.songs.delete(id: "am:41", at: StoreFixture.date(20))

        song.appleMusicCatalogID = "41"
        song.bpm = 111
        let report = try Self.importDjay(DjayLibrary(songs: [song]), into: database, at: Self.laterDate)
        #expect(report.keptDeleted == 0)
        #expect(report.matches == [.djayTitleID: 1])
        #expect(report.songIDs["am:41"] == localID)
        let live = try #require(try database.songs.song(id: localID))
        #expect(live.bpm?.value == 111, "the same djay title's newer word")
        #expect(live.appleMusicId == "41")
        #expect(try database.songs.song(id: "am:41") == nil)
    }

    @Test("A djay song the user re-keyed still takes djay's newer values")
    func rekeyedDjaySong() throws {
        let database = try Self.database(withBackup: false)
        let bare = Self.djay.songs[5]
        try Self.importDjay(DjayLibrary(songs: [bare]), into: database)
        let localID = bare.preferredSongID
        // The user matched it to Apple Music: re-keyed to am:606.
        let current = try #require(try database.songs.song(id: localID))
        var matched = current
        matched.id = "am:606"
        matched.appleMusicId = "606"
        try database.songs.replace(localID, with: matched, at: StoreFixture.date(86_500))

        var analyzed = bare
        analyzed.bpm = 124
        analyzed.keyIndex = 9
        analyzed.key = Self.key(9)
        let report = try Self.importDjay(DjayLibrary(songs: [analyzed]), into: database, at: Self.laterDate)
        #expect(report.matches == [.songID: 1])
        #expect(report.songIDs[localID] == "am:606")
        let song = try #require(try database.songs.song(id: "am:606"))
        #expect(song.bpm?.value == 124 && song.bpm?.source == .djay)
        #expect(song.key?.value == Self.key(9))
        #expect(try database.songs.count() == 1)
    }

    @Test("Two djay titles with one name stay two songs")
    func djayDuplicates() throws {
        let database = try Self.database(withBackup: false)
        let library = DjayLibrary(songs: [
            DjaySong(titleID: Self.titleID(11), title: "Same", artist: "Name", bpm: 120),
            DjaySong(titleID: Self.titleID(12), title: "Same", artist: "Name", bpm: 121),
        ])
        let report = try Self.importDjay(library, into: database)
        #expect(report.summary.songs.added == 2)
        #expect(Set(report.songIDs.values).count == 2)
    }

    @Test("A song the user deleted stays deleted")
    func deletedStaysDeleted() throws {
        let database = try Self.database()
        try database.songs.delete(id: "am:101", at: StoreFixture.date(86_500))
        let report = try Self.importDjay(into: database)
        #expect(report.keptDeleted == 1)
        #expect(report.songIDs["am:101"] == nil)
        #expect(try database.songs.song(id: "am:101") == nil)
        #expect(try database.songs.count() == 5)
    }

    @Test("A song under an ID the user re-keyed only brings the DJ's details, as a backup's does")
    func rekeyedID() throws {
        let database = try Self.database()
        // The user decided am:101 was the wrong match and moved it to am:111.
        let current = try #require(try database.songs.song(id: "am:101"))
        var moved = current
        moved.id = "am:111"
        moved.appleMusicId = "111"
        try database.songs.replace("am:101", with: moved, at: StoreFixture.date(86_500))
        let before = try #require(try database.songs.song(id: "am:111"))

        let report = try Self.importDjay(DjayLibrary(songs: [Self.djay.songs[0]]), into: database)
        #expect(report.matches == [.songID: 1])
        #expect(report.songIDs["am:101"] == "am:111")
        #expect(try database.songs.song(id: "am:111") == before, "djay's 101 is the recording the user said this isn't")
    }

    // MARK: - The same source's newer word

    @Test("A djay value is refreshed by a newer djay value, as after calibrating the key table")
    func refreshFromSameSource() throws {
        let database = try Self.database(withBackup: false)
        try Self.importDjay(into: database)
        let calibrated = try #require(DjayKeyMapping(name: "test", isProvisional: false, keys: DjayKeyMapping.provisional.keys.reversed()))
        var library = Self.djay
        for index in library.songs.indices {
            library.songs[index].key = library.songs[index].keyIndex.flatMap(calibrated.key(forIndex:))
        }
        library.songs[0].bpm = 124.5
        let report = try Self.importDjay(library, into: database, at: Self.laterDate)
        #expect(report.summary.songs == ImportSummary.Counts(updated: 5, unchanged: 1))
        let night = try #require(try database.songs.song(id: "am:101"))
        #expect(night.key?.value == calibrated.key(forIndex: 1))
        #expect(night.key?.date == Self.laterDate)
        #expect(night.bpm?.value == 124.5)
        #expect(night.updatedAt == Self.laterDate)
    }

    @Test("A refresh never touches the user's override")
    func refreshKeepsOverride() throws {
        let database = try Self.database(withBackup: false)
        try Self.importDjay(into: database)
        var night = try #require(try database.songs.song(id: "am:101"))
        night.keyOverride = MusicalKey(tonic: 4, mode: .minor)
        try database.songs.save(night)
        var library = Self.djay
        library.songs[0].key = MusicalKey(tonic: 7, mode: .major)
        try Self.importDjay(library, into: database, at: Self.laterDate)
        let after = try #require(try database.songs.song(id: "am:101"))
        #expect(after.keyOverride == MusicalKey(tonic: 4, mode: .minor))
        #expect(after.effectiveKey == MusicalKey(tonic: 4, mode: .minor))
        #expect(after.key?.value == MusicalKey(tonic: 7, mode: .major))
    }

    // MARK: - History

    @Test("Confirmed suggestions save as transitions between the library's songs; others don't")
    func confirmedSuggestions() throws {
        let database = try Self.database()
        let played = Date(timeIntervalSinceReferenceDate: 815_000_000)
        let suggestions = [
            // Night Drive into Low Tide: the backup already has it, tested, so there's nothing to add.
            DjaySuggestedTransition(fromTitleID: Self.titleID(1), toTitleID: Self.titleID(2), sessionCount: 2, playCount: 2, firstPlayed: played, lastPlayed: played),
            // Fresh into Label Cut: new.
            DjaySuggestedTransition(fromTitleID: Self.titleID(4), toTitleID: Self.titleID(5), sessionCount: 1, playCount: 1, firstPlayed: played, lastPlayed: played),
        ]
        let report = try Self.importDjay(into: database, confirming: suggestions)
        #expect(report.summary.transitions == ImportSummary.Counts(added: 1, unchanged: 1))
        #expect(report.summary.skippedTransitions == 0)

        let saved = try #require(try database.transitions.transition(id: TransitionID.make(from: "am:404", to: "isrc:XXA012600005", kind: .transition)))
        #expect(saved.source == .djayHistory && saved.status == .tested)
        let existing = try #require(try database.transitions.transition(id: StoreFixture.first))
        #expect(existing.status == .tested, "it was already tested; a status never moves back")
        #expect(existing.source == .notes, "the backup's own source stays")
        #expect(existing.rating == Rating(3))
    }

    @Test("A confirmed suggestion onto a deleted song is skipped")
    func suggestionOntoDeletedSong() throws {
        let database = try Self.database()
        try database.songs.delete(id: "am:101", at: StoreFixture.date(86_500))
        let played = Date(timeIntervalSinceReferenceDate: 815_000_000)
        let suggestion = DjaySuggestedTransition(fromTitleID: Self.titleID(1), toTitleID: Self.titleID(4), sessionCount: 1, playCount: 1, firstPlayed: played, lastPlayed: played)
        let report = try Self.importDjay(into: database, confirming: [suggestion])
        #expect(report.summary.skippedTransitions == 1)
        #expect(report.summary.transitions.added == 0)
    }

    @Test("One transaction: a failure part way leaves the library as it was")
    func oneTransaction() throws {
        let database = try Self.database()
        let before = try database.songs.songs()
        // The database refuses the last new song, after the others have been merged and added.
        try database.writer.write { db in
            try db.execute(sql: "CREATE TEMP TRIGGER refuse BEFORE INSERT ON song WHEN NEW.title = 'Bare' BEGIN SELECT RAISE(ABORT, 'test'); END")
        }
        #expect(throws: (any Error).self) { try Self.importDjay(into: database) }
        #expect(try database.songs.songs() == before)
    }
}
