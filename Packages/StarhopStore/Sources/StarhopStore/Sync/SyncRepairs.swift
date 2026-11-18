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
        let aliases = try SongAliasRepository.all(db)
        guard !aliases.isEmpty else { return }
        let map = SongAliasMap(aliases)

        for alias in aliases {
            let target = map.resolve(alias.oldID)
            guard target != alias.oldID, try SongRepository.song(db, id: alias.oldID) != nil,
                  let survivor = try SongRepository.song(db, id: target)
            else { continue }
            _ = try SongRepository.replace(db, oldID: alias.oldID, with: survivor, at: date)
        }

        for transition in try TransitionRepository.all(db) {
            let from = map.resolve(transition.from), to = map.resolve(transition.to)
            guard from != transition.from || to != transition.to else { continue }
            _ = try TransitionRepository.tombstone(db, ids: [transition.id], at: date)
            guard from != to else { continue }
            var moved = transition.moved(from: from, to: to)
            if let existing = try TransitionRepository.transition(db, id: moved.id) {
                moved = existing.merged(with: moved)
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

    static func foldDuplicates(_ db: Database, among ids: Set<String>, at date: Date) throws {
        guard !ids.isEmpty else { return }
        // One read of the live songs, indexed by the two strong IDs.
        let live = try SongRepository.live.fetchAll(db).map(\.song)
        var byID: [String: Song] = [:]
        var byCatalog: [String: [Song]] = [:]
        var byISRC: [String: [Song]] = [:]
        for song in live {
            byID[song.id] = song
            if let catalogID = song.appleMusicId, !catalogID.isEmpty {
                byCatalog[catalogID, default: []].append(song)
            }
            if let isrc = song.isrc.map(SongID.normalizedISRC), !isrc.isEmpty {
                byISRC[isrc, default: []].append(song)
            }
        }
        var settled: Set<String> = []
        for id in ids.sorted() where !settled.contains(id) {
            guard let song = byID[id] else { continue }
            var group: [String: Song] = [id: song]
            for other in song.appleMusicId.flatMap({ byCatalog[$0] }) ?? [] {
                group[other.id] = other
            }
            for other in song.isrc.map(SongID.normalizedISRC).flatMap({ byISRC[$0] }) ?? [] {
                group[other.id] = other
            }
            settled.formUnion(group.keys)
            guard group.count > 1 else { continue }
            let ranked = group.values.sorted(by: survivesOver)
            let survivorID = ranked[0].id
            for other in ranked.dropFirst() {
                guard let survivor = try SongRepository.song(db, id: survivorID),
                      let current = try SongRepository.song(db, id: other.id),
                      LibrarySongIndex.isCompatible(survivor, current)
                else { continue }
                _ = try SongRepository.replace(db, oldID: current.id, with: survivor.fillingGaps(from: current), at: date)
            }
        }
    }

    /// True when `a` keeps its ID over `b`: the better ID scheme, then the smaller ID.
    static func survivesOver(_ a: Song, _ b: Song) -> Bool {
        let rankA = SongID.scheme(of: a.id)?.rank ?? .max
        let rankB = SongID.scheme(of: b.id)?.rank ?? .max
        return rankA != rankB ? rankA < rankB : a.id < b.id
    }
}
