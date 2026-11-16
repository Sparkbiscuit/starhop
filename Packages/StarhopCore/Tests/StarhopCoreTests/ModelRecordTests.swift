import Foundation
import Testing
@testable import StarhopCore

@Suite("Song IDs")
struct SongIDTests {
    @Test("Builds each scheme")
    func schemes() throws {
        #expect(SongID.appleMusic("1440857781") == "am:1440857781")
        #expect(SongID.isrc("US-RC1-76-07839") == "isrc:USRC17607839")
        #expect(SongID.isrc("usrc1 760 7839") == "isrc:USRC17607839")
        #expect(SongID.file(fingerprint: "1234-8fede696fa4e6d30") == "file:1234-8fede696fa4e6d30")
        let uuid = try #require(UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F"))
        #expect(SongID.local(uuid) == "local:e621e1f8-c36c-495a-93fc-0c247a3e6e5f")
    }

    @Test("Reads the scheme and value back")
    func parse() {
        #expect(SongID.scheme(of: "am:1440857781") == .appleMusic)
        #expect(SongID.scheme(of: "isrc:USRC17607839") == .isrc)
        #expect(SongID.scheme(of: "file:1-ab") == .file)
        #expect(SongID.scheme(of: SongID.local()) == .local)
        #expect(SongID.scheme(of: "am:") == nil)
        #expect(SongID.scheme(of: "ln:notes0") == nil)
        #expect(SongID.value(of: "am:1440857781") == "1440857781")
        #expect(SongID.value(of: "tr:e27f621b7354603e") == nil)
    }

    @Test("Prefers Apple Music, then ISRC, then the file, then a placeholder")
    func preferred() {
        #expect(SongID.preferred(appleMusicId: "1", isrc: "USRC17607839", fileFingerprint: "9-ab") == "am:1")
        #expect(SongID.preferred(appleMusicId: nil, isrc: "usrc17607839", fileFingerprint: "9-ab") == "isrc:USRC17607839")
        #expect(SongID.preferred(appleMusicId: "", isrc: "--", fileFingerprint: "9-ab") == "file:9-ab")
        #expect(SongID.scheme(of: SongID.preferred(appleMusicId: nil, isrc: nil, fileFingerprint: "")) == .local)
    }

    @Test("Re-keying only ever moves up the order")
    func upgrades() {
        #expect(SongID.isUpgrade(from: "local:x", to: "am:1"))
        #expect(SongID.isUpgrade(from: "file:9-ab", to: "isrc:USRC17607839"))
        #expect(!SongID.isUpgrade(from: "am:1", to: "isrc:USRC17607839"))
        #expect(!SongID.isUpgrade(from: "am:1", to: "am:2"))
        #expect(!SongID.isUpgrade(from: "am:1", to: "nonsense"))
    }

    @Test("A file fingerprint is the size and the hash of both ends")
    func fingerprint() {
        // printf 'head-bytes' | shasum -a 256 starts 8fede696fa4e6d30
        let fingerprint = SongID.fileFingerprint(byteCount: 1234, head: Array("head-".utf8), tail: Array("bytes".utf8))
        #expect(fingerprint == "1234-8fede696fa4e6d30")
        #expect(SongID.fingerprintSampleByteCount == 262_144)
    }
}

@Suite("Songs")
struct SongTests {
    let added = Date(timeIntervalSince1970: 1_763_164_800)

    func song() -> Song {
        Song(id: SongID.appleMusic("1440857781"), title: "Say My Name", artist: "ODESZA", addedAt: added)
    }

    @Test("A new song starts with plain defaults")
    func defaults() {
        let song = song()
        #expect(song.updatedAt == added)
        #expect(song.album.isEmpty && song.notes.isEmpty && song.tags.isEmpty && song.genres.isEmpty)
        #expect(!song.explicit)
        #expect(!song.isDeleted)
        #expect(song.effectiveBPM == nil && song.effectiveKey == nil && song.effectiveEnergy == nil)
    }

