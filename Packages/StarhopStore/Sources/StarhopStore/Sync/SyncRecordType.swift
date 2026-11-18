import Foundation
import GRDB
import StarhopCore

/// The record types that sync, one per table (docs/spec/data-model.md, Storage and sync).
///
/// The raw value is the CloudKit record type. Like field names, record types are named once and never
/// renamed: CloudKit's Production schema is add-only.
public enum SyncRecordType: String, Sendable, Hashable, CaseIterable, Codable {
    case song = "Song"
    case transition = "Transition"
    case setlist = "Set"
    case idea = "Idea"
    case settings = "Settings"
    case alias = "Alias"

    /// The table the type's rows live in.
    public var table: String {
        switch self {
        case .song: SongRecord.databaseTableName
        case .transition: TransitionRecord.databaseTableName
        case .setlist: SetlistRecord.databaseTableName
        case .idea: IdeaRecord.databaseTableName
        case .settings: SettingsRecord.databaseTableName
        case .alias: AliasRecord.databaseTableName
        }
    }

    /// The table's primary key column, which also travels as a field.
    public var keyColumn: String {
        self == .alias ? "oldID" : "id"
    }

    /// Columns of the table that never sync. None yet: every column of a synced table is a field. A column
    /// that's per device (a bookmark, a cache) belongs in a table of its own, but if one ever lands here, list
    /// it so the mapping leaves it out.
    var localOnlyColumns: Set<String> {
        []
    }

    /// The order a batch of fetched records is applied in: songs before the transitions and sets that name
    /// them, aliases last, so a re-key's records are all in before its alias is followed.
    var applyOrder: Int {
        switch self {
        case .settings: 0
        case .song: 1
        case .transition: 2
        case .setlist: 3
        case .idea: 4
        case .alias: 5
        }
    }
}

/// CloudKit record names: one zone holds every type, so a name must be unique across types.
///
/// - A song's record name is its ID (`am:…`, `isrc:…`, `file:…`, `local:…`), as the data model says.
/// - A transition's is its ID too (`tr:` plus 16 hex characters).
/// - The others get a prefix: `set:`, `idea:`, `alias:` (an alias's old ID is also a song's ID, so it
///   can't be the bare ID) and `settings` for the one settings row.
///
/// CloudKit takes up to 255 ASCII characters and no leading underscore. An ID that isn't plain (letters,
/// digits, `:`, `.`, `-`), or a song ID that starts with another type's prefix, is percent-escaped under a
/// `song:` or `transition:` prefix. One that would still be too long becomes `hash:<type>:` plus its SHA-256.
/// Names only ever go one way: the sync tables remember each record's type and ID by name (`syncRecord`).
public enum SyncRecordName {
    static let maxLength = 255
    static let reservedPrefixes = ["song:", "transition:", "tr:", "set:", "idea:", "alias:", "settings", "hash:"]

    public static func make(_ type: SyncRecordType, id: String) -> String {
        let name: String = switch type {
        case .song:
            isPlain(id) && !reservedPrefixes.contains(where: id.hasPrefix) ? id : "song:" + escaped(id)
        case .transition:
            isPlain(id) && id.hasPrefix("tr:") ? id : "transition:" + escaped(id)
        case .setlist:
            "set:" + escaped(id)
        case .idea:
            "idea:" + escaped(id)
        case .settings:
            id == SettingsRecord.rowID ? "settings" : "settings:" + escaped(id)
        case .alias:
            "alias:" + escaped(id)
        }
        guard name.utf8.count > maxLength else { return name }
        return "hash:\(type.rawValue.lowercased()):" + SHA256.hexDigest(id)
    }

    private static func isSafe(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "0")...UInt8(ascii: "9"):
            true
        case UInt8(ascii: ":"), UInt8(ascii: "."), UInt8(ascii: "-"):
            true
        default:
            false
        }
    }

    static func isPlain(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.allSatisfy(isSafe)
    }

    /// Percent-escapes every byte outside the plain set, `%` and `_` included.
    static func escaped(_ id: String) -> String {
        var out = ""
        for byte in id.utf8 {
            if isSafe(byte) {
                out.append(Character(Unicode.Scalar(byte)))
            } else {
                out += String(format: "%%%02X", byte)
            }
        }
        return out
    }
}
