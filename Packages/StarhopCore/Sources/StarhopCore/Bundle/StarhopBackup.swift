import Foundation

/// The native backup, `.starhop.json`: version 2 of the web's bundle (docs/spec/data-model.md, Backups
/// and imports).
///
/// It holds the live library in native field names: songs, transitions, sets and ideas, plus the aliases
/// left by re-keyed songs, so a restore lands old IDs on new ones. Tombstoned records aren't in it. Encode
/// and decode it with `BackupJSON`, which writes dates as epoch milliseconds like version 1.
public struct StarhopBackup: Codable, Sendable, Hashable {
    /// The file extension the app gives a backup.
    public static let fileExtension = "starhop.json"

    public var app: String
    public var version: Int
    public var exportedAt: Date
    public var songs: [Song]
    public var transitions: [Transition]
    public var sets: [Setlist]
    public var ideas: [Idea]
    public var aliases: [SongAlias]

    public init(
        exportedAt: Date,
        songs: [Song] = [],
        transitions: [Transition] = [],
        sets: [Setlist] = [],
        ideas: [Idea] = [],
        aliases: [SongAlias] = []
    ) {
        self.app = BackupApp.starhop.rawValue
        self.version = BackupApp.starhop.version
        self.exportedAt = exportedAt
        self.songs = songs
        self.transitions = transitions
        self.sets = sets
        self.ideas = ideas
        self.aliases = aliases
    }

    /// A backup of `snapshot`, every list in ID order, so the same library always writes the same file.
    public init(snapshot: LibrarySnapshot, exportedAt: Date) {
        self.init(
            exportedAt: exportedAt,
            songs: snapshot.songs.sorted { $0.id < $1.id },
            transitions: snapshot.transitions.sorted { $0.id < $1.id },
            sets: snapshot.setlists.sorted { $0.id < $1.id },
            ideas: snapshot.ideas.sorted { $0.id < $1.id },
            aliases: snapshot.aliases.sorted { $0.oldID < $1.oldID }
        )
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        app = try c.decode(String.self, forKey: .app)
        version = try c.decode(Int.self, forKey: .version)
        exportedAt = try c.decode(.exportedAt, default: Date(timeIntervalSince1970: 0))
        songs = try c.decode(.songs, default: [])
        transitions = try c.decode(.transitions, default: [])
        sets = try c.decode(.sets, default: [])
        ideas = try c.decode(.ideas, default: [])
        aliases = try c.decode(.aliases, default: [])
    }

    /// The backup's records as native values, ready to import.
    public var snapshot: LibrarySnapshot {
        LibrarySnapshot(songs: songs, transitions: transitions, setlists: sets, ideas: ideas, aliases: aliases)
    }

    /// The file's bytes: pretty-printed, sorted keys, dates in epoch milliseconds.
    public func encoded() throws -> Data {
        try BackupJSON.makeEncoder().encode(self)
    }
}
