import Foundation
import StarhopCore
import Testing
@testable import StarhopSources

@Suite("Reviewed file into songs, transitions and sets")
struct ImportPlanTests {
    let date = Date(timeIntervalSince1970: 1_794_000_000)

    func batch() throws -> ImportBatch {
        try RekordboxFixture.collection().batch(at: date)
    }

    func row(_ track: ImportedTrack, _ choice: NoteChoice, confidence: SongOrigin.MatchConfidence? = .exact, alternatives: [NoteChoice] = []) -> NoteRow {
        NoteRow(reference: track.reference, choice: choice, confidence: confidence, alternatives: alternatives)
    }

    @Test("A track nothing was asked about comes in as the file has it")
    func unmatched() throws {
        let batch = try batch()
        let plan = ImportPlan.make(batch: batch, rows: [:], label: "rekordbox.xml", at: date)
        #expect(plan.songs.count == 4)
        let lantern = try #require(plan.songs.first)
        #expect(lantern.id == batch.track("101")?.fallbackSongID)
        #expect(lantern.bpm?.source == .rekordbox)
        #expect(lantern.cues == SongCues(mixIn: 0.05, mixOut: 180.5))
        #expect(lantern.origin?.kind == .rekordbox)
        #expect(lantern.origin?.label == "rekordbox.xml")
        #expect(lantern.refs.rekordboxTrackID == "101")
        #expect(plan.transitions.isEmpty)
        #expect(plan.sets.isEmpty)
        #expect(plan.firstSongID == lantern.id)
    }