    @Test("The resolved value shows when there's no override")
    func resolvedValues() {
        var song = song()
        song.bpm = ResolvedValue(value: 124, source: .previewEstimate, confidence: 0.6, date: added)
        song.key = ResolvedValue(value: MusicalKey(tonic: 9, mode: .minor), source: .previewEstimate, confidence: 0.4, date: added)
        song.energy = ResolvedValue(value: 6, source: .previewEstimate, confidence: 0.5, date: added)
        #expect(song.effectiveBPM == 124)
        #expect(song.effectiveKey == MusicalKey(tonic: 9, mode: .minor))
        #expect(song.effectiveEnergy == 6)
    }

    @Test("The user's override always wins")
    func overrideWins() {
        var song = song()
        song.bpm = ResolvedValue(value: 124, source: .djay, confidence: 1, date: added)
        song.key = ResolvedValue(value: MusicalKey(tonic: 9, mode: .minor), source: .djay, confidence: 1, date: added)
        song.energy = ResolvedValue(value: 6, source: .fullTrackAnalysis, confidence: 1, date: added)
        song.bpmOverride = 62
        song.keyOverride = MusicalKey(tonic: 0, mode: .major)
        song.energyOverride = 8
        #expect(song.effectiveBPM == 62)
        #expect(song.effectiveKey == MusicalKey(tonic: 0, mode: .major))
        #expect(song.effectiveEnergy == 8)
    }

    @Test("Round-trips every field through JSON")
    func roundTrip() throws {
        var song = song()
        song.album = "Say My Name (Remixes)"
        song.durationMs = 262_000
        song.durationSource = .appleMusic
        song.isrc = "USRC17607839"
        song.appleMusicId = "1440857781"
        song.artworkURL = "https://example.com/{w}x{h}.jpg"
        song.previewURL = "https://example.com/preview.m4a"
        song.url = "https://music.apple.com/us/song/1440857781"
        song.genres = ["Electronic"]
        song.releaseDate = Date(timeIntervalSince1970: 1_400_000_000)
        song.explicit = true
        song.refs = SongRefs(spotifyURI: "spotify:track:x", djayTitleID: "42")
        song.bpm = ResolvedValue(value: 128, source: .rekordbox, confidence: 0.9, candidates: [128, 64], date: added)
        song.keyOverride = MusicalKey(tonic: 2, mode: .minor)
        song.rating = 4
        song.notes = "Big room opener"
        song.tags = ["warmup", "vocal"]
        song.cues = SongCues(mixIn: 16, mixOut: 230.5)
        song.origin = SongOrigin(kind: .notes, label: "Friday", raw: "say my name odesza", confidence: .check, alternatives: [
            CatalogCandidate(appleMusicId: "2", title: "Say My Name", artist: "Destiny's Child"),
        ])
        song.deletedAt = added.addingTimeInterval(60)
        #expect(try JSON.roundTrip(song) == song)
    }

    @Test("A minimal record decodes with defaults")
    func minimalRecord() throws {
        let song = try JSON.decode(Song.self, #"{"id":"local:x","title":"3am","artist":"Łaszewo","addedAt":0,"updatedAt":5}"#)
        #expect(song.id == "local:x")
        #expect(song.genres.isEmpty && song.tags.isEmpty && song.notes.isEmpty)
        #expect(song.refs == SongRefs())
        #expect(song.cues == SongCues())
        #expect(song.updatedAt.timeIntervalSinceReferenceDate == 5)
    }

    @Test("A record without its identity doesn't decode")
    func missingIdentity() {
        #expect(throws: DecodingError.self) {
            try JSON.decode(Song.self, #"{"title":"3am","artist":"Łaszewo","addedAt":0,"updatedAt":0}"#)
        }
    }

    @Test("An origin keeps at most six alternatives")
    func originAlternatives() {
        let candidates = (1...9).map { CatalogCandidate(appleMusicId: "\($0)", title: "t", artist: "a") }
        var origin = SongOrigin(kind: .search, alternatives: candidates)
        #expect(origin.alternatives.count == 6)
        origin.alternatives = candidates
        #expect(origin.alternatives.count == 6)
        #expect(SongOrigin.Kind.applePlaylist.rawValue == "apple-playlist")
    }
}

@Suite("Transitions")
struct TransitionTests {
    let created = Date(timeIntervalSince1970: 1_763_164_800)

