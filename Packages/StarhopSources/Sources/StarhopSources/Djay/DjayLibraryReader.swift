import Foundation
import StarhopCore

/// Why a djay library didn't read. Values only: the app words them.
public enum DjayLibraryError: Error, Sendable, Hashable {
    /// There's no djay library where it lives (djay isn't installed, or has never run).
    case notFound
    /// The library couldn't be copied, opened or read.
    case unreadable
    /// A schema this build doesn't know (a newer djay, most likely): refused rather than guessed at.
    case unrecognized(DjaySchemaFingerprint)
    /// The schema looked right, but most song records didn't decode: djay changed its record format.
    case undecodable(failed: Int, total: Int)
}

/// Reads a copy of djay's library database, `MediaLibrary.db`, a YapDatabase in SQLite (docs/spec/
/// sources.md, "djay library (Mac), the v1 headline").
///
/// Never point it at djay's live file: copy the database and its `-wal` and `-shm` first
/// (`DjayLibrarySnapshot`). It opens the copy read-only, checks the schema's fingerprint, then reads:
/// - songs from `mediaItemTitleIDs` (TSAF records: title, artist, duration, ISRC),
/// - Apple Music catalog IDs from `globalMediaItemLocations` (`apple-music:catalog:track:<id>`),
/// - BPM and key from `secondaryIndex_mediaItemAnalyzedDataIndex`, plain SQL joined on `database2.rowid`
///   (a BPM set by hand in djay wins over its analysis),
/// - plays from `historySessionItems` and `historySessions`, turned into suggested transitions
///   (`DjayHistory`).
///
/// A record that doesn't decode is skipped and counted; the read goes on. Synchronous: call it off the
/// main actor.
public struct DjayLibraryReader: Sendable {
    public var keyMapping: DjayKeyMapping
    public var historyRules: DjayHistoryRules

    public init(keyMapping: DjayKeyMapping = .provisional, historyRules: DjayHistoryRules = .standard) {
        self.keyMapping = keyMapping
        self.historyRules = historyRules
    }

    /// Reads the database at `url`, a copy.
    public func read(databaseAt url: URL) throws(DjayLibraryError) -> DjayLibrary {
        guard FileManager.default.fileExists(atPath: url.path) else { throw .notFound }
        do {
            let database = try ReadOnlySQLite(url: url)
            return try read(database)
        } catch let error as DjayLibraryError {
            throw error
        } catch {
            throw .unreadable
        }
    }

    // MARK: - Reading

    private func read(_ database: ReadOnlySQLite) throws -> DjayLibrary {
        let fingerprint = try DjaySchema.fingerprint(of: database)
        guard fingerprint.isRecognized else { throw DjayLibraryError.unrecognized(fingerprint) }

        var skipped = DjaySkippedRecords()
        var songs = try readSongs(database, skipped: &skipped)
        if !songs.isEmpty || skipped.titles > 0 {
            let total = songs.count + skipped.titles
            if skipped.titles * 2 > total {
                throw DjayLibraryError.undecodable(failed: skipped.titles, total: total)
            }
        }
        let index = Dictionary(uniqueKeysWithValues: songs.enumerated().map { ($1.titleID, $0) })

        for (titleID, catalogID) in try readCatalogIDs(database, skipped: &skipped) {
            guard let position = index[titleID] else { continue }
            songs[position].appleMusicCatalogID = catalogID
        }
        for (titleID, analysis) in try readAnalyses(database, skipped: &skipped) {
            guard let position = index[titleID] else { continue }
            songs[position].bpm = analysis.bpm
            songs[position].isManualBPM = analysis.isManual
            songs[position].keyIndex = analysis.keyIndex
            songs[position].key = analysis.keyIndex.flatMap(keyMapping.key(forIndex:))
        }

        let plays = try readPlays(database, skipped: &skipped)
        let sessionIDs = try readSessionIDs(database, skipped: &skipped).union(plays.map(\.sessionID))
        let durations = Dictionary(songs.compactMap { song in song.duration.map { (song.titleID, $0) } }, uniquingKeysWith: { first, _ in first })
        let suggestions = DjayHistory.suggestions(from: plays, durations: durations, rules: historyRules)
            .filter { index[$0.fromTitleID] != nil && index[$0.toTitleID] != nil }

        return DjayLibrary(
            songs: songs,
            plays: plays,
            sessionCount: sessionIDs.count,
            suggestedTransitions: suggestions,
            skipped: skipped,
            fingerprint: fingerprint,
            keyMapping: keyMapping
        )
    }

