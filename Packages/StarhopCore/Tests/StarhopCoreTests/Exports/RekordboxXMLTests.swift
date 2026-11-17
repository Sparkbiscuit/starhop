import Foundation
import Testing
@testable import StarhopCore

@Suite("rekordbox XML")
struct RekordboxXMLTests {
    typealias Fixture = ExportFixture

    @Test("The file, exactly: root, product, a track per song with rekordbox's attributes, one playlist")
    func golden() {
        let expected = """
        <?xml version="1.0" encoding="UTF-8"?>

        <DJ_PLAYLISTS Version="1.0.0">
          <PRODUCT Name="Starhop" Version="1.0" Company="Starhop"/>
          <COLLECTION Entries="3">
            <TRACK TrackID="1" Name="Night Drive" Artist="Glass Harbor" Composer="" Album="Coastline" Grouping="" Genre="Dance" Kind="" Size="0" TotalTime="201" DiscNumber="0" TrackNumber="0" Year="2024" AverageBpm="124.20" DateAdded="2026-11-15" BitRate="0" SampleRate="0" Comments="" PlayCount="0" Rating="0" Remixer="" Tonality="Am" Label="" Mix=""/>
            <TRACK TrackID="2" Name="Low Tide" Artist="Glass Harbor" Composer="" Album="" Grouping="" Genre="" Kind="" Size="0" TotalTime="184" DiscNumber="0" TrackNumber="0" Year="0" AverageBpm="126.00" DateAdded="2026-11-15" BitRate="0" SampleRate="0" Comments="" PlayCount="0" Rating="0" Remixer="" Tonality="D" Label="" Mix=""/>
            <TRACK TrackID="3" Name="Warehouse Edit" Artist="" Composer="" Album="" Grouping="" Genre="" Kind="" Size="0" TotalTime="0" DiscNumber="0" TrackNumber="0" Year="0" AverageBpm="0.00" DateAdded="2026-11-15" BitRate="0" SampleRate="0" Comments="" PlayCount="0" Rating="0" Remixer="" Tonality="" Label="" Mix=""/>
          </COLLECTION>
          <PLAYLISTS>
            <NODE Type="0" Name="ROOT" Count="1">
              <NODE Name="Friday" Type="1" KeyType="0" Entries="3">
                <TRACK Key="1"/>
                <TRACK Key="2"/>
                <TRACK Key="3"/>
              </NODE>
            </NODE>
          </PLAYLISTS>
        </DJ_PLAYLISTS>

        """
        #expect(RekordboxXML.document(Fixture.friday()) == expected)
    }

    @Test("Tonality is rekordbox's classic notation for all 24 keys: flats, except F sharp")
    func tonality() {
        let major = ["C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
        let minor = ["Cm", "Dbm", "Dm", "Ebm", "Em", "Fm", "F#m", "Gm", "Abm", "Am", "Bbm", "Bm"]
        for tonic in 0...11 {
            #expect(RekordboxXML.tonality(MusicalKey(tonic: tonic, mode: .major)) == major[tonic])
            #expect(RekordboxXML.tonality(MusicalKey(tonic: tonic, mode: .minor)) == minor[tonic])
        }
        // C sharp minor and G sharp minor are the two keys the app's own names spell with sharps.
        #expect(Camelot.musicalName(MusicalKey(tonic: 1, mode: .minor)) == "C♯m")
        #expect(RekordboxXML.tonality(MusicalKey(tonic: 1, mode: .minor)) == "Dbm")
        #expect(RekordboxXML.tonality(MusicalKey(tonic: 8, mode: .minor)) == "Abm")
        // Plain ASCII: no flat or sharp symbols.
        let names = (0...11).flatMap { [RekordboxXML.tonality(MusicalKey(tonic: $0, mode: .major)), RekordboxXML.tonality(MusicalKey(tonic: $0, mode: .minor))] }
        #expect(Set(names).count == 24)
        #expect(names.allSatisfy { $0.allSatisfy(\.isASCII) })
    }

    @Test("The key is the song's effective one, and a song with no key has an empty Tonality")
    func effectiveKey() {
        let xml = RekordboxXML.document(Fixture.friday())
        #expect(xml.contains(#"Tonality="Am""#), "resolved A minor")
        #expect(xml.contains(#"Tonality="D""#), "the DJ's own D major")
        #expect(xml.contains(#"Tonality="" Label"#), "no key")
    }

    @Test("AverageBpm has two decimals, and a missing tempo is 0.00 as rekordbox writes an unanalysed track")
    func averageBPM() {
        let songs = [
            Song(id: "a", title: "A", artist: "X", bpm: Fixture.resolved(128), addedAt: Fixture.added),
            Song(id: "b", title: "B", artist: "X", bpm: Fixture.resolved(131.994), addedAt: Fixture.added),
            Song(id: "c", title: "C", artist: "X", addedAt: Fixture.added),
            Song(id: "d", title: "D", artist: "X", bpm: Fixture.resolved(-5), addedAt: Fixture.added),
        ]
        let xml = RekordboxXML.document(Fixture.plain(songs))
        let values = xml.matches(of: /AverageBpm="([^"]*)"/).map { String($0.1) }
        #expect(values == ["128.00", "131.99", "0.00", "0.00"])
    }

