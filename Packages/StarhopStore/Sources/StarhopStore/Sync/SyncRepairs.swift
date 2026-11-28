import Foundation
import GRDB
import StarhopCore

/// What this device does after iCloud's changes land, so every device ends up with one record per song.
/// These are this device's own edits: the triggers mark them, and they sync like any other.
///
/// 1. **Follow aliases.** A re-key on another device arrives as its records (the song under its new ID,
///    the old one tombstoned, the moved transitions and set slots) plus an alias, old ID to new. Anything
///    still naming the old ID here (an edit this device made meanwhile that won over the tombstone, a
///    transition or set slot it added) moves to the new ID the way the re-key moved it (`SongRekey`).
/// 2. **Fold the same song.** Two devices can add one recording under two IDs: an `isrc:` song from djay on
///    the Mac, the `am:` song from Apple Music on the phone. A song that arrives with the same Apple Music ID
///    or ISRC as another live song, and no ID that says they differ (`LibrarySongIndex.isCompatible`), is
///    folded into the one with the better ID (am, then isrc, file, local; then the smaller ID), keeping both
///    sides' details. Two catalog songs never fold: an album track and its single share an ISRC but have
///    different Apple Music IDs. Every device picks the same survivor, so they converge.
enum SyncRepairs {
    static func run(_ db: Database, touchedSongs: Set<String>, at date: Date) throws {
        let stamp = EpochMilliseconds.normalized(date)
        try followAliases(db, at: stamp)
        try foldDuplicates(db, among: touchedSongs, at: stamp)
    }

    static func followAliases(_ db: Database, at date: Date) throws {
        let all = try SongAliasRepository.all(db)
        guard !all.isEmpty else { return }
        let aliases = try retiringCycles(all, db, at: date)
        let map = SongAliasMap(aliases)

        for alias in aliases {
            let target = map.resolve(alias.oldID)
            guard target != alias.oldID, let old = try SongRepository.song(db, id: alias.oldID),
                  let survivor = try SongRepository.song(db, id: target)
            else { continue }
            // The re-key keeps the new song's own corrections and notes (`SongRekey`), so an edit this device
            // made to the old song after the re-key (which won over its tombstone) goes onto the new one first.
            let carried = try carryingEdits(of: old, onto: survivor, db) ?? survivor
            if carried != survivor {
                try SongRecord(carried).save(db)
            }
            _ = try SongRepository.replace(db, oldID: alias.oldID, with: carried, at: date)
        }

        for transition in try TransitionRepository.all(db) {
            let from = map.resolve(transition.from), to = map.resolve(transition.to)
            guard from != transition.from || to != transition.to else { continue }
            _ = try TransitionRepository.tombstone(db, ids: [transition.id], at: date)
            guard from != to else { continue }
            var moved = transition.moved(from: from, to: to)
            if let existing = try TransitionRepository.row(db, id: moved.id) {
                if let deleted = existing.deletedAt {
                    // Deleted at its new ID after this one last changed: the later delete stands, as in a merge
                    // (`SyncMerge`, rule 3). A tie isn't a delete: a re-key stamps the transition it moves away
                    // and the one it makes with the same date, and following an alias back undoes that move.
                    guard deleted <= transition.updatedAt else { continue }
                } else {
                    moved = existing.merged(with: moved)
                }
            }
            moved.updatedAt = date
            moved.deletedAt = nil
            try TransitionRecord(moved).save(db)
        }

        for setlist in try SetlistRepository.all(db) {
            var changed = setlist
            changed.items = setlist.items.map { item in
                var item = item
                item.songID = map.resolve(item.songID)
                return item
            }
            guard changed.items != setlist.items else { continue }
            changed.updatedAt = date
            try SetlistRecord(changed).save(db)
        }
    }

    /// `aliases` without the ones that close a cycle, which are retired. Two devices offline can re-key two
    /// songs into each other (each picks the other version as the match): with both aliases live, every
    /// fetch moved the transitions from one ID to the other, on both devices, for ever, and left them on the
    /// deleted song half the time. The later re-key wins: newest first (ties by old ID, so every device picks
    /// the same), an alias whose new ID already leads back to its old one is retired, as recording a re-key
    /// here retires an alias away from a song that's live again (`SongAliasRepository.record`).
    static func retiringCycles(_ aliases: [SongAlias], _ db: Database, at date: Date) throws -> [SongAlias] {
        let newestFirst = aliases.sorted { a, b in
            a.createdAt != b.createdAt ? a.createdAt > b.createdAt : a.oldID > b.oldID
        }
        var kept: [SongAlias] = []
        var map = SongAliasMap([])
        for alias in newestFirst {
            if map.resolve(alias.newID) == alias.oldID {
                let stamp = EpochMilliseconds.milliseconds(date)
                try SongAliasRepository.live.filter(key: alias.oldID).updateAll(
                    db, StoreColumn.deletedAt.set(to: stamp), StoreColumn.updatedAt.set(to: stamp),
                    StoreColumn.v.set(to: StarhopSchema.recordVersion)
                )
                continue
            }
            kept.append(alias)
            map = SongAliasMap(kept)
        }
        return kept
    }

