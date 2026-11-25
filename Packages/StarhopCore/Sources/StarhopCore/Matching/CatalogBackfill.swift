import Foundation

/// Where the backfill asks: Apple Music through MusicKit, else the iTunes API. Tests answer with a fake.
public protocol CatalogBackfillSource: Sendable {
    /// Catalog songs by ID, keeping what answered (`CatalogLookup`). Never throws.
    func lookUp(ids: [String]) async -> CatalogLookup
    /// A song looked up by its title and artist (and ISRC first, when it has one), as an import's notes are.
    /// `artistFallback` false makes it one request: no second look through the artist's own songs.
    func resolve(_ reference: ParsedNotes.Reference, isrc: String?, artistFallback: Bool) async -> CatalogResolution
}

/// Repairs songs that came into the library without what Apple Music knows about them: no preview (so no
/// BPM, key or energy), no artwork, or no catalog ID (2026-11-18: on the Mac, MusicKit gives a library
/// playlist's songs no catalog ID, so a 240-song playlist import came in bare).
///
/// - **Which songs** (`plan(for:)`): a live song missing its preview, its artwork or a real catalog ID.
///   - With a catalog ID, it's looked up by that ID, whatever its origin. Lookups are batched, so this is
///     cheap.
///   - Without one (or with a Mac library ID that only looks like one), a song that came from Apple Music
///     (a playlist, the library, a search or a shared link) is looked up by title and artist, ISRC first,
///     through the import's own matcher (`CatalogResolver`).
///   - A song from a CSV or music files that came in with no lookup at all (`origin.confidence` is nil: the
///     import didn't wait for matching, as a big folder's can't) is looked up the same way. One the review
///     did ask the catalog about, found or not, or the person chose for by hand, has a confidence and is
///     left as it is: a late match never replaces a choice.
///     Such a song is looked up with one request, never the look through the artist's own songs, and one the
///     catalog has no sure match for is marked asked (`Song.markedCatalogNotFound()`: a `.check`
///     confidence and a new `updatedAt`, as an import's own unmatched rows are), so the next launch leaves it
///     alone.
///   - Songs from other places (djay, rekordbox, notes) are never matched by name here: their imports had
///     their own say.
/// - **What counts** (`acceptedMatch(for:in:)`): an `.exact` match whose length, when both sides know it,
///   is within five seconds or 4%; or, when the matcher was in doubt, one of its picks with the song's own
///   title, artist and length to two seconds. Anything else is left for the DJ.
/// - **What it writes** (`Song.fillingCatalogGaps(from:)`): only gaps. The title, artist, BPM, key, energy,
///   overrides, notes and everything else the user set stay.
public enum CatalogBackfill {
    /// How a song is looked up.
    public enum Plan: Sendable, Hashable {
        /// By its catalog ID.
        case byID(String)
        /// By title and artist, with the ISRC tried first when there is one.
        case byName(ParsedNotes.Reference, isrc: String?)
    }

    /// What looking a song up came to.
    public enum Result: Sendable, Hashable {
        /// The catalog song it is.
        case found(CatalogCandidate)
        /// The catalog answered, and has no song that's surely this one.
        case notFound
        /// The catalog couldn't be asked (no connection, a busy service).
        case failed
    }

    /// The origins whose songs are known to be in Apple Music, so worth finding by name.
    public static let appleMusicOrigins: Set<SongOrigin.Kind> = [.applePlaylist, .appleLibrary, .search, .share]

    /// The origins whose songs are worth finding by name when the import never asked the catalog (no match
    /// confidence yet): a CSV playlist's and music files'.
    public static let unmatchedImportOrigins: Set<SongOrigin.Kind> = [.csv, .file]

    /// True when `song` came from a CSV or music files and the catalog was never asked about it.
    public static func isUnmatchedImport(_ song: Song) -> Bool {
        guard let origin = song.origin else { return false }
        return unmatchedImportOrigins.contains(origin.kind) && origin.confidence == nil
    }

    /// How to look `song` up, or nil when there's nothing to add or nothing to go on.
    public static func plan(for song: Song) -> Plan? {
        guard !song.isDeleted, song.wantsCatalogDetails else { return nil }
        if let id = song.appleMusicId, SongID.isCatalogID(id) { return .byID(id) }
        guard let origin = song.origin, appleMusicOrigins.contains(origin.kind) || isUnmatchedImport(song) else { return nil }
        let title = song.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = song.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !artist.isEmpty else { return nil }
        return .byName(reference(title: title, artist: artist, id: song.id), isrc: song.isrc)
    }