    @Test("Ampersands, quotes, angle brackets and line breaks are escaped; accents stay as they are")
    func escaping() {
        let song = Song(
            id: "a", title: "Rock & \"Roll\" <Edit>", artist: "Tiësto", album: "Łaszewo\nPart 2\t'94",
            genres: ["House", "Pop & Rock"], addedAt: Fixture.added
        )
        let xml = RekordboxXML.document(Fixture.plain([song], name: "A & B \"live\""))
        #expect(xml.contains(#"Name="Rock &amp; &quot;Roll&quot; &lt;Edit&gt;""#))
        #expect(xml.contains(#"Artist="Tiësto""#))
        #expect(xml.contains(#"Album="Łaszewo&#10;Part 2&#9;'94""#))
        #expect(xml.contains(#"Genre="House, Pop &amp; Rock""#))
        #expect(xml.contains(#"<NODE Name="A &amp; B &quot;live&quot;" Type="1""#))
        #expect(RekordboxXML.escaped("a\u{1}b\u{FFFE}c\r") == "abc&#13;", "characters XML 1.0 can't hold are dropped")
    }

    @Test("What it writes parses as XML, and the values come back")
    func wellFormed() throws {
        let song = Song(id: "a", title: "Rock & \"Roll\" <Edit>\nLive", artist: "Tiësto", genres: ["House"], addedAt: Fixture.added)
        let set = Fixture.plain([song, Fixture.nightDrive, song], name: "Łaszewo & Co")
        let xml = RekordboxXML.document(set)

        let parser = XMLParser(data: Data(xml.utf8))
        let reader = Reader()
        parser.delegate = reader
        #expect(parser.parse(), "\(parser.parserError?.localizedDescription ?? "")")
        #expect(reader.root == "DJ_PLAYLISTS")
        #expect(reader.tracks.count == 2, "the collection lists each song once")
        #expect(reader.tracks[0]["Name"] == "Rock & \"Roll\" <Edit>\nLive")
        #expect(reader.tracks[0]["Artist"] == "Tiësto")
        #expect(reader.tracks[1]["Name"] == "Night Drive")
        #expect(reader.playlistName == "Łaszewo & Co")
        #expect(reader.playlistKeys == ["1", "2", "1"], "a song in the set twice is in the playlist twice")
    }

    @Test("A song in the set twice has one TrackID and two playlist entries")
    func duplicates() {
        let xml = RekordboxXML.document(Fixture.plain([Fixture.nightDrive, Fixture.lowTide, Fixture.nightDrive]))
        #expect(xml.contains(#"<COLLECTION Entries="2">"#))
        #expect(xml.contains(#"Entries="3">"#))
        let keys = xml.matches(of: /<TRACK Key="(\d+)"\/>/).map { String($0.1) }
        #expect(keys == ["1", "2", "1"])
    }

