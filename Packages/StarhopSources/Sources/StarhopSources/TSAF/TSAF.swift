import Foundation

// TSAF: the binary archive djay writes into its YapDatabase rows (docs/spec/sources.md, "djay library").
//
// Undocumented. Read from the bytes of a copied library and checked against the MIT prior art (ArloL/
// tsaf-parser's TSAF.md, which is unsure of several tags). Every record of the five collections the importer
// reads decodes exactly with the rules below on Nick's Mac (2026-11-17): no bytes left over, and the header's
// string count equals the strings the record interns.
//
// Layout, little-endian:
//
// | Offset | Bytes | Meaning |
// |---|---|---|
// | 0 | 4 | `TSAF` |
// | 4 | 4 | version: two u16s, 3 and 3 |
// | 8 | 4 | u32, unknown (1 to 4 here) |
// | 12 | 4 | u32, zero here |
// | 16 | 4 | u32: how many strings the record interns |
// | 20 | | the root value, an object |
//
// A value is a tag byte, then its payload. Numbers are aligned to their width from the start of the record,
// with zero padding after the tag. Every new string is interned in order; `05 nn` refers back to one.
//
// | Tag | Value |
// |---|---|
// | `00` | nil |
// | `05 nn` | the string interned `nn`th (u8) |
// | `08` ... `00` | a new UTF-8 string, NUL-terminated |
// | `0B`, `0C`, `1A` | an array: pad to 4, u32 count, then that many values |
// | `0D` | true |
// | `0F nn` | an unsigned 8-bit integer |
// | `13` | float32, aligned to 4 |
// | `21` value value | a URL: its relative string, then its base (nil here) |
// | `2B` | an object: its class name (a string), then value-then-key pairs, until `00` |
// | `2D`, `2E` | the integers 1 and 0 |
// | `30` | float64, aligned to 8 (dates are seconds since 2001) |
//
// Tags seen elsewhere in djay's library but not understood well enough to trust (`02`, `0A`, `11`, `15`
// raw data) are unknown here: a record holding one fails to decode and its reader skips it. The collections
// the importer reads don't use them.

/// A decoded TSAF value.
public enum TSAFValue: Sendable, Hashable {
    case null
    case string(String)
    case integer(Int)
    case bool(Bool)
    case float(Float)
    case double(Double)
    case array([TSAFValue])
    case object(TSAFObject)
    /// A URL as its string, with the base's string folded in front when there is one.
    case url(String)

    public var string: String? {
        if case let .string(text) = self { return text }
        return nil
    }

    /// A string, or the text of a URL.
    public var text: String? {
        switch self {
        case let .string(text), let .url(text): text
        default: nil
        }
    }

    /// Any number as a double. Booleans aren't numbers.
    public var number: Double? {
        switch self {
        case let .integer(value): Double(value)
        case let .float(value): Double(value)
        case let .double(value): value
        default: nil
        }
    }

    /// An integer, or a float or double with no fraction.
    public var integer: Int? {
        switch self {
        case let .integer(value):
            return value
        case .float, .double:
            guard let number, number.isFinite, number.rounded() == number, abs(number) < 1e15 else { return nil }
            return Int(number)
        default:
            return nil
        }
    }

    public var object: TSAFObject? {
        if case let .object(object) = self { return object }
        return nil
    }

    public var array: [TSAFValue]? {
        if case let .array(values) = self { return values }
        return nil
    }
}

/// A decoded TSAF object: its class name and its fields. A key that appears twice keeps its last value.
public struct TSAFObject: Sendable, Hashable {
    public var className: String
    public var fields: [String: TSAFValue]

    public init(className: String, fields: [String: TSAFValue] = [:]) {
        self.className = className
        self.fields = fields
    }

    public subscript(key: String) -> TSAFValue? {
        fields[key]
    }

    public func string(_ key: String) -> String? {
        fields[key]?.string
    }

    public func number(_ key: String) -> Double? {
        fields[key]?.number
    }

    public func integer(_ key: String) -> Int? {
        fields[key]?.integer
    }

    public func object(_ key: String) -> TSAFObject? {
        fields[key]?.object
    }

    public func array(_ key: String) -> [TSAFValue]? {
        fields[key]?.array
    }
}

/// Why a record didn't decode. Offsets count from the start of the record.
public enum TSAFError: Error, Sendable, Hashable {
    /// Shorter than the header, or not starting with `TSAF`.
    case badMagic
    /// A version other than 3.3.
    case unsupportedVersion(major: UInt16, minor: UInt16)
    /// The record ended inside a value.
    case truncated(offset: Int)
    case unknownTag(UInt8, offset: Int)
    /// `05 nn` named a string the record hasn't interned yet.
    case badStringReference(Int, offset: Int)
    /// A key or class name that isn't a string.
    case expectedString(offset: Int)
    /// Bytes that aren't UTF-8.
    case invalidString(offset: Int)
    /// Nested deeper than any real record.
    case tooDeep(offset: Int)
    /// The record interned a different number of strings than its header says: the bytes were misread.
    case stringCountMismatch(expected: Int, actual: Int)
    /// Bytes after the root value.
    case trailingBytes(offset: Int)
    /// The root isn't an object.
    case rootNotObject
}

/// Decodes TSAF records. Strict: anything it doesn't understand is an error, so a misread never turns into
/// wrong data. Callers skip a record that fails.
public enum TSAFDecoder {
    public static let magic = Array("TSAF".utf8)
    public static let supportedVersion: (major: UInt16, minor: UInt16) = (3, 3)
    public static let headerSize = 20
    /// Real records nest three deep at most; this only guards against a hostile one.
    static let maxDepth = 32

