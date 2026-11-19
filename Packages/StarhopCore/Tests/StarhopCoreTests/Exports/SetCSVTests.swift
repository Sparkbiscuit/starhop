import Foundation
import Testing
@testable import StarhopCore

@Suite("Set CSV")
struct SetCSVTests {
    typealias Fixture = ExportFixture

    private static let header = "#,Start,Title,Artist,Album,BPM,Camelot,Key,Energy,Length,Transition,Rating,Transition notes,Apple Music,ISRC"

    private static func records(_ rows: [String]) -> String {
        ([header] + rows).joined(separator: "\r\n") + "\r\n"
    }

    @Test("The file, exactly: a header, then a record per song, each ending CRLF")
    func golden() {
        let expected = Self.records([
            "1,0:00,Night Drive,Glass Harbor,Coastline,124.2,8A,Am,7,3:21,blend,3,In G♭,https://music.apple.com/us/song/101,USX9P2400101",
            "2,3:21,Low Tide,Glass Harbor,,126.0,10B,D,,3:04,echo,0,,,",
            "3,6:25,Warehouse Edit,,,,,,,,,,,,",
        ])
        #expect(SetCSV.csv(Fixture.friday()) == expected)
    }

    @Test("Every record has the header's fifteen fields")
    func fieldCount() {
        for row in SetCSV.csv(Fixture.friday()).split(separator: "\r\n") {
            #expect(row.filter { $0 == "," }.count == 14, "\(row)")
        }
        #expect(SetCSV.header.count == 15)
    }

    @Test("A field with a comma, a quote or a line break is quoted, with quotes doubled (RFC 4180)")
    func quoting() {
        let song = Song(
            id: "a", title: "Hello, \"World\"", artist: "Line\nBreak", album: "CR\r\nLF",
            url: "https://example.com/?a=1,2", addedAt: Fixture.added
        )
        let csv = SetCSV.csv(Fixture.plain([song]))
        #expect(csv.contains("1,0:00,\"Hello, \"\"World\"\"\",\"Line\nBreak\",\"CR\r\nLF\",,,,,,,,,\"https://example.com/?a=1,2\","))
        #expect(SetCSV.quoted("plain") == "plain")
        #expect(SetCSV.quoted("a,b") == "\"a,b\"")
        #expect(SetCSV.quoted("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(SetCSV.quoted("two\nlines") == "\"two\nlines\"")
        #expect(SetCSV.quoted("two\rlines") == "\"two\rlines\"")
        #expect(SetCSV.quoted("a\r\nb") == "\"a\r\nb\"")
        // A quote with a combining mark after it is still doubled.
        #expect(SetCSV.quoted("a\"\u{0301}b") == "\"a\"\"\u{0301}b\"")
        #expect(SetCSV.quoted("\"\u{0308}\"") == "\"\"\"\u{0308}\"\"\"")
        #expect(SetCSV.quoted("") == "")
        #expect(SetCSV.quoted(" padded ") == " padded ", "spaces are part of a field in RFC 4180, so they need no quotes")
    }

    @Test("Ampersands, accents and symbols stay as they are, in UTF-8")
    func nonASCII() throws {
        let song = Song(id: "a", title: "Łaszewo", artist: "Tiësto & Friends", album: "Café ☕ del Mar", addedAt: Fixture.added)
        let csv = SetCSV.csv(Fixture.plain([song]))
        #expect(csv.contains("1,0:00,Łaszewo,Tiësto & Friends,Café ☕ del Mar,"))
        let bytes = Array(csv.utf8)
        #expect(!bytes.starts(with: [0xEF, 0xBB, 0xBF]), "no byte order mark")
        #expect(String(bytes: bytes, encoding: .utf8) == csv)
        #expect(bytes.contains(0xC5), "Ł is two bytes in UTF-8")
    }

    @Test("A song missing BPM, key, energy or length leaves those fields empty, never zero")
    func missingValues() {
        let noValues = Song(id: "a", title: "One", artist: "A", durationMs: 0, bpm: Fixture.resolved(0), addedAt: Fixture.added)
        let lengthOnly = Song(id: "b", title: "Two", artist: "B", durationMs: 3_725_000, addedAt: Fixture.added)
        let energyZero = Song(id: "c", title: "Three", artist: "C", energy: Fixture.resolved(0), addedAt: Fixture.added)
        let csv = SetCSV.csv(Fixture.plain([noValues, lengthOnly, energyZero]))
        #expect(csv == Self.records([
            "1,0:00,One,A,,,,,,,,,,,",
            "2,0:00,Two,B,,,,,,1:02:05,,,,,",
            "3,1:02:05,Three,C,,,,,,,,,,,",
        ]))
    }

    @Test("The BPM has one decimal and is the song's effective value")
    func bpm() {
        let songs = [
            Song(id: "a", title: "One", artist: "A", bpm: Fixture.resolved(128), addedAt: Fixture.added),
            Song(id: "b", title: "Two", artist: "B", bpm: Fixture.resolved(127.96), addedAt: Fixture.added),
            Song(id: "c", title: "Three", artist: "C", bpm: Fixture.resolved(90), bpmOverride: 90.04, addedAt: Fixture.added),
        ]
        let rows = SetCSV.csv(Fixture.plain(songs)).split(separator: "\r\n").dropFirst().map { $0.split(separator: ",", omittingEmptySubsequences: false)[5] }
        #expect(rows == ["128.0", "128.0", "90.0"])
    }

    @Test("A transition with no flames still writes its rating, a missing one writes none")
    func transitionColumns() {
        let csv = SetCSV.csv(Fixture.friday())
        let lines = csv.split(separator: "\r\n").map(String.init)
        #expect(lines[2].contains(",echo,0,"))
        #expect(lines[3].hasSuffix(",,,,,,,,,,,,"), "the last song has no way out saved")
    }

    @Test("An empty set is just the header")
    func empty() {
        #expect(SetCSV.csv(Fixture.plain([])) == Self.header + "\r\n")
    }

    @Test("A chain exports like a set")
    func chain() {
        let csv = SetCSV.csv(Fixture.friday(kind: .chain))
        #expect(csv.split(separator: "\r\n").count == 4)
    }
}