    /// The details a person gives a song, which a re-key carries to its new ID (`SongRekey`).
    static var personalFields: [MergeField<SongRecord>] { [
        .lines(\.song.notes), .higher(\.song.rating), .tags(\.song.tags),
        .newer(\.song.cues.mixIn), .newer(\.song.cues.mixOut),
        .newer(\.song.bpmOverride), .newer(\.song.keyOverride), .newer(\.song.energyOverride),
    ] }

    /// `survivor` with what this device changed on the live song `old` since the re-key, field by field by the
    /// merge rules (`SyncMerge`), or nil when that can't be told.
    ///
    /// It can be told when iCloud's last copy of `old` here (its merge base) is a tombstone: the re-key's,
    /// which this device's later edit won over in a fetch. That's the old song as the re-key carried it onto
    /// the new one, so a field this device changed since takes its value, and one it didn't keeps the new
    /// song's, the other device's corrections since included. When the base is live (this device sent its
    /// edit before it heard of the re-key, and the base is now its own copy), a field that differs can't be
    /// told from the other device's later change, so the re-key's own rule stands.
    static func carryingEdits(of old: Song, onto survivor: Song, _ db: Database) throws -> Song? {
        let name = SyncRecordName.make(.song, id: old.id)
        guard let fields = try SyncStore.known(name, db)?.base,
              let base = try? SongRecord.decode(fields, id: old.id, db), base.song.deletedAt != nil
        else { return nil }
        let local = SongRecord(old), server = SongRecord(survivor)
        var result = server
        for field in personalFields {
            field.merge(local, server, base, old.updatedAt > survivor.updatedAt, &result)
        }
        return result.song
    }

    static func foldDuplicates(_ db: Database, among ids: Set<String>, at date: Date) throws {
        guard !ids.isEmpty else { return }
        // One read of the live songs' IDs, indexed by the two strong ones. Only the IDs: this runs after every
        // fetched batch, and reading a 10,000-song library whole took most of each batch's write.
        let live = try Row.fetchAll(db, SongRepository.live.select(Column("id"), Column("isrc"), Column("appleMusicId")))
        var byID: [String: (isrc: String?, catalogID: String?)] = [:]
        var byCatalog: [String: [String]] = [:]
        var byISRC: [String: [String]] = [:]
        for row in live {
            let id: String = row["id"]
            let isrc = (row["isrc"] as String?).map(SongID.normalizedISRC).flatMap { $0.isEmpty ? nil : $0 }
            let catalogID = (row["appleMusicId"] as String?).flatMap { $0.isEmpty ? nil : $0 }
            byID[id] = (isrc, catalogID)
            if let catalogID { byCatalog[catalogID, default: []].append(id) }
            if let isrc { byISRC[isrc, default: []].append(id) }
        }
        var settled: Set<String> = []
        for id in ids.sorted() where !settled.contains(id) {
            guard let song = byID[id] else { continue }
            var group: Set<String> = [id]
            group.formUnion(song.catalogID.flatMap { byCatalog[$0] } ?? [])
            group.formUnion(song.isrc.flatMap { byISRC[$0] } ?? [])
            settled.formUnion(group)
            guard group.count > 1 else { continue }
            let ranked = group.sorted(by: survivesOver)
            let survivorID = ranked[0]
            for other in ranked.dropFirst() {
                guard let survivor = try SongRepository.song(db, id: survivorID),
                      let current = try SongRepository.song(db, id: other),
                      LibrarySongIndex.isCompatible(survivor, current)
                else { continue }
                _ = try SongRepository.replace(db, oldID: current.id, with: survivor.fillingGaps(from: current), at: date)
            }
        }
    }

    /// True when `a` keeps its ID over `b`: the better ID scheme, then the smaller ID.
    static func survivesOver(_ a: String, _ b: String) -> Bool {
        let rankA = SongID.scheme(of: a)?.rank ?? .max
        let rankB = SongID.scheme(of: b)?.rank ?? .max
        return rankA != rankB ? rankA < rankB : a < b
    }
}
