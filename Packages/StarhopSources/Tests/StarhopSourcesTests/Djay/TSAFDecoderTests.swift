import Foundation
import Testing
@testable import StarhopSources

@Suite("TSAF decoder")
struct TSAFDecoderTests {
    static let id = titleID(1)

    static func titleRecord(isrc: String? = "XXA012600001") -> Data {
        TSAFWriter.record(DjayRecords.title(id, title: "Night Drive", artist: "Glass Harbor", duration: 201.5, isrc: isrc))
    }

    @Test("A song's title record decodes: class, strings and a float32")
    func titleRecord() throws {
        let object = try TSAFDecoder.decodeObject(Self.titleRecord())
        #expect(object.className == "ADCMediaItemTitleID")
        #expect(object.string("uuid") == Self.id)
        #expect(object.string("title") == "Night Drive")
        #expect(object.string("artist") == "Glass Harbor")
        #expect(object.number("duration") == 201.5)
        #expect(object.string("isrc") == "XXA012600001")
        #expect(object.fields.count == 5)
    }

    @Test("The bytes match the layout djay writes: header, object, value before key, 4-byte alignment")
    func layout() throws {
        let bytes = [UInt8](Self.titleRecord(isrc: nil))
        #expect(Array(bytes[0..<8]) == [0x54, 0x53, 0x41, 0x46, 3, 0, 3, 0])
        // Interned: the class, the ID, "uuid", the title, "title", the artist, "artist", "duration".
        #expect(bytes[16] == 8)
        #expect(bytes[20] == 0x2B && bytes[21] == 0x08)
        let floatTag = try #require(bytes.firstIndex(of: 0x13))
        let value = floatTag + 1 + (4 - (floatTag + 1) % 4) % 4
        #expect(value % 4 == 0)
        #expect(Float(bitPattern: UInt32(bytes[value]) | UInt32(bytes[value + 1]) << 8 | UInt32(bytes[value + 2]) << 16 | UInt32(bytes[value + 3]) << 24) == 201.5)
        #expect(bytes.last == 0x00)
    }

    @Test("Repeated strings come back through references, in nested objects and arrays")
    func references() throws {
        let title = DjayRecords.title(Self.id, title: "Low Tide", artist: "Glass Harbor", duration: 180)
        let record = TSAFWriter.record(DjayRecords.analyzed(title, titleIDString: Self.id, bpm: 124, keyIndex: 19))
        // The nested title's "uuid" pair is written as two references, `05 01 05 02`, as djay does.
        #expect([UInt8](record).windows(ofCount: 4).contains([0x05, 0x01, 0x05, 0x02]))

        let object = try TSAFDecoder.decodeObject(record)
        #expect(object.className == "ADCMediaItemAnalyzedData")
        #expect(object.number("bpm") == 124)
        #expect(object.integer("keySignatureIndex") == 19)
        #expect(object["isStraightGrid"] == .bool(true))
        let nested = try #require(object.array("titleIDs")?.first?.object)
        #expect(nested.className == "ADCMediaItemTitleID")
        #expect(nested.string("uuid") == Self.id)
        #expect(nested.string("title") == "Low Tide")
    }

    @Test("History items: float64 dates aligned to 8, small integers, booleans as 1 and 0")
    func historyItem() throws {
        let title = DjayRecords.title(Self.id, title: "A", artist: "B", duration: 200)
        for deck: UInt8 in [1, 2] {
            let record = TSAFWriter.record(DjayRecords.play("item-1", session: "session-1", title: title, deck: deck, start: 815_000_123.25))
            let object = try TSAFDecoder.decodeObject(record)
            #expect(object.integer("deckNumber") == Int(deck))
            #expect(object.number("startTime") == 815_000_123.25)
            #expect(object.string("sessionUUID") == "session-1")
            #expect(object.object("titleID")?.string("uuid") == Self.id)
        }
        let session = try TSAFDecoder.decodeObject(TSAFWriter.record(DjayRecords.session("s", items: ["a", "b"], start: 1, end: 2)))
        #expect(session.integer("deviceType") == 0)
        #expect(session.array("itemUUIDs") == [.string("a"), .string("b")])
    }

    @Test("Locations: URLs inside an array")
    func locations() throws {
        let title = DjayRecords.title(Self.id, title: "A", artist: "B", duration: 200)
        let record = TSAFWriter.record(DjayRecords.location(Self.id, titleIDs: [title], uris: [
            "apple-music:catalog:track:1440833098", "apple-music:library:track:i.abc",
        ]))
        let object = try TSAFDecoder.decodeObject(record)
        #expect(object.array("sourceURIs") == [.url("apple-music:catalog:track:1440833098"), .url("apple-music:library:track:i.abc")])
        #expect(object.integer("type") == 1)
    }

    @Test("Every truncation of a good record fails cleanly")
    func truncated() {
        let bytes = [UInt8](Self.titleRecord())
        for length in 0..<bytes.count {
            #expect(throws: TSAFError.self) { try TSAFDecoder.decode(Data(bytes[0..<length])) }
        }
    }

