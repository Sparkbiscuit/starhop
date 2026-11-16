import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

@Suite("Repositories")
struct RepositoryTests {
    let day = StoreFixture.date(0)

    func song(_ id: String, _ title: String, artist: String = "X", added seconds: Double = 0) -> Song {
        Song(id: id, title: title, artist: artist, addedAt: StoreFixture.date(seconds))
    }

    @Test("A song survives a trip through its row, every field included")
    func songRoundTrip() throws {
        let database = try StarhopDatabase.inMemory()
        var song = Song(id: "am:1440857781", title: "Say My Name", artist: "ODESZA", addedAt: day)
        song.album = "Remixes"
        song.durationMs = 262_000
        song.durationSource = .appleMusic
        song.isrc = "USRC17607839"
        song.appleMusicId = "1440857781"
        song.artworkURL = "https://example.com/{w}x{h}.jpg"
        song.previewURL = "https://example.com/p.m4a"
        song.url = "https://music.apple.com/us/song/1440857781"
        song.genres = ["Electronic", "Dance"]
        song.releaseDate = Date(timeIntervalSince1970: 1_400_000_000)
        song.explicit = true
        song.refs = SongRefs(spotifyURI: "spotify:track:x", djayTitleID: "42", fileFingerprint: "9-ab")
        song.bpm = ResolvedValue(value: 128.5, source: .rekordbox, confidence: 0.9, candidates: [128.5, 64.25], date: day)
        song.key = ResolvedValue(value: MusicalKey(tonic: 9, mode: .minor), source: .previewEstimate, confidence: 0.4,
                                 candidates: [MusicalKey(tonic: 9, mode: .minor), MusicalKey(tonic: 0, mode: .major)], date: day)
        song.energy = ResolvedValue(value: 6, source: .web, confidence: 0, date: day)
        song.bpmOverride = 64
        song.keyOverride = MusicalKey(tonic: 2, mode: .minor)
        song.energyOverride = 8
        song.rating = 4
        song.notes = "Big room opener"
        song.tags = ["warmup", "vocal"]
        song.cues = SongCues(mixIn: 16, mixOut: 230.5)
        song.origin = SongOrigin(kind: .notes, label: "Friday", raw: "say my name", confidence: .check, alternatives: [
            CatalogCandidate(appleMusicId: "2", title: "Say My Name", artist: "Destiny's Child", releaseDate: day),
        ])
        song.updatedAt = StoreFixture.date(60)
        try database.songs.save(song)
        #expect(try database.songs.song(id: song.id) == song)

        let minimal = self.song("local:x", "Bare")
        try database.songs.save(minimal)
        #expect(try database.songs.song(id: "local:x") == minimal)
    }

    @Test("Rows record the format version")
    func recordVersion() throws {
        let database = try StarhopDatabase.inMemory()
        try database.importer.importData(StoreFixture.data(), at: StoreFixture.importDate)
        try database.reader.read { db in
            for table in ["song", "transition", "setlist", "idea"] {
                let versions = try Int.fetchSet(db, sql: "SELECT DISTINCT v FROM \(table)")
                #expect(versions == [StarhopSchema.recordVersion], "\(table)")
            }
        }
    }

    @Test("The library list sorts by title as Finder does, then artist, then ID")
    func sortedSongs() throws {
        let database = try StarhopDatabase.inMemory()
        for song in [
            song("am:4", "track 10", added: 1), song("am:3", "Track 2", added: 2), song("am:2", "Échappée", added: 3),
            song("am:1", "Alpha", artist: "Zed", added: 4), song("am:5", "Alpha", artist: "Abe", added: 5),
        ] {
            try database.songs.save(song)
        }
        #expect(try database.songs.songs().map(\.id) == ["am:5", "am:1", "am:2", "am:3", "am:4"])
        #expect(try database.songs.songs(order: .artist).map(\.artist) == ["Abe", "X", "X", "X", "Zed"])
        #expect(try database.songs.songs(order: .recentlyAdded).map(\.id) == ["am:5", "am:1", "am:2", "am:3", "am:4"])
    }

    @Test("A tombstoned song drops out of every read but keeps its row")
    func tombstones() throws {
        let database = try StarhopDatabase.inMemory()
        try database.songs.save(song("am:1", "A"))
        try database.songs.save(song("am:2", "B"))
        #expect(try database.songs.delete(id: "am:1", at: StoreFixture.date(99)))
        #expect(try !database.songs.delete(id: "am:1", at: StoreFixture.date(100)))
        #expect(try database.songs.songs().map(\.id) == ["am:2"])
        #expect(try database.songs.song(id: "am:1") == nil)
        #expect(try database.songs.count() == 1)
        let row = try database.reader.read { db in try SongRepository.row(db, id: "am:1") }
        #expect(row?.deletedAt == StoreFixture.date(99))
        #expect(row?.updatedAt == StoreFixture.date(99))
    }

