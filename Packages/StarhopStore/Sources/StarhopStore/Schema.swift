import GRDB
import StarhopCore

/// The database schema and its migrations (docs/spec/data-model.md).
///
/// One table per type: `song`, `transition`, `setlist`, `idea`, `syncedSettings` and `songAlias`. Column
/// names are the model's field names, which are also the synced CloudKit field names, so they're named
/// once and never renamed; later versions only add. Conventions:
/// - IDs are text primary keys: the CloudKit record names.
/// - Dates are whole epoch milliseconds (INTEGER), the web bundle's format, so imported dates round-trip
///   exactly.
/// - Fields the spec gives as JSON (refs, cues, origin, the resolved BPM, key and energy, set items, the
///   energy shape) and lists (genres, tags) are JSON text. Enums are their raw values.
/// - Every table has `deletedAt`, the sync tombstone, and `v`, the record format version CloudKit carries.
/// - Transitions name their songs as plain text with no foreign key, so a transition can arrive by sync
///   before its songs do.
/// - From v4, triggers mark every insert, update and delete on those six tables as a pending sync change
///   (`syncPending`). A later migration that rewrites rows is marked too, so the rewrite syncs; one that
///   shouldn't sync must set `syncState.applyingRemote` around its writes, as applying iCloud's changes does.
/// - Tables that are this device's alone (the sync bookkeeping from v4, `localFile` from v5, `oneTimeJob`
///   from v7) have no triggers and belong to no `SyncRecordType`, so nothing in them ever leaves the device.
public enum StarhopSchema {
    /// The record format version written into every row's `v`.
    public static let recordVersion = 1

    /// The registered migrations, oldest first.
    public static let migrationIDs = ["v1", "v2", "v3", "v4", "v5", "v6", "v7"]