    @Test("Round-trips through JSON")
    func roundTrip() throws {
        var transition = Transition(from: "am:1", to: "am:2", rating: 4, technique: .echo, bars: 16, outAt: 200, inAt: 32,
                                    notes: "Echo out on the vocal", status: .tested, source: .notes, starred: true, createdAt: created)
        transition.status = transition.status.advanced(to: .idea)
        #expect(transition.status == .tested)
        #expect(try JSON.roundTrip(transition) == transition)
    }

    @Test("A record without an ID gets the derived one; a stored ID is kept")
    func storedID() throws {
        let derived = try JSON.decode(Transition.self, #"{"from":"am:1","to":"am:2","createdAt":0,"updatedAt":0}"#)
        #expect(derived.id == "tr:e27f621b7354603e")
        #expect(derived.kind == .transition && derived.status == .idea && derived.rating == 0)
        let stored = try JSON.decode(Transition.self, #"{"id":"tr:0000000000000000","from":"am:1","to":"am:2","createdAt":0,"updatedAt":0}"#)
        #expect(stored.id == "tr:0000000000000000")
    }
}

@Suite("Sets, chains and ideas")
struct SetlistTests {
    let created = Date(timeIntervalSince1970: 1_763_164_800)

    @Test("Sets and chains share one type")
    func kinds() throws {
        let chain = Setlist(kind: .chain, name: "Opener run", items: [
            SetItem(itemID: "i1", songID: "am:1"),
            SetItem(itemID: "i2", songID: "am:2", note: "Loop the intro"),
            SetItem(itemID: "i3", songID: "am:1"),
        ], createdAt: created)
        #expect(chain.songIDs == ["am:1", "am:2", "am:1"])
        #expect(chain.items.map(\.id) == ["i1", "i2", "i3"])
        #expect(Setlist.Kind.allCases.map(\.rawValue) == ["set", "chain"])
        #expect(try JSON.roundTrip(chain) == chain)
    }

    @Test("A set item encodes its three fields and nothing else")
    func setItemShape() throws {
        #expect(try JSON.encode(SetItem(itemID: "i1", songID: "am:1")) == #"{"itemID":"i1","note":"","songID":"am:1"}"#)
        #expect(try JSON.decode(SetItem.self, #"{"itemID":"i1","songID":"am:1"}"#).note.isEmpty)
    }

    @Test("A set round-trips with its optional fields")
    func setRoundTrip() throws {
        let set = Setlist(name: "Friday", notes: "Rooftop", venue: "Proctor", date: created, energyShape: [4, 6, 8, 7],
                          targetMinutes: 90, createdAt: created)
        #expect(try JSON.roundTrip(set) == set)
        #expect(set.kind == .set)
    }

    @Test("Ideas round-trip")
    func ideas() throws {
        let idea = Idea(id: "idea1", text: "More Fred again..", kind: .artist, source: "Note 2", createdAt: created)
        #expect(try JSON.roundTrip(idea) == idea)
        #expect(Idea.Kind.allCases.map(\.rawValue) == ["artist", "note", "unresolved"])
    }
}

@Suite("Synced settings")
struct SyncedSettingsTests {
    @Test("Defaults follow the spec")
    func defaults() {
        let settings = SyncedSettings()
        #expect(settings.keyNotation == .camelot)
        #expect(settings.tempoFoldRange == 78..<156)
        #expect(settings.maxPitchPercent == 6)
        #expect(settings.assumesKeyLock)
        #expect(settings.learnedMixCheckWeights == nil)
        #expect(settings.allowsPreviewEstimates)
    }

    @Test("An empty record decodes to the defaults")
    func emptyRecord() throws {
        #expect(try JSON.decode(SyncedSettings.self, "{}") == SyncedSettings())
    }

    @Test("Round-trips through JSON")
    func roundTrip() throws {
        let settings = SyncedSettings(keyNotation: .openKey, tempoFoldRange: 85..<170, maxPitchPercent: 8, assumesKeyLock: false,
                                      learnedMixCheckWeights: ["key": 0.4, "tempo": 0.3], allowsPreviewEstimates: false)
        #expect(try JSON.roundTrip(settings) == settings)
    }
}
