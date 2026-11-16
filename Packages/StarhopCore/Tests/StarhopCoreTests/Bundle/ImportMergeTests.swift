import Foundation
import Testing
@testable import StarhopCore

@Suite("Importing again")
struct ImportMergeTests {
    let day = Date(timeIntervalSince1970: 1_763_164_800)

    // Ported from web/src/lib/state.test.ts, "importing again".
    @Test("fills gaps but never overwrites what was set in the app")
    func neverOverwrites() {
        let imported = Transition(from: "local:a", to: "local:b", rating: 3, notes: "In G♭", status: .tested, createdAt: day)
        var edited = imported
        edited.rating = 5
        edited.status = .played
        edited.notes = "Loop the intro"
        let again = edited.fillingGaps(from: imported)
        #expect(again.rating == 5)
        #expect(again.status == .played)
        #expect(again.notes == "Loop the intro")
        #expect(again == edited)
    }

    @Test("A transition's gaps fill and its status only moves forward")
    func transitionGaps() {
        let existing = Transition(from: "am:1", to: "am:2", status: .idea, createdAt: day)
        let incoming = Transition(from: "am:1", to: "am:2", rating: 4, technique: .loop, bars: 8, outAt: 200, inAt: 12,
                                  notes: "Wait for the drop", status: .tested, starred: true, createdAt: day)
        let filled = existing.fillingGaps(from: incoming)
        #expect(filled.rating == 4)
        #expect(filled.technique == .loop)
        #expect(filled.bars == 8 && filled.outAt == 200 && filled.inAt == 12)
        #expect(filled.notes == "Wait for the drop")
        #expect(filled.status == .tested)
        #expect(!filled.starred, "a star is the user's to set")
        #expect(filled.id == existing.id && filled.updatedAt == existing.updatedAt)

        var played = existing
        played.status = .played
        #expect(played.fillingGaps(from: incoming).status == .played)
    }

    @Test("A mashup saved the other way round fills cue points the right way round")
    func mashupOrientation() {
        let existing = Transition(from: "am:1", to: "am:2", kind: .mashup, createdAt: day)
        let incoming = Transition(from: "am:2", to: "am:1", kind: .mashup, outAt: 10, inAt: 20, createdAt: day)
        #expect(existing.id == incoming.id)
        let filled = existing.fillingGaps(from: incoming)
        #expect(filled.outAt == 20 && filled.inAt == 10)
        #expect((filled.from, filled.to) == ("am:1", "am:2"))
    }

    @Test("A song keeps its own details and takes only what it lacks")
    func songGaps() {
        var existing = Song(id: "am:1", title: "Mine", artist: "Edited", addedAt: day)
        existing.notes = "My notes"
        existing.tags = ["closer"]
        existing.rating = 0
        existing.bpmOverride = 128
        existing.cues = SongCues(mixIn: 8)
        var incoming = Song(id: "am:1", title: "Original", artist: "Artist", album: "LP", durationMs: 200_000,
                            previewURL: "https://example.com/p.m4a", genres: ["House"], addedAt: day.addingTimeInterval(-60))
        incoming.notes = "Theirs"
        incoming.tags = ["opener"]
        incoming.rating = 3
        incoming.bpmOverride = 64
        incoming.keyOverride = MusicalKey(tonic: 4, mode: .minor)
        incoming.cues = SongCues(mixIn: 1, mixOut: 190)
        incoming.refs = SongRefs(spotifyURI: "spotify:track:1")
        incoming.origin = SongOrigin(kind: .backup)

        let filled = existing.fillingGaps(from: incoming)
        #expect(filled.title == "Mine" && filled.artist == "Edited")
        #expect(filled.album == "LP" && filled.durationMs == 200_000 && filled.genres == ["House"])
        #expect(filled.previewURL == "https://example.com/p.m4a")
        #expect(filled.notes == "My notes" && filled.tags == ["closer"])
        #expect(filled.rating == 3, "unrated counts as a gap, as in the web")
        #expect(filled.bpmOverride == 128 && filled.keyOverride == MusicalKey(tonic: 4, mode: .minor))
        #expect(filled.cues == SongCues(mixIn: 8, mixOut: 190))
        #expect(filled.refs.spotifyURI == "spotify:track:1")
        #expect(filled.origin?.kind == .backup)
        #expect(filled.addedAt == existing.addedAt && filled.updatedAt == existing.updatedAt)
    }

    @Test("A BPM or key is replaced only from a better tier")
    func valueTiers() {
        let web = ResolvedValue<Double>(value: 120, source: .web, confidence: 0.5, date: day)
        let estimate = ResolvedValue<Double>(value: 121, source: .previewEstimate, confidence: 0.9, date: day)
        let rekordbox = ResolvedValue<Double>(value: 122, source: .rekordbox, confidence: 1, date: day)
        let user = ResolvedValue<Double>(value: 60, source: .user, confidence: 1, date: day)
        #expect(ResolvedValue.keeping(nil, unlessBetter: estimate) == estimate)
        #expect(ResolvedValue.keeping(web, unlessBetter: estimate) == web)
        #expect(ResolvedValue.keeping(web, unlessBetter: nil) == web)
        #expect(ResolvedValue.keeping(estimate, unlessBetter: web) == web)
        #expect(ResolvedValue.keeping(web, unlessBetter: rekordbox) == rekordbox)
        #expect(ResolvedValue.keeping(user, unlessBetter: rekordbox) == user)
        #expect(ResolvedValue.keeping(web, unlessBetter: ResolvedValue(value: 99, source: .musicApp, confidence: 1, date: day)) == web)
    }

    @Test("An idea already saved stays as it is")
    func ideas() {
        let existing = Idea(id: "idea:1", text: "Mine", kind: .artist, createdAt: day)
        let incoming = Idea(id: "idea:1", text: "Theirs", kind: .note, source: "Note 2", createdAt: day)
        #expect(existing.fillingGaps(from: incoming) == Idea(id: "idea:1", text: "Mine", kind: .artist, source: "Note 2", createdAt: day))
    }

    @Test("A set keeps its songs and order; empty details fill")
    func setGaps() {
        let existing = Setlist(id: "set:1", name: "Friday", items: [SetItem(itemID: "i1", songID: "am:1")], createdAt: day)
        let incoming = Setlist(id: "set:1", name: "Old name", notes: "Warm room", venue: "Basement",
                               items: [SetItem(itemID: "i9", songID: "am:9")], targetMinutes: 90, createdAt: day)
        let filled = existing.fillingGaps(from: incoming)
        #expect(filled.name == "Friday")
        #expect(filled.items == existing.items)
        #expect(filled.notes == "Warm room" && filled.venue == "Basement" && filled.targetMinutes == 90)
    }
}
