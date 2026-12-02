import Foundation
import GRDB
import StarhopCore

/// The sample sky's library (docs/design/sample-sky.md, The sample): the store's demo library, whole (44 made-up
/// songs, 53 transitions, the set Friday at Kiln and its 2 ideas), restored into an in-memory database of its own
/// as onboarding's sky is, each song wearing its bundled cover.
///
/// It never touches the person's library: it's a separate database that lives only in memory and goes with the
/// sample. And it says what it is in the database itself (`PRAGMA application_id`, `isSampleSky`), so whatever
/// works on the person's library refuses it even if it were handed one: sync (`CloudSyncEngine`,
/// `SyncCoordinator`), the whole-file reading (`FullTrackQueue`), and the catalog backfill's and the preview
/// analyzer's questions (`SongRepository.wantingCatalogDetails`, `wantingPreviewAnalysis`). Its songs don't exist;
/// they'd go looking.
public enum SampleSkyLibrary {
    /// The sample's mark, `PRAGMA application_id`: "SSKY".
    public static let applicationID: Int32 = 0x5353_4B59

    /// Restores the sample from its bundle: the backup `file`, and `covers`, a folder of `<slug>.heic` (the song
    /// `demo:<slug>` wears `<slug>.heic`). A song with no cover there keeps none.
    public static func open(file: URL, covers: URL?, at date: Date = Date()) throws -> StarhopDatabase {
        try open(Data(contentsOf: file), covers: covers, at: date)
    }

    /// Restores the sample from a backup's bytes into a new in-memory database, marked as the sample.
    public static func open(_ data: Data, covers: URL?, at date: Date = Date()) throws -> StarhopDatabase {
        let queue = try DatabaseQueue(configuration: StarhopDatabase.configuration)
        try queue.writeWithoutTransaction { db in
            try db.execute(sql: "PRAGMA application_id = \(applicationID)")
        }
        let database = try StarhopDatabase(queue)
        try database.importer.importData(covers.map { try dressed(data, covers: $0) } ?? data, at: date)
        return database
    }

    /// The backup with each song's artwork pointing at its cover's file, as the demo store's loader does
    /// (App/Debug/DemoStore.swift), so the artwork loader fetches it like any cover.
    static func dressed(_ data: Data, covers: URL) throws -> Data {
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              var tracks = root["tracks"] as? [[String: Any]]
        else { return data }
        for index in tracks.indices {
            guard let id = tracks[index]["id"] as? String, let slug = slug(of: id) else { continue }
            let cover = covers.appending(path: slug + ".heic", directoryHint: .notDirectory)
            if FileManager.default.fileExists(atPath: cover.path) {
                tracks[index]["artwork"] = cover.absoluteString
            }
        }
        root["tracks"] = tracks
        return try JSONSerialization.data(withJSONObject: root)
    }

    /// The cover's name for a sample song: `demo:tidewater` wears `tidewater`.
    static func slug(of id: String) -> String? {
        let prefix = "demo:"
        guard id.hasPrefix(prefix), id.count > prefix.count else { return nil }
        return String(id.dropFirst(prefix.count))
    }
}

/// What the sample's database is refused for.
public enum SampleSkyRefusal: Error, Sendable, Hashable {
    /// Sync: the sample never reaches iCloud.
    case sync
}

extension Database {
    /// This is the sample sky's database (`SampleSkyLibrary`).
    public var isSampleSky: Bool {
        (try? Int32.fetchOne(self, sql: "PRAGMA application_id")) == SampleSkyLibrary.applicationID
    }
}
