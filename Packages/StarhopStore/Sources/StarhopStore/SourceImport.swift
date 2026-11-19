import Foundation
import GRDB
import StarhopCore

/// How an incoming song found its library song, best first.
public enum SongMatchKind: String, Sendable, Hashable, CaseIterable {
    /// The same song ID (through the library's aliases).
    case songID
    /// The same djay title ID: the song came from this djay library before.
    case djayTitleID
    /// The same Apple Music catalog ID.
    case appleMusicID
    /// The same ISRC.
    case isrc
    /// The same title and artist, compared loosely (`TextNormalizer`), with no ID that says otherwise.
    case titleAndArtist
}

/// What a source import did, in counts and IDs. Values only: the app words it.
public struct SourceImportReport: Sendable, Hashable {
    public var summary: ImportSummary
    /// Each incoming song's ID, and the live library song it landed on (its own ID when it was added).
    public var songIDs: [String: String]
    /// How many incoming songs matched a library song, by how.
    public var matches: [SongMatchKind: Int]
    /// Incoming songs that matched only a song the user deleted, and stayed deleted: a bulk import never
    /// brings back what the user deleted.
    public var keptDeleted: Int
    /// The songs new to the library, under the IDs they went in with, in the order they went in.
    public var addedSongIDs: [String] = []
    /// The deleted library songs an interactive add brought back (`SourceImporter.merge`'s `reviving`), in
    /// the order the incoming songs named them. Counted in `summary.songs.added` too.
    public var revivedSongIDs: [String]
    /// How many of the library songs the import touched now have both a BPM and a key.
    public var songsWithBPMAndKey: Int
    /// Where the map starts after the import: the start of the longest chain in the whole library.
    public var chainStartID: String?

    public init(
        summary: ImportSummary = ImportSummary(),
        songIDs: [String: String] = [:],
        matches: [SongMatchKind: Int] = [:],
        keptDeleted: Int = 0,
        revivedSongIDs: [String] = [],
        songsWithBPMAndKey: Int = 0,
        chainStartID: String? = nil
    ) {
        self.summary = summary
        self.songIDs = songIDs
        self.matches = matches
        self.keptDeleted = keptDeleted
        self.revivedSongIDs = revivedSongIDs
        self.songsWithBPMAndKey = songsWithBPMAndKey
        self.chainStartID = chainStartID
    }

    /// The same counts in the shape the import sheet shows, under `name`.
    public func openingReport(named name: String) -> BackupOpeningReport {
        BackupOpeningReport(fileName: name, summary: summary, songsWithBPMAndKey: songsWithBPMAndKey, chainStartID: chainStartID)
    }
}

