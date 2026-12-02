import Foundation
import GRDB
import StarhopCore

/// The library database: a migrated GRDB writer plus the repositories over it.
///
/// The app opens one `DatabasePool` (`open(at:)`) and shares this value everywhere; GRDB's pool is
/// thread-safe, so nothing wraps it in an actor (docs/spec/architecture.md, Concurrency and state). Tests
/// and previews use an in-memory `DatabaseQueue` (`inMemory()`), which behaves the same.
public struct StarhopDatabase: Sendable {
    public let writer: any DatabaseWriter

    /// The sample sky's own library (`SampleSkyLibrary`), marked in the database itself: nothing that works on
    /// the person's library (sync, the whole-file reading, the backfill, the analyzer) takes it.
    public let isSampleSky: Bool

    public var reader: any DatabaseReader {
        writer
    }

    /// Wraps `writer` and brings its schema up to date.
    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try StarhopSchema.migrator.migrate(writer)
        isSampleSky = try writer.read { db in db.isSampleSky }
    }

    /// The app's database: a WAL-mode `DatabasePool` at `url`, created with its folder if needed, then
    /// migrated.
    public static func open(at url: URL) throws -> StarhopDatabase {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return try StarhopDatabase(DatabasePool(path: url.path, configuration: configuration))
    }

    /// An empty, migrated in-memory database.
    public static func inMemory() throws -> StarhopDatabase {
        try StarhopDatabase(DatabaseQueue(configuration: configuration))
    }

    /// Where the app keeps its library: `Library.sqlite` in a `Starhop` folder of Application Support.
    public static func defaultURL(fileManager: FileManager = .default) throws -> URL {
        try fileManager
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "Starhop", directoryHint: .isDirectory)
            .appending(path: "Library.sqlite", directoryHint: .notDirectory)
    }

    static var configuration: Configuration {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        configuration.label = "Starhop"
        return configuration
    }

    // MARK: - Repositories

    public var songs: SongRepository {
        SongRepository(writer)
    }

    public var transitions: TransitionRepository {
        TransitionRepository(writer)
    }

    public var setlists: SetlistRepository {
        SetlistRepository(writer)
    }

    public var ideas: IdeaRepository {
        IdeaRepository(writer)
    }

    public var settings: SettingsRepository {
        SettingsRepository(writer)
    }

    public var aliases: SongAliasRepository {
        SongAliasRepository(writer)
    }

    /// The library's edits and their undo.
    public var editor: LibraryEditor {
        LibraryEditor(writer)
    }

    public var importer: BackupImporter {
        BackupImporter(writer)
    }

    public var exporter: BackupExporter {
        BackupExporter(writer)
    }
}