    /// The search a song makes: "Title Artist", with the two as hints, as a CSV row's is.
    static func reference(title: String, artist: String, id: String) -> ParsedNotes.Reference {
        ParsedNotes.Reference(
            id: id, raw: "\(title) - \(artist)", query: "\(title) \(artist)", titleHint: title, artistHint: artist,
            note: 0, line: 0
        )
    }

    /// The catalog song `resolution` found for `song`, when it's surely the one:
    /// - an exact match, of the same length to five seconds or 4% when both know it; or
    /// - one of the matcher's picks, even when it was in doubt, with the song's own title and artist (as the
    ///   matcher compares them) and its length to two seconds. A Mac library song carries Apple's own names
    ///   and length, so that's this recording, and not one of the remixes that made the matcher doubt
    ///   ("Cola" has eight versions by the same artists; only one is 3:44).
    public static func acceptedMatch(for song: Song, in resolution: CatalogResolution) -> CatalogCandidate? {
        guard !resolution.didFail else { return nil }
        let mine = song.durationMs.flatMap { $0 > 0 ? $0 : nil }
        if let choice = resolution.choice, resolution.confidence == .exact, SongID.isCatalogID(choice.appleMusicId) {
            guard let mine, let theirs = choice.durationMs, theirs > 0 else { return choice }
            if abs(mine - theirs) <= max(5000, Int(Double(mine) * 0.04)) { return choice }
        }
        guard let mine else { return nil }
        let title = MatchText.normalize(song.title)
        let artist = MatchText.normalize(song.artist)
        guard !title.isEmpty, !artist.isEmpty else { return nil }
        return resolution.alternatives.first { candidate in
            SongID.isCatalogID(candidate.appleMusicId)
                && MatchText.normalize(candidate.title) == title && MatchText.normalize(candidate.artist) == artist
                && candidate.durationMs.map { abs($0 - mine) <= 2000 } == true
        }
    }

    /// Looks `songs` up: every one with a catalog ID in one lookup (batched by the source), then the rest
    /// one by one, `concurrency` at a time. Reports each song's result by ID as it's known; songs with no
    /// plan are skipped. Stops starting new ones when the task is cancelled.
    public static func lookUp(
        _ songs: [Song],
        in source: some CatalogBackfillSource,
        concurrency: Int = 2,
        timeLimit: Duration = CatalogResolver.lookupTimeLimit,
        onResult: @escaping @Sendable (String, Result) async -> Void
    ) async {
        var byID: [(song: String, catalogID: String)] = []
        var byName: [(song: Song, reference: ParsedNotes.Reference, isrc: String?, artistFallback: Bool)] = []
        for song in songs {
            switch plan(for: song) {
            case let .byID(id): byID.append((song.id, id))
            case let .byName(reference, isrc):
                // A song the import never asked about is asked once, plainly: most of a big folder isn't in the catalog.
                byName.append((song, reference, isrc, !isUnmatchedImport(song)))
            case nil: continue
            }
        }

        if !byID.isEmpty, !Task.isCancelled {
            // A request that never answers fails the batch at the limit, as a refused one does.
            let ids = byID.map(\.catalogID)
            let lookup = await TimeLimit.run(timeLimit) { await source.lookUp(ids: ids) } ?? CatalogLookup(failedIDs: ids)
            var found: [String: CatalogCandidate] = [:]
            for candidate in lookup.found where found[candidate.appleMusicId] == nil {
                found[candidate.appleMusicId] = candidate
            }
            let failed = Set(lookup.failedIDs)
            for entry in byID {
                let result: Result = found[entry.catalogID].map(Result.found) ?? (failed.contains(entry.catalogID) ? .failed : .notFound)
                await onResult(entry.song, result)
            }
        }

        guard !byName.isEmpty else { return }
        await withTaskGroup(of: Void.self) { group in
            var next = 0
            func startNext() {
                guard next < byName.count, !Task.isCancelled else { return }
                let entry = byName[next]
                next += 1
                group.addTask {
                    // One that never answers is given up on at the limit and the next goes on, as a failed one.
                    let answered = await TimeLimit.run(timeLimit) {
                        await source.resolve(entry.reference, isrc: entry.isrc, artistFallback: entry.artistFallback)
                    }
                    let resolution = answered ?? CatalogResolution(reference: entry.reference, didFail: true)
                    let result: Result = resolution.didFail
                        ? .failed
                        : acceptedMatch(for: entry.song, in: resolution).map(Result.found) ?? .notFound
                    await onResult(entry.song.id, result)
                }
            }
            for _ in 0..<max(1, concurrency) { startNext() }
            while await group.next() != nil { startNext() }
        }
    }
}

