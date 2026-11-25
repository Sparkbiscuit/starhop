import Foundation
import StarhopCore
import Testing
@testable import StarhopSources

/// A made-up collection: four songs, a playlist in a folder, one keyed by location, and two histories.
enum RekordboxFixture {
    static let xml = """
    <?xml version="1.0" encoding="UTF-8"?>
    <DJ_PLAYLISTS Version="1.0.0">
      <PRODUCT Name="rekordbox" Version="6.8.5" Company="AlphaTheta"/>
      <COLLECTION Entries="5">
        <TRACK TrackID="101" Name="Lantern Road" Artist="Mira Vale" Album="Night Bus" Genre="House" TotalTime="214"
               AverageBpm="124.00" Tonality="8A" Location="file://localhost/Music/Lantern%20Road.mp3" PlayCount="4"
               DateAdded="2026-03-01">
          <TEMPO Inizio="0.050" Bpm="124.00" Metro="4/4" Battito="1"/>
          <POSITION_MARK Name="" Type="0" Start="0.050" Num="-1"/>
          <POSITION_MARK Name="" Type="0" Start="31.020" Num="-1"/>
          <POSITION_MARK Name="Drop" Type="0" Start="62.0" Num="0" Red="40" Green="226" Blue="20"/>
          <POSITION_MARK Name="" Type="0" Start="180.500" Num="-1"/>
          <POSITION_MARK Name="" Type="4" Start="90.0" End="97.7" Num="1"/>
        </TRACK>
        <TRACK TrackID="102" Name="Paper Comets" Artist="Odd Harbour" TotalTime="198" AverageBpm="126.50"
               Tonality="F#m" ISRC="QZ-ABC-26-00001" Location="file://localhost/Music/Paper%20Comets.m4a">
          <POSITION_MARK Name="Mix In" Type="0" Start="16.0" Num="2"/>
          <POSITION_MARK Name="mix out" Type="0" Start="170.0" Num="3"/>
        </TRACK>
        <TRACK TrackID="103" Name="Low Tide" Artist="Mira Vale" TotalTime="240" AverageBpm="0.00" Tonality=""
               Location="file://localhost/Music/Low%20Tide.wav">
          <POSITION_MARK Name="" Type="1" Start="8.0" Num="-1"/>
          <POSITION_MARK Name="" Type="2" Start="200.0" Num="-1"/>
          <POSITION_MARK Name="" Type="0" Start="20.0" Num="-1"/>
        </TRACK>
        <TRACK TrackID="104" Name="Glass Sky" Artist="Juno Park" TotalTime="187" AverageBpm="122,00" Tonality="Ebmaj"
               Location="file://localhost/Music/Glass%20Sky.flac">
          <POSITION_MARK Name="" Type="0" Start="12.0" Num="-1"/>
        </TRACK>
        <TRACK TrackID="105" Name="" Artist="Nobody"/>
      </COLLECTION>
      <PLAYLISTS>
        <NODE Type="0" Name="ROOT" Count="3">
          <NODE Type="0" Name="Gigs" Count="1">
            <NODE Name="Friday Warmup" Type="1" KeyType="0" Entries="3">
              <TRACK Key="101"/>
              <TRACK Key="102"/>
              <TRACK Key="999"/>
              <TRACK Key="104"/>
            </NODE>
          </NODE>
          <NODE Name="By Location" Type="1" KeyType="1" Entries="2">
            <TRACK Key="file://localhost/Music/Low%20Tide.wav"/>
            <TRACK Key="file://localhost/Music/Lantern%20Road.mp3"/>
          </NODE>
          <NODE Type="0" Name="HISTORY" Count="2">
            <NODE Name="HISTORY 2026-04-02" Type="1" KeyType="0" Entries="3">
              <TRACK Key="101"/>
              <TRACK Key="102"/>
              <TRACK Key="102"/>
              <TRACK Key="103"/>
            </NODE>
            <NODE Name="HISTORY 2026-04-09" Type="1" KeyType="0" Entries="3">
              <TRACK Key="104"/>
              <TRACK Key="101"/>
              <TRACK Key="102"/>
            </NODE>
          </NODE>
        </NODE>
      </PLAYLISTS>
    </DJ_PLAYLISTS>
    """

    static func collection() throws -> RekordboxCollection {
        try RekordboxXMLReader().read(Data(xml.utf8))
    }
}

@Suite("rekordbox collection XML")
struct RekordboxXMLTests {
    let date = Date(timeIntervalSince1970: 1_794_000_000)