    @Test("A cut inside a value says where")
    func truncatedOffset() {
        let bytes = [UInt8](Self.titleRecord())
        #expect(throws: TSAFError.truncated(offset: bytes.count - 1)) {
            try TSAFDecoder.decode(Data(bytes.dropLast()))
        }
    }

    @Test("Wrong magic")
    func wrongMagic() {
        var bytes = [UInt8](Self.titleRecord())
        bytes[0] = 0x42
        #expect(throws: TSAFError.badMagic) { try TSAFDecoder.decode(Data(bytes)) }
        #expect(throws: TSAFError.badMagic) { try TSAFDecoder.decode(Data("bplist00".utf8)) }
        #expect(throws: TSAFError.badMagic) { try TSAFDecoder.decode(Data()) }
    }

    @Test("Wrong version")
    func wrongVersion() {
        let record = TSAFWriter.record(DjayRecords.title(Self.id, title: "A", artist: "B", duration: 1), version: (4, 3))
        #expect(throws: TSAFError.unsupportedVersion(major: 4, minor: 3)) { try TSAFDecoder.decode(record) }
        let minor = TSAFWriter.record(DjayRecords.title(Self.id, title: "A", artist: "B", duration: 1), version: (3, 2))
        #expect(throws: TSAFError.unsupportedVersion(major: 3, minor: 2)) { try TSAFDecoder.decode(minor) }
    }

    @Test("An unknown tag fails the record rather than guessing")
    func unknownTag() {
        let record = TSAFWriter.record(.object("X", [("blob", .raw([0x15, 0, 0, 0, 2, 0, 0, 0, 1, 2]))]))
        #expect(throws: TSAFError.unknownTag(0x15, offset: 24)) { try TSAFDecoder.decode(record) }
    }

    @Test("A reference to a string not yet interned")
    func badReference() {
        let record = TSAFWriter.record(.object("X", [("a", .raw([0x05, 0x07]))]), stringCount: 2)
        #expect(throws: TSAFError.badStringReference(7, offset: 24)) { try TSAFDecoder.decode(record) }
    }

    @Test("A header count that doesn't match the strings means the bytes were misread")
    func stringCountMismatch() {
        let record = TSAFWriter.record(DjayRecords.title(Self.id, title: "A", artist: "B", duration: 1), stringCount: 3)
        #expect(throws: TSAFError.stringCountMismatch(expected: 3, actual: 8)) { try TSAFDecoder.decode(record) }
    }

    @Test("Bytes after the root")
    func trailingBytes() {
        let record = Self.titleRecord() + Data([0x00])
        #expect(throws: TSAFError.trailingBytes(offset: record.count - 1)) { try TSAFDecoder.decode(record) }
    }

    @Test("The root must be an object")
    func rootNotObject() {
        let record = TSAFWriter.record(.string("loose"))
        #expect(throws: TSAFError.rootNotObject) { try TSAFDecoder.decode(record) }
    }

    @Test("A key that isn't a string")
    func keyNotString() {
        let record = TSAFWriter.record(.object("X", [("a", .raw([]))]))
        // The value `.raw([])` writes nothing, so the key's 08 lands where a value goes and "a" is read as a
        // value, then 0x00 ends the object early: anything but a clean decode.
        #expect(throws: TSAFError.self) { try TSAFDecoder.decode(record) }
        let numberKey = TSAFWriter.record(.object("X", [("ignored", .raw([0x2D, 0x2D]))]))
        #expect(throws: TSAFError.self) { try TSAFDecoder.decode(numberKey) }
    }

    @Test("Bytes that aren't UTF-8")
    func invalidUTF8() {
        let record = TSAFWriter.record(.object("X", [("a", .raw([0x08, 0xFF, 0xFE, 0x00]))]), stringCount: 3)
        #expect(throws: TSAFError.invalidString(offset: 25)) { try TSAFDecoder.decode(record) }
    }

    @Test("An array count past the end of the record")
    func hugeArray() {
        let record = TSAFWriter.record(.object("X", [("a", .raw([0x0B, 0, 0, 0, 0xFF, 0xFF, 0xFF, 0x7F]))]))
        #expect(throws: TSAFError.self) { try TSAFDecoder.decode(record) }
    }

    @Test("Nesting deeper than any real record")
    func tooDeep() {
        var value = TSAFWriter.Value.string("leaf")
        for _ in 0..<40 {
            value = .array([value])
        }
        let record = TSAFWriter.record(.object("X", [("deep", value)]))
        #expect(throws: TSAFError.self) { try TSAFDecoder.decode(record) }
        var shallow = TSAFWriter.Value.string("leaf")
        for _ in 0..<10 {
            shallow = .array([shallow])
        }
        #expect(throws: Never.self) { try TSAFDecoder.decode(TSAFWriter.record(.object("X", [("deep", shallow)]))) }
    }

    @Test("Random bytes after a good header never crash")
    func fuzz() {
        var generator = SplitMix(seed: 0x5EED)
        let header = [UInt8](Self.titleRecord()).prefix(20)
        for _ in 0..<2000 {
            let count = Int(generator.next() % 64)
            let tail = (0..<count).map { _ in UInt8(truncatingIfNeeded: generator.next()) }
            _ = try? TSAFDecoder.decode(Data(header + [0x2B, 0x08, 0x41, 0x00] + tail))
        }
        // Flipping each byte of a good record either decodes or throws; it never traps.
        let good = [UInt8](Self.titleRecord())
        for index in good.indices {
            var bytes = good
            bytes[index] ^= 0x5A
            _ = try? TSAFDecoder.decode(Data(bytes))
        }
    }

    @Test("Value accessors")
    func accessors() {
        #expect(TSAFValue.float(2).integer == 2)
        #expect(TSAFValue.double(2.5).integer == nil)
        #expect(TSAFValue.bool(true).number == nil)
        #expect(TSAFValue.url("x").text == "x")
        #expect(TSAFValue.url("x").string == nil)
        #expect(TSAFValue.integer(3).number == 3)
        #expect(TSAFValue.double(.nan).integer == nil)
    }
}

/// A small seeded generator, so the fuzz test is the same every run.
struct SplitMix {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension Array where Element: Equatable {
    /// Every run of `count` neighbours.
    func windows(ofCount count: Int) -> [[Element]] {
        guard count > 0, self.count >= count else { return [] }
        return (0...(self.count - count)).map { Array(self[$0..<($0 + count)]) }
    }
}
