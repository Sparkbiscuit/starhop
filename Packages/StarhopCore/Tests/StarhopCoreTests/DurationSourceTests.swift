import Foundation
import Testing
@testable import StarhopCore

@Suite("Where a song's length came from")
struct DurationSourceTests {
    let day = Date(timeIntervalSince1970: 1_794_774_120)

    // MARK: - The Song page's credit

    @Test("Apple Music is credited only for a length recorded as Apple's")
    func creditFollowsTheRecordedSource() {
        #expect(LengthCredit(durationMs: 201_000, source: .appleMusic) == .appleMusic)
        #expect(LengthCredit(durationMs: 201_000, source: .djay) == .djApp)
        #expect(LengthCredit(durationMs: 201_000, source: .rekordbox) == .djApp)
        #expect(LengthCredit(durationMs: 201_000, source: .file) == .files)
        #expect(LengthCredit(durationMs: 201_000, source: .playlistExport) == .files)
        #expect(LengthCredit(durationMs: 201_000, source: nil) == .backup)
        #expect(LengthCredit(durationMs: nil, source: .djay) == nil)
    }

    @Test("A song with an Apple Music ID but no recorded source says From your backup")
    func appleMusicIDAloneIsNotACredit() {
        var song = Song(id: "am:101", title: "Night Drive", artist: "Glass Harbor", appleMusicId: "101", addedAt: day)
        song.durationMs = 201_000
        #expect(song.durationSource == nil)
        #expect(LengthCredit(song) == .backup)
        song.durationSource = .appleMusic
        #expect(LengthCredit(song) == .appleMusic)
    }

    @Test("No length, or none above zero, has no credit")
    func noLengthNoCredit() {
        #expect(LengthCredit(durationMs: nil, source: nil) == nil)
        #expect(LengthCredit(durationMs: nil, source: .appleMusic) == nil)
        #expect(LengthCredit(durationMs: 0, source: .appleMusic) == nil)
        #expect(LengthCredit(durationMs: -5, source: nil) == nil)
        #expect(LengthCredit(Song(id: "local:x", title: "A", artist: "B", addedAt: day)) == nil)
    }

    // MARK: - Web backups

    @Test("A web length is Apple's only on a song with an Apple Music ID")
    func webRule() {
        #expect(DurationSource.ofWebLength(durationMs: 201_000, appleMusicId: "101") == .appleMusic)
        #expect(DurationSource.ofWebLength(durationMs: 201_000, appleMusicId: nil) == nil, "a rekordbox length")
        #expect(DurationSource.ofWebLength(durationMs: 201_000, appleMusicId: "") == nil)
        #expect(DurationSource.ofWebLength(durationMs: nil, appleMusicId: "101") == nil)
    }

    @Test("Converting a web bundle records Apple's lengths and leaves rekordbox's unknown")
    func webConversion() throws {
        let bundle = WebBundle(tracks: [
            WebTrack(id: "am:101", appleId: "101", title: "Night Drive", artist: "Glass Harbor", durationMs: 201_000, addedAt: 0),
            WebTrack(id: "am:303", appleId: "303", title: "No Length", artist: "Glass Harbor", addedAt: 0),
            // The web's rekordbox import: a local song with rekordbox's TotalTime, and no catalog ID.
            WebTrack(id: "local:rb1", title: "Warehouse Edit", artist: "Pier Nine", durationMs: 312_000,
                     imported: WebValues(bpm: 126), origin: WebTrackOrigin(kind: "rekordbox"), addedAt: 0),
        ])
        let snapshot = bundle.snapshot()
        #expect(try #require(snapshot.song(id: "am:101")).durationSource == .appleMusic)
        #expect(try #require(snapshot.song(id: "am:303")).durationSource == nil)
        let rekordbox = try #require(snapshot.song(id: "local:rb1"))
        #expect(rekordbox.durationMs == 312_000 && rekordbox.durationSource == nil)
        #expect(LengthCredit(rekordbox) == .backup)
    }

    // MARK: - The model

    @Test("A source with no length is dropped")
    func sourceNeedsALength() {
        let song = Song(id: "am:1", title: "A", artist: "B", durationSource: .appleMusic, addedAt: day)
        #expect(song.durationSource == nil)
    }

    @Test("Encodes as its raw value, and not at all when unknown")
    func encoding() throws {
        var song = Song(id: "am:1", title: "A", artist: "B", durationMs: 200_000, durationSource: .appleMusic, addedAt: day)
        #expect(try JSON.encode(song).contains(#""durationSource":"appleMusic""#))
        #expect(try JSON.roundTrip(song) == song)
        song.durationSource = nil
        #expect(try !JSON.encode(song).contains("durationSource"))
        #expect(try JSON.roundTrip(song) == song)
    }

    @Test("A source this build doesn't know reads as none, and the song still decodes")
    func unknownSource() throws {
        let song = try JSON.decode(Song.self, #"{"id":"am:1","title":"A","artist":"B","durationMs":200000,"durationSource":"rekordboxXML","addedAt":0,"updatedAt":0}"#)
        #expect(song.durationMs == 200_000)
        #expect(song.durationSource == nil)
        let djay = try JSON.decode(Song.self, #"{"id":"am:1","title":"A","artist":"B","durationMs":200000,"durationSource":"djay","addedAt":0,"updatedAt":0}"#)
        #expect(djay.durationSource == .djay)
        #expect(throws: DecodingError.self) {
            try JSON.decode(Song.self, #"{"id":"am:1","title":"A","artist":"B","durationMs":1,"durationSource":7,"addedAt":0,"updatedAt":0}"#)
        }
    }

    @Test("A catalog match's length is Apple's")
    func catalogCandidate() {
        let song = Song(candidate: CatalogCandidate(appleMusicId: "9", title: "A", artist: "B", durationMs: 180_000), addedAt: day)
        #expect(song.durationSource == .appleMusic)
        let bare = Song(candidate: CatalogCandidate(appleMusicId: "9", title: "A", artist: "B"), addedAt: day)
        #expect(bare.durationSource == nil)
    }

    // MARK: - Importing again

    @Test("A filled length brings its source; a length already there keeps its own")
    func fillingGaps() {
        let empty = Song(id: "am:1", title: "A", artist: "B", addedAt: day)
        let apple = Song(id: "am:1", title: "A", artist: "B", durationMs: 200_000, durationSource: .appleMusic, addedAt: day)
        let unknown = Song(id: "am:1", title: "A", artist: "B", durationMs: 200_000, addedAt: day)
        let other = Song(id: "am:1", title: "A", artist: "B", durationMs: 199_000, durationSource: .appleMusic, addedAt: day)

        #expect(empty.fillingGaps(from: apple).durationSource == .appleMusic)
        #expect(empty.fillingGaps(from: unknown).durationSource == nil)
        #expect(apple.fillingGaps(from: unknown).durationSource == .appleMusic, "a known source stays")
        // The same length from a file that knows its source: now this one does too.
        #expect(unknown.fillingGaps(from: apple).durationSource == .appleMusic)
        // A different length: this song's own stays, and so does its unknown source.
        let kept = unknown.fillingGaps(from: other)
        #expect(kept.durationMs == 200_000 && kept.durationSource == nil)
    }
}