    public static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1", migrate: createV1)
        migrator.registerMigration("v2", migrate: addDurationSource)
        migrator.registerMigration("v3", migrate: addTransitionKeys)
        // v4: iCloud sync's local bookkeeping and change tracking (Sync/SyncSchema.swift).
        migrator.registerMigration("v4", migrate: addSyncTracking)
        // v5: this device's music files, their bookmarks and what reading them gave (LocalFiles.swift).
        migrator.registerMigration("v5", migrate: addLocalFiles)
        // v6: a web bundle's analysis values become the preview estimates they are.
        migrator.registerMigration("v6", migrate: retierWebAnalysis)
        // v7: the one-time jobs that have run on this library (SoakCleanup.swift).
        migrator.registerMigration("v7", migrate: addOneTimeJobs)
        return migrator
    }

    private static func createV1(_ db: Database) throws {
        try db.create(table: SongRecord.databaseTableName) { t in
            t.primaryKey("id", .text)
            t.column("title", .text).notNull()
            t.column("artist", .text).notNull()
            t.column("album", .text).notNull().defaults(to: "")
            t.column("durationMs", .integer)
            t.column("isrc", .text).indexed()
            t.column("appleMusicId", .text).indexed()
            t.column("artworkURL", .text)
            t.column("previewURL", .text)
            t.column("url", .text)
            t.column("genres", .jsonText).notNull().defaults(to: "[]")
            t.column("releaseDate", .integer)
            t.column("explicit", .boolean).notNull().defaults(to: false)
            t.column("refs", .jsonText).notNull().defaults(to: "{}")
            t.column("bpm", .jsonText)
            t.column("key", .jsonText)
            t.column("energy", .jsonText)
            t.column("bpmOverride", .double)
            t.column("keyOverride", .jsonText)
            t.column("energyOverride", .integer)
            t.column("rating", .integer)
            t.column("notes", .text).notNull().defaults(to: "")
            t.column("tags", .jsonText).notNull().defaults(to: "[]")
            t.column("cues", .jsonText).notNull().defaults(to: "{}")
            t.column("origin", .jsonText)
            t.column("addedAt", .integer).notNull()
            t.column("updatedAt", .integer).notNull()
            t.column("deletedAt", .integer)
            t.column("v", .integer).notNull().defaults(to: recordVersion)
        }

        try db.create(table: TransitionRecord.databaseTableName) { t in
            t.primaryKey("id", .text)
            t.column("from", .text).notNull().indexed()
            t.column("to", .text).notNull().indexed()
            t.column("kind", .text).notNull()
            t.column("rating", .integer).notNull().defaults(to: 0)
            t.column("technique", .text)
            t.column("bars", .integer)
            t.column("outAt", .double)
            t.column("inAt", .double)
            t.column("notes", .text).notNull().defaults(to: "")
            t.column("status", .text).notNull()
            t.column("source", .text).notNull()
            t.column("starred", .boolean).notNull().defaults(to: false)
            t.column("createdAt", .integer).notNull()
            t.column("updatedAt", .integer).notNull()
            t.column("deletedAt", .integer)
            t.column("v", .integer).notNull().defaults(to: recordVersion)
        }

        try db.create(table: SetlistRecord.databaseTableName) { t in
            t.primaryKey("id", .text)
            t.column("kind", .text).notNull()
            t.column("name", .text).notNull()
            t.column("notes", .text).notNull().defaults(to: "")
            t.column("venue", .text).notNull().defaults(to: "")
            t.column("date", .integer)
            t.column("items", .jsonText).notNull().defaults(to: "[]")
            t.column("energyShape", .jsonText)
            t.column("targetMinutes", .integer)
            t.column("createdAt", .integer).notNull()
            t.column("updatedAt", .integer).notNull()
            t.column("deletedAt", .integer)
            t.column("v", .integer).notNull().defaults(to: recordVersion)
        }

        try db.create(table: IdeaRecord.databaseTableName) { t in
            t.primaryKey("id", .text)
            t.column("text", .text).notNull()
            t.column("kind", .text).notNull()
            t.column("source", .text)
            t.column("createdAt", .integer).notNull()
            t.column("updatedAt", .integer).notNull()
            t.column("deletedAt", .integer)
            t.column("v", .integer).notNull().defaults(to: recordVersion)
        }

        try db.create(table: SettingsRecord.databaseTableName) { t in
            t.primaryKey("id", .text)
            t.column("keyNotation", .text).notNull()
            t.column("tempoFoldLower", .double).notNull()
            t.column("tempoFoldUpper", .double).notNull()
            t.column("maxPitchPercent", .double).notNull()
            t.column("assumesKeyLock", .boolean).notNull()
            t.column("learnedMixCheckWeights", .jsonText)
            t.column("allowsPreviewEstimates", .boolean).notNull()
            t.column("updatedAt", .integer).notNull()
            t.column("deletedAt", .integer)
            t.column("v", .integer).notNull().defaults(to: recordVersion)
        }

        try db.create(table: AliasRecord.databaseTableName) { t in
            t.primaryKey("oldID", .text)
            t.column("newID", .text).notNull().indexed()
            t.column("createdAt", .integer).notNull()
            t.column("updatedAt", .integer).notNull()
            t.column("deletedAt", .integer)
            t.column("v", .integer).notNull().defaults(to: recordVersion)
        }
    }

    /// v2 adds `song.durationSource`, where a song's length came from (`DurationSource`). The column is
    /// added in place, so no other data in a row changes, `updatedAt` included.
    ///
    /// Rows from v1 are filled in, by the rule a web backup's lengths follow (`DurationSource.ofWebLength`):
    /// a v1 library only ever got songs from backups, and every length in one traces back to a web backup,
    /// where a length on a song with an Apple Music ID came from Apple's catalog. So those rows get
    /// `appleMusic`, and any other length stays unknown (a rekordbox length, on a song with no catalog ID).
    /// v3 (2026-11-17): the key each song is played in for a transition (`Transition.fromKey`, `toKey`), as
    /// JSON like `song.keyOverride`; none on every transition saved before.
    ///
    /// A web library kept "Wasted in Gflat" as the note "In G♭" (joined with " · " to any others), so each
    /// transition with such a note gets that key as its `toKey`; the note stays as it was.
    private static func addTransitionKeys(_ db: Database) throws {
        try db.alter(table: TransitionRecord.databaseTableName) { t in
            t.add(column: "fromKey", .jsonText)
            t.add(column: "toKey", .jsonText)
        }
        let rows = try Row.fetchAll(db, sql: "SELECT id, notes FROM transition WHERE notes LIKE '%In %'")
        for row in rows {
            let id: String = row["id"]
            let notes: String = row["notes"] ?? ""
            guard let key = playedKey(inNotes: notes), let json = try ColumnJSON.textIfPresent(key) else { continue }
            try db.execute(sql: "UPDATE transition SET toKey = ? WHERE id = ?", arguments: [json, id])
        }
    }

    /// The key in a web note's "In G♭" part, if it has one (`Transition.playedKey(inNotes:)`).
    static func playedKey(inNotes notes: String) -> MusicalKey? {
        Transition.playedKey(inNotes: notes)
    }

    /// v6 (2026-11-18): every song's BPM, key and energy stored with the source `web` becomes a preview
    /// estimate of analyzer version 1, its value, confidence, candidates and date kept.
    ///
    /// Builds before this one imported a web bundle's `analysis` values as `web`, tier 3, which no analyzer
    /// replaces, so the web's energy (7 or 8 for nearly every club track) stuck. They're the web analyzer's
    /// preview estimates, version 1, and are imported as such now (`WebTrack.webAnalyzerVersion`).
    ///
    /// Every stored `web` value is one of those: the bundle conversion is the only code that ever wrote `web`,
    /// and the other way to get it, reading a source this build doesn't know (`ValueSource.reading`), arrived
    /// on 2026-11-17 after the last source was added (`playlistExport`), so it has had nothing to read. Only
    /// the exact text `web` is matched, so a source from a newer build kept as written stays as it is. The
    /// user's overrides are separate columns and aren't read. Tombstoned songs are re-tiered too, so one that
    /// comes back doesn't bring the stuck value with it. `updatedAt` stays, as v3 left it; the change syncs
    /// like any other (the v4 triggers mark it).
    private static func retierWebAnalysis(_ db: Database) throws {
        func retiered<V>(_ value: ResolvedValue<V>) -> ResolvedValue<V> {
            ResolvedValue(
                value: value.value, source: .previewEstimate, confidence: value.confidence, candidates: value.candidates,
                date: value.date, analyzerVersion: WebTrack.webAnalyzerVersion
            )
        }
        let web = ValueSource.web.rawValue
        let rows = try Row.fetchAll(db, sql: """
            SELECT id, bpm, "key", energy,
                json_extract(bpm, '$.source') = ? AS bpmIsWeb,
                json_extract("key", '$.source') = ? AS keyIsWeb,
                json_extract(energy, '$.source') = ? AS energyIsWeb
            FROM song
            WHERE json_extract(bpm, '$.source') = ? OR json_extract("key", '$.source') = ? OR json_extract(energy, '$.source') = ?
            """, arguments: [web, web, web, web, web, web])
        for row in rows {
            let id: String = row["id"]
            if (row["bpmIsWeb"] as Bool?) == true, let bpm = try row.jsonIfPresent(ResolvedValue<Double>.self, "bpm") {
                try db.execute(sql: "UPDATE song SET bpm = ? WHERE id = ?", arguments: [try ColumnJSON.text(retiered(bpm)), id])
            }
            if (row["keyIsWeb"] as Bool?) == true, let key = try row.jsonIfPresent(ResolvedValue<MusicalKey>.self, "key") {
                try db.execute(sql: #"UPDATE song SET "key" = ? WHERE id = ?"#, arguments: [try ColumnJSON.text(retiered(key)), id])
            }
            if (row["energyIsWeb"] as Bool?) == true, let energy = try row.jsonIfPresent(ResolvedValue<Int>.self, "energy") {
                try db.execute(sql: "UPDATE song SET energy = ? WHERE id = ?", arguments: [try ColumnJSON.text(retiered(energy)), id])
            }
        }
    }

    private static func addDurationSource(_ db: Database) throws {
        try db.alter(table: SongRecord.databaseTableName) { t in
            t.add(column: "durationSource", .text)
        }
        try db.execute(
            sql: """
                UPDATE song SET durationSource = ?
                WHERE durationMs IS NOT NULL AND appleMusicId IS NOT NULL AND appleMusicId <> ''
                """,
            arguments: [DurationSource.appleMusic.rawValue]
        )
    }
}
