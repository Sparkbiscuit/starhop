import Foundation
import Testing
@testable import StarhopCore

@Suite("Web bundle to native values")
struct WebBundleConversionTests {
    let snapshot = BundleFixture.bundle().snapshot()

    func song(_ id: String) throws -> Song {
        try #require(snapshot.song(id: id))
    }

    @Test("Tracks become songs under the same IDs, renamed per the table")
    func trackFields() throws {
        #expect(snapshot.songs.map(\.id) == ["am:101", "am:202", "local:abc"])
        let song = try song("am:101")
        #expect(song.title == "Night Drive")
        #expect(song.artist == "Glass Harbor")
        #expect(song.album == "Coastline")
        #expect(song.durationMs == 201_000)
        #expect(song.isrc == "USX9P2400101")
        #expect(song.appleMusicId == "101")
        #expect(song.artworkURL == "https://example.com/101/{w}x{h}bb.jpg")
        #expect(song.previewURL == "https://example.com/101.m4a")
        #expect(song.url == "https://music.apple.com/us/song/101")
        #expect(song.genres == ["Dance"])
        #expect(song.releaseDate == Date(timeIntervalSince1970: 1_717_243_200))
        #expect(song.explicit)
        #expect(song.rating == 4)
        #expect(song.tags == ["opener"])
        #expect(song.notes == "Big intro")
        #expect(song.cues == SongCues(mixIn: 16, mixOut: 180.5))
        #expect(song.addedAt == BundleFixture.date(0))
        #expect(song.updatedAt == BundleFixture.date(5))
        #expect(song.deletedAt == nil)
        #expect(song.refs == SongRefs())
    }