    private func readSongs(_ database: ReadOnlySQLite, skipped: inout DjaySkippedRecords) throws -> [DjaySong] {
        var songs: [DjaySong] = []
        var seen: Set<String> = []
        try database.forEachRow(Self.recordsSQL, [DjaySchema.Collection.titles]) { row in
            guard let titleID = row.text(0).flatMap(Self.titleID),
                  let data = row.blob(1),
                  let object = try? TSAFDecoder.decodeObject(data),
                  let title = object.string("title"),
                  seen.insert(titleID).inserted
            else {
                skipped.titles += 1
                return
            }
            songs.append(DjaySong(
                titleID: titleID,
                title: title,
                artist: object.string("artist") ?? "",
                duration: Self.length(object.number("duration")),
                isrc: object.string("isrc").flatMap(Self.isrc)
            ))
        }
        return songs
    }

    /// Each title's Apple Music catalog ID. A location's own title (its key) wins over a title it merely
    /// lists, and the first catalog link wins over later ones.
    private func readCatalogIDs(_ database: ReadOnlySQLite, skipped: inout DjaySkippedRecords) throws -> [String: String] {
        var own: [String: String] = [:]
        var listed: [String: String] = [:]
        try database.forEachRow(Self.recordsSQL, [DjaySchema.Collection.locations]) { row in
            guard let data = row.blob(1), let object = try? TSAFDecoder.decodeObject(data) else {
                skipped.locations += 1
                return
            }
            let catalogIDs = (object.array("sourceURIs") ?? []).compactMap { $0.text.flatMap(Self.catalogID) }
            guard let catalogID = catalogIDs.first else { return }
            if let key = row.text(0).flatMap(Self.titleID), own[key] == nil {
                own[key] = catalogID
            }
            for value in object.array("titleIDs") ?? [] {
                guard let titleID = value.object?.string("uuid").flatMap(Self.titleID), listed[titleID] == nil else { continue }
                listed[titleID] = catalogID
            }
        }
        return listed.merging(own) { _, owned in owned }
    }

    private struct Analysis {
        var bpm: Double?
        var isManual: Bool
        var keyIndex: Int?
    }

    private func readAnalyses(_ database: ReadOnlySQLite, skipped: inout DjaySkippedRecords) throws -> [String: Analysis] {
        let table = DjaySchema.analysisIndexTable
        let hasManual = try database.columns(of: table).contains("manualBPM")
        let sql = """
            SELECT d.key, i.bpm, i.keySignatureIndex\(hasManual ? ", i.manualBPM" : "")
            FROM "\(table)" AS i JOIN database2 AS d ON d.rowid = i.rowid
            WHERE d.collection = ? ORDER BY d.rowid
            """
        var analyses: [String: Analysis] = [:]
        try database.forEachRow(sql, [DjaySchema.Collection.analyses]) { row in
            guard let titleID = row.text(0).flatMap(Self.titleID) else {
                skipped.analyses += 1
                return
            }
            let manual = hasManual ? row.double(3).flatMap(Self.tempo) : nil
            let keyIndex = row.integer(2).flatMap { (0..<DjayKeyMapping.indexCount).contains($0) ? $0 : nil }
            analyses[titleID] = Analysis(bpm: manual ?? row.double(1).flatMap(Self.tempo), isManual: manual != nil, keyIndex: keyIndex)
        }

        // A BPM set by hand in djay, when djay keeps one in its user-data index.
        let userTable = DjaySchema.userDataIndexTable
        if try database.columns(of: userTable).isSuperset(of: ["rowid", "manualBPM"]) {
            let userSQL = """
                SELECT d.key, u.manualBPM FROM "\(userTable)" AS u JOIN database2 AS d ON d.rowid = u.rowid
                WHERE d.collection = ? AND u.manualBPM IS NOT NULL
                """
            try database.forEachRow(userSQL, [DjaySchema.Collection.userData]) { row in
                guard let titleID = row.text(0).flatMap(Self.titleID), let bpm = row.double(1).flatMap(Self.tempo) else { return }
                var analysis = analyses[titleID] ?? Analysis(bpm: nil, isManual: false, keyIndex: nil)
                analysis.bpm = bpm
                analysis.isManual = true
                analyses[titleID] = analysis
            }
        }
        return analyses
    }