    @Test("Each track's title, artist, length, BPM, key and ISRC")
    func trackValues() throws {
        let collection = try RekordboxFixture.collection()
        #expect(collection.tracks.map(\.trackID) == ["101", "102", "103", "104"])
        #expect(collection.skippedTracks == 1)
        let lantern = try #require(collection.tracks.first)
        #expect(lantern.title == "Lantern Road")
        #expect(lantern.artist == "Mira Vale")
        #expect(lantern.album == "Night Bus")
        #expect(lantern.genre == "House")
        #expect(lantern.duration == 214)
        #expect(lantern.bpm == 124)
        #expect(lantern.key == Camelot.parseKey("Am"))
        #expect(lantern.playCount == 4)
        #expect(lantern.cues.count == 5)
        let comets = collection.tracks[1]
        #expect(comets.key == MusicalKey(tonic: 6, mode: .minor))
        #expect(comets.bpm == 126.5)
        #expect(comets.isrc == "QZ-ABC-26-00001")
        // Not analyzed: no BPM, no key.
        #expect(collection.tracks[2].bpm == nil)
        #expect(collection.tracks[2].key == nil)
        // A comma for the decimal point still reads.
        #expect(collection.tracks[3].bpm == 122)
        #expect(collection.tracks[3].key == MusicalKey(tonic: 3, mode: .major))
    }

    @Test("Cues become mix in and out only where they say so")
    func mixPoints() throws {
        let tracks = try RekordboxFixture.collection().tracks
        // Three memory cues: the first and the last; the hot cue and loop are left alone.
        #expect(tracks[0].mixPoints == SongCues(mixIn: 0.05, mixOut: 180.5))
        // Named hot cues.
        #expect(tracks[1].mixPoints == SongCues(mixIn: 16, mixOut: 170))
        // Fade-in and fade-out marks win over memory cues.
        #expect(tracks[2].mixPoints == SongCues(mixIn: 8, mixOut: 200))
        // One memory cue says nothing.
        #expect(tracks[3].mixPoints == SongCues())
    }

    @Test("Playlists keep their folders and order; a location key finds its track; unknown keys drop")
    func playlists() throws {
        let collection = try RekordboxFixture.collection()
        #expect(collection.playlists.map(\.name) == ["Friday Warmup", "By Location", "HISTORY 2026-04-02", "HISTORY 2026-04-09"])
        #expect(collection.playlists[0].folders == ["Gigs"])
        #expect(collection.playlists[1].trackIDs == ["103", "101"])
        #expect(collection.playlists.map(\.isHistory) == [false, false, true, true])

        let batch = collection.batch(at: date)
        #expect(batch.playlists.map(\.name) == ["Friday Warmup", "By Location"])
        #expect(batch.playlists[0].trackIDs == ["101", "102", "104"])
    }

    @Test("Histories become suggested transitions, the pair in both sessions first")
    func historySuggestions() throws {
        let batch = try RekordboxFixture.collection().batch(at: date)
        let pairs = batch.suggestions.map { "\($0.fromTrackID)>\($0.toTrackID)" }
        #expect(pairs == ["101>102", "102>103", "104>101"])
        #expect(batch.suggestions[0].sessionCount == 2)
        #expect(batch.suggestions[0].playCount == 2)
        #expect(batch.suggestions[1].sessionCount == 1)
    }

    @Test("A track's BPM and key are rekordbox's, tier 1; its ID is stable across imports")
    func importedTrack() throws {
        let collection = try RekordboxFixture.collection()
        let batch = collection.batch(at: date)
        #expect(batch.source == .rekordbox)
        #expect(batch.originKind == .rekordbox)
        let lantern = try #require(batch.track("101"))
        #expect(lantern.bpm?.value == 124)
        #expect(lantern.bpm?.source == .rekordbox)
        #expect(lantern.key?.source.tier == 1)
        #expect(lantern.durationMs == 214_000)
        #expect(lantern.durationSource == .rekordbox)
        #expect(lantern.refs.rekordboxTrackID == "101")
        #expect(SongID.scheme(of: lantern.fallbackSongID) == .local)
        #expect(lantern.fallbackSongID == collection.batch(at: date.addingTimeInterval(60)).track("101")?.fallbackSongID)
        // An ISRC makes the ID.
        #expect(batch.track("102")?.isrc == "QZABC2600001")
        #expect(batch.track("102")?.fallbackSongID == "isrc:QZABC2600001")
    }