extension Song {
    /// True when Apple Music could add something the song lacks: its preview, its artwork, or a real
    /// catalog ID.
    public var wantsCatalogDetails: Bool {
        let hasPreview = !(previewURL ?? "").isEmpty
        let hasArtwork = artworkURL.map { $0.hasPrefix("http") } ?? false
        let hasCatalogID = appleMusicId.map(SongID.isCatalogID) ?? false
        return !hasPreview || !hasArtwork || !hasCatalogID
    }

    /// This song with its gaps filled from `candidate`, the catalog song it is: the catalog ID (replacing a
    /// Mac library ID that only looked like one, and the link that came with it), preview, artwork, link,
    /// ISRC, album, length, genres, release date and the explicit mark. Nothing already set changes. A
    /// candidate that isn't this song's catalog song (another catalog ID) changes nothing.
    public func fillingCatalogGaps(from candidate: CatalogCandidate) -> Song {
        let catalogID = candidate.appleMusicId
        guard SongID.isCatalogID(catalogID) else { return self }
        var song = self
        if let mine = appleMusicId, SongID.isCatalogID(mine) {
            guard mine == catalogID else { return self }
        } else {
            if let bogus = appleMusicId, !bogus.isEmpty, let link = song.url, link.contains(bogus) { song.url = nil }
            song.appleMusicId = catalogID
        }
        if (song.previewURL ?? "").isEmpty { song.previewURL = candidate.previewURL.flatMap { $0.isEmpty ? nil : $0 } }
        if !(song.artworkURL.map { $0.hasPrefix("http") } ?? false), let art = candidate.artworkURL, art.hasPrefix("http") {
            song.artworkURL = art
        }
        if (song.url ?? "").isEmpty { song.url = candidate.url.flatMap { $0.isEmpty ? nil : $0 } }
        if (song.isrc ?? "").isEmpty {
            song.isrc = candidate.isrc.map(SongID.normalizedISRC).flatMap { $0.isEmpty ? nil : $0 }
        }
        if song.album.isEmpty, let album = candidate.album { song.album = album }
        if song.durationMs == nil, let length = candidate.durationMs, length > 0 {
            song.durationMs = length
            song.durationSource = .appleMusic
        }
        if song.genres.isEmpty { song.genres = candidate.genres }
        song.releaseDate = song.releaseDate ?? candidate.releaseDate
        if candidate.explicit { song.explicit = true }
        return song
    }

    /// This song marked as asked of the catalog and not found, as an import marks its unmatched rows
    /// (`origin.confidence` `.check`), or nil when it isn't an unmatched import (`CatalogBackfill.isUnmatchedImport`):
    /// a song the review or the person has chosen for keeps its choice. The caller stamps `updatedAt`.
    public func markedCatalogNotFound() -> Song? {
        guard !isDeleted, CatalogBackfill.isUnmatchedImport(self) else { return nil }
        var song = self
        song.origin?.confidence = .check
        return song
    }

    /// The ID this song moves to once it's matched to `candidate`: `am:` and the catalog ID, when its own
    /// ID isn't that already and is a lesser one (a placeholder, an ISRC, a file) or an `am:` ID made of a
    /// Mac library ID. Nil when it keeps its ID.
    public func catalogRekeyID(for candidate: CatalogCandidate) -> String? {
        guard SongID.isCatalogID(candidate.appleMusicId) else { return nil }
        let target = SongID.appleMusic(candidate.appleMusicId)
        guard id != target else { return nil }
        if SongID.scheme(of: id) == .appleMusic {
            // A real catalog ID stays; only one made of a library ID moves.
            return SongID.value(of: id).map(SongID.isCatalogID) == true ? nil : target
        }
        return target
    }
}