    @Test("A song's page lists what it mixes into and comes from, mashups on both sides")
    func transitionsForASong() throws {
        let database = try StarhopDatabase.inMemory()
        let a = "am:1", b = "am:2", c = "am:3", d = "am:4"
        let ab = Transition(from: a, to: b, rating: 2, createdAt: StoreFixture.date(1))
        let ac = Transition(from: a, to: c, rating: 5, createdAt: StoreFixture.date(2))
        let ad = Transition(from: a, to: d, rating: 2, starred: true, createdAt: StoreFixture.date(3))
        let ca = Transition(from: c, to: a, createdAt: StoreFixture.date(4))
        let mashup = Transition(from: d, to: a, kind: .mashup, rating: 1, createdAt: StoreFixture.date(5))
        for transition in [ab, ac, ad, ca, mashup] {
            try database.transitions.save(transition)
        }
        #expect(try database.transitions.from(songID: a).map(\.id) == [ac.id, ad.id, ab.id, mashup.id])
        #expect(try database.transitions.to(songID: a).map(\.id) == [mashup.id, ca.id])
        #expect(try database.transitions.from(songID: d).map(\.id) == [mashup.id])
        #expect(try database.transitions.to(songID: d).map(\.id) == [ad.id, mashup.id])
        #expect(try database.transitions.all().map(\.id) == [ab.id, ac.id, ad.id, ca.id, mashup.id])

        try database.transitions.delete(id: ac.id, at: StoreFixture.date(9))
        #expect(try database.transitions.from(songID: a).map(\.id) == [ad.id, ab.id, mashup.id])
        #expect(try database.transitions.count() == 4)
    }

    @Test("A transition saved under the wrong ID lands under its derived one")
    func derivedIDs() throws {
        let database = try StarhopDatabase.inMemory()
        let json = #"{"id":"tr:wrong","from":"am:1","to":"am:2","createdAt":0,"updatedAt":0}"#
        let decoded = try BackupJSON.makeDecoder().decode(Transition.self, from: Data(json.utf8))
        #expect(decoded.id == "tr:wrong")
        try database.transitions.save(decoded)
        let derived = TransitionID.make(from: "am:1", to: "am:2", kind: .transition)
        #expect(try database.transitions.all().map(\.id) == [derived])
    }

    @Test("A transition survives a trip through its row")
    func transitionRoundTrip() throws {
        let database = try StarhopDatabase.inMemory()
        let transition = Transition(from: "am:1", to: "am:2", kind: .mashup, rating: 4, technique: .acapella, bars: 32,
                                    outAt: 200.5, inAt: 8, notes: "Vocals over", status: .played, source: .djayHistory,
                                    starred: true, createdAt: day, updatedAt: StoreFixture.date(3))
        try database.transitions.save(transition)
        #expect(try database.transitions.transition(id: transition.id) == transition)
    }

    @Test("Sets, ideas and settings round-trip")
    func otherRecords() throws {
        let database = try StarhopDatabase.inMemory()
        let set = Setlist(id: "set:1", kind: .chain, name: "Peak run", notes: "n", venue: "Basement", date: day,
                          items: [SetItem(itemID: "i1", songID: "am:1", note: "Loop it"), SetItem(itemID: "i2", songID: "am:1")],
                          energyShape: [4, 6, 8], targetMinutes: 12, createdAt: day, updatedAt: StoreFixture.date(8))
        try database.setlists.save(set)
        #expect(try database.setlists.setlist(id: "set:1") == set)
        #expect(try database.setlists.all() == [set])
        #expect(try database.setlists.delete(id: "set:1", at: StoreFixture.date(9)))
        #expect(try database.setlists.all().isEmpty)

        let idea = Idea(id: "idea:1", text: "Mystery Artist", kind: .artist, source: "Note 2", createdAt: day)
        try database.ideas.save(idea, at: day)
        #expect(try database.ideas.all() == [idea])
        #expect(try database.ideas.delete(id: "idea:1", at: StoreFixture.date(2)))
        #expect(try database.ideas.count() == 0)

        #expect(try database.settings.settings() == SyncedSettings())
        let settings = SyncedSettings(keyNotation: .openKey, tempoFoldRange: 85..<170, maxPitchPercent: 8,
                                      assumesKeyLock: false, learnedMixCheckWeights: ["key": 0.4], allowsPreviewEstimates: false)
        try database.settings.save(settings, at: day)
        #expect(try database.settings.settings() == settings)
        #expect(try database.reader.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM syncedSettings") } == 1)
    }

    @Test("The songs observation sees changes as they land", .timeLimit(.minutes(1)))
    func observeSongs() async throws {
        let database = try StarhopDatabase.inMemory()
        var songs = database.songs.observeSongs().values(in: database.reader).makeAsyncIterator()
        #expect(try await songs.next() == [])
        try database.songs.save(song("am:2", "Beta"))
        #expect(try await songs.next()?.map(\.id) == ["am:2"])
        try database.importer.importData(StoreFixture.data(), at: StoreFixture.importDate)
        #expect(try await songs.next()?.map(\.title) == ["Beta", "Low Tide", "Night Drive", "Warehouse Edit"])
    }

    @Test("The transition observations follow a song", .timeLimit(.minutes(1)))
    func observeTransitions() async throws {
        let database = try StarhopDatabase.inMemory()
        var out = database.transitions.observeFrom(songID: "am:101").values(in: database.reader).makeAsyncIterator()
        var into = database.transitions.observeTo(songID: "am:202").values(in: database.reader).makeAsyncIterator()
        var all = database.transitions.observeAll().values(in: database.reader).makeAsyncIterator()
        #expect(try await out.next() == [])
        #expect(try await into.next() == [])
        #expect(try await all.next() == [])
        try database.importer.importData(StoreFixture.data(), at: StoreFixture.importDate)
        #expect(try await out.next()?.map(\.id) == [StoreFixture.first, StoreFixture.mashup])
        #expect(try await into.next()?.map(\.id) == [StoreFixture.first])
        #expect(try await all.next()?.count == 3)
    }
}
