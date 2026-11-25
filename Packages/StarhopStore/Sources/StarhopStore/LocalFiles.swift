import Foundation
import GRDB
import StarhopCore

/// A music file on this device that a song was read from, or will be (docs/plans/analyzer.md, 3.3 and 3.4):
/// where it is, as a bookmark, and what reading it gave.
///
/// Local only. A bookmark means nothing on another device, so the `localFile` table belongs to no
/// `SyncRecordType`, has no sync triggers and never goes in a backup (docs/spec/data-model.md, local-only
/// data). The values a reading gives go in the song as usual and sync from there, so a file read on the
/// Mac fills the song on the iPhone.
public struct LocalFile: Sendable, Hashable {
    /// What the last reading of the file gave.
    public enum Outcome: String, Sendable, Hashable, CaseIterable {
        /// BPM, key and energy (as many as the file had) went to its song, or the ladder kept better ones.
        case read
        /// Read, but there's no steady beat: no BPM. Key and energy may be there.
        case noTempo
        /// It decoded, but there's nothing to hear.
        case silent
        /// The file opened but holds no audio.
        case noAudio
        /// Copy-protected: no app can read it.
        case protected
        /// Not media, or it failed part way through.
        case damaged
        /// Over 15 minutes: a mix, not a song.
        case tooLong
        /// It didn't open in time, twice.
        case timedOut
    }

    /// Why the file can't be reached now. Cleared when it's found again.
    public enum Missing: String, Sendable, Hashable, CaseIterable {
        /// Moved, renamed, deleted, or on a drive that isn't connected.
        case notFound
        /// In iCloud Drive and not downloaded. It waits, with no error.
        case inCloud
    }

    /// `SongID.fileFingerprint`: the key, which finds the file's song whatever ID it has taken.
    public var fingerprint: String
    /// The song the last import put the file on. It may since have been re-keyed (a catalog match) or
    /// merged; then the song carrying the fingerprint is the file's.
    public var songID: String?
    /// The file's bookmark, security-scoped on the Mac. Nil when none could be made (an ad hoc Mac build has no
    /// bookmarks entitlement): then the file is read only while its import holds it.
    public var bookmark: Data?
    /// The file's name as it was last seen, "Track 1.mp3".
    public var displayName: String
    /// When the file was last found where its bookmark points: its import, or a launch.
    public var lastSeenAt: Date?
    /// The whole-file analyzer version (`AnalyzerVersions.current`) the file was last read with. Nil until a
    /// reading finished, whatever came of it. A file is read once per version (`Song.wantsWholeFileReading`).
    public var triedVersion: Int?
    public var outcome: Outcome?
    public var missing: Missing?
    /// The person has seen this file's failure in the Library's notice (docs/design/analyzer-states.md, 16). A
    /// failure that changes kind is new again.
    public var noticed: Bool

    public init(
        fingerprint: String, songID: String? = nil, bookmark: Data? = nil, displayName: String = "",
        lastSeenAt: Date? = nil, triedVersion: Int? = nil, outcome: Outcome? = nil, missing: Missing? = nil,
        noticed: Bool = false
    ) {
        self.fingerprint = fingerprint
        self.songID = songID
        self.bookmark = bookmark
        self.displayName = displayName
        self.lastSeenAt = lastSeenAt
        self.triedVersion = triedVersion
        self.outcome = outcome
        self.missing = missing
        self.noticed = noticed
    }

    /// The state this row alone gives, before the queue's own (waiting, reading). Missing wins over the last
    /// reading's outcome.
    public var state: LocalFileState? {
        switch missing {
        case .notFound?: return .notFound
        case .inCloud?: return .inCloud
        case nil: break
        }
        switch outcome {
        case .read?: return .read
        case .noTempo?: return .noTempo
        case .protected?: return .protected
        case .tooLong?: return .tooLong
        case .damaged?, .noAudio?, .silent?, .timedOut?: return .damaged
        case nil: return nil
        }
    }

    /// True while the Library's notice should count this file: it's failed and not yet been seen.
    public var isUnnoticedFailure: Bool {
        !noticed && (state?.isFailure ?? false)
    }

    /// After a write that may have changed the state: a failure of a new kind wants noticing again.
    mutating func notice(changedFrom before: LocalFileState?) {
        if state != before { noticed = false }
    }
}