    @Test("A file location is written the way rekordbox writes one; a song without a file has none")
    func locations() {
        var options = RekordboxXML.Options()
        options.fileLocations = ["am:101": URL(fileURLWithPath: "/Users/dj/Music/Night Drive (Original Mix).mp3")]
        let xml = RekordboxXML.document(Fixture.friday(), options: options)
        #expect(xml.contains(#"Rating="0" Location="file://localhost/Users/dj/Music/Night%20Drive%20(Original%20Mix).mp3" Remixer="""#))
        #expect(xml.matches(of: /Location=/).count == 1)

        #expect(RekordboxXML.location(of: URL(fileURLWithPath: "/a b/c#d?e%f.wav")) == "file://localhost/a%20b/c%23d%3Fe%25f.wav")
        // Non-ASCII is percent-encoded as UTF-8 (the path as the file system gives it: "ë" would arrive as
        // "e" and a combining mark, so this uses a letter that has no such form).
        #expect(RekordboxXML.location(of: URL(fileURLWithPath: "/Music/Łaszewo.wav")) == "file://localhost/Music/%C5%81aszewo.wav")
    }

    @Test("The date added is the day the song joined the library, in the zone given")
    func dateAdded() {
        let late = Song(id: "a", title: "A", artist: "X", addedAt: Fixture.utc(2026, 11, 15, 23))
        var options = RekordboxXML.Options()
        #expect(RekordboxXML.document(Fixture.plain([late]), options: options).contains(#"DateAdded="2026-11-15""#))
        options.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        #expect(RekordboxXML.document(Fixture.plain([late]), options: options).contains(#"DateAdded="2026-11-16""#))
    }

    @Test("A song with a length rounds it to seconds; a release date gives its year")
    func lengthAndYear() {
        let xml = RekordboxXML.document(Fixture.plain([Fixture.lowTide, Fixture.nightDrive]))
        #expect(xml.contains(#"TotalTime="184""#))
        #expect(xml.contains(#"TotalTime="201""#))
        #expect(xml.contains(#"Year="2024""#))
    }

    @Test("The product's version is the app's to give")
    func productVersion() {
        var options = RekordboxXML.Options()
        options.productVersion = "0.9.2"
        #expect(RekordboxXML.document(Fixture.friday(), options: options).contains(#"<PRODUCT Name="Starhop" Version="0.9.2" Company="Starhop"/>"#))
    }

    @Test("An empty set is an empty collection and an empty playlist")
    func empty() {
        let expected = """
        <?xml version="1.0" encoding="UTF-8"?>

        <DJ_PLAYLISTS Version="1.0.0">
          <PRODUCT Name="Starhop" Version="1.0" Company="Starhop"/>
          <COLLECTION Entries="0">
          </COLLECTION>
          <PLAYLISTS>
            <NODE Type="0" Name="ROOT" Count="1">
              <NODE Name="Nothing yet" Type="1" KeyType="0" Entries="0"/>
            </NODE>
          </PLAYLISTS>
        </DJ_PLAYLISTS>

        """
        #expect(RekordboxXML.document(Fixture.plain([], name: "Nothing yet")) == expected)
    }

    @Test("A chain is a playlist like a set")
    func chain() {
        let xml = RekordboxXML.document(Fixture.friday(name: "Warm up", kind: .chain))
        #expect(xml.contains(#"<NODE Name="Warm up" Type="1" KeyType="0" Entries="3">"#))
    }

    /// Collects what the parser sees, to check the file is well formed and says what the set says.
    private final class Reader: NSObject, XMLParserDelegate {
        var root: String?
        var tracks: [[String: String]] = []
        var playlistName: String?
        var playlistKeys: [String] = []
        private var path: [String] = []

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            if root == nil { root = name }
            if name == "TRACK", path.last == "COLLECTION" { tracks.append(attributes) }
            if name == "TRACK", path.last == "NODE", let key = attributes["Key"] { playlistKeys.append(key) }
            if name == "NODE", attributes["Type"] == "1" { playlistName = attributes["Name"] }
            path.append(name)
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            path.removeLast()
        }
    }
}