/// Brings songs from another source into the library: djay now, later rekordbox XML, CSV and files
/// (docs/spec/sources.md). Unlike a backup, these songs carry the source's IDs rather than the library's, so
/// each is matched first, in this order (`SongMatchKind`):
/// 1. its song ID, through the library's aliases,
/// 2. its djay title ID (`refs.djayTitleID`), so the same djay library imports onto the same songs,
/// 3. its Apple Music catalog ID,
/// 4. its ISRC,
/// 5. its title and artist, loosely compared, when exactly one library song has them and no Apple Music ID,
///    ISRC or djay title ID on either side says they're different recordings.
///
/// A live song found by any step wins over a deleted one found by an earlier step. A song that matches only
/// one the user deleted stays deleted (`keptDeleted`): re-importing a djay library mustn't bring back what the
/// user deleted since. A song the user picks on purpose (Jot, Add from Apple Music) is different: `merge`'s
/// `reviving` brings the deleted song back instead (`LibraryEditor.addSongs(_:reviving:at:)`). A song with no
/// match is added under its own ID.
///
/// Then it merges as a backup does: a match keeps everything already set and only has its gaps filled
/// (`Song.fillingGaps(from:)`), a BPM or key is replaced only from a better tier of the source ladder, and
/// the user's own overrides are never touched. One addition: the same djay title's newer values replace its
/// older ones (`refreshingValues`), so re-importing after djay re-analyzes a song, or after the djay key table
/// is calibrated, corrects it. An ID the user re-keyed brings only the DJ's own details, as in a backup,
/// unless the song under the old ID was this same djay title.
///
/// Transitions come only when the user confirmed them (djay's history is suggestions), between incoming
/// song IDs; they're moved onto the library songs those landed on, and skipped when either end isn't a live
/// song. Everything happens in one transaction.
public struct SourceImporter: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    /// Imports `songs`, then `transitions` between them. Synchronous and thread-safe: the app calls it off
    /// the main actor.
    @discardableResult
    public func importSongs(_ songs: [Song], transitions: [Transition] = [], at date: Date = Date()) throws -> SourceImportReport {
        try writer.write { db in
            var report = try Self.merge(songs, transitions: transitions, into: db, at: date)
            let complete = try SongRepository.liveIDsWithBPMAndKey(db)
            report.songsWithBPMAndKey = Set(report.songIDs.values).intersection(complete).count
            report.chainStartID = TransitionGraph(try TransitionRepository.all(db)).chainStart(among: try SongRepository.liveIDsOldestFirst(db))
            return report
        }
    }

    /// The merge, inside the caller's write.
    /// - Parameter reviving: when a song matches only one the user deleted, bring that one back rather than
    ///   leave it deleted: its tombstone is cleared, its gaps are filled as a live match's are, and it's
    ///   stamped as changed after its delete, so sync's later-wins rule (docs/plans/sync.md, "Merge rules" 3)
    ///   carries the add to every device. Its transitions and set slots stay deleted. Off for bulk imports.
    static func merge(
        _ songs: [Song], transitions: [Transition], into db: Database, at date: Date, reviving: Bool = false
    ) throws -> SourceImportReport {
        var report = SourceImportReport()
        let aliases = try SongAliasRepository.map(db)
        // Only what matching reads, for every song: the whole row is read for the songs that match.
        var index = LibrarySongIndex(try LibrarySongIndex.Entry.fetchAll(db), aliases: aliases)

        for incoming in songs where !incoming.isDeleted {
            let match = index.match(incoming)
            guard let match, let existing = try SongRepository.row(db, id: match.id) else {
                var added = incoming
                // An ID an alias moved on lands where it moved, as a backup's does.
                added.id = aliases.resolve(incoming.id)
                try SongRecord(added).insert(db)
                index.insert(added)
                report.summary.songs.added += 1
                report.addedSongIDs.append(added.id)
                report.songIDs[incoming.id] = added.id
                continue
            }
            report.matches[match.kind, default: 0] += 1
            guard reviving || !existing.isDeleted else {
                report.keptDeleted += 1
                continue
            }
            report.songIDs[incoming.id] = existing.id

            var anchored = incoming
            anchored.id = existing.id
            var merged: Song
            if match.kind == .songID, match.id != incoming.id, !(index.entry(id: incoming.id)?.isSameSourceRecord(as: incoming) ?? false) {
                // An ID the user's re-key moved on: the old ID may have been a wrong match, so only the DJ's
                // own details cross, as in a backup (`BackupImporter`). When the song under the old ID was this
                // same djay title, the user moved the djay song itself, and it's a full match.
                merged = existing.fillingDJDetails(from: anchored)
            } else {
                merged = existing.fillingGaps(from: anchored)
                if existing.isSameSourceRecord(as: anchored) {
                    merged = merged.refreshingValues(from: anchored)
                }
            }
            if let deletedAt = existing.deletedAt {
                merged.deletedAt = nil
                merged.updatedAt = Self.revivalDate(date, after: deletedAt, updatedAt: existing.updatedAt)
                try SongRecord(merged).save(db)
                index.insert(merged)
                report.summary.songs.added += 1
                report.revivedSongIDs.append(merged.id)
                continue
            }
            guard merged != existing else {
                report.summary.songs.unchanged += 1
                continue
            }
            merged.updatedAt = max(existing.updatedAt, date)
            try SongRecord(merged).save(db)
            index.insert(merged)
            report.summary.songs.updated += 1
        }

        let live = try SongRepository.liveIDs(db)
        for transition in transitions where !transition.isDeleted {
            let from = report.songIDs[transition.from] ?? aliases.resolve(transition.from)
            let to = report.songIDs[transition.to] ?? aliases.resolve(transition.to)
            guard from != to, live.contains(from), live.contains(to) else {
                report.summary.skippedTransitions += 1
                continue
            }
            try BackupImporter.mergeTransition(transition.moved(from: from, to: to), into: db, at: date, summary: &report.summary)
        }
        return report
    }

    /// When a revived song counts as changed: `date`, unless a clock behind the delete's would leave it no
    /// later than the tombstone, which sync would then keep (a tie goes to the delete). Then a millisecond
    /// after the delete, or after the row's own last change if that's later.
    static func revivalDate(_ date: Date, after deletedAt: Date, updatedAt: Date) -> Date {
        let floor = EpochMilliseconds.date(max(EpochMilliseconds.milliseconds(deletedAt), EpochMilliseconds.milliseconds(updatedAt)) + 1)
        return max(EpochMilliseconds.normalized(date), floor)
    }
}