/// A song's file as the app shows it (docs/design/analyzer-states.md; docs/plans/analyzer.md, 3.6). One per
/// song: when a song has more than one file here, the first in `allCases`' order wins, as the design's table
/// orders its lines.
public enum LocalFileState: String, Sendable, Hashable, CaseIterable {
    /// 10. Moved, renamed, or its drive isn't connected. Action: Locate File.
    case notFound
    /// 7. Not audio, or damaged (also: silent, or it never opened in time). Action: Read Again.
    case damaged
    /// 6. Copy-protected. Nothing is wrong with the file; no app can read it.
    case protected
    /// 8. Over 15 minutes: a mix, not a song.
    case tooLong
    /// 9. Read, but no steady beat, so no BPM.
    case noTempo
    /// 11. In iCloud and not downloaded yet. It waits, with no error.
    case inCloud
    /// 2. Being read now.
    case reading
    /// 1. Waiting its turn (or paused: `FullTrackQueue.pause` says why).
    case waiting
    /// 3. Read from the whole file. Whether its values show depends on the ladder (4 and 5 show nothing).
    case read

    /// The failures the Library's notice and its Couldn't Read list count: 6, 7, 8 and 10. Not 9 (it was
    /// read; it has no beat) and not 11 (it's waiting, not failed).
    public var isFailure: Bool {
        switch self {
        case .notFound, .damaged, .protected, .tooLong: true
        case .noTempo, .inCloud, .reading, .waiting, .read: false
        }
    }

    /// The one action that can change the outcome, where there is one.
    public enum Action: Sendable, Hashable {
        /// Read the file again, first in the queue.
        case readAgain
        /// Pick the file again, then read it, first in the queue.
        case locate
    }

    public var action: Action? {
        switch self {
        case .notFound: .locate
        case .damaged: .readAgain
        default: nil
        }
    }

    /// The more important of two states, by the design's order.
    static func first(_ a: Self?, _ b: Self?) -> Self? {
        guard let a else { return b }
        guard let b else { return a }
        let order = Self.allCases
        return order.firstIndex(of: a)! <= order.firstIndex(of: b)! ? a : b
    }
}

// MARK: - The table

extension StarhopSchema {
    /// v5 (2026-11-19): `localFile`, one row per music file this device knows, by fingerprint. It touches no
    /// library row, has no sync triggers, and starts empty: files imported before it were read only while
    /// their import held them.
    static func addLocalFiles(_ db: Database) throws {
        try db.create(table: LocalFileRecord.databaseTableName) { t in
            t.primaryKey("fingerprint", .text)
            t.column("songID", .text).indexed()
            t.column("bookmark", .blob)
            t.column("displayName", .text).notNull().defaults(to: "")
            t.column("lastSeenAt", .integer)
            t.column("triedVersion", .integer)
            t.column("outcome", .text)
            t.column("missing", .text)
            t.column("noticed", .boolean).notNull().defaults(to: false)
        }
    }
}

struct LocalFileRecord: FetchableRecord, PersistableRecord {
    static let databaseTableName = "localFile"

    var file: LocalFile

    init(_ file: LocalFile) {
        self.file = file
    }

    init(row: Row) throws {
        file = LocalFile(
            fingerprint: row["fingerprint"],
            songID: row["songID"],
            bookmark: row["bookmark"],
            displayName: row["displayName"] ?? "",
            lastSeenAt: try row.dateIfPresent("lastSeenAt"),
            triedVersion: row["triedVersion"],
            outcome: try row.enumValueIfPresent("outcome"),
            missing: try row.enumValueIfPresent("missing"),
            noticed: row["noticed"] ?? false
        )
    }

    func encode(to container: inout PersistenceContainer) {
        container["fingerprint"] = file.fingerprint
        container["songID"] = file.songID
        container["bookmark"] = file.bookmark
        container["displayName"] = file.displayName
        container.set(date: file.lastSeenAt, for: "lastSeenAt")
        container["triedVersion"] = file.triedVersion
        container["outcome"] = file.outcome?.rawValue
        container["missing"] = file.missing?.rawValue
        container["noticed"] = file.noticed
    }
}

// MARK: - Reads and writes