    private func readPlays(_ database: ReadOnlySQLite, skipped: inout DjaySkippedRecords) throws -> [DjayPlay] {
        var plays: [DjayPlay] = []
        try database.forEachRow(Self.recordsSQL, [DjaySchema.Collection.historyItems]) { row in
            guard let data = row.blob(1),
                  let object = try? TSAFDecoder.decodeObject(data),
                  let sessionID = object.string("sessionUUID"),
                  let start = object.number("startTime"), start.isFinite,
                  let title = object.object("titleID"),
                  let titleID = title.string("uuid").flatMap(Self.titleID),
                  let itemID = object.string("uuid") ?? row.text(0)
            else {
                skipped.plays += 1
                return
            }
            plays.append(DjayPlay(
                itemID: itemID,
                sessionID: sessionID,
                titleID: titleID,
                deck: object.integer("deckNumber"),
                startTime: Date(timeIntervalSinceReferenceDate: start),
                duration: Self.length(title.number("duration"))
            ))
        }
        return plays.sorted { ($0.startTime, $0.itemID) < ($1.startTime, $1.itemID) }
    }

    private func readSessionIDs(_ database: ReadOnlySQLite, skipped: inout DjaySkippedRecords) throws -> Set<String> {
        var sessions: Set<String> = []
        try database.forEachRow(Self.recordsSQL, [DjaySchema.Collection.historySessions]) { row in
            guard let data = row.blob(1),
                  let object = try? TSAFDecoder.decodeObject(data),
                  let sessionID = object.string("uuid") ?? row.text(0)
            else {
                skipped.sessions += 1
                return
            }
            sessions.insert(sessionID)
        }
        return sessions
    }

    private static let recordsSQL = "SELECT key, data FROM database2 WHERE collection = ? ORDER BY rowid"

    // MARK: - Field checks

    /// djay's title IDs are 32 hex characters; kept in lowercase.
    static func titleID(_ text: String) -> String? {
        guard text.utf8.count == 32, text.utf8.allSatisfy(\.isHexDigit) else { return nil }
        return text.lowercased()
    }

    /// The catalog ID in an `apple-music:catalog:track:<digits>` location.
    static func catalogID(_ uri: String) -> String? {
        let prefix = "apple-music:catalog:track:"
        guard uri.hasPrefix(prefix) else { return nil }
        let id = uri.dropFirst(prefix.count)
        guard !id.isEmpty, id.utf8.allSatisfy({ (0x30...0x39).contains($0) }) else { return nil }
        return String(id)
    }

    /// A well-formed ISRC, normalized: two letters, three letters or digits, seven digits.
    static func isrc(_ text: String) -> String? {
        let code = SongID.normalizedISRC(text)
        let bytes = Array(code.utf8)
        guard bytes.count == 12,
              bytes[0..<2].allSatisfy({ (0x41...0x5A).contains($0) }),
              bytes[5..<12].allSatisfy({ (0x30...0x39).contains($0) })
        else { return nil }
        return code
    }

    /// A tempo a DJ app could show: finite, above 0 and below 1000.
    static func tempo(_ value: Double) -> Double? {
        value.isFinite && value > 0 && value < 1000 ? value : nil
    }

    /// The longest length a song may have: a day. Anything longer is a broken record, and would overflow
    /// when turned into milliseconds.
    static let longestLength: TimeInterval = 86_400

    /// A song's length in seconds: above 0 and at most a day.
    static func length(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0, value <= longestLength else { return nil }
        return value
    }
}

private extension UInt8 {
    var isHexDigit: Bool {
        (0x30...0x39).contains(self) || (0x41...0x46).contains(self) || (0x61...0x66).contains(self)
    }
}
