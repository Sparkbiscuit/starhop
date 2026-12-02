import Foundation
@testable import StarhopCore
import Testing
import zlib

@Suite("Share links")
struct SharedSelectionTests {
    // MARK: - Fixtures

    private static let words = [
        "Lemonade", "Lido", "Velvet", "Static", "Tidewater", "Last", "Tram", "Home", "Kiln", "Glass", "Harbour", "Neon",
        "Vestry", "Saltmarsh", "Orbit", "Low", "Tide", "Paper", "Moon", "Copper", "Signal", "Quiet", "Engine", "Room",
    ]

    /// A set of `count` songs that reads like a real one: two or three word titles, an artist, a key, a tempo, a
    /// ten-digit Apple Music ID and a place.
    static func selection(_ count: Int, kind: SharedSelection.Kind = .set) -> SharedSelection {
        let songs = (0..<count).map { i in
            SharedSelection.Song(
                title: "\(words[i % 24]) \(words[(i * 7 + 3) % 24])" + (i % 3 == 0 ? " \(words[(i * 5 + 1) % 24])" : ""),
                artist: "\(words[(i * 11 + 5) % 24]) \(words[(i * 13 + 2) % 24])",
                key: CamelotKey(number: i % 12 + 1, letter: i % 2 == 0 ? .a : .b),
                bpm: 112 + Double(i % 19),
                appleMusicID: String(1_500_000_000 + i * 7_919),
                place: MapPoint(x: Double((i * 37) % 100) / 100 + 0.004, y: Double((i * 53) % 100) / 100 + 0.002)
            )
        }
        let techniques: [Technique?] = [.blend, nil, .echo, .cut, nil, .filter]
        var selection = SharedSelection.running(kind: kind, name: "Friday at Kiln", songs: songs) { from, _ in
            techniques[from % techniques.count]
        }
        selection.aspect = 0.4637
        return selection
    }

    private static func roundTrip(_ selection: SharedSelection) -> SharedSelection? {
        guard case let .selection(read)? = SharedLink.read(SharedLink.url(for: selection)) else { return nil }
        return read
    }

    // MARK: - Round trips

    @Test("A set goes to a link and back with every field", arguments: [1, 2, 12, 100])
    func roundTrip(count: Int) throws {
        let sent = Self.selection(count)
        let read = try #require(Self.roundTrip(sent))
        #expect(read.kind == .set)
        #expect(read.name == sent.name)
        #expect(read.aspect == 0.464)
        #expect(read.more == 0)
        #expect(read.songs.count == count)
        for (a, b) in zip(sent.songs, read.songs) {
            #expect(a.title == b.title)
            #expect(a.artist == b.artist)
            #expect(a.key == b.key)
            #expect(a.bpm == b.bpm)
            #expect(a.appleMusicID == b.appleMusicID)
            let place = try #require(b.place)
            let expected = try #require(a.place)
            #expect(abs(place.x - expected.x) <= 0.0005 && abs(place.y - expected.y) <= 0.0005)
        }
        #expect(read.links == sent.links)
        #expect(read.links.count == count - 1)
    }

    @Test("Past 100 songs the link carries the first 100 and how many more")
    func longSet() throws {
        let songs = Self.selection(100).songs + [SharedSelection.Song(title: "One Too Many", artist: "Overflow")]
        let sent = SharedSelection.running(kind: .set, name: "Long Night", songs: songs)
        #expect(sent.songs.count == 100)
        #expect(sent.more == 1)
        #expect(sent.links.count == 99)
        let read = try #require(Self.roundTrip(sent))
        #expect(read.songs.count == 100)
        #expect(read.more == 1)
        #expect(read.songs.last?.title == songs[99].title)
    }