    @Test("An Apple Music match carries the file's BPM, key, cues and references; a library match lands on that song")
    func matched() throws {
        let batch = try batch()
        let lanternTrack = try #require(batch.track("101"))
        let cometsTrack = try #require(batch.track("102"))
        let candidate = CatalogCandidate(appleMusicId: "555", title: "Lantern Road", artist: "Mira Vale", durationMs: 213_000, isrc: "QZABC2600009")
        let other = CatalogCandidate(appleMusicId: "556", title: "Lantern Road (Live)", artist: "Mira Vale")
        let librarySong = Song(id: "am:777", title: "Paper Comets", artist: "Odd Harbour", appleMusicId: "777")
        let rows = [
            "101": row(lanternTrack, .catalog(candidate), confidence: .check, alternatives: [.catalog(candidate), .catalog(other)]),
            "102": row(cometsTrack, .library(librarySong)),
            "103": row(try #require(batch.track("103")), .skip, confidence: nil),
        ]
        let plan = ImportPlan.make(batch: batch, rows: rows, at: date)
        let glass = try #require(batch.track("104"))
        #expect(plan.songs.map(\.id) == ["am:555", "am:777", glass.fallbackSongID])
        let lantern = plan.songs[0]
        #expect(lantern.appleMusicId == "555")
        #expect(lantern.durationMs == 213_000)
        #expect(lantern.durationSource == .appleMusic)
        #expect(lantern.isrc == "QZABC2600009")
        #expect(lantern.bpm?.value == 124)
        #expect(lantern.bpm?.source == .rekordbox)
        #expect(lantern.key?.source == .rekordbox)
        #expect(lantern.cues.mixIn == 0.05)
        #expect(lantern.refs.rekordboxTrackID == "101")
        #expect(lantern.origin?.confidence == .check)
        #expect(lantern.origin?.alternatives.map(\.appleMusicId) == ["555", "556"])
        let comets = plan.songs[1]
        #expect(comets.title == "Paper Comets")
        #expect(comets.bpm?.value == 126.5)
        #expect(comets.cues == SongCues(mixIn: 16, mixOut: 170))
        // The library song had no ISRC: the file's fills it.
        #expect(comets.isrc == "QZABC2600001")
    }

    @Test("A track the catalog didn't find is the file's own song, marked to check, with what the catalog did find")
    func typed() throws {
        let batch = try batch()
        let track = try #require(batch.track("104"))
        let near = CatalogCandidate(appleMusicId: "9", title: "Glass Skies", artist: "Juno Park")
        let plan = ImportPlan.make(batch: batch, rows: ["104": row(track, .typed, confidence: nil, alternatives: [.catalog(near)])], at: date)
        let song = try #require(plan.songs.first { $0.id == track.fallbackSongID })
        #expect(song.origin?.confidence == .check)
        #expect(song.origin?.alternatives.map(\.appleMusicId) == ["9"])
        #expect(song.bpm?.value == 122)
    }

    @Test("Confirmed history pairs are tested transitions from rekordbox's history; picked playlists are sets")
    func transitionsAndSets() throws {
        let batch = try batch()
        let confirmed = Set(batch.suggestions.prefix(2).map(\.id))
        let plan = ImportPlan.make(batch: batch, rows: [:], playlists: ["p0"], suggestions: confirmed, at: date)
        let ids = Dictionary(uniqueKeysWithValues: batch.tracks.map { ($0.id, $0.fallbackSongID) })
        #expect(plan.transitions.map { "\($0.from)>\($0.to)" } == ["\(ids["101"]!)>\(ids["102"]!)", "\(ids["102"]!)>\(ids["103"]!)"])
        #expect(plan.transitions.allSatisfy { $0.status == .tested && $0.source == .rekordboxHistory })
        #expect(plan.sets.map(\.name) == ["Friday Warmup"])
        #expect(plan.sets[0].songIDs == [ids["101"]!, ids["102"]!, ids["104"]!])
        #expect(plan.firstSongID == ids["101"])
    }

    @Test("Two tracks that matched one song are one song; a pair that's one song isn't a transition")
    func duplicates() throws {
        let batch = try batch()
        let candidate = CatalogCandidate(appleMusicId: "555", title: "Lantern Road", artist: "Mira Vale")
        let rows = [
            "101": row(try #require(batch.track("101")), .catalog(candidate)),
            "102": row(try #require(batch.track("102")), .catalog(candidate)),
        ]
        let plan = ImportPlan.make(batch: batch, rows: rows, suggestions: Set(batch.suggestions.map(\.id)), at: date)
        #expect(plan.songs.filter { $0.id == "am:555" }.count == 1)
        #expect(!plan.transitions.contains { $0.from == $0.to })
        #expect(!plan.transitions.contains { $0.from == "am:555" && $0.to == "am:555" })
    }

    @Test("The running order of a CSV playlist saves as ideas from the playlist's order")
    func runningOrder() throws {
        let text = "Title,Artist\nA,X\nB,Y\nC,Z\n"
        let batch = try PlaylistCSV.read(Data(text.utf8), name: "List", at: date)
        let plan = ImportPlan.make(batch: batch, rows: [:], runningOrder: true, at: date)
        #expect(plan.transitions.count == 2)
        #expect(plan.transitions.allSatisfy { $0.status == .idea && $0.source == .playlistOrder })
        #expect(plan.sets.isEmpty)
        let none = ImportPlan.make(batch: batch, rows: [:], at: date)
        #expect(none.transitions.isEmpty)
    }

    @Test("Merged onto a library song: rekordbox's BPM and key replace a preview estimate, never the user's own")
    func mergeRanksBySource() throws {
        let batch = try batch()
        let track = try #require(batch.track("101"))
        let estimate = ResolvedValue(value: 120.0, source: .previewEstimate, confidence: 0.4, date: date)
        let library = Song(
            id: "am:1", title: "Lantern Road", artist: "Mira Vale", appleMusicId: "1", bpm: estimate,
            keyOverride: MusicalKey(tonic: 0, mode: .major), cues: SongCues(mixIn: 12)
        )
        let plan = ImportPlan.make(batch: batch, rows: ["101": row(track, .library(library))], at: date)
        let incoming = try #require(plan.songs.first { $0.id == "am:1" })
        let merged = library.fillingGaps(from: incoming)
        #expect(merged.bpm?.source == .rekordbox)
        #expect(merged.bpm?.value == 124)
        #expect(merged.key?.source == .rekordbox)
        // The user's key stays what shows; their own mix in stays too.
        #expect(merged.effectiveKey == MusicalKey(tonic: 0, mode: .major))
        #expect(merged.cues.mixIn == 12)
        #expect(merged.cues.mixOut == 180.5)
    }

    @Test("Suggestions rank by sessions, then plays, then the file's order")
    func ranking() {
        let suggestions = ImportSuggestion.consecutive(in: [["a", "b", "c"], ["c", "d", "a", "b"], ["x", "x", "y"]])
        #expect(suggestions.map(\.id) == ["a→b", "b→c", "c→d", "d→a", "x→y"])
        #expect(suggestions[0].sessionCount == 2)
    }
}
