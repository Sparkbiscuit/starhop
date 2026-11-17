import Foundation
import GRDB
import StarhopCore

/// What an import did, in counts. The app words it from its string catalog.
public struct ImportSummary: Sendable, Hashable {
    public struct Counts: Sendable, Hashable {
        /// New to the library, or brought back from a tombstone.
        public var added = 0
        /// Already there, with gaps the file filled.
        public var updated = 0
        /// Already there, and the file had nothing to add.
        public var unchanged = 0

        public init(added: Int = 0, updated: Int = 0, unchanged: Int = 0) {
            self.added = added
            self.updated = updated
            self.unchanged = unchanged
        }
    }

    public var songs = Counts()
    public var transitions = Counts()
    public var setlists = Counts()
    public var ideas = Counts()
    /// Transitions left out: a song missing on either end, or a song mixed into itself.
    public var skippedTransitions = 0
    /// Library songs moved to a new ID by an alias in the file.
    public var rekeyedSongs = 0

    public init() {}
}

/// Brings a backup file into the library: a web `.segue.json` (version 1) or a native `.starhop.json`
/// (version 2).
///
/// Re-importing never overwrites edits, as in the web (`web/src/lib/state.ts`, mergeBundle and addLink):
/// - A record the library doesn't have is added as the file has it, dates included.
/// - A record it has keeps everything already set; the file only fills gaps (`Song.fillingGaps(from:)` and
///   its siblings in StarhopCore). A status only moves forward, and a BPM, key or energy value is replaced
///   only from a better tier of the source ladder. What changed is stamped with the import date.
/// - A tombstoned record comes back, as a deleted song comes back when the web imports it again: a backup
///   is how something lost gets restored.
/// - IDs go through the library's aliases first, so a file that still names a re-keyed song's old ID lands
///   on the new one, where it fills only the DJ's own details (the old ID may have been a wrong match);
///   aliases in the file re-key the library's songs the same way.
/// - Transitions whose songs aren't in the library after the import are skipped, as the web skips them.
///
/// Everything happens in one transaction: a file imports whole or not at all.
public struct BackupImporter: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    /// Reads and imports the file at `url`. Its name decides the source of a web bundle's analysis values
    /// (`WebBundle.analysisSource(forFileName:)`). The caller handles security-scoped access.
    /// - Throws: `BackupFileError` when the file isn't a library, or the read or database error.
    @discardableResult
    public func importFile(at url: URL, at date: Date = Date()) throws -> ImportSummary {
        try importData(Data(contentsOf: url), fileName: url.lastPathComponent, at: date)
    }

    /// Checks and imports a file's bytes.
    /// - Throws: `BackupFileError` when the data isn't a library, or the database error.
    @discardableResult
    public func importData(_ data: Data, fileName: String? = nil, at date: Date = Date()) throws -> ImportSummary {
        let file = try BackupFile.read(data)
        return try importFile(file, analysisSource: WebBundle.analysisSource(forFileName: fileName), at: date)
    }

    @discardableResult
    public func importFile(_ file: BackupFile, analysisSource: ValueSource = .web, at date: Date = Date()) throws -> ImportSummary {
        try importSnapshot(file.snapshot(analysisSource: analysisSource), at: date)
    }

    @discardableResult
    public func importSnapshot(_ snapshot: LibrarySnapshot, at date: Date = Date()) throws -> ImportSummary {
        try writer.write { db in try Self.merge(snapshot, into: db, at: date) }
    }

    // MARK: - The merge

    static func merge(_ incoming: LibrarySnapshot, into db: Database, at date: Date) throws -> ImportSummary {
        var summary = ImportSummary()

        // The library's aliases win over the file's for the same old ID, retired ones included: a retired
        // alias means that ID is a live song here again.
        let libraryAliases = try SongAliasRepository.all(db)
        let known = Set(try String.fetchAll(db, AliasRecord.select(Column("oldID"))))
        let fileAliases = incoming.aliases.filter { $0.oldID != $0.newID && !known.contains($0.oldID) }
        let resolver = SongAliasMap(libraryAliases + fileAliases)

        for song in incoming.songs where !song.isDeleted {
            let id = resolver.resolve(song.id)
            if id == song.id {
                try mergeSong(song, into: db, at: date, summary: &summary)
            } else {
                try mergeRekeyedSong(song, into: id, db: db, at: date, summary: &summary)
            }
        }

        // A file alias whose old ID is still a live song here re-keys that song onto the new one.
        for alias in fileAliases {
            guard try SongAliasRepository.row(db, oldID: alias.oldID) == nil else { continue }
            let newID = resolver.resolve(alias.newID)
            if let old = try SongRepository.song(db, id: alias.oldID) {
                guard old.id != newID, let target = try SongRepository.song(db, id: newID) else { continue }
                if try SongRepository.replace(db, oldID: old.id, with: target, at: date) != nil {
                    summary.rekeyedSongs += 1
                }
            } else {
                try SongAliasRepository.record(db, SongAlias(oldID: alias.oldID, newID: newID, createdAt: alias.createdAt), at: date)
            }
        }

        let liveSongs = try SongRepository.liveIDs(db)
        for transition in incoming.transitions where !transition.isDeleted {
            let from = resolver.resolve(transition.from)
            let to = resolver.resolve(transition.to)
            guard from != to, liveSongs.contains(from), liveSongs.contains(to) else {
                summary.skippedTransitions += 1
                continue
            }
            try mergeTransition(transition.moved(from: from, to: to), into: db, at: date, summary: &summary)
        }

        for setlist in incoming.setlists where !setlist.isDeleted {
            var setlist = setlist
            setlist.items = setlist.items.map { item in
                var item = item
                item.songID = resolver.resolve(item.songID)
                return item
            }
            try mergeSetlist(setlist, into: db, at: date, summary: &summary)
        }

        for idea in incoming.ideas {
            try mergeIdea(idea, into: db, at: date, summary: &summary)
        }
        return summary
    }

    private static func mergeSong(_ song: Song, into db: Database, at date: Date, summary: inout ImportSummary) throws {
        guard let existing = try SongRepository.row(db, id: song.id) else {
            try SongRecord(song).insert(db)
            summary.songs.added += 1
            return
        }
        if existing.isDeleted {
            var restored = song
            restored.updatedAt = max(existing.updatedAt, date)
            try SongRecord(restored).save(db)
            summary.songs.added += 1
            return
        }
        var merged = existing.fillingGaps(from: song)
        guard merged != existing else {
            summary.songs.unchanged += 1
            return
        }
        merged.updatedAt = max(existing.updatedAt, date)
        try SongRecord(merged).save(db)
        summary.songs.updated += 1
    }

    /// A file song under an ID that an alias moved to `id`. The song there keeps its own identity: the file
    /// only fills the DJ's details (`Song.fillingDJDetails(from:)`), since the old ID may have been a wrong
    /// match. A tombstoned song there comes back as itself, with those details.
    private static func mergeRekeyedSong(_ song: Song, into id: String, db: Database, at date: Date, summary: inout ImportSummary) throws {
        guard let existing = try SongRepository.row(db, id: id) else {
            // Nothing under the new ID to anchor to: the file's song lands there as it is.
            var moved = song
            moved.id = id
            try mergeSong(moved, into: db, at: date, summary: &summary)
            return
        }
        var merged = existing.fillingDJDetails(from: song)
        if existing.isDeleted {
            merged.deletedAt = nil
            merged.updatedAt = max(existing.updatedAt, date)
            try SongRecord(merged).save(db)
            summary.songs.added += 1
            return
        }
        guard merged != existing else {
            summary.songs.unchanged += 1
            return
        }
        merged.updatedAt = max(existing.updatedAt, date)
        try SongRecord(merged).save(db)
        summary.songs.updated += 1
    }

    /// Also how a source import saves the transitions the user confirmed (`SourceImporter`).
    static func mergeTransition(_ transition: Transition, into db: Database, at date: Date, summary: inout ImportSummary) throws {
        guard let existing = try TransitionRepository.row(db, id: transition.id) else {
            try TransitionRecord(transition).insert(db)
            summary.transitions.added += 1
            return
        }
        if existing.isDeleted {
            var restored = transition
            restored.updatedAt = max(existing.updatedAt, date)
            try TransitionRecord(restored).save(db)
            summary.transitions.added += 1
            return
        }
        var merged = existing.fillingGaps(from: transition)
        guard merged != existing else {
            summary.transitions.unchanged += 1
            return
        }
        merged.updatedAt = max(existing.updatedAt, date)
        try TransitionRecord(merged).save(db)
        summary.transitions.updated += 1
    }

    private static func mergeSetlist(_ setlist: Setlist, into db: Database, at date: Date, summary: inout ImportSummary) throws {
        guard let existing = try SetlistRepository.row(db, id: setlist.id) else {
            try SetlistRecord(setlist).insert(db)
            summary.setlists.added += 1
            return
        }
        if existing.isDeleted {
            var restored = setlist
            restored.updatedAt = max(existing.updatedAt, date)
            try SetlistRecord(restored).save(db)
            summary.setlists.added += 1
            return
        }
        var merged = existing.fillingGaps(from: setlist)
        guard merged != existing else {
            summary.setlists.unchanged += 1
            return
        }
        merged.updatedAt = max(existing.updatedAt, date)
        try SetlistRecord(merged).save(db)
        summary.setlists.updated += 1
    }

    private static func mergeIdea(_ idea: Idea, into db: Database, at date: Date, summary: inout ImportSummary) throws {
        guard let existing = try IdeaRecord.fetchOne(db, key: idea.id) else {
            try IdeaRecord(idea).insert(db)
            summary.ideas.added += 1
            return
        }
        if existing.isDeleted {
            try IdeaRecord(idea, updatedAt: max(existing.updatedAt, date)).save(db)
            summary.ideas.added += 1
            return
        }
        let merged = existing.idea.fillingGaps(from: idea)
        guard merged != existing.idea else {
            summary.ideas.unchanged += 1
            return
        }
        try IdeaRecord(merged, updatedAt: max(existing.updatedAt, date)).save(db)
        summary.ideas.updated += 1
    }
}