    @Test("A path keeps its kind, and a song with no key, BPM, ID or place leaves them out")
    func pathAndGaps() throws {
        let sent = SharedSelection.running(kind: .path, name: "Velvet Static to Tidewater", songs: [
            SharedSelection.Song(title: "Velvet Static", artist: "Copper Signal", key: CamelotKey(number: 8, letter: .a), bpm: 124.5),
            SharedSelection.Song(title: "Tidewater", artist: ""),
        ])
        let json = try #require(String(data: SharedLink.json(for: sent), encoding: .utf8))
        #expect(json.contains("\"k\":\"path\""))
        #expect(json.contains("\"k\":\"8A\""))
        #expect(json.contains("\"b\":124.5"))
        #expect(!json.contains("\"am\""))
        #expect(!json.contains("\"p\""))
        #expect(!json.contains("\"m\""))
        #expect(!json.contains("\"r\""))
        #expect(json.contains("\"l\":[[0,1,null]]"))
        let read = try #require(Self.roundTrip(sent))
        #expect(read == sent)
        #expect(read.bandAspect == 0.5625)
        // With no place, the reader lays the stars out itself, inside the band.
        let places = read.places
        #expect(places.count == 2)
        #expect(places.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
    }

    @Test("Names and titles in any script survive the trip")
    func unicode() throws {
        let sent = SharedSelection.running(kind: .set, name: "Łaszewo 🔥 Nacht", songs: [
            SharedSelection.Song(title: "Spätkauf", artist: "Łódź Kollektiv"),
            SharedSelection.Song(title: "東京の夜", artist: "Ñandú & Søren"),
        ])
        #expect(Self.roundTrip(sent) == sent)
    }

    // MARK: - What a link never carries