extension Song {
    /// True when both came from the same record of the same source: the same djay title. Two djay titles
    /// can land on one library song (a stream and a file of one recording); only the first one's values are
    /// refreshed, so the two never take turns on every import.
    func isSameSourceRecord(as incoming: Song) -> Bool {
        guard let titleID = refs.djayTitleID, !titleID.isEmpty else { return false }
        return incoming.refs.djayTitleID == titleID
    }

    /// This song with a BPM, key or energy replaced where `incoming`, the same source record
    /// (`isSameSourceRecord`), has a different value from the same source: that source's newer word. Only
    /// the value counts, not the date it was read.
    func refreshingValues(from incoming: Song) -> Song {
        var song = self
        if let new = incoming.bpm, let old = song.bpm, new.source == old.source, new.value != old.value {
            song.bpm = new
        }
        if let new = incoming.key, let old = song.key, new.source == old.source, new.value != old.value {
            song.key = new
        }
        if let new = incoming.energy, let old = song.energy, new.source == old.source, new.value != old.value {
            song.energy = new
        }
        return song
    }
}

/// The library's songs, tombstoned ones too, looked up the ways a source import matches them. It keeps only
/// what matching reads (`Entry`), so a big library is never decoded whole.
struct LibrarySongIndex {
    /// What the index knows of a library song.
    struct Entry: Hashable {
        var id: String
        var title: String
        var artist: String
        var isDeleted: Bool
        var appleMusicId: String?
        var isrc: String?
        var djayTitleID: String?

        init(_ song: Song) {
            id = song.id
            title = song.title
            artist = song.artist
            isDeleted = song.isDeleted
            appleMusicId = song.appleMusicId
            isrc = song.isrc
            djayTitleID = song.refs.djayTitleID
        }

        init(row: Row) {
            id = row["id"]
            title = row["title"]
            artist = row["artist"]
            isDeleted = row["isDeleted"]
            appleMusicId = row["appleMusicId"]
            isrc = row["isrc"]
            djayTitleID = row["djayTitleID"]
        }

        /// Every song's entry, tombstoned ones too, read from its columns (`refs` through SQLite's JSON).
        static func fetchAll(_ db: Database) throws -> [Entry] {
            try Row.fetchAll(db, sql: """
                SELECT id, title, artist, deletedAt IS NOT NULL AS isDeleted, appleMusicId, isrc,
                    json_extract(refs, '$.djayTitleID') AS djayTitleID
                FROM song
                """).map(Entry.init(row:))
        }

        /// `Song.isSameSourceRecord(as:)` for the song this is.
        func isSameSourceRecord(as incoming: Song) -> Bool {
            guard let djayTitleID, !djayTitleID.isEmpty else { return false }
            return incoming.refs.djayTitleID == djayTitleID
        }
    }

    private struct Name: Hashable {
        var title: String
        var artist: String

        init?(title: String, artist: String) {
            self.title = LibrarySongIndex.nameKey(title)
            self.artist = LibrarySongIndex.nameKey(artist)
            guard !self.title.isEmpty else { return nil }
        }
    }

