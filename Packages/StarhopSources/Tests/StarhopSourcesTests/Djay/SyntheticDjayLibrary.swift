import Foundation
import SQLite3

/// A small made-up djay library: a YapDatabase file with djay's tables, version rows and records, written
/// to a temporary folder for one test. Nothing in it comes from a real library.
final class SyntheticDjayLibrary {
    struct Song {
        var titleID: String
        var title: String
        var artist: String
        var duration: Float
        var isrc: String?
        var catalogID: String?
        var libraryID: String?
        var bpm: Float?
        var manualBPM: Double?
        var keyIndex: Int?
    }

    struct Play {
        var itemID: String
        var session: String
        var titleID: String
        var deck: UInt8
        /// Seconds since 2001.
        var start: Double
    }

    /// The folder standing in for djay's library package.
    let folder: URL
    var databaseURL: URL {
        folder.appending(path: "MediaLibrary.db")
    }

    private var handle: OpaquePointer?

    /// The versions djay writes today.
    var formatVersion = 2
    var modelVersion = 2
    var analysisVersionTag = "2"

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "starhop-djay-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard sqlite3_open(databaseURL.path, &handle) == SQLITE_OK else {
            throw Failure(message: "can't create the test database")
        }
    }

    deinit {
        sqlite3_close_v2(handle)
        try? FileManager.default.removeItem(at: folder)
    }

    struct Failure: Error {
        var message: String
    }

    // MARK: - Building

    /// djay's tables, as its database declares them (the ones the reader touches).
    func createSchema(includeAnalysisIndex: Bool = true, includeUserDataIndex: Bool = false) throws {
        try execute("""
            CREATE TABLE "yap2" ("extension" CHAR NOT NULL, "key" CHAR NOT NULL, "data" BLOB, PRIMARY KEY ("extension", "key"));
            CREATE TABLE "database2" ("rowid" INTEGER PRIMARY KEY, "collection" CHAR NOT NULL, "key" CHAR NOT NULL, "data" BLOB, "metadata" BLOB);
            CREATE UNIQUE INDEX "true_primary_key" ON "database2" ("collection", "key");
            """)
        if includeAnalysisIndex {
            try execute("""
                CREATE TABLE "secondaryIndex_mediaItemAnalyzedDataIndex" ("rowid" INTEGER PRIMARY KEY, "bpm" REAL, "manualBPM" REAL, "keySignatureIndex" INTEGER);
                """)
        }
        if includeUserDataIndex {
            try execute("""
                CREATE TABLE "secondaryIndex_mediaItemUserDataIndex" ("rowid" INTEGER PRIMARY KEY, "tags" TEXT, "manualBPM" REAL);
                """)
        }
    }

    /// The `yap2` rows for the analysis index, and the `databaseInfo` versions.
    func writeVersions() throws {
        try insertYap("mediaItemAnalyzedDataIndex", "class", text: "YapDatabaseSecondaryIndex")
        try insertYap("mediaItemAnalyzedDataIndex", "classVersion", integer: 1)
        try insertYap("mediaItemAnalyzedDataIndex", "versionTag", text: analysisVersionTag)
        try insertRecord("databaseInfo", "formatVersion", data: archived(formatVersion))
        try insertRecord("databaseInfo", "modelVersion", data: archived(modelVersion))
        try insertRecord("databaseInfo", "platform", data: archived(2))
    }

    /// A whole library: the schema, versions, songs and history.
    func write(songs: [Song], plays: [Play] = [], sessions: [String] = []) throws {
        try createSchema(includeUserDataIndex: songs.contains { $0.manualBPM != nil })
        try writeVersions()
        for song in songs {
            try add(song)
        }
        try addHistory(plays, sessions: sessions, songs: songs)
    }

    func add(_ song: Song) throws {
        let title = DjayRecords.title(song.titleID, title: song.title, artist: song.artist, duration: song.duration, isrc: song.isrc)
        try insertRecord("mediaItemTitleIDs", song.titleID, data: TSAFWriter.record(title))

        let uris = [song.catalogID.map { "apple-music:catalog:track:\($0)" }, song.libraryID.map { "apple-music:library:track:\($0)" }].compactMap(\.self)
        if !uris.isEmpty {
            let location = DjayRecords.location(song.titleID, titleIDs: [title], uris: uris)
            try insertRecord("globalMediaItemLocations", song.titleID, data: TSAFWriter.record(location))
        }

        if let bpm = song.bpm, let keyIndex = song.keyIndex {
            let analyzed = DjayRecords.analyzed(title, titleIDString: song.titleID, bpm: bpm, keyIndex: UInt8(keyIndex))
            let rowid = try insertRecord("mediaItemAnalyzedData", song.titleID, data: TSAFWriter.record(analyzed))
            try execute(
                "INSERT INTO secondaryIndex_mediaItemAnalyzedDataIndex (rowid, bpm, manualBPM, keySignatureIndex) VALUES (?, ?, NULL, ?)",
                [.integer(rowid), .real(Double(bpm)), .integer(Int64(keyIndex))]
            )
        }
        if let manualBPM = song.manualBPM {
            let rowid = try insertRecord("mediaItemUserData", song.titleID, data: Data("not read".utf8))
            try execute(
                "INSERT INTO secondaryIndex_mediaItemUserDataIndex (rowid, tags, manualBPM) VALUES (?, NULL, ?)",
                [.integer(rowid), .real(manualBPM)]
            )
        }
    }

    func addHistory(_ plays: [Play], sessions: [String], songs: [Song]) throws {
        let byID = Dictionary(uniqueKeysWithValues: songs.map { ($0.titleID, $0) })
        for play in plays {
            guard let song = byID[play.titleID] else { continue }
            let title = DjayRecords.title(song.titleID, title: song.title, artist: song.artist, duration: song.duration, isrc: song.isrc)
            let record = DjayRecords.play(play.itemID, session: play.session, title: title, deck: play.deck, start: play.start)
            try insertRecord("historySessionItems", play.itemID, data: TSAFWriter.record(record))
        }
        for session in sessions {
            let items = plays.filter { $0.session == session }
            let starts = items.map(\.start)
            let record = DjayRecords.session(session, items: items.map(\.itemID), start: starts.min() ?? 0, end: starts.max() ?? 0)
            try insertRecord("historySessions", session, data: TSAFWriter.record(record))
        }
    }

    // MARK: - SQL

    enum Argument {
        case integer(Int64)
        case real(Double)
        case text(String)
        case blob(Data)
    }

    @discardableResult
    func insertRecord(_ collection: String, _ key: String, data: Data) throws -> Int64 {
        try execute(
            "INSERT INTO database2 (collection, key, data, metadata) VALUES (?, ?, ?, NULL)",
            [.text(collection), .text(key), .blob(data)]
        )
        return sqlite3_last_insert_rowid(handle)
    }

    func insertYap(_ extensionName: String, _ key: String, text: String) throws {
        try execute("INSERT INTO yap2 (extension, key, data) VALUES (?, ?, ?)", [.text(extensionName), .text(key), .text(text)])
    }

    func insertYap(_ extensionName: String, _ key: String, integer: Int64) throws {
        try execute("INSERT INTO yap2 (extension, key, data) VALUES (?, ?, ?)", [.text(extensionName), .text(key), .integer(integer)])
    }

    func execute(_ sql: String, _ arguments: [Argument] = []) throws {
        if arguments.isEmpty {
            guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw failure() }
            return
        }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw failure() }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, argument) in arguments.enumerated() {
            let index = Int32(offset + 1)
            switch argument {
            case let .integer(value): sqlite3_bind_int64(statement, index, value)
            case let .real(value): sqlite3_bind_double(statement, index, value)
            case let .text(value): sqlite3_bind_text(statement, index, value, -1, transient)
            case let .blob(value):
                _ = value.withUnsafeBytes { buffer in
                    sqlite3_bind_blob(statement, index, buffer.baseAddress, Int32(buffer.count), transient)
                }
            }
        }
        guard sqlite3_step(statement) == SQLITE_DONE else { throw failure() }
    }

    /// Switches the database to WAL and leaves some writes in the WAL, as djay's live file has them.
    func switchToWAL() throws {
        try execute("PRAGMA journal_mode = WAL; PRAGMA wal_autocheckpoint = 0;")
    }

    private func failure() -> Failure {
        Failure(message: String(cString: sqlite3_errmsg(handle)))
    }

    private func archived(_ number: Int) throws -> Data {
        try NSKeyedArchiver.archivedData(withRootObject: NSNumber(value: number), requiringSecureCoding: true)
    }
}

/// Made-up title IDs: 32 hex characters ending in `n`.
func titleID(_ n: Int) -> String {
    String(format: "%032x", n + 0xABC000)
}