    @Test("Origins keep the note line, the confidence and the alternatives")
    func origin() throws {
        let origin = try #require(try song("am:101").origin)
        #expect(origin.kind == .notes)
        #expect(origin.raw == "night drive")
        #expect(origin.confidence == .check)
        #expect(origin.alternatives == [
            CatalogCandidate(appleMusicId: "102", title: "Night Drive", artist: "Other Band", genres: ["Pop"],
                             releaseDate: Date(timeIntervalSince1970: 1_577_836_800)),
        ])
    }

    @Test("A bare placeholder gets plain defaults")
    func placeholder() throws {
        let song = try song("local:abc")
        #expect(song.artist.isEmpty && song.album.isEmpty && song.genres.isEmpty)
        #expect(!song.explicit)
        #expect(song.appleMusicId == nil && song.bpm == nil && song.key == nil && song.energy == nil)
        #expect(song.notes == "Find the vinyl rip")
        #expect(song.updatedAt == song.addedAt)
        #expect(song.origin == nil)
    }

    @Test("The analysis becomes the web analyzer's preview estimates, version 1, whatever the file's name")
    func analysisAsPreviewEstimates() throws {
        let song = try song("am:101")
        let bpm = try #require(song.bpm)
        #expect(bpm.value == 124.2)
        #expect(bpm.source == .previewEstimate)
        #expect(bpm.analyzerVersion == 1)
        #expect(bpm.confidence == 0.81)
        #expect(bpm.candidates == [124.2, 62.1, 248.4])
        #expect(bpm.date == song.updatedAt)
        let key = try #require(song.key)
        #expect(key.value == MusicalKey(tonic: 9, mode: .minor))
        #expect(key.source == .previewEstimate)
        #expect(key.analyzerVersion == 1)
        #expect(key.confidence == 0.42)
        #expect(key.candidates == [MusicalKey(tonic: 9, mode: .minor), MusicalKey(tonic: 0, mode: .major)])
        let energy = try #require(song.energy)
        #expect(energy.value == 7)
        #expect(energy.source == .previewEstimate)
        #expect(energy.analyzerVersion == 1)
        #expect(energy.confidence == 0)
    }

    /// Stored as `web` (tier 3), energy v1 stuck: the analyzer never offered to replace it.
    @Test("A newer analyzer replaces the energy it has moved on, and keeps the BPM and key it hasn't")
    func newerAnalyzerReplacesEnergy() throws {
        let song = try song("am:101")
        let versions = AnalyzerVersions(current: 2, bpm: 1, key: 1, energy: 2)
        #expect(song.wantsPreviewAnalysis(versions))
        let now = BundleFixture.date(500)
        let estimates = AnalyzerEstimates(
            bpm: ResolvedValue(value: 124, source: .previewEstimate, confidence: 0.9, date: now, analyzerVersion: 2),
            key: ResolvedValue(value: MusicalKey(tonic: 2, mode: .minor), source: .previewEstimate, confidence: 0.9, date: now, analyzerVersion: 2),
            energy: ResolvedValue(value: 5, source: .previewEstimate, confidence: 0, date: now, analyzerVersion: 2)
        )
        let analyzed = song.applyingEstimates(estimates, versions: versions)
        #expect(analyzed.energy?.value == 5)
        #expect(analyzed.bpm == song.bpm, "BPM's floor is still 1")
        #expect(analyzed.key == song.key)
        #expect(!analyzed.wantsPreviewAnalysis(versions))
    }

    @Test("rekordbox values are tier 1 and win over the analysis; overrides stay the user's")
    func importedAndOverrides() throws {
        let song = try song("am:202")
        #expect(song.bpm == ResolvedValue(value: 125.5, source: .rekordbox, confidence: 1, date: song.updatedAt))
        #expect(song.key == ResolvedValue(value: MusicalKey(tonic: 7, mode: .minor), source: .rekordbox, confidence: 1, date: song.updatedAt))
        #expect(song.bpm?.source.tier == 1)
        #expect(song.energy?.source == .previewEstimate)
        #expect(song.bpmOverride == 126)
        #expect(song.keyOverride == MusicalKey(tonic: 2, mode: .major))
        #expect(song.energyOverride == 8)
        #expect(song.effectiveBPM == 126)
        #expect(song.effectiveKey == MusicalKey(tonic: 2, mode: .major))
        #expect(song.effectiveEnergy == 8)
    }

    @Test("Links become transitions with the deterministic ID")
    func links() throws {
        let first = TransitionID.make(from: "am:101", to: "am:202", kind: .transition)
        let second = TransitionID.make(from: "am:202", to: "local:abc", kind: .transition)
        let mashup = TransitionID.make(from: "am:101", to: "local:abc", kind: .mashup)
        #expect(snapshot.transitions.map(\.id) == [first, second, mashup])

        let a = try #require(snapshot.transition(id: first))
        #expect((a.from, a.to, a.kind) == ("am:101", "am:202", .transition))
        #expect(a.rating == 3)
        #expect(a.notes == "In G♭")
        #expect(a.status == .tested)
        #expect(a.source == .notes)
        #expect(!a.starred)
        #expect(a.createdAt == BundleFixture.date(10))
        #expect(a.updatedAt == BundleFixture.date(10))

        let b = try #require(snapshot.transition(id: second))
        #expect(b.technique == .echo)
        #expect(b.bars == 16)
        #expect(b.outAt == 170 && b.inAt == 4)
        #expect(b.status == .played)
        #expect(b.starred)
        #expect(b.source == .manual)
        #expect(b.updatedAt == BundleFixture.date(20))

        let c = try #require(snapshot.transition(id: mashup))
        #expect(c.kind == .mashup)
        #expect((c.from, c.to) == ("local:abc", "am:101"))
    }

    @Test("A self-link is dropped, and links on the same transition merge")
    func duplicateLinks() {
        let bundle = WebBundle(
            tracks: [
                WebTrack(id: "am:1", title: "A", artist: "", addedAt: 0),
                WebTrack(id: "am:2", title: "B", artist: "", addedAt: 0),
            ],
            links: [
                WebLink(id: "ln:1", from: "am:1", to: "am:1", createdAt: 0),
                WebLink(id: "ln:2", from: "am:1", to: "am:2", status: .tested, createdAt: 0),
                WebLink(id: "ln:3", from: "am:1", to: "am:2", rating: 4, notes: "Second", createdAt: 1),
                WebLink(id: "ln:4", from: "am:2", to: "am:1", kind: .mashup, createdAt: 2),
                WebLink(id: "ln:5", from: "am:1", to: "am:2", kind: .mashup, rating: 2, createdAt: 3),
            ]
        )
        let transitions = bundle.snapshot().transitions
        #expect(transitions.count == 2)
        let plain = transitions[0]
        #expect(plain.kind == .transition)
        #expect(plain.rating == 4 && plain.notes == "Second" && plain.status == .tested)
        let mashup = transitions[1]
        #expect(mashup.kind == .mashup && mashup.rating == 2)
    }

    @Test("Sets keep their slots, notes and planned length")
    func sets() throws {
        let setlist = try #require(snapshot.setlist(id: "set:fri"))
        #expect(setlist.kind == .set)
        #expect(setlist.name == "Friday")
        #expect(setlist.notes == "Warm room")
        #expect(setlist.venue.isEmpty)
        #expect(setlist.date == Date(timeIntervalSince1970: 1_795_132_800))
        #expect(setlist.targetMinutes == 60)
        #expect(setlist.items == [
            SetItem(itemID: "i1", songID: "am:101"),
            SetItem(itemID: "i2", songID: "am:202", note: "Ride the break"),
            SetItem(itemID: "i3", songID: "local:abc"),
        ])
        #expect(setlist.createdAt == BundleFixture.date(30))
        #expect(setlist.updatedAt == BundleFixture.date(31))
    }

    @Test("Ideas keep their kind and the note they came from")
    func ideas() {
        #expect(snapshot.ideas == [
            Idea(id: "idea:1", text: "Dig into Glass Harbor remixes", kind: .note, source: "Note 1", createdAt: BundleFixture.date(40)),
            Idea(id: "idea:2", text: "Mystery Artist", kind: .artist, createdAt: BundleFixture.date(41)),
        ])
    }

    @Test("Odd values are dropped one by one, not the whole library")
    func forgiving() throws {
        let json = """
        {"app":"segue","version":1,"tracks":[
          {"id":"am:1","title":"A","artist":"X","addedAt":1000,"durationMs":201000.4,
           "analysis":{"bpm":-5,"key":{"tonic":14,"mode":"minor"},"energy":42,
                       "keyCandidates":[{"key":{"tonic":99,"mode":"minor"},"score":1},{"key":{"tonic":2,"mode":"major"},"score":0.5}]},
           "override":{"key":{"tonic":1,"mode":"dorian"},"bpm":"fast"},
           "origin":{"kind":"tidal","confidence":"maybe"}},
          {"id":"am:2","title":"B","artist":"Y","addedAt":2000,"tags":"not a list"}],
         "links":[{"from":"am:1","to":"am:2","kind":"crossfade","technique":"scratch","status":"perfect","rating":9,"createdAt":5}],
         "ideas":[{"id":"i","text":"t","kind":"vibe","createdAt":1}]}
        """
        guard case let .web(bundle) = try BackupFile.read(Data(json.utf8)) else {
            Issue.record("expected a web bundle")
            return
        }
        let snapshot = bundle.snapshot()
        let first = try #require(snapshot.song(id: "am:1"))
        #expect(first.durationMs == 201_000)
        #expect(first.bpm == nil)
        #expect(first.key == nil)
        #expect(first.energy?.value == 10)
        #expect(first.keyOverride == nil && first.bpmOverride == nil)
        #expect(first.origin?.kind == .backup)
        #expect(first.origin?.confidence == nil)
        #expect(bundle.tracks[0].analysis?.keyCandidates == [WebKeyCandidate(key: MusicalKey(tonic: 2, mode: .major), score: 0.5)])
        #expect(try #require(snapshot.song(id: "am:2")).tags.isEmpty)

        let transition = try #require(snapshot.transitions.first)
        #expect(transition.kind == .transition)
        #expect(transition.technique == nil)
        #expect(transition.status == .idea)
        #expect(transition.rating == 5)
        #expect(snapshot.ideas.first?.kind == .note)
        #expect(snapshot.setlists.isEmpty)
    }

    @Test("One unreadable tempo candidate doesn't drop the others")
    func forgivingTempoCandidates() throws {
        // JSON.stringify writes NaN as null, so a candidate can arrive without a score.
        let json = """
        {"app":"segue","version":1,"tracks":[
          {"id":"am:1","title":"A","artist":"X","addedAt":1000,
           "analysis":{"bpm":124,"bpmConfidence":0.8,
                       "bpmCandidates":[{"bpm":124,"score":0.9},{"bpm":62,"score":null},{"bpm":248,"score":0.2}]}}]}
        """
        guard case let .web(bundle) = try BackupFile.read(Data(json.utf8)) else {
            Issue.record("expected a web bundle")
            return
        }
        #expect(bundle.tracks[0].analysis?.bpmCandidates == [WebTempoCandidate(bpm: 124, score: 0.9), WebTempoCandidate(bpm: 248, score: 0.2)])
        #expect(try #require(bundle.snapshot().song(id: "am:1")).bpm?.candidates == [124, 248])
    }

    @Test("Web dates as text read in Apple's forms")
    func dateText() {
        #expect(WebDateText.date("2014-11-24T08:00:00Z") == Date(timeIntervalSince1970: 1_416_816_000))
        #expect(WebDateText.date("2014-11-24T08:00:00.250Z") == Date(timeIntervalSince1970: 1_416_816_000.25))
        #expect(WebDateText.date("2014-11-24") == Date(timeIntervalSince1970: 1_416_787_200))
        // Apple Music gives a year alone when that's all it knows ("YYYY-MM-DD or YYYY").
        #expect(WebDateText.date("1997") == Date(timeIntervalSince1970: 852_076_800))
        #expect(WebDateText.date("2014-11") == Date(timeIntervalSince1970: 1_414_800_000))
        #expect(WebDateText.date("97") == nil)
        #expect(WebDateText.date("2014-13") == nil)
        #expect(WebDateText.date("Friday") == nil)
        #expect(WebDateText.date("") == nil)
        #expect(WebDateText.date(nil) == nil)
    }
}
