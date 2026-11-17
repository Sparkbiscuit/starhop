import Foundation

/// Writes TSAF records for tests, the way djay lays them out (StarhopSources/TSAF/TSAF.swift): a 20-byte
/// header, then the root object. Strings are interned in order and repeated ones written as `05 nn`;
/// numbers are padded to their width from the start of the record. Every fixture here is made up.
struct TSAFWriter {
    indirect enum Value {
        case null
        case string(String)
        case u8(UInt8)
        case one
        case zero
        case yes
        case f32(Float)
        case f64(Double)
        case array([Value], tag: UInt8 = 0x0B)
        case object(String, [(String, Value)])
        case url(String)
        /// Bytes written as they are, for broken records.
        case raw([UInt8])
    }

    private(set) var bytes: [UInt8] = []
    private var interned: [String: Int] = [:]

    /// A record holding `root`. `stringCount` overrides the header's count, for broken records.
    static func record(_ root: Value, version: (UInt8, UInt8) = (3, 3), stringCount: Int? = nil) -> Data {
        var writer = TSAFWriter()
        writer.bytes = Array("TSAF".utf8) + [version.0, 0, version.1, 0] + [1, 0, 0, 0] + [0, 0, 0, 0] + [0, 0, 0, 0]
        writer.write(root)
        let count = UInt32(stringCount ?? writer.interned.count)
        for index in 0..<4 {
            writer.bytes[16 + index] = UInt8(truncatingIfNeeded: count >> (8 * UInt32(index)))
        }
        return Data(writer.bytes)
    }

    private mutating func write(_ value: Value) {
        switch value {
        case .null:
            bytes.append(0x00)
        case let .string(text):
            writeString(text)
        case let .u8(number):
            bytes += [0x0F, number]
        case .one:
            bytes.append(0x2D)
        case .zero:
            bytes.append(0x2E)
        case .yes:
            bytes.append(0x0D)
        case let .f32(number):
            bytes.append(0x13)
            pad(4)
            appendLittleEndian(UInt64(number.bitPattern), count: 4)
        case let .f64(number):
            bytes.append(0x30)
            pad(8)
            appendLittleEndian(number.bitPattern, count: 8)
        case let .array(values, tag):
            bytes.append(tag)
            pad(4)
            appendLittleEndian(UInt64(values.count), count: 4)
            values.forEach { write($0) }
        case let .object(className, fields):
            bytes.append(0x2B)
            writeString(className)
            for (key, fieldValue) in fields {
                write(fieldValue)
                writeString(key)
            }
            bytes.append(0x00)
        case let .url(text):
            bytes.append(0x21)
            writeString(text)
            bytes.append(0x00)
        case let .raw(raw):
            bytes += raw
        }
    }

    private mutating func writeString(_ text: String) {
        if let index = interned[text] {
            bytes += [0x05, UInt8(index)]
            return
        }
        interned[text] = interned.count
        bytes.append(0x08)
        bytes += Array(text.utf8)
        bytes.append(0x00)
    }

    private mutating func pad(_ width: Int) {
        while bytes.count % width != 0 {
            bytes.append(0)
        }
    }

    private mutating func appendLittleEndian(_ value: UInt64, count: Int) {
        for index in 0..<count {
            bytes.append(UInt8(truncatingIfNeeded: value >> (8 * UInt64(index))))
        }
    }
}

/// djay's record shapes, with made-up songs.
enum DjayRecords {
    /// A song's identity, `ADCMediaItemTitleID`.
    static func title(_ titleID: String, title: String, artist: String, duration: Float, isrc: String? = nil) -> TSAFWriter.Value {
        var fields: [(String, TSAFWriter.Value)] = [
            ("uuid", .string(titleID)),
            ("title", .string(title)),
            ("artist", .string(artist)),
            ("duration", .f32(duration)),
        ]
        if let isrc { fields.append(("isrc", .string(isrc))) }
        return .object("ADCMediaItemTitleID", fields)
    }

    /// `ADCMediaItemAnalyzedData`: the title nested in `titleIDs`, then bpm and key.
    static func analyzed(_ titleID: TSAFWriter.Value, titleIDString: String, bpm: Float, keyIndex: UInt8) -> TSAFWriter.Value {
        .object("ADCMediaItemAnalyzedData", [
            ("uuid", .string(titleIDString)),
            ("titleIDs", .array([titleID])),
            ("bpm", .f32(bpm)),
            ("keySignatureIndex", .u8(keyIndex)),
            ("isStraightGrid", .yes),
        ])
    }

    /// `ADCMediaItemLocation` with its source URIs.
    static func location(_ titleIDString: String, titleIDs: [TSAFWriter.Value], uris: [String]) -> TSAFWriter.Value {
        .object("ADCMediaItemLocation", [
            ("uuid", .string(titleIDString)),
            ("titleIDs", .array(titleIDs)),
            ("sourceURIs", .array(uris.map { .url($0) })),
            ("type", .one),
        ])
    }

    /// `ADCHistorySessionItem`.
    static func play(_ itemID: String, session: String, title: TSAFWriter.Value, deck: UInt8, start: Double) -> TSAFWriter.Value {
        .object("ADCHistorySessionItem", [
            ("uuid", .string(itemID)),
            ("sessionUUID", .string(session)),
            ("titleID", title),
            ("deckNumber", deck == 1 ? .one : .u8(deck)),
            ("startTime", .f64(start)),
            ("originSourceID", .string("apple-music")),
        ])
    }

    /// `ADCHistorySession`.
    static func session(_ sessionID: String, items: [String], start: Double, end: Double) -> TSAFWriter.Value {
        .object("ADCHistorySession", [
            ("uuid", .string(sessionID)),
            ("deviceName", .string("Test Mac")),
            ("deviceType", .zero),
            ("startDate", .f64(start)),
            ("endDate", .f64(end)),
            ("itemUUIDs", .array(items.map { .string($0) }, tag: 0x0C)),
        ])
    }
}
