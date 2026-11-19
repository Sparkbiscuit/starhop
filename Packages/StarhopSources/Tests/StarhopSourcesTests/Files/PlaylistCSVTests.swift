import Foundation
import StarhopCore
import Testing
@testable import StarhopSources

@Suite("CSV playlists")
struct PlaylistCSVTests {
    let date = Date(timeIntervalSince1970: 1_794_000_000)

    // MARK: - The table

    @Test("Quotes, doubled quotes, commas and line breaks inside quotes, CRLF and a byte order mark")
    func table() {
        let text = "\u{FEFF}Title,Artist\r\n\"Hello, Again\",\"The \"\"Bright\"\" Ones\"\r\n\"Two\nLines\",Solo\r\n\r\nPlain , Spaced \r\n"
        let table = CSVTable(text: text)
        #expect(table.rows == [
            ["Title", "Artist"],
            ["Hello, Again", "The \"Bright\" Ones"],
            ["Two\nLines", "Solo"],
            ["Plain", "Spaced"],
        ])
    }

    @Test("A semicolon or tab header picks its separator")
    func separators() {
        #expect(CSVTable(text: "Title;Artist\nA;B, C\n").rows == [["Title", "Artist"], ["A", "B, C"]])
        #expect(CSVTable(text: "Title\tArtist\nA\tB\n").rows == [["Title", "Artist"], ["A", "B"]])
        #expect(CSVTable(text: "Title\nOnly\n").rows == [["Title"], ["Only"]])
        #expect(CSVTable(text: "sep=;\r\nTitle;Artist\r\nA, Part 2;B\r\n").rows == [["Title", "Artist"], ["A, Part 2", "B"]])
    }

    @Test("Windows Latin 1 still reads")
    func latin1() {
        let data = Data([0x54, 0x69, 0x74, 0x6C, 0x65, 0x0A, 0x54, 0x69, 0xEB, 0x73, 0x74, 0x6F, 0x0A])
        #expect(CSVTable(data: data).rows == [["Title"], ["Tiësto"]])
    }

    // MARK: - Encodings

    static let accented = "Title,Artist\r\nTiësto – Red Lights,Röyksopp\r\nStraße,Mötley Crüe\r\n"
    static let accentedRows = [["Title", "Artist"], ["Tiësto – Red Lights", "Röyksopp"], ["Straße", "Mötley Crüe"]]

    /// `text` as UTF-16, with a byte order mark unless `bom` is false, in either order (Excel's "Unicode
    /// Text" is little endian).
    static func utf16(_ text: String, bigEndian: Bool, bom: Bool = true) -> Data {
        var bytes: [UInt8] = bom ? (bigEndian ? [0xFE, 0xFF] : [0xFF, 0xFE]) : []
        for unit in text.utf16 {
            bytes += bigEndian ? [UInt8(unit >> 8), UInt8(unit & 0xFF)] : [UInt8(unit & 0xFF), UInt8(unit >> 8)]
        }
        return Data(bytes)
    }

    @Test("UTF-16 with a byte order mark reads, either way round, ahead of the UTF-8 guess")
    func utf16() {
        #expect(CSVTable(data: Self.utf16(Self.accented, bigEndian: false)).rows == Self.accentedRows)
        #expect(CSVTable(data: Self.utf16(Self.accented, bigEndian: true)).rows == Self.accentedRows)
        // Tab separated, as Excel writes "Unicode Text": the separator is found after decoding.
        let tabs = Self.utf16("Title\tArtist\r\nA, B\tC\r\n", bigEndian: false)
        #expect(CSVTable(data: tabs).rows == [["Title", "Artist"], ["A, B", "C"]])
        // And as a playlist: the titles come through whole, not as one letter between NULs.
        let batch = try? PlaylistCSV.read(Self.utf16(Self.accented, bigEndian: false), name: "x")
        #expect(batch?.tracks.map(\.title) == ["Tiësto – Red Lights", "Straße"])
        #expect(batch?.tracks.map(\.artist) == ["Röyksopp", "Mötley Crüe"])
        // A half character at the end (a cut file) doesn't lose the rest.
        let cut = Self.utf16("Title\nA\n", bigEndian: false) + Data([0x41])
        #expect(CSVTable(data: cut).rows == [["Title"], ["A"]])
    }

    @Test("UTF-8 reads with or without its byte order mark")
    func utf8() {
        #expect(CSVTable(data: Data(Self.accented.utf8)).rows == Self.accentedRows)
        #expect(CSVTable(data: Data([0xEF, 0xBB, 0xBF]) + Data(Self.accented.utf8)).rows == Self.accentedRows)
    }

    @Test("Text with NULs is refused rather than imported as garbage")
    func nuls() {
        // UTF-16 with no byte order mark is NUL, letter, NUL, letter.
        let bare = Self.utf16("Title,Artist\nA,B\n", bigEndian: false, bom: false)
        #expect(CSVTable(data: bare).rows.isEmpty)
        #expect(CSVTable(data: Self.utf16("Title,Artist\nA,B\n", bigEndian: true, bom: false)).rows.isEmpty)
        #expect(CSVTable(data: Data("Title,Artist\nA\0,B\n".utf8)).rows.isEmpty)
        #expect(CSVTable(text: "Title,Artist\nA,B\0\n").rows.isEmpty)
        #expect(throws: PlaylistCSVError.noRows) {
            try PlaylistCSV.read(bare, name: "x")
        }
        // A binary file isn't a playlist either.
        #expect(throws: PlaylistCSVError.self) {
            try PlaylistCSV.read(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D]), name: "x")
        }
    }

    @Test("Windows Latin 1 reads, curly quotes and dashes included")
    func windows1252() throws {
        let data = try #require(Self.accented.data(using: .windowsCP1252))
        #expect(CSVTable(data: data).rows == Self.accentedRows)
        let quoted = try #require("Title,Artist\nDon\u{2019}t Stop \u{2013} \u{201C}Remix\u{201D},Beyoncé\n".data(using: .windowsCP1252))
        #expect(CSVTable(data: quoted).rows == [["Title", "Artist"], ["Don\u{2019}t Stop \u{2013} \u{201C}Remix\u{201D}", "Beyoncé"]])
        // Accents alone, with no curly punctuation to go by: Windows, as before.
        let plain = try #require("Title,Artist\nCafé del Mar,Zoë\n".data(using: .windowsCP1252))
        #expect(CSVTable(data: plain).rows == [["Title", "Artist"], ["Café del Mar", "Zoë"]])
    }

    @Test("Mac Excel's CSV (Macintosh) is Mac Roman, and is told from Windows by where its letters land")
    func macRoman() throws {
        let data = try #require(Self.accented.data(using: .macOSRoman))
        // Mac Roman's ë, ö, ü and ß are bytes Windows reads as punctuation or symbols between two letters.
        #expect(CSVTable(data: data).rows == Self.accentedRows)
        let german = try #require("Title,Artist\nÜber den Wolken,Reinhard Mey\nGrün,Müller\n".data(using: .macOSRoman))
        #expect(CSVTable(data: german).rows == [["Title", "Artist"], ["Über den Wolken", "Reinhard Mey"], ["Grün", "Müller"]])
        // Bytes Windows has no character for are Mac Roman for certain.
        let undefined = try #require("Title,Artist\nÅsa,Françoise\nHélène,Gaëtan\n".data(using: .macOSRoman))
        #expect(CSVTable(data: undefined).rows == [["Title", "Artist"], ["Åsa", "Françoise"], ["Hélène", "Gaëtan"]])
    }

    // MARK: - Exportify

    static let exportify = """
    "Track URI","Track Name","Album Name","Artist Name(s)","Release Date","Duration (ms)","Popularity","Explicit","Added By","Added At","Genres","Record Label","Danceability","Energy","Key","Loudness","Mode","Speechiness","Acousticness","Instrumentalness","Liveness","Valence","Tempo","Time Signature"
    "spotify:track:0AbCdEfGhIjKlMnOpQrStU","Lantern Road","Night Bus","Mira Vale,Odd Harbour","2026-01-09","214000","40","false","","2026-02-01T10:00:00Z","house","Indie","0.7","0.8","9","-6.1","0","0.05","0.01","0.2","0.1","0.5","124.012","4"
    "spotify:track:1AbCdEfGhIjKlMnOpQrStU","Paper Comets","","Juno Park","2025","198000","40","false","","","","","0.7","0.8","-1","-6","1","0.05","0.01","0.2","0.1","0.5","0","4"
    "spotify:track:0AbCdEfGhIjKlMnOpQrStU","Lantern Road","Night Bus","Mira Vale,Odd Harbour","2026-01-09","214000","40","false","","","","","","","9","","0","","","","","","124.012","4"
    """

    @Test("Exportify: the layout, artists spaced, the Spotify URI, the length, and Spotify's tempo and key at tier 3")
    func exportifyLayout() throws {
        let batch = try PlaylistCSV.read(Data(Self.exportify.utf8), name: "Friday", at: date)
        #expect(batch.source == .csv(.exportify))
        #expect(batch.originKind == .csv)
        #expect(batch.tracks.count == 2)
        let lantern = batch.tracks[0]
        #expect(lantern.title == "Lantern Road")
        #expect(lantern.artist == "Mira Vale, Odd Harbour")
        #expect(lantern.album == "Night Bus")
        #expect(lantern.durationMs == 214_000)
        #expect(lantern.durationSource == .playlistExport)
        #expect(lantern.refs.spotifyURI == "spotify:track:0AbCdEfGhIjKlMnOpQrStU")
        #expect(lantern.bpm?.value == 124.01)
        #expect(lantern.bpm?.source == .playlistExport)
        #expect(lantern.bpm?.source.tier == 3)
        #expect(lantern.key?.value == MusicalKey(tonic: 9, mode: .minor))
        // Spotify's -1 key and 0 tempo are none.
        #expect(batch.tracks[1].key == nil)
        #expect(batch.tracks[1].bpm == nil)
        // One playlist, named for the file, with the repeat listed twice.
        #expect(batch.playlists.map(\.name) == ["Friday"])
        #expect(batch.playlists[0].trackIDs == ["r1", "r2", "r1"])
        // The same Spotify song always takes the same ID.
        let again = try PlaylistCSV.read(Data(Self.exportify.utf8), name: "Friday", at: date)
        #expect(again.tracks[0].fallbackSongID == lantern.fallbackSongID)
    }

    // MARK: - TuneMyMusic

    static let tuneMyMusic = """
    Track name,Artist name,Album,Playlist name,Type,ISRC,Spotify - id
    Lantern Road,Mira Vale,Night Bus,Warmup,Playlist,QZABC2600001,0AbCdEfGhIjKlMnOpQrStU
    Glass Sky,Juno Park,,Warmup,Playlist,,
    Low Tide,Mira Vale,,Peak,Playlist,qz-abc-26-00002,
    ,Nobody,,Peak,Playlist,,
    """

    @Test("TuneMyMusic: a set for each playlist name, ISRCs kept, a row with no title skipped")
    func tuneMyMusicLayout() throws {
        let batch = try PlaylistCSV.read(Data(Self.tuneMyMusic.utf8), name: "export", at: date)
        #expect(batch.source == .csv(.tuneMyMusic))
        #expect(batch.tracks.map(\.title) == ["Lantern Road", "Glass Sky", "Low Tide"])
        #expect(batch.skipped == 1)
        #expect(batch.tracks[0].isrc == "QZABC2600001")
        #expect(batch.tracks[0].fallbackSongID == "isrc:QZABC2600001")
        #expect(batch.tracks[0].refs.spotifyURI == "spotify:track:0AbCdEfGhIjKlMnOpQrStU")
        #expect(batch.tracks[2].isrc == "QZABC2600002")
        #expect(batch.playlists.map(\.name) == ["Warmup", "Peak"])
        #expect(batch.playlists[1].trackIDs == ["r3"])
        #expect(batch.tracks.allSatisfy { $0.bpm == nil && $0.key == nil })
    }

    // MARK: - Generic

    @Test("Any CSV with a title column: artist, length, BPM and key found by header")
    func genericLayout() throws {
        let text = """
        Song;Performer;Length;BPM;Key;Comment
        Lantern Road;Mira Vale;3:34;124;8A;warm
        Paper Comets;;198;126,5;F#m;
        """
        let batch = try PlaylistCSV.read(Data(text.utf8), name: "My list", at: date)
        #expect(batch.source == .csv(.generic))
        #expect(batch.tracks.count == 2)
        #expect(batch.tracks[0].artist == "Mira Vale")
        #expect(batch.tracks[0].durationMs == 214_000)
        #expect(batch.tracks[0].bpm?.value == 124)
        #expect(batch.tracks[0].key?.value == Camelot.parseKey("Am"))
        #expect(batch.tracks[0].key?.source == .playlistExport)
        #expect(batch.tracks[1].artist.isEmpty)
        #expect(batch.tracks[1].durationMs == 198_000)
        #expect(batch.tracks[1].bpm?.value == 126.5)
        #expect(batch.playlists.map(\.name) == ["My list"])
    }

    @Test("Headers meet whatever their case or punctuation")
    func headerNames() {
        #expect(PlaylistCSV.layout(of: ["track_name", "ARTIST NAME(S)"]) == .exportify)
        #expect(PlaylistCSV.layout(of: ["Track name", "Artist name", "Playlist name"]) == .tuneMyMusic)
        #expect(PlaylistCSV.layout(of: ["Title", "Artist"]) == .generic)
        #expect(PlaylistCSV.Columns(header: ["#", "Title", "Artist"]).title == 1)
        #expect(PlaylistCSV.Columns(header: ["Name", "Track Title"]).title == 1)
    }

    @Test("No title column, or no rows, is an error")
    func errors() {
        #expect(throws: PlaylistCSVError.noTitleColumn) {
            try PlaylistCSV.read(Data("Artist,Album\nA,B\n".utf8), name: "x")
        }
        #expect(throws: PlaylistCSVError.noRows) {
            try PlaylistCSV.read(Data("Title,Artist\n".utf8), name: "x")
        }
        #expect(throws: PlaylistCSVError.noRows) {
            try PlaylistCSV.read(Data("".utf8), name: "x")
        }
    }

    @Test("Lengths and Spotify IDs in their common spellings")
    func values() {
        #expect(PlaylistCSV.milliseconds("3:45") == 225_000)
        #expect(PlaylistCSV.milliseconds("1:02:03") == 3_723_000)
        #expect(PlaylistCSV.milliseconds("215") == 215_000)
        #expect(PlaylistCSV.milliseconds("215000") == 215_000)
        #expect(PlaylistCSV.milliseconds("soon") == nil)
        #expect(PlaylistCSV.spotifyURI("https://open.spotify.com/track/0AbCdEfGhIjKlMnOpQrStU?si=x") == "spotify:track:0AbCdEfGhIjKlMnOpQrStU")
        #expect(PlaylistCSV.spotifyURI("0AbCdEfGhIjKlMnOpQrStU") == "spotify:track:0AbCdEfGhIjKlMnOpQrStU")
        #expect(PlaylistCSV.spotifyURI("not an id") == nil)
        #expect(PlaylistCSV.spacedArtists("Dom Dolla,Tiësto") == "Dom Dolla, Tiësto")
        #expect(PlaylistCSV.spacedArtists("Dom Dolla;Tiësto; Rita Ora") == "Dom Dolla, Tiësto, Rita Ora")
    }

    @Test("A length no song has reads as none instead of trapping: inf, 1e400, a 20-digit number, nan, a negative")
    func hugeDurations() throws {
        for text in ["inf", "-inf", "Infinity", "nan", "1e400", "99999999999999999999", "3000000000", "-5", "0", "1e19"] {
            let csv = "Title,Artist,Duration (ms)\nSong,Someone,\(text)\n"
            let batch = try PlaylistCSV.read(Data(csv.utf8), name: "x", at: date)
            #expect(batch.tracks.count == 1, "\(text)")
            #expect(batch.tracks[0].durationMs == nil, "\(text)")
        }
        // The same with the length in a plain column, which also reads m:ss.
        for text in ["inf", "1e400", "99999999999999999999", "nan"] {
            let csv = "Title,Artist,Duration\nSong,Someone,\(text)\n"
            #expect(try PlaylistCSV.read(Data(csv.utf8), name: "x", at: date).tracks[0].durationMs == nil, "\(text)")
        }
        // The widest a length can be is the 32-bit cap djay's and rekordbox's share; one past it is none.
        let widest = "Title,Artist,Duration (ms)\nSong,Someone,\(Int32.max)\n"
        #expect(try PlaylistCSV.read(Data(widest.utf8), name: "x", at: date).tracks[0].durationMs == Int(Int32.max))
        let pastIt = "Title,Artist,Duration (ms)\nSong,Someone,\(Int64(Int32.max) + 1)\n"
        #expect(try PlaylistCSV.read(Data(pastIt.utf8), name: "x", at: date).tracks[0].durationMs == nil)
        // Ordinary lengths are untouched, fractions rounded.
        let fine = "Title,Artist,Duration (ms)\nSong,Someone,214000.6\n"
        #expect(try PlaylistCSV.read(Data(fine.utf8), name: "x", at: date).tracks[0].durationMs == 214_001)
    }

    @Test("A playlist ten times bigger than a big one reads quickly")
    func largeFile() throws {
        var text = "Track Name,Artist Name(s),Duration (ms)\n"
        for n in 0..<50_000 { text += "\"Song \(n), Part 2\",\"Artist \(n % 500)\",200000\n" }
        let start = Date()
        let batch = try PlaylistCSV.read(Data(text.utf8), name: "big", at: date)
        #expect(batch.tracks.count == 50_000)
        #expect(Date().timeIntervalSince(start) < 10)
    }
}