/// The `localFile` table. Every write reads the row inside its transaction and changes only its own
/// columns, so an import's bookmark and a reading's outcome can land in either order.
public struct LocalFileRepository: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    public static func all(_ db: Database) throws -> [LocalFile] {
        try LocalFileRecord.order(Column("fingerprint")).fetchAll(db).map(\.file)
    }

    public func all() throws -> [LocalFile] {
        try writer.read(Self.all)
    }

    public func file(fingerprint: String) throws -> LocalFile? {
        try writer.read { db in try LocalFileRecord.fetchOne(db, key: fingerprint)?.file }
    }

    /// Saves `file` as it is. For the debug harness's states and for tests.
    public func save(_ file: LocalFile) throws {
        try writer.write { db in try LocalFileRecord(file).save(db) }
    }

    /// A file an import handed over, its bookmark made while its scope was held.
    public struct Imported: Sendable, Hashable {
        public var fingerprint: String
        public var songID: String?
        public var bookmark: Data?
        public var displayName: String

        public init(fingerprint: String, songID: String?, bookmark: Data?, displayName: String) {
            self.fingerprint = fingerprint
            self.songID = songID
            self.bookmark = bookmark
            self.displayName = displayName
        }
    }

    /// Remembers imported files: where each is and which song it went to, found now. What reading them gave
    /// is kept. A bookmark that couldn't be made this time keeps the one from before, which may still point
    /// at the file.
    @discardableResult
    public func remember(_ files: [Imported], at date: Date = Date()) throws -> [LocalFile] {
        guard !files.isEmpty else { return [] }
        return try writer.write { db in
            try files.map { imported in
                var file = try LocalFileRecord.fetchOne(db, key: imported.fingerprint)?.file
                    ?? LocalFile(fingerprint: imported.fingerprint)
                let before = file.state
                file.songID = imported.songID ?? file.songID
                file.bookmark = imported.bookmark ?? file.bookmark
                file.displayName = imported.displayName
                file.lastSeenAt = EpochMilliseconds.normalized(date)
                file.missing = nil
                file.notice(changedFrom: before)
                try LocalFileRecord(file).save(db)
                return file
            }
        }
    }

    /// Records what reading the file with analyzer `version` gave. It was found to be read, so it's no longer
    /// missing. A row is made if the import's hasn't landed yet.
    @discardableResult
    public func record(
        _ outcome: LocalFile.Outcome, version: Int, fingerprint: String, displayName: String, at date: Date = Date()
    ) throws -> LocalFile {
        try writer.write { db in
            try Self.record(db, outcome, version: version, fingerprint: fingerprint, displayName: displayName, at: date)
        }
    }

    /// `record(_:version:fingerprint:displayName:at:)` inside a write the caller holds.
    static func record(
        _ db: Database, _ outcome: LocalFile.Outcome, version: Int, fingerprint: String, displayName: String, at date: Date
    ) throws -> LocalFile {
        var file = try LocalFileRecord.fetchOne(db, key: fingerprint)?.file
            ?? LocalFile(fingerprint: fingerprint, displayName: displayName)
        let before = file.state
        file.outcome = outcome
        file.triedVersion = version
        file.missing = nil
        file.lastSeenAt = EpochMilliseconds.normalized(date)
        file.notice(changedFrom: before)
        try LocalFileRecord(file).save(db)
        return file
    }

    /// Where a file was found to be, or not, when its bookmark was resolved.
    public enum Sighting: Sendable, Hashable {
        /// Found where the bookmark points. `refreshed` replaces a stale bookmark.
        case found(String, refreshed: Data?)
        case missing(String, LocalFile.Missing)
    }

    /// Writes each sighting in one transaction: a found file is seen now, no longer missing, with its
    /// refreshed bookmark; a missing one is marked and keeps everything else. Rows that are gone are skipped.
    /// - Returns: the rows as written.
    @discardableResult
    public func apply(_ sightings: [Sighting], at date: Date = Date()) throws -> [LocalFile] {
        guard !sightings.isEmpty else { return [] }
        let stamp = EpochMilliseconds.normalized(date)
        return try writer.write { db in
            var written: [LocalFile] = []
            for sighting in sightings {
                let fingerprint = switch sighting {
                case let .found(fingerprint, _), let .missing(fingerprint, _): fingerprint
                }
                guard var file = try LocalFileRecord.fetchOne(db, key: fingerprint)?.file else { continue }
                let before = file.state
                switch sighting {
                case let .found(_, refreshed):
                    file.missing = nil
                    file.lastSeenAt = stamp
                    if let refreshed { file.bookmark = refreshed }
                case let .missing(_, missing):
                    file.missing = missing
                }
                file.notice(changedFrom: before)
                try LocalFileRecord(file).save(db)
                written.append(file)
            }
            return written
        }
    }

    /// Locate File: the person picked `displayName` for the file `fingerprint`, which couldn't be found. Its
    /// bookmark points there now, and it's no longer missing. The fingerprint stays the row's key even when
    /// the new file's would differ: the person is the judge of which file is the song's.
    @discardableResult
    public func relocate(fingerprint: String, songID: String?, bookmark: Data?, displayName: String, at date: Date = Date()) throws -> LocalFile {
        try writer.write { db in
            var file = try LocalFileRecord.fetchOne(db, key: fingerprint)?.file ?? LocalFile(fingerprint: fingerprint)
            let before = file.state
            file.songID = songID ?? file.songID
            file.bookmark = bookmark ?? file.bookmark
            file.displayName = displayName
            file.lastSeenAt = EpochMilliseconds.normalized(date)
            file.missing = nil
            file.notice(changedFrom: before)
            try LocalFileRecord(file).save(db)
            return file
        }
    }

    /// The person has seen these files' failures (the Library's notice was opened or dismissed).
    @discardableResult
    public func markNoticed(_ fingerprints: some Collection<String>) throws -> [LocalFile] {
        guard !fingerprints.isEmpty else { return [] }
        return try writer.write { db in
            var written: [LocalFile] = []
            for fingerprint in fingerprints {
                guard var file = try LocalFileRecord.fetchOne(db, key: fingerprint)?.file, !file.noticed else { continue }
                file.noticed = true
                try LocalFileRecord(file).save(db)
                written.append(file)
            }
            return written
        }
    }

    /// A file with a bookmark and a live song, as a launch finds it (`launchWork(versions:)`).
    public struct LaunchItem: Sendable, Hashable {
        public var file: LocalFile
        /// Some song of the file's could take a new reading at `versions` (`Song.wantsWholeFileReading`).
        public var wantsRead: Bool
        /// Every song of the file's has a BPM and a key already: a reading is a quiet re-read, which the
        /// Library's progress line doesn't count.
        public var isQuiet: Bool
    }

    /// Every file with a bookmark whose song is still in the library, and whether reading it again could
    /// change that song: never read, or read before a floor of `versions` rose, with a measure the reading
    /// could replace. A file's songs are found as a reading finds them (`applyEstimates(_:toFile:...)`): the
    /// song its import put it on while that's live, otherwise every live song carrying its fingerprint.
    public func launchWork(versions: AnalyzerVersions) throws -> [LaunchItem] {
        try writer.read { db in
            let files = try LocalFileRecord.filter(Column("bookmark") != nil).order(Column("fingerprint")).fetchAll(db).map(\.file)
            guard !files.isEmpty else { return [] }
            var index: [String: [Song]]?
            var items: [LaunchItem] = []
            for file in files {
                let songs: [Song]
                if let id = file.songID, let landed = try SongRepository.song(db, id: id) {
                    songs = [landed]
                } else {
                    if index == nil { index = try SongRepository.songsByFileFingerprint(db) }
                    songs = index?[file.fingerprint] ?? []
                }
                guard !songs.isEmpty else { continue }
                items.append(LaunchItem(
                    file: file,
                    wantsRead: songs.contains { $0.wantsWholeFileReading(triedVersion: file.triedVersion, versions: versions) },
                    isQuiet: songs.allSatisfy { $0.effectiveBPM != nil && $0.effectiveKey != nil }
                ))
            }
            return items
        }
    }
}

extension SongRepository {
    /// Every live song a music file belongs to, by the file's fingerprint: `file:` songs by their ID, and any
    /// song carrying a fingerprint in its references. One pass, for a launch's thousands of files.
    static func songsByFileFingerprint(_ db: Database) throws -> [String: [Song]] {
        let prefix = SongID.Scheme.file.prefix
        let songs = try live
            .filter(StoreColumn.id.like(prefix + "%") || Column("refs").like("%fileFingerprint%"))
            .order(Column("addedAt"), StoreColumn.id)
            .fetchAll(db).map(\.song)
        var index: [String: [Song]] = [:]
        for song in songs {
            var fingerprints: Set<String> = []
            if song.id.hasPrefix(prefix) { fingerprints.insert(String(song.id.dropFirst(prefix.count))) }
            if let fingerprint = song.refs.fileFingerprint, !fingerprint.isEmpty { fingerprints.insert(fingerprint) }
            for fingerprint in fingerprints { index[fingerprint, default: []].append(song) }
        }
        return index
    }
}

extension StarhopDatabase {
    /// This device's music files (local only).
    public var localFiles: LocalFileRepository {
        LocalFileRepository(writer)
    }
}
