import Foundation
import GRDB
import StarhopCore

/// How the library list is ordered.
public enum SongOrder: String, Sendable, Hashable, CaseIterable {
    /// By title as Finder sorts names (case and digits handled naturally), then artist.
    case title
    /// By artist, then title.
    case artist
    /// Newest first.
    case recentlyAdded
}

/// Songs: reads, writes and observable requests. Every read skips tombstoned songs.
///
/// The static request functions take a `Database`, so they run inside any read, and inside
/// `ValueObservation.tracking`; the `observe` methods wrap them, so views update when anything, an import
/// or sync, changes the songs.
public struct SongRepository: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    // MARK: Requests

    /// The live songs in `order`, ties broken by ID so the order never wobbles.
    public static func songs(_ db: Database, order: SongOrder = .title) throws -> [Song] {
        let title = Column("title").collating(.localizedStandardCompare)
        let artist = Column("artist").collating(.localizedStandardCompare)
        let ordering: [any SQLOrderingTerm] = switch order {
        case .title: [title, artist, StoreColumn.id]
        case .artist: [artist, title, StoreColumn.id]
        case .recentlyAdded: [Column("addedAt").desc, StoreColumn.id]
        }
        return try live.order(ordering).fetchAll(db).map(\.song)
    }

    /// The live song with `id`.
    public static func song(_ db: Database, id: String) throws -> Song? {
        try live.filter(key: id).fetchOne(db)?.song
    }

    public static func count(_ db: Database) throws -> Int {
        try live.fetchCount(db)
    }

    static var live: QueryInterfaceRequest<SongRecord> {
        SongRecord.filter(StoreColumn.deletedAt == nil)
    }

    /// The row with `id`, tombstoned or not.
    static func row(_ db: Database, id: String) throws -> Song? {
        try SongRecord.fetchOne(db, key: id)?.song
    }

    static func liveIDs(_ db: Database) throws -> Set<String> {
        try Set(String.fetchAll(db, live.select(StoreColumn.id)))
    }

    // MARK: Observations

    public func observeSongs(order: SongOrder = .title) -> ValueObservation<ValueReducers.Fetch<[Song]>> {
        ValueObservation.tracking { db in try Self.songs(db, order: order) }
    }

    public func observeSong(id: String) -> ValueObservation<ValueReducers.Fetch<Song?>> {
        ValueObservation.tracking { db in try Self.song(db, id: id) }
    }

    // MARK: Reads

    public func songs(order: SongOrder = .title) throws -> [Song] {
        try writer.read { db in try Self.songs(db, order: order) }
    }

    public func song(id: String) throws -> Song? {
        try writer.read { db in try Self.song(db, id: id) }
    }

    public func count() throws -> Int {
        try writer.read(Self.count)
    }

    // MARK: Writes

    /// Inserts or replaces the song, as it is.
    public func save(_ song: Song) throws {
        try writer.write { db in try SongRecord(song).save(db) }
    }

    /// Tombstones the song alone, leaving its transitions and set slots live: for tests and the store's own
    /// use. The app deletes songs with `LibraryEditor.deleteSongs(ids:at:)`, which takes those with it and
    /// returns the undo. Returns false when there was no live song with `id`.
    @discardableResult
    func delete(id: String, at date: Date = Date()) throws -> Bool {
        try writer.write { db in try Self.tombstone(db, ids: [id], at: date) > 0 }
    }

    static func tombstone(_ db: Database, ids: some Collection<String>, at date: Date) throws -> Int {
        guard !ids.isEmpty else { return 0 }
        let stamp = EpochMilliseconds.milliseconds(date)
        return try live.filter(keys: ids).updateAll(
            db, StoreColumn.deletedAt.set(to: stamp), StoreColumn.updatedAt.set(to: stamp),
            StoreColumn.v.set(to: StarhopSchema.recordVersion)
        )
    }

    // MARK: Analyzer estimates

    /// Live songs the preview analyzer has something to add to (`Song.wantsPreviewAnalysis`), oldest first,
    /// so a library fills in the order it came in.
    public static func wantingPreviewAnalysis(_ db: Database, versions: AnalyzerVersions) throws -> [Song] {
        // The sample sky's songs don't exist: the analyzer never goes looking for their previews.
        guard !db.isSampleSky else { return [] }
        return try wantingPreviewAnalysisRequest(versions: versions).fetchAll(db)
            .map(\.song).filter { $0.wantsPreviewAnalysis(versions) }
    }

    /// `Song.wantsPreviewAnalysis` in SQL, so only the songs it picks are decoded: live, with a preview, and
    /// a BPM, key or energy with no override that's missing or a preview estimate from before that measure's
    /// floor (an estimate with no version counts as version 1). A missing BPM doesn't count when a preview
    /// read at or above the BPM floor already heard no tempo (its key or energy carries that version). The
    /// Swift rule still runs over what this returns; a test holds the two to the same answer.
    static func wantingPreviewAnalysisRequest(versions: AnalyzerVersions) -> QueryInterfaceRequest<SongRecord> {
        func wants(_ column: String, override: String, floor: Int, unless lookedFor: SQL = "0") -> SQL {
            """
            ("\(sql: override)" IS NULL AND (("\(sql: column)" IS NULL AND NOT \(lookedFor)) OR (
                json_extract("\(sql: column)", '$.source') = \(ValueSource.previewEstimate.rawValue)
                AND COALESCE(json_extract("\(sql: column)", '$.analyzerVersion'), 1) < \(floor))))
            """
        }
        /// 1 when `column` is a preview estimate from `floor` or later, else 0 (never NULL, so NOT works).
        func previewSince(_ column: String, floor: Int) -> SQL {
            """
            COALESCE(json_extract("\(sql: column)", '$.source') = \(ValueSource.previewEstimate.rawValue)
                AND COALESCE(json_extract("\(sql: column)", '$.analyzerVersion'), 1) >= \(floor), 0)
            """
        }
        let tempoLookedFor: SQL = "(\(previewSince("key", floor: versions.bpm)) OR \(previewSince("energy", floor: versions.bpm)))"
        let bpm = wants("bpm", override: "bpmOverride", floor: versions.bpm, unless: tempoLookedFor)
        let key = wants("key", override: "keyOverride", floor: versions.key)
        let energy = wants("energy", override: "energyOverride", floor: versions.energy)
        return live
            .filter(literal: "\"previewURL\" IS NOT NULL AND \"previewURL\" <> '' AND (\(bpm) OR \(key) OR \(energy))")
            .order(Column("addedAt"), StoreColumn.id)
    }

    /// The IDs of `wantingPreviewAnalysis`, again whenever the songs change: an import, an edit or sync.
    public func observeWantingPreviewAnalysis(versions: AnalyzerVersions) -> ValueObservation<ValueReducers.Fetch<[String]>> {
        ValueObservation.tracking { db in
            try Self.wantingPreviewAnalysis(db, versions: versions).map(\.id)
        }
    }

    /// Clears the preview tempos the analyzer no longer stores (analyzer version 4: under `minConfidence`,
    /// `Analyzer.minPreviewTempoConfidence`), in place and with no re-read: a preview BPM keeps the confidence
    /// its own reading gave it. Only a live song's BPM that's a preview estimate with a confidence above 0 and
    /// under the floor; a confidence of 0 is unknown (a web backup that carried none) and stays, and no other
    /// source's tempo or the user's override is touched. The cleared song's key or energy from the same
    /// preview tells `wantsPreviewAnalysis` the tempo was looked for, so it isn't fetched again. `updatedAt`
    /// moves on each song cleared, so sync carries it. Nothing else matches afterwards, so it can run at every
    /// launch.
    /// - Returns: the IDs of the songs cleared.
    @discardableResult
    public func clearWeakPreviewTempos(below minConfidence: Double, at date: Date = Date()) throws -> [String] {
        let stamp = EpochMilliseconds.normalized(date)
        return try writer.write { db in
            let previewTempos = try Self.live
                .filter(literal: "json_extract(\"bpm\", '$.source') = \(ValueSource.previewEstimate.rawValue)")
                .fetchAll(db)
            var cleared: [String] = []
            for record in previewTempos {
                var song = record.song
                guard let bpm = song.bpm, bpm.source == .previewEstimate, bpm.confidence > 0, bpm.confidence < minConfidence
                else { continue }
                song.bpm = nil
                song.updatedAt = max(song.updatedAt, stamp)
                try SongRecord(song).save(db)
                cleared.append(song.id)
            }
            return cleared
        }
    }

    /// The launch pass: moves the analyzer's stored tempos into the tempo range stored now, read inside this
    /// write (so two passes started for two quick changes can't land out of order), in place and with no
    /// re-read. Only a tempo the analyzer couldn't have read under that range moves
    /// (`TempoFold.refold(_:from:to:)` with no old range): a range that came by sync, or a launch after a quit.
    /// A tempo it could have read stays, a doubled 156 to 190 in the default 78 to 156 included, so a library
    /// on the default range sees no change. Never a tempo from the user's DJ software, tags or the web, and
    /// never the user's override. `updatedAt` moves on each song moved, so sync carries it. Idempotent.
    /// - Returns: the IDs of the songs moved.
    @discardableResult
    public func refoldAnalyzerTempos(at date: Date = Date()) throws -> [String] {
        try writer.write { db in
            try Self.refoldAnalyzerTempos(db, from: nil, to: try SettingsRepository.settings(db).tempoFoldRange, at: date)
        }
    }

    /// Moves the analyzer's stored tempos from `old` to `new` (`TempoFold.refold(_:from:to:)`) inside a write the
    /// caller holds, so a new range and the tempos it moves are one transaction
    /// (`SettingsRepository.setTempoFoldRange`). With no `old`, only what the analyzer couldn't read under `new`.
    static func refoldAnalyzerTempos(_ db: Database, from old: Range<Double>?, to new: Range<Double>, at date: Date) throws -> [String] {
        let stamp = EpochMilliseconds.normalized(date)
        // Every analyzer tempo outside the new range; `refold` decides which of them move.
        let analyzerTempos = try Self.live
            .filter(
                literal: "json_extract(\"bpm\", '$.source') IN (\(ValueSource.previewEstimate.rawValue), \(ValueSource.fullTrackAnalysis.rawValue))"
            )
            .filter(literal: "(json_extract(\"bpm\", '$.value') < \(new.lowerBound) OR json_extract(\"bpm\", '$.value') >= \(new.upperBound))")
            .fetchAll(db)
        var moved: [String] = []
        for record in analyzerTempos {
            guard var song = record.song.refoldingAnalyzerTempo(from: old, to: new) else { continue }
            song.updatedAt = max(song.updatedAt, stamp)
            try SongRecord(song).save(db)
            moved.append(song.id)
        }
        return moved
    }

    /// Writes the analyzer's estimates over the live song `id`, keeping the source ladder
    /// (`Song.applyingEstimates`): a value from a better source stays, the user's overrides are never
    /// touched, and an estimate from before its measure's current version gives way to the new one. It
    /// reads the song inside the write, so an edit made while the analysis ran is kept. `updatedAt` moves
    /// only when a value changed. Not undoable: it's the analyzer's, not the user's. `refresh` also replaces
    /// a current estimate that reads differently (the debug harness's re-analysis).
    /// - Returns: the song as stored, or nil when there's no live song `id`.
    @discardableResult
    public func applyEstimates(
        _ estimates: AnalyzerEstimates, toSong id: String, versions: AnalyzerVersions, refresh: Bool = false,
        at date: Date = Date()
    ) throws -> Song? {
        let stamp = EpochMilliseconds.normalized(date)
        return try writer.write { db in
            guard let current = try Self.song(db, id: id) else { return nil }
            // A tempo the analyzer couldn't have read under the range as it is now (it changed during the
            // reading) folds into it; one it could have, a doubled 174 in 78 to 156 included, is written as read.
            let estimates = estimates.refolded(to: try SettingsRepository.settings(db).tempoFoldRange)
            var updated = current.applyingEstimates(estimates, versions: versions, refresh: refresh)
            guard updated != current else { return current }
            updated.updatedAt = max(current.updatedAt, stamp)
            try SongRecord(updated).save(db)
            return try Self.song(db, id: id)
        }
    }

    /// The live songs a music file belongs to: the `file:` song for its fingerprint, and any song carrying the
    /// fingerprint in its references (a file song keeps it when a catalog match re-keys it, and an import
    /// adds it to the library or catalog song a file was matched to). Oldest first.
    public static func songs(_ db: Database, fileFingerprint fingerprint: String) throws -> [Song] {
        guard !fingerprint.isEmpty else { return [] }
        let fileID = SongID.file(fingerprint: fingerprint)
        // `refs` is JSON text: LIKE narrows it in SQL, and the decoded references decide.
        let pattern = "%" + fingerprint.replacing("\\", with: "\\\\").replacing("%", with: "\\%").replacing("_", with: "\\_") + "%"
        return try live.filter(StoreColumn.id == fileID || Column("refs").like(pattern, escape: "\\"))
            .order(Column("addedAt"), StoreColumn.id).fetchAll(db)
            .map(\.song).filter { $0.id == fileID || $0.refs.fileFingerprint == fingerprint }
    }

    /// What writing a whole file's reading did (`applyEstimates(_:toFile:landedOn:versions:at:)`).
    public struct FileReadingWrite: Sendable, Hashable {
        /// Every live song the file belongs to, as stored after the write. Empty when its song is gone.
        public var songs: [Song] = []
        /// The IDs of the songs whose values changed.
        public var changed: [String] = []
    }

    /// Writes a whole file's reading (`fullTrackAnalysis`) over the song the file belongs to: `songID`, the
    /// song this import put the file on, while it's live (it may not carry the fingerprint: the file was
    /// merged into a library song that already had another file's); otherwise every song carrying the
    /// fingerprint, whatever ID it has taken since the import (a catalog match re-keys a file song, and the
    /// fingerprint goes with it; `songs(_:fileFingerprint:)`). So a file once matched to one song and now
    /// imported onto another fills only the one it's on now. Each song is written as
    /// `applyEstimates(_:toSong:versions:refresh:at:)` writes one, in one transaction: the ladder holds (a
    /// whole file replaces a preview estimate and a bare tag, never the user's DJ software, never an
    /// override), the songs are read inside the write so an edit made during the reading is kept, and
    /// `updatedAt` moves only on a song that changed. Not undoable: it's the analyzer's, not the user's.
    /// `refresh` lets a reading the person asked for (Read Again, Locate File) replace a whole-file value of
    /// the same version that reads differently: a located file may not be the one read before.
    @discardableResult
    public func applyEstimates(
        _ estimates: AnalyzerEstimates, toFile fingerprint: String, landedOn songID: String?, versions: AnalyzerVersions,
        refresh: Bool = false, at date: Date = Date()
    ) throws -> FileReadingWrite {
        try writer.write { db in
            try Self.applyEstimates(db, estimates, toFile: fingerprint, landedOn: songID, versions: versions, refresh: refresh, at: date)
        }
    }

    /// `applyEstimates(_:toFile:landedOn:versions:refresh:at:)` inside a write the caller holds, so the
    /// whole-file queue writes the values and the file's row in one transaction.
    static func applyEstimates(
        _ db: Database, _ estimates: AnalyzerEstimates, toFile fingerprint: String, landedOn songID: String?,
        versions: AnalyzerVersions, refresh: Bool, at date: Date
    ) throws -> FileReadingWrite {
        let stamp = EpochMilliseconds.normalized(date)
        // A tempo the analyzer couldn't have read under the range as it is now (it changed during the reading)
        // folds into it; one it could have, a doubled 174 in 78 to 156 included, is written as read.
        let estimates = estimates.refolded(to: try SettingsRepository.settings(db).tempoFoldRange)
        let targets: [Song]
        if let songID, let landed = try song(db, id: songID) {
            targets = [landed]
        } else {
            targets = try songs(db, fileFingerprint: fingerprint)
        }
        var write = FileReadingWrite()
        for current in targets {
            var updated = current.applyingEstimates(estimates, versions: versions, refresh: refresh)
            if updated != current {
                updated.updatedAt = max(current.updatedAt, stamp)
                try SongRecord(updated).save(db)
                write.changed.append(updated.id)
            }
            write.songs.append(updated)
        }
        return write
    }

    // MARK: Catalog backfill

    /// Live songs the catalog backfill has something to look up (`CatalogBackfill.plan(for:)`): missing a
    /// preview, artwork or a real catalog ID, with a catalog ID or an Apple Music origin to go on. Oldest
    /// first, so a library fills in the order it came in.
    public static func wantingCatalogDetails(_ db: Database) throws -> [Song] {
        // The sample sky's songs don't exist: the catalog is never asked about them.
        guard !db.isSampleSky else { return [] }
        let previewURL = Column("previewURL"), artworkURL = Column("artworkURL"), appleMusicId = Column("appleMusicId")
        let lacking = previewURL == nil || previewURL == ""
            || artworkURL == nil || !artworkURL.like("http%")
            || appleMusicId == nil || length(appleMusicId) > 12
            || appleMusicId.like("%-%") || appleMusicId.like("%.%")
        return try live.filter(lacking).order(Column("addedAt"), StoreColumn.id).fetchAll(db)
            .map(\.song).filter { CatalogBackfill.plan(for: $0) != nil }
    }

    /// Writes what the catalog knows about the live song `id`, the catalog song `candidate`, in one
    /// transaction. It reads the song inside the write, so an edit made while the lookup ran is kept, and it
    /// only fills gaps (`Song.fillingCatalogGaps(from:)`): nothing the user set changes. A song whose ID
    /// isn't the candidate's `am:` one, and is a lesser one (a placeholder, or an `am:` ID made of a Mac
    /// library ID), is re-keyed to it (`replace`), its transitions and set slots moving with it; when the
    /// library has that song already, the two become one. `updatedAt` moves only when something changed.
    /// Not undoable: it's the catalog's, not the user's.
    /// - Returns: what happened, or nil when there's no live song `id`.
    @discardableResult
    public func applyCatalogMatch(_ candidate: CatalogCandidate, toSong id: String, at date: Date = Date()) throws -> CatalogMatchOutcome? {
        let stamp = EpochMilliseconds.normalized(date)
        return try writer.write { db in
            guard let current = try Self.song(db, id: id) else { return nil }
            var filled = current.fillingCatalogGaps(from: candidate)
            if let newID = current.catalogRekeyID(for: candidate), filled.appleMusicId == candidate.appleMusicId {
                filled.id = newID
                guard let replacement = try Self.replace(db, oldID: id, with: filled, at: stamp) else { return .unchanged }
                return .rekeyed(replacement.song.id)
            }
            guard filled != current else { return .unchanged }
            filled.updatedAt = max(current.updatedAt, stamp)
            try SongRecord(filled).save(db)
            return .filled
        }
    }

    /// Marks the live song `id` as asked of the catalog and not found, in one transaction: its origin's
    /// confidence becomes `.check` and `updatedAt` moves (what an import's own unmatched rows carry), so the
    /// backfill doesn't ask about it at every launch. It reads the song inside the write and marks it only
    /// while it's still an unmatched CSV or file song (`Song.markedCatalogNotFound()`), so a match or a
    /// choice made while the lookup ran is kept. Not undoable: it's bookkeeping, not an edit.
    /// - Returns: true when the song was marked.
    @discardableResult
    public func markCatalogNotFound(_ id: String, at date: Date = Date()) throws -> Bool {
        let stamp = EpochMilliseconds.normalized(date)
        return try writer.write { db in
            guard let current = try Self.song(db, id: id), var marked = current.markedCatalogNotFound() else { return false }
            marked.updatedAt = max(current.updatedAt, stamp)
            try SongRecord(marked).save(db)
            return true
        }
    }

    /// Re-keys the song `oldID` as `incoming`, the web's `replaceTrack` (see `SongRekey`), in one
    /// transaction: the song is saved under its new ID, its transitions and set slots move, the old song and
    /// old transitions are tombstoned, and an alias records the move. Returns nil when there's no live song
    /// `oldID` or the ID wouldn't change.
    @discardableResult
    public func replace(_ oldID: String, with incoming: Song, at date: Date = Date()) throws -> SongReplacement? {
        try writer.write { db in try Self.replace(db, oldID: oldID, with: incoming, at: date) }
    }

    static func replace(_ db: Database, oldID: String, with incoming: Song, at date: Date) throws -> SongReplacement? {
        guard let old = try song(db, id: oldID) else { return nil }
        let target = try song(db, id: incoming.id)
        let transitions = try TransitionRepository.touching(db, songIDs: [oldID, incoming.id])
        let setlists = try SetlistRepository.containing(db, songID: oldID)
        guard let replacement = SongRekey.replace(
            old, with: incoming, target: target, transitions: transitions, setlists: setlists, at: date
        ) else { return nil }

        try SongRecord(replacement.song).save(db)
        _ = try tombstone(db, ids: [replacement.removedSongID], at: date)
        _ = try TransitionRepository.tombstone(db, ids: replacement.removedTransitionIDs, at: date)
        for transition in replacement.transitions {
            try TransitionRecord(transition).save(db)
        }
        for setlist in replacement.setlists {
            try SetlistRecord(setlist).save(db)
        }
        try SongAliasRepository.record(db, replacement.alias, at: date)
        return replacement
    }
}

/// What `SongRepository.applyCatalogMatch` did.
public enum CatalogMatchOutcome: Sendable, Hashable {
    /// The song had everything the catalog could add.
    case unchanged
    /// Gaps were filled; the song kept its ID.
    case filled
    /// The song moved to this `am:` ID (or merged into the song already there).
    case rekeyed(String)
}