    /// The record's root value.
    public static func decode(_ data: Data) throws(TSAFError) -> TSAFValue {
        var reader = Reader(bytes: [UInt8](data))
        return try reader.readRecord()
    }

    /// The record's root object.
    public static func decodeObject(_ data: Data) throws(TSAFError) -> TSAFObject {
        guard case let .object(object) = try decode(data) else { throw .rootNotObject }
        return object
    }

    private struct Reader {
        let bytes: [UInt8]
        var offset = 0
        var strings: [String] = []

        init(bytes: [UInt8]) {
            self.bytes = bytes
        }

        mutating func readRecord() throws(TSAFError) -> TSAFValue {
            guard bytes.count >= TSAFDecoder.headerSize, Array(bytes[0..<4]) == TSAFDecoder.magic else {
                throw .badMagic
            }
            let major = UInt16(bytes[4]) | UInt16(bytes[5]) << 8
            let minor = UInt16(bytes[6]) | UInt16(bytes[7]) << 8
            guard major == TSAFDecoder.supportedVersion.major, minor == TSAFDecoder.supportedVersion.minor else {
                throw .unsupportedVersion(major: major, minor: minor)
            }
            offset = 16
            let stringCount = Int(try u32())
            let root = try value(depth: 0)
            guard offset == bytes.count else { throw .trailingBytes(offset: offset) }
            guard strings.count == stringCount else {
                throw .stringCountMismatch(expected: stringCount, actual: strings.count)
            }
            guard case .object = root else { throw .rootNotObject }
            return root
        }

        mutating func value(depth: Int) throws(TSAFError) -> TSAFValue {
            let at = offset
            guard depth <= TSAFDecoder.maxDepth else { throw .tooDeep(offset: at) }
            let tag = try byte()
            switch tag {
            case 0x00:
                return .null
            case 0x05:
                return .string(try reference(at: at))
            case 0x08:
                return .string(try newString())
            case 0x0B, 0x0C, 0x1A:
                try align(4)
                let count = Int(try u32())
                // Each value takes at least a byte, so a count past the end is corrupt, not a big array.
                guard count <= bytes.count - offset else { throw .truncated(offset: offset) }
                var values: [TSAFValue] = []
                // Capped, so a hostile count can't reserve much before the decode fails.
                values.reserveCapacity(min(count, 256))
                for _ in 0..<count {
                    values.append(try value(depth: depth + 1))
                }
                return .array(values)
            case 0x0D:
                return .bool(true)
            case 0x0F:
                return .integer(Int(try byte()))
            case 0x13:
                try align(4)
                return .float(Float(bitPattern: try u32()))
            case 0x21:
                let relative = try value(depth: depth + 1)
                let base = try value(depth: depth + 1)
                guard let text = relative.text else { throw .expectedString(offset: at) }
                switch base {
                case .null: return .url(text)
                case let .url(baseText), let .string(baseText): return .url(baseText + text)
                default: throw .expectedString(offset: at)
                }
            case 0x2B:
                return .object(try object(depth: depth))
            case 0x2D:
                return .integer(1)
            case 0x2E:
                return .integer(0)
            case 0x30:
                try align(8)
                return .double(Double(bitPattern: try u64()))
            default:
                throw .unknownTag(tag, offset: at)
            }
        }

        /// The class name, then value-then-key pairs until a `00` where a value would start.
        mutating func object(depth: Int) throws(TSAFError) -> TSAFObject {
            var object = TSAFObject(className: try keyString())
            while true {
                guard offset < bytes.count else { throw .truncated(offset: offset) }
                if bytes[offset] == 0x00 {
                    offset += 1
                    return object
                }
                let fieldValue = try value(depth: depth + 1)
                object.fields[try keyString()] = fieldValue
            }
        }

        /// A class name or key: a new string or a reference to one.
        mutating func keyString() throws(TSAFError) -> String {
            let at = offset
            switch try byte() {
            case 0x08: return try newString()
            case 0x05: return try reference(at: at)
            default: throw .expectedString(offset: at)
            }
        }

        mutating func newString() throws(TSAFError) -> String {
            let start = offset
            guard let end = bytes[start...].firstIndex(of: 0) else { throw .truncated(offset: start) }
            guard let text = String(validating: bytes[start..<end], as: UTF8.self) else {
                throw .invalidString(offset: start)
            }
            offset = end + 1
            strings.append(text)
            return text
        }

        mutating func reference(at: Int) throws(TSAFError) -> String {
            let index = Int(try byte())
            guard index < strings.count else { throw .badStringReference(index, offset: at) }
            return strings[index]
        }

        mutating func byte() throws(TSAFError) -> UInt8 {
            guard offset < bytes.count else { throw .truncated(offset: offset) }
            defer { offset += 1 }
            return bytes[offset]
        }

        mutating func align(_ width: Int) throws(TSAFError) {
            let padded = offset + (width - offset % width) % width
            guard padded <= bytes.count else { throw .truncated(offset: offset) }
            offset = padded
        }

        mutating func u32() throws(TSAFError) -> UInt32 {
            guard offset + 4 <= bytes.count else { throw .truncated(offset: offset) }
            defer { offset += 4 }
            return (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[offset + $1]) << (8 * $1) }
        }

        mutating func u64() throws(TSAFError) -> UInt64 {
            guard offset + 8 <= bytes.count else { throw .truncated(offset: offset) }
            defer { offset += 8 }
            return (0..<8).reduce(UInt64(0)) { $0 | UInt64(bytes[offset + $1]) << (8 * $1) }
        }
    }
}
