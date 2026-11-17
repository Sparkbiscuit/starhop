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
    /// Incoming songs that matched a song the user deleted. They stay deleted.
    public var keptDeleted: Int
    /// How many of the library songs the import touched now have both a BPM and a key.
    public var songsWithBPMAndKey: Int
    /// Where the map starts after the import: the start of the longest chain in the whole library.
    public var chainStartID: String?

    public init(
        summary: ImportSummary = ImportSummary(),
        songIDs: [String: String] = [:],
        matches: [SongMatchKind: Int] = [:],
        keptDeleted: Int = 0,
        songsWithBPMAndKey: Int = 0,
        chainStartID: String? = nil
    ) {
        self.summary = summary
        self.songIDs = songIDs
        self.matches = matches
        self.keptDeleted = keptDeleted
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
/// Then it merges as a backup does: a match keeps everything already set and only has its gaps filled
/// (`Song.fillingGaps(from:)`), a BPM or key is replaced only from a better tier of the source ladder, and
/// the user's own overrides are never touched. One addition: a value from the same source as the one held
/// (djay's BPM over djay's BPM) is that source's newer word and replaces it, so re-importing after djay
/// re-analyzes a song, or after the djay key table is calibrated, corrects it. A song that matches one the
/// user deleted stays deleted. A song with no match is added under its own ID.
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
            let touched = Set(report.songIDs.values)
            let library = try SongRepository.live.order(Column("addedAt"), StoreColumn.id).fetchAll(db).map(\.song)
            report.songsWithBPMAndKey = library.filter {
                touched.contains($0.id) && $0.effectiveBPM != nil && $0.effectiveKey != nil
            }.count
            report.chainStartID = TransitionGraph(try TransitionRepository.all(db)).chainStart(among: library.map(\.id))
            return report
        }
    }

    static func merge(_ songs: [Song], transitions: [Transition], into db: Database, at date: Date) throws -> SourceImportReport {
        var report = SourceImportReport()
        let aliases = try SongAliasRepository.map(db)
        var index = LibrarySongIndex(try SongRecord.fetchAll(db).map(\.song), aliases: aliases)

        for incoming in songs where !incoming.isDeleted {
            guard let match = index.match(incoming) else {
                var added = incoming
                // An ID an alias moved on lands where it moved, as a backup's does.
                added.id = aliases.resolve(incoming.id)
                try SongRecord(added).insert(db)
                index.insert(added)
                report.summary.songs.added += 1
                report.songIDs[incoming.id] = added.id
                continue
            }
            report.matches[match.kind, default: 0] += 1
            guard let existing = index.song(id: match.id), !existing.isDeleted else {
                report.keptDeleted += 1
                continue
            }
            report.songIDs[incoming.id] = existing.id

            var anchored = incoming
            anchored.id = existing.id
            var merged: Song
            if match.kind == .songID && match.id != incoming.id {
                // An ID the user's re-key moved on: the old ID may have been a wrong match, so only the DJ's
                // own details cross, as in a backup (`BackupImporter`).
                merged = existing.fillingDJDetails(from: anchored)
            } else {
                merged = existing.fillingGaps(from: anchored).refreshingValues(from: anchored)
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
}

extension Song {
    /// This song with a BPM, key or energy replaced where `incoming` has a different value from the same
    /// source: that source's newer word. Only the value counts, not the date it was read.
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

/// The library's songs, tombstoned ones too, looked up the ways a source import matches them.
struct LibrarySongIndex {
    private struct Name: Hashable {
        var title: String
        var artist: String

        init?(_ song: Song) {
            title = TextNormalizer.normalize(song.title)
            artist = TextNormalizer.normalize(song.artist)
            guard !title.isEmpty else { return nil }
        }
    }

    private let aliases: SongAliasMap
    private var songs: [String: Song] = [:]
    private var byDjayTitleID: [String: [String]] = [:]
    private var byAppleMusicID: [String: [String]] = [:]
    private var byISRC: [String: [String]] = [:]
    private var byName: [Name: [String]] = [:]

    init(_ songs: [Song], aliases: SongAliasMap) {
        self.aliases = aliases
        // IDs in order, so a lookup that finds several always prefers the same one.
        for song in songs.sorted(by: { $0.id < $1.id }) {
            insert(song)
        }
    }

    func song(id: String) -> Song? {
        songs[id]
    }

    /// Adds `song`, or updates it after a merge (a merge only adds IDs, so nothing needs taking out).
    mutating func insert(_ song: Song) {
        songs[song.id] = song
        func add<Key: Hashable>(_ key: Key?, to map: inout [Key: [String]]) {
            guard let key, map[key]?.contains(song.id) != true else { return }
            map[key, default: []].append(song.id)
        }
        add(song.refs.djayTitleID.flatMap { $0.isEmpty ? nil : $0 }, to: &byDjayTitleID)
        add(song.appleMusicId.flatMap { $0.isEmpty ? nil : $0 }, to: &byAppleMusicID)
        add(song.isrc.map(SongID.normalizedISRC).flatMap { $0.isEmpty ? nil : $0 }, to: &byISRC)
        add(Name(song), to: &byName)
    }

    /// The library song `incoming` is, and how it was found; nil when it's new.
    func match(_ incoming: Song) -> (id: String, kind: SongMatchKind)? {
        let resolved = aliases.resolve(incoming.id)
        if songs[resolved] != nil {
            return (resolved, .songID)
        }
        if let id = first(incoming.refs.djayTitleID.flatMap { byDjayTitleID[$0] }) {
            return (id, .djayTitleID)
        }
        if let id = first(incoming.appleMusicId.flatMap { byAppleMusicID[$0] }) {
            return (id, .appleMusicID)
        }
        if let id = first(incoming.isrc.flatMap { byISRC[SongID.normalizedISRC($0)] }) {
            return (id, .isrc)
        }
        if let name = Name(incoming), let id = onlyCompatible(byName[name] ?? [], with: incoming) {
            return (id, .titleAndArtist)
        }
        return nil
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
        func differs(_ a: String?, _ b: String?) -> Bool {
            guard let a, let b, !a.isEmpty, !b.isEmpty else { return false }
            return a != b
        }
        return !differs(song.appleMusicId, incoming.appleMusicId)
            && !differs(song.isrc.map(SongID.normalizedISRC), incoming.isrc.map(SongID.normalizedISRC))
            && !differs(song.refs.djayTitleID, incoming.refs.djayTitleID)
    }
}

extension StarhopDatabase {
    /// Imports songs from a source other than a backup: djay now, rekordbox, CSV and files later.
    public var sourceImporter: SourceImporter {
        SourceImporter(writer)
    }
}