/// Writes the library out as a native backup, `.starhop.json` (version 2): every live song, transition,
/// set, idea and alias, read in one transaction so the file is a consistent snapshot. Backup is free, Pro
/// or not (docs/spec/data-model.md).
public struct BackupExporter: Sendable {
    let reader: any DatabaseReader

    init(_ reader: any DatabaseReader) {
        self.reader = reader
    }

    public func snapshot() throws -> LibrarySnapshot {
        try reader.read { db in
            LibrarySnapshot(
                songs: try SongRepository.live.order(StoreColumn.id).fetchAll(db).map(\.song),
                transitions: try TransitionRepository.live.order(StoreColumn.id).fetchAll(db).map(\.transition),
                setlists: try SetlistRepository.live.order(StoreColumn.id).fetchAll(db).map(\.setlist),
                ideas: try IdeaRepository.live.order(StoreColumn.id).fetchAll(db).map(\.idea),
                aliases: try SongAliasRepository.all(db)
            )
        }
    }

    public func backup(exportedAt: Date = Date()) throws -> StarhopBackup {
        StarhopBackup(snapshot: try snapshot(), exportedAt: exportedAt)
    }

    /// The backup file's bytes: pretty-printed JSON with sorted keys, so the same library always writes
    /// the same file.
    public func exportData(exportedAt: Date = Date()) throws -> Data {
        try backup(exportedAt: exportedAt).encoded()
    }
}