    /// A loose key for a title or an artist: `TextNormalizer.normalize` ("Tiësto" and "TIESTO" meet), unless
    /// that would drop letters or digits it doesn't know (Japanese, Cyrillic, Greek…). Then it's the text
    /// itself, folded for case, accents and width, so two names in another script never both become "" and
    /// meet. An empty key means the text has no letters or digits at all.
    static func nameKey(_ text: String) -> String {
        let normalized = TextNormalizer.normalize(text)
        let handled: Set<UInt32> = [0x00DF, 0x00D8, 0x00F8, 0x0141, 0x0142]
        let dropsLetters = text.decomposedStringWithCompatibilityMapping.unicodeScalars.contains { scalar in
            !scalar.isASCII
                && (scalar.properties.isAlphabetic || scalar.properties.numericType != nil)
                && !(0x0300...0x036F).contains(scalar.value)
                && !handled.contains(scalar.value)
        }
        guard dropsLetters else { return normalized }
        return text
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private let aliases: SongAliasMap
    private var songs: [String: Entry] = [:]
    private var byDjayTitleID: [String: [String]] = [:]
    private var byAppleMusicID: [String: [String]] = [:]
    private var byISRC: [String: [String]] = [:]
    private var byName: [Name: [String]] = [:]

    init(_ entries: [Entry], aliases: SongAliasMap) {
        self.aliases = aliases
        // IDs in order, so a lookup that finds several always prefers the same one.
        for entry in entries.sorted(by: { $0.id < $1.id }) {
            insert(entry)
        }
    }

    init(_ songs: [Song], aliases: SongAliasMap) {
        self.init(songs.map(Entry.init), aliases: aliases)
    }

    func entry(id: String) -> Entry? {
        songs[id]
    }

    /// Adds `song`, or updates it after a merge (a merge only adds IDs, so nothing needs taking out).
    mutating func insert(_ song: Song) {
        insert(Entry(song))
    }

    private mutating func insert(_ entry: Entry) {
        songs[entry.id] = entry
        func add<Key: Hashable>(_ key: Key?, to map: inout [Key: [String]]) {
            guard let key, map[key]?.contains(entry.id) != true else { return }
            map[key, default: []].append(entry.id)
        }
        add(entry.djayTitleID.flatMap { $0.isEmpty ? nil : $0 }, to: &byDjayTitleID)
        add(entry.appleMusicId.flatMap { $0.isEmpty ? nil : $0 }, to: &byAppleMusicID)
        add(entry.isrc.map(SongID.normalizedISRC).flatMap { $0.isEmpty ? nil : $0 }, to: &byISRC)
        add(Name(title: entry.title, artist: entry.artist), to: &byName)
    }

    /// The library song `incoming` is, and how it was found; nil when it's new. The first live song the steps
    /// find; failing that, the first deleted one.
    func match(_ incoming: Song) -> (id: String, kind: SongMatchKind)? {
        var hits: [(id: String, kind: SongMatchKind)] = []
        let resolved = aliases.resolve(incoming.id)
        if songs[resolved] != nil {
            hits.append((resolved, .songID))
        }
        if let id = first(incoming.refs.djayTitleID.flatMap { byDjayTitleID[$0] }) {
            hits.append((id, .djayTitleID))
        }
        if let id = first(incoming.appleMusicId.flatMap { byAppleMusicID[$0] }) {
            hits.append((id, .appleMusicID))
        }
        if let id = first(incoming.isrc.flatMap { byISRC[SongID.normalizedISRC($0)] }) {
            hits.append((id, .isrc))
        }
        if let name = Name(title: incoming.title, artist: incoming.artist), let id = onlyCompatible(byName[name] ?? [], with: incoming) {
            hits.append((id, .titleAndArtist))
        }
        return hits.first { songs[$0.id]?.isDeleted == false } ?? hits.first
    }

    /// Of `ids`, a live song first, then a deleted one; each followed through the aliases to where it lives.
    private func first(_ ids: [String]?) -> String? {
        let candidates = (ids ?? []).map { id in songs[aliases.resolve(id)] != nil ? aliases.resolve(id) : id }
        return candidates.first { songs[$0]?.isDeleted == false } ?? candidates.first
    }

    /// The one song among `ids` that `incoming` could be: live ones first, and none whose IDs say it's
    /// another recording. Nil when there's none, or more than one to choose from.
    private func onlyCompatible(_ ids: [String], with incoming: Song) -> String? {
        let compatible = ids.compactMap { songs[$0] }.filter { Self.isCompatible($0, incoming) }
        let live = compatible.filter { !$0.isDeleted }
        if live.count == 1 { return live[0].id }
        if live.isEmpty, compatible.count == 1 { return compatible[0].id }
        return nil
    }

    /// False when an ID both songs carry differs: two catalog songs, two recordings or two djay titles.
    static func isCompatible(_ song: Song, _ incoming: Song) -> Bool {
        isCompatible(Entry(song), incoming)
    }

    static func isCompatible(_ song: Entry, _ incoming: Song) -> Bool {
        func differs(_ a: String?, _ b: String?) -> Bool {
            guard let a, let b, !a.isEmpty, !b.isEmpty else { return false }
            return a != b
        }
        return !differs(song.appleMusicId, incoming.appleMusicId)
            && !differs(song.isrc.map(SongID.normalizedISRC), incoming.isrc.map(SongID.normalizedISRC))
            && !differs(song.djayTitleID, incoming.refs.djayTitleID)
    }
}

extension StarhopDatabase {
    /// Imports songs from a source other than a backup: djay now, rekordbox, CSV and files later.
    public var sourceImporter: SourceImporter {
        SourceImporter(writer)
    }
}

extension SongRepository {
    /// The live songs' IDs, oldest first: the order `TransitionGraph.chainStart(among:)` breaks ties in, as the
    /// library's own order.
    static func liveIDsOldestFirst(_ db: Database) throws -> [String] {
        try String.fetchAll(db, live.select(StoreColumn.id).order(Column("addedAt"), StoreColumn.id))
    }

    /// The live songs with both a BPM and a key (`Song.effectiveBPM`, `effectiveKey`: an override or a
    /// resolved value), read from the columns alone.
    static func liveIDsWithBPMAndKey(_ db: Database) throws -> Set<String> {
        let bpm = Column("bpmOverride") != nil || Column("bpm") != nil
        let key = Column("keyOverride") != nil || Column("key") != nil
        return try Set(String.fetchAll(db, live.filter(bpm && key).select(StoreColumn.id)))
    }
}
