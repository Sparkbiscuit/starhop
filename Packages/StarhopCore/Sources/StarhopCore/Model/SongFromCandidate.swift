import Foundation

extension Song {
    /// A library song for a catalog result, as the web's `candidateToTrack` makes one: the catalog's own
    /// title, artist, album, artwork, preview and link, with the ID chosen by the song ID rules
    /// (`SongID.preferred`: `am:` with a catalog ID, `isrc:` with only an ISRC, otherwise `local:`).
    ///
    /// A candidate with an empty catalog ID is a song the catalog doesn't have (a file the user uploaded to
    /// their Apple Music library); it keeps its ISRC if it has one, else becomes a placeholder `local:` song.
    /// The length is recorded as Apple's. No BPM, key or energy: those come from other sources.
    ///
    /// - Parameters:
    ///   - origin: how the song got here (`CatalogResolution.origin`, or a playlist's name for an import).
    ///   - date: when it was added; an import uses one date for every song.
    public init(candidate: CatalogCandidate, origin: SongOrigin? = nil, at date: Date = Date()) {
        let catalogID = candidate.appleMusicId.isEmpty ? nil : candidate.appleMusicId
        let isrc = candidate.isrc.map(SongID.normalizedISRC).flatMap { $0.isEmpty ? nil : $0 }
        let duration = candidate.durationMs.flatMap { $0 > 0 ? $0 : nil }
        self.init(
            id: SongID.preferred(appleMusicId: catalogID, isrc: isrc, fileFingerprint: nil),
            title: candidate.title,
            artist: candidate.artist,
            album: candidate.album ?? "",
            durationMs: duration,
            durationSource: .appleMusic,
            isrc: isrc,
            appleMusicId: catalogID,
            artworkURL: candidate.artworkURL.flatMap { $0.isEmpty ? nil : $0 },
            previewURL: candidate.previewURL.flatMap { $0.isEmpty ? nil : $0 },
            url: candidate.url.flatMap { $0.isEmpty ? nil : $0 },
            genres: candidate.genres,
            releaseDate: candidate.releaseDate,
            explicit: candidate.explicit,
            origin: origin,
            addedAt: date
        )
    }
}