    @Test("Not rekordbox, and not XML, say so")
    func errors() {
        #expect(throws: RekordboxXMLError.notRekordbox) {
            try RekordboxXMLReader().read(Data("<plist><dict/></plist>".utf8))
        }
        #expect(throws: RekordboxXMLError.notRekordbox) {
            try RekordboxXMLReader().read(Data("Track Name,Artist\nA,B\n".utf8))
        }
        #expect(throws: RekordboxXMLError.self) {
            try RekordboxXMLReader().read(Data("<DJ_PLAYLISTS><COLLECTION><TRACK TrackID=\"1\" Name=\"A\"".utf8))
        }
    }

    @Test("A collection ten times bigger than a big one reads quickly")
    func largeCollection() throws {
        var xml = "<DJ_PLAYLISTS><COLLECTION>"
        for n in 0..<20_000 {
            xml += "<TRACK TrackID=\"\(n)\" Name=\"Song \(n)\" Artist=\"Artist \(n % 300)\" AverageBpm=\"124.00\" Tonality=\"8A\" TotalTime=\"200\">"
            xml += "<POSITION_MARK Type=\"0\" Start=\"1.0\" Num=\"-1\"/><POSITION_MARK Type=\"0\" Start=\"190.0\" Num=\"-1\"/></TRACK>"
        }
        xml += "</COLLECTION><PLAYLISTS><NODE Type=\"0\" Name=\"ROOT\"><NODE Type=\"1\" Name=\"HISTORY 1\" KeyType=\"0\">"
        for n in 0..<2_000 { xml += "<TRACK Key=\"\(n * 7 % 20_000)\"/>" }
        xml += "</NODE></NODE></PLAYLISTS></DJ_PLAYLISTS>"
        let start = Date()
        let batch = try RekordboxXMLReader().read(Data(xml.utf8)).batch(at: date)
        #expect(batch.tracks.count == 20_000)
        #expect(batch.suggestions.count == 1_999)
        #expect(Date().timeIntervalSince(start) < 10)
    }
}

/// rekordbox writes a play history as a playlist named "HISTORY" and a date or number ("HISTORY 2026-04-02",
/// "HISTORY 001"), kept in a top-level folder named HISTORY. A playlist of a DJ's own that starts with the
/// word, "History of House", is a set to pick, not a play history (audit, 2026-11-18).
@Suite("rekordbox histories: the HISTORY folder and its dated playlists, nothing that merely starts with the word")
struct RekordboxHistoryShapeTests {
    private func isHistory(_ name: String, in folders: [String] = []) -> Bool {
        RekordboxPlaylist(name: name, folders: folders, trackIDs: []).isHistory
    }

    @Test("Dated or numbered HISTORY playlists are histories, anywhere and in any case")
    func historyNames() {
        #expect(isHistory("HISTORY 2026-04-02"))
        #expect(isHistory("HISTORY 001"))
        #expect(isHistory("History 12"))
        #expect(isHistory("history 2026-04-02 21:30"))
        #expect(isHistory("  HISTORY 2026/04/02  "))
        #expect(isHistory("HISTORY 2026-04-02", in: ["HISTORY"]))
        #expect(isHistory("HISTORY 2026-04-02", in: ["Gigs"]))
    }

    @Test("Playlists in the top-level HISTORY folder are histories when they're dated or numbered")
    func historyFolder() {
        #expect(isHistory("2026-04-02", in: ["HISTORY"]))
        #expect(isHistory("001", in: ["history"]))
        #expect(isHistory("2026-04-02 21:30", in: [" HISTORY "]))
        // A playlist of the DJ's own in that folder, with a name no session gets, isn't.
        #expect(!isHistory("My Favourites", in: ["HISTORY"]))
        #expect(!isHistory("Summer 2026 Mixes", in: ["HISTORY"]))
        // Not rekordbox's folder if it's deeper down.
        #expect(!isHistory("2026-04-02", in: ["Gigs", "HISTORY"]))
    }

    @Test("A name that only starts with the word is a set, not a history")
    func lookAlikes() {
        for name in ["History of House", "History", "HISTORY", "Historic Sets", "History Lessons 2", "History 2026 Mixes", "History 2020s",
                     "HISTORY-of-house", "Historyx 12", "Late History 2026-04-02"] {
            #expect(!isHistory(name), "\(name)")
        }
        #expect(!isHistory("Friday Warmup", in: ["History Lessons"]))
        #expect(!isHistory("Mix 1", in: ["History of House"]))
        #expect(!isHistory("2026-04-02", in: ["History of House"]))
    }

    @Test("In a collection, a playlist called History of House comes in as a set and suggests nothing")
    func importKeepsTheLookAlikes() throws {
        let xml = RekordboxFixture.xml.replacingOccurrences(
            of: "<NODE Type=\"0\" Name=\"HISTORY\" Count=\"2\">",
            with: """
            <NODE Name="History of House" Type="1" KeyType="0" Entries="2">
                  <TRACK Key="103"/>
                  <TRACK Key="104"/>
                </NODE>
                <NODE Type="0" Name="History Lessons" Count="1">
                  <NODE Name="Warm Ups" Type="1" KeyType="0" Entries="2">
                    <TRACK Key="101"/>
                    <TRACK Key="103"/>
                  </NODE>
                </NODE>
                <NODE Type="0" Name="HISTORY" Count="2">
            """
        )
        let collection = try RekordboxXMLReader().read(Data(xml.utf8))
        #expect(collection.playlists.map(\.isHistory) == [false, false, false, false, true, true])
        let batch = collection.batch(at: Date(timeIntervalSince1970: 1_794_000_000))
        #expect(batch.playlists.map(\.name) == ["Friday Warmup", "By Location", "History of House", "Warm Ups"])
        // Only the two real histories give suggestions, as before.
        #expect(batch.suggestions.map { "\($0.fromTrackID)>\($0.toTrackID)" } == ["101>102", "102>103", "104>101"])
    }
}