    @Test("Notes, ratings, play counts, dates and file names never go in the JSON")
    func private_() throws {
        var song = Song(
            id: SongID.appleMusic("1599999999"), title: "Lemonade Lido", artist: "Pablo Serrat", appleMusicId: "1599999999",
            keyOverride: MusicalKey(tonic: 5, mode: .major), rating: Rating(4), notes: "SECRET-SONG-NOTE",
            tags: ["SECRET-TAG"], addedAt: Date(timeIntervalSince1970: 1_790_000_000)
        )
        song.refs = SongRefs()
        let local = Song(id: SongID.file(fingerprint: "SECRET-FILE"), title: "Last Tram Home", artist: "Neon Vestry", bpmOverride: 126)
        let sent = SharedSelection.running(kind: .set, name: "Friday", songs: [song.shared(), local.shared()]) { _, _ in .blend }
        let json = try #require(String(data: SharedLink.json(for: sent), encoding: .utf8))
        for secret in ["SECRET", "rating", "notes", "1790000000", "2026", "file:", "local:", "am:"] {
            #expect(!json.contains(secret), "\(secret) leaked into \(json)")
        }
        // Only the link's own keys appear.
        let object = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(Set(object.keys).isSubset(of: ["k", "n", "r", "s", "l", "m"]))
        for item in try #require(object["s"] as? [[String: Any]]) {
            #expect(Set(item.keys).isSubset(of: ["t", "a", "k", "b", "am", "p"]))
        }
        #expect(json.contains("\"k\":\"7B\""))
        #expect(json.contains("\"am\":\"1599999999\""))
    }

    // MARK: - The format

    @Test("The link is https://christoforakis.com/starhop/s#v1. and base64url with no padding")
    func format() throws {
        let url = SharedLink.url(for: Self.selection(12))
        let text = url.absoluteString
        #expect(text.hasPrefix("https://christoforakis.com/starhop/s#v1."))
        let payload = String(text.dropFirst("https://christoforakis.com/starhop/s#v1.".count))
        #expect(!payload.isEmpty)
        #expect(payload.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
    }

    @Test("The payload is raw DEFLATE, with no zlib header, as DecompressionStream('deflate-raw') reads it")
    func rawDeflate() throws {
        let selection = Self.selection(12)
        let json = SharedLink.json(for: selection)
        let compressed = SharedLink.deflate(json)
        // A zlib stream starts 0x78; a raw one has no header, so zlib with its header refuses it.
        #expect(compressed.first != 0x78)
        #expect(Self.inflate(compressed, windowBits: MAX_WBITS) == nil)
        #expect(Self.inflate(compressed, windowBits: -MAX_WBITS) == json)
    }

    /// zlib's own inflate, with a header (15) or raw (-15).
    private static func inflate(_ data: Data, windowBits: Int32) -> Data? {
        var stream = z_stream()
        guard inflateInit2_(&stream, windowBits, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { return nil }
        defer { inflateEnd(&stream) }
        var input = [UInt8](data)
        var output = [UInt8](repeating: 0, count: 1 << 20)
        let status = input.withUnsafeMutableBufferPointer { inBuffer in
            output.withUnsafeMutableBufferPointer { outBuffer in
                stream.next_in = inBuffer.baseAddress
                stream.avail_in = UInt32(inBuffer.count)
                stream.next_out = outBuffer.baseAddress
                stream.avail_out = UInt32(outBuffer.count)
                return zlib.inflate(&stream, Z_FINISH)
            }
        }
        guard status == Z_STREAM_END else { return nil }
        return Data(output.prefix(Int(stream.total_out)))
    }

    /// Titles and artists of made-up words that share almost nothing, so they compress about as badly as a
    /// real crate's: the worst case for the link's length.
    static func scattered(_ count: Int) -> SharedSelection {
        var state: UInt64 = 0x5EED
        func word() -> String {
            let letters = Array("abcdefghijklmnopqrstuvwxyz")
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let length = Int(state >> 60) % 6 + 4
            return String((0..<length).map { k in letters[Int((state >> UInt64(k * 5 % 58)) % 26)] }).capitalized
        }
        let songs = (0..<count).map { i in
            SharedSelection.Song(
                title: "\(word()) \(word())" + (i % 2 == 0 ? " \(word())" : ""), artist: "\(word()) \(word())",
                key: CamelotKey(number: i % 12 + 1, letter: i % 2 == 0 ? .a : .b), bpm: 110 + Double((i * 7) % 23),
                appleMusicID: String(1_400_000_000 + (i * 104_729) % 300_000_000),
                place: MapPoint(x: Double((i * 37) % 97) / 97, y: Double((i * 53) % 89) / 89)
            )
        }
        return SharedSelection.running(kind: .set, name: "Friday at Kiln", songs: songs) { from, _ in from % 3 == 0 ? .blend : nil }
    }

    @Test("Measured: a 12-song set's link and a 100-song set's")
    func lengths() {
        let prefix = "https://christoforakis.com/starhop/s#".count
        let sets: [(label: String, twelve: SharedSelection, hundred: SharedSelection)] = [
            ("words", Self.selection(12), Self.selection(100)), ("scattered", Self.scattered(12), Self.scattered(100)),
        ]
        for (label, twelveSet, hundredSet) in sets {
            let twelve = SharedLink.url(for: twelveSet).absoluteString
            let hundred = SharedLink.url(for: hundredSet).absoluteString
            print("Share link (\(label)): 12 songs \(twelve.count) characters (fragment \(twelve.count - prefix)); 100 songs \(hundred.count) (fragment \(hundred.count - prefix))")
            // The spec's budget: about 900 bytes for 12, about 6 KB for 100.
            #expect(twelve.count - prefix < 1_400)
            #expect(hundred.count - prefix < 9_000)
        }
        print("Share link sample: \(SharedLink.url(for: Self.selection(3)).absoluteString)")
    }

    // MARK: - Reading what isn't whole

    @Test("A link cut short, mangled or empty is broken", arguments: [
        "", "v1.", "v1", "v.", "x1.abc", "v1.!!!!", "v1.AAAA", "1.abcd", "vv1.abcd", "v1.abc=",
    ])
    func broken(fragment: String) {
        #expect(SharedLink.decode(fragment: fragment) == .broken)
    }

    @Test("Half a real link is broken")
    func truncated() {
        let fragment = SharedLink.fragment(for: Self.selection(12))
        #expect(SharedLink.decode(fragment: String(fragment.prefix(fragment.count / 2))) == .broken)
        #expect(SharedLink.decode(fragment: String(fragment.dropLast(3))) == .broken)
    }

    @Test("JSON that isn't a selection is broken")
    func wrongShape() {
        func fragment(_ json: String) -> String { "v1." + SharedLink.base64URL(SharedLink.deflate(Data(json.utf8))) }
        #expect(SharedLink.decode(fragment: fragment("{}")) == .broken)
        #expect(SharedLink.decode(fragment: fragment(#"{"k":"set","n":"x","s":[]}"#)) == .broken)
        #expect(SharedLink.decode(fragment: fragment(#"{"k":"mixtape","n":"x","s":[{"t":"a","a":"b"}]}"#)) == .broken)
        #expect(SharedLink.decode(fragment: fragment(#"{"k":"set","n":"x","s":[{"a":"b"}]}"#)) == .broken)
        let many = Array(repeating: #"{"t":"a"}"#, count: 101).joined(separator: ",")
        #expect(SharedLink.decode(fragment: fragment(#"{"k":"set","n":"x","s":[\#(many)]}"#)) == .broken)
    }

    @Test("A value it can do without is left out: a bad key, BPM, ID or place, a link to nowhere, a new technique")
    func lenient() throws {
        let json = #"{"k":"set","n":"x","s":[{"t":"a","a":"b","k":"14C","b":-3,"am":"am:12","p":[2,"x"]},{"t":"c","k":"12b","p":[-1,1.5]}],"l":[[0,1,"scratch"],[0,9,"blend"],[1,1,null],"junk",[1,0,"echo"]],"m":-4}"#
        let fragment = "v1." + SharedLink.base64URL(SharedLink.deflate(Data(json.utf8)))
        guard case let .selection(read) = SharedLink.decode(fragment: fragment) else {
            Issue.record("Expected a selection")
            return
        }
        #expect(read.songs[0].key == nil)
        #expect(read.songs[0].bpm == nil)
        #expect(read.songs[0].appleMusicID == nil)
        #expect(read.songs[0].place == nil)
        #expect(read.songs[1].key == CamelotKey(number: 12, letter: .b))
        #expect(read.songs[1].place == MapPoint(x: 0, y: 1))
        #expect(read.links == [SharedSelection.Link(from: 0, to: 1), SharedSelection.Link(from: 1, to: 0, technique: .echo)])
        #expect(read.more == 0)
    }

    // MARK: - Bounds on what a link can hold

    private static func fragment(_ json: String) -> String {
        "v1." + SharedLink.base64URL(SharedLink.deflate(Data(json.utf8)))
    }

    private static func read(_ json: String) -> SharedSelection? {
        guard case let .selection(read) = SharedLink.decode(fragment: fragment(json)) else { return nil }
        return read
    }

    @Test("Up to 10,000 songs past the link's own are counted; more than that, in any form, is broken", arguments: [
        "10001", "50000000", "9000000000000000000", "9223372036854775807", "99999999999999999999999", "1e30",
    ])
    func hugeMore(more: String) {
        let json = #"{"k":"set","n":"x","s":[{"t":"a"},{"t":"b"}],"l":[[0,1,null]],"m":\#(more)}"#
        #expect(SharedLink.decode(fragment: Self.fragment(json)) == .broken)
    }

    @Test("A count of songs left out reads up to 10,000, and one it can't read is none")
    func moreInBounds() {
        func more(_ value: String) -> Int? {
            Self.read(#"{"k":"set","n":"x","s":[{"t":"a"}],"m":\#(value)}"#)?.more
        }
        #expect(more("10000") == 10_000)
        #expect(more("3") == 3)
        #expect(more("0") == 0)
        #expect(more("-4") == 0)
        #expect(more("2.5") == 0)
        #expect(more(#""many""#) == 0)
        #expect(more("null") == 0)
    }

    @Test("A long set's writer never counts more than a reader takes")
    func writerCapsMore() throws {
        var sent = Self.selection(100)
        sent.more = 2_000_000
        let read = try #require(Self.roundTrip(sent))
        #expect(read.more == SharedLink.moreLimit)
    }

    @Test("A link given twice comes in once, the first standing, and a song linked to itself is dropped")
    func duplicateLinks() throws {
        let repeats = Array(repeating: "[0,1,\"echo\"]", count: 5_000).joined(separator: ",")
        let read = try #require(Self.read(
            #"{"k":"set","n":"x","s":[{"t":"a"},{"t":"b"},{"t":"c"}],"l":[[0,1,"blend"],\#(repeats),[1,1,null],[2,2,"cut"],[1,0,null],[1,2,null],[0,1,null]]}"#
        ))
        #expect(read.links == [
            SharedSelection.Link(from: 0, to: 1, technique: .blend), SharedSelection.Link(from: 1, to: 0),
            SharedSelection.Link(from: 1, to: 2),
        ])
        // The review's case: a fragment of about a kilobyte that inflates to 85,000 copies of one link.
        let flood = Self.fragment(#"{"k":"set","n":"x","s":[{"t":"a"},{"t":"b"}],"l":["# + Array(repeating: "[0,1]", count: 85_000).joined(separator: ",") + "]}")
        #expect(flood.utf8.count < 2_000)
        guard case let .selection(flooded) = SharedLink.decode(fragment: flood) else {
            Issue.record("Expected a selection")
            return
        }
        #expect(flooded.links == [SharedSelection.Link(from: 0, to: 1)])
    }

    /// `count` distinct links among 100 songs, each pair one way.
    private static func links(_ count: Int) -> String {
        (0..<count).map { "[\($0 / 99),\(($0 / 99 + 1 + $0 % 99) % 100),null]" }.joined(separator: ",")
    }

    private static func hundredSongs() -> String {
        (0..<100).map { #"{"t":"s\#($0)"}"# }.joined(separator: ",")
    }

    @Test("Up to 300 distinct links read; one more is broken, however small the fragment")
    func linkLimit() throws {
        let songs = Self.hundredSongs()
        let read = try #require(Self.read(#"{"k":"set","n":"x","s":[\#(songs)],"l":[\#(Self.links(300))]}"#))
        #expect(read.links.count == 300)
        #expect(Set(read.links.map { [$0.from, $0.to] }).count == 300)
        #expect(read.links.allSatisfy { $0.from != $0.to })
        #expect(SharedLink.decode(fragment: Self.fragment(#"{"k":"set","n":"x","s":[\#(songs)],"l":[\#(Self.links(301))]}"#)) == .broken)
        // Every pair of 100 songs, 9,900 links, still fits a fragment.
        let every = Self.fragment(#"{"k":"set","n":"x","s":[\#(songs)],"l":[\#(Self.links(9_900))]}"#)
        #expect(every.utf8.count <= SharedLink.fragmentLimit)
        #expect(SharedLink.decode(fragment: every) == .broken)
    }

    @Test("A writer sends each pair once and no more than a reader takes")
    func writerCapsLinks() throws {
        var sent = Self.selection(100)
        sent.links = (0..<9_900).map { SharedSelection.Link(from: $0 / 99, to: ($0 / 99 + 1 + $0 % 99) % 100) } + sent.links
        let read = try #require(Self.roundTrip(sent))
        #expect(read.links.count == SharedLink.linkLimit)
        #expect(read.links == Array(sent.links.prefix(SharedLink.linkLimit)))
    }

    @Test("Names, titles and artists are cut to 1,024 bytes of UTF-8 at a character's end, as well as 200 characters")
    func textBytes() throws {
        // 200 four-byte characters: 800 bytes, all kept.
        let emoji = String(repeating: "🔥", count: 250)
        // A letter under 600 combining marks: one character, 1,201 bytes.
        let stacked = "a" + String(repeating: "\u{0301}", count: 600)
        #expect(stacked.count == 1)
        // 150 three-byte characters then "é" stacked thick: 450 bytes, then a character that doesn't fit.
        let mixed = String(repeating: "東", count: 150) + "e" + String(repeating: "\u{0301}", count: 400)
        let json = #"{"k":"set","n":"\#(stacked)","s":[{"t":"\#(emoji)","a":"\#(mixed)"},{"t":"x\#(stacked)"}]}"#
        let read = try #require(Self.read(json))
        #expect(read.name.isEmpty)
        #expect(read.songs[0].title == String(repeating: "🔥", count: 200))
        #expect(read.songs[0].artist == String(repeating: "東", count: 150))
        #expect(read.songs[1].title == "x")
        for text in [read.name, read.songs[0].title, read.songs[0].artist, read.songs[1].title] {
            #expect(text.utf8.count <= SharedLink.textByteLimit)
        }
        // A title that's nothing but the stack has no title left: broken.
        #expect(SharedLink.decode(fragment: Self.fragment(#"{"k":"set","n":"x","s":[{"t":"\#(stacked)"}]}"#)) == .broken)
        // The writer cuts the same way.
        let sent = SharedSelection.running(kind: .set, name: "Late " + stacked, songs: [
            SharedSelection.Song(title: String(repeating: "ab", count: 600), artist: "y"),
        ])
        let back = try #require(Self.roundTrip(sent))
        #expect(back.name == "Late ")
        #expect(back.songs[0].title == String(repeating: "ab", count: 100))
    }

    @Test("A later version says so")
    func newer() {
        #expect(SharedLink.decode(fragment: "v2.whatever") == .newer)
        #expect(SharedLink.decode(fragment: "v12.") == .newer)
        let url = URL(string: "https://christoforakis.com/starhop/s#v3.abc")!
        #expect(SharedLink.read(url) == .newer)
    }

    @Test("Only /starhop/s on christoforakis.com is a share link")
    func addresses() {
        let fragment = SharedLink.fragment(for: Self.selection(2))
        for good in ["https://christoforakis.com/starhop/s", "https://www.christoforakis.com/starhop/s/", "http://Christoforakis.com/starhop/s"] {
            #expect(SharedLink.isShareLink(URL(string: good + "#" + fragment)!), "\(good)")
        }
        for other in ["https://christoforakis.com/starhop/", "https://christoforakis.com/starhop/sets", "https://example.com/starhop/s",
                      "starhop://map", "https://christoforakis.com.evil.com/starhop/s"] {
            #expect(SharedLink.read(URL(string: other + "#" + fragment)!) == nil, "\(other)")
        }
        #expect(SharedLink.read(URL(string: "https://christoforakis.com/starhop/s")!) == .broken)
    }

    @Test("A link laid out without its card says the band it was laid out in, and reads back the same")
    func placedSaysItsAspect() throws {
        let sent = SharedSelection.running(kind: .path, name: "Chain", songs: Self.selection(5).songs.map {
            var song = $0
            song.place = nil
            return song
        }).placed()
        #expect(sent.aspect == SharedSelection.defaultAspect)
        #expect(sent.songs.allSatisfy { $0.place != nil })
        let json = try #require(String(data: SharedLink.json(for: sent), encoding: .utf8))
        #expect(json.contains("\"r\":0.563") || json.contains("\"r\":0.562"))
        let read = try #require(Self.roundTrip(sent))
        #expect(read.songs.map(\.place) == sent.songs.map { $0.place.map { MapPoint(x: Self.thousandths($0.x), y: Self.thousandths($0.y)) } })
    }

    private static func thousandths(_ value: Double) -> Double {
        (value * 1000).rounded() / 1000
    }

    // MARK: - From the library

    @Test("A song's shared fields: the effective key as a Camelot code, the BPM, and a catalog ID from either place")
    func fromSong() {
        let song = Song(id: SongID.appleMusic("1440000001"), title: "Wasted", artist: "Ritual", bpmOverride: 128,
                        keyOverride: MusicalKey(tonic: 2, mode: .major))
        let shared = song.shared(place: MapPoint(x: 0.5, y: 0.25))
        #expect(shared.appleMusicID == "1440000001")
        #expect(shared.key == CamelotKey(number: 10, letter: .b))
        #expect(shared.bpm == 128)
        #expect(shared.place == MapPoint(x: 0.5, y: 0.25))
        let mac = Song(id: SongID.local(), title: "Bare", artist: "", appleMusicId: "-1269548172834888142")
        #expect(mac.shared().appleMusicID == nil)
    }

    @Test("A song straight after itself isn't linked to itself")
    func repeats() {
        let a = SharedSelection.Song(title: "A", artist: "x", appleMusicID: "1")
        let b = SharedSelection.Song(title: "B", artist: "y")
        let selection = SharedSelection.running(kind: .set, name: "Loop", songs: [a, a, b, a])
        #expect(selection.links == [SharedSelection.Link(from: 1, to: 2), SharedSelection.Link(from: 2, to: 3)])
    }
}
