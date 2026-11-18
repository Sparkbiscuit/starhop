import Foundation
import MusicKit
import StarhopCore

/// Everything `AppleMusic` asks of the MusicKit framework, in one place so the rest of the app reads as plain
/// Swift. Every function is off the main actor and returns Starhop's own values (`CatalogCandidate`).
///
/// MusicKit has its own `Song`; in this file `Song` is always written `MusicKit.Song`.
enum MusicKitCatalog {
    /// A song in one of the user's library playlists: what the library says about it, and the catalog song it
    /// is when the library knows one.
    struct LibraryTrack: Sendable, Hashable {
        /// Built from the library's own metadata, for when the catalog can't be asked or doesn't have it.
        var fallback: CatalogCandidate
        /// The catalog ID behind a library song (`playParameters.catalogId`), nil for a file the user
        /// uploaded.
        var catalogID: String?
    }

    // MARK: - Catalog

    /// MusicKit's catalog search, songs only. At most 25: the service's limit.
    @concurrent
    static func search(_ term: String, limit: Int) async throws -> [CatalogCandidate] {
        var request = MusicCatalogSearchRequest(term: term, types: [MusicKit.Song.self])
        request.limit = min(max(limit, 1), 25)
        let response = try await request.response()
        return response.songs.map { candidate($0) }
    }

    /// The catalog songs with an ISRC.
    @concurrent
    static func songs(isrc: String) async throws -> [CatalogCandidate] {
        let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.isrc, equalTo: isrc)
        return try await request.response().items.map { candidate($0) }
    }

    /// Catalog songs by ID, 100 to a request, in the order the service answers.
    @concurrent
    static func songs(ids: [String]) async throws -> [CatalogCandidate] {
        var found: [CatalogCandidate] = []
        for start in stride(from: 0, to: ids.count, by: 100) {
            let batch = ids[start..<min(start + 100, ids.count)].map { MusicItemID($0) }
            let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, memberOf: batch)
            found += try await request.response().items.map { candidate($0) }
        }
        return found
    }

    /// An album's songs, from the catalog.
    @concurrent
    static func songs(inAlbum id: String) async throws -> [CatalogCandidate] {
        let request = MusicCatalogResourceRequest<MusicKit.Album>(matching: \.id, equalTo: MusicItemID(id))
        guard let album = try await request.response().items.first else { return [] }
        let detailed = try await album.with([.tracks])
        return try await songs(in: detailed.tracks)
    }

    /// A catalog playlist's songs: the one a pasted music.apple.com playlist link names.
    @concurrent
    static func songs(inCatalogPlaylist id: String) async throws -> [CatalogCandidate] {
        let request = MusicCatalogResourceRequest<MusicKit.Playlist>(matching: \.id, equalTo: MusicItemID(id))
        guard let playlist = try await request.response().items.first else { return [] }
        let detailed = try await playlist.with([.tracks])
        return try await songs(in: detailed.tracks)
    }

    /// The songs among some tracks, every following batch included.
    private static func songs(in tracks: MusicItemCollection<Track>?) async throws -> [CatalogCandidate] {
        guard var tracks else { return [] }
        while tracks.hasNextBatch, let next = try await tracks.nextBatch() { tracks += next }
        return tracks.compactMap { track in
            if case let .song(song) = track { candidate(song) } else { nil }
        }
    }

    // MARK: - The user's library

    /// The user's library playlists, A to Z. Needs authorization.
    @concurrent
    static func libraryPlaylists() async throws -> [AppleMusicPlaylist] {
        var request = MusicLibraryRequest<MusicKit.Playlist>()
        request.sort(by: \.name, ascending: true)
        var items = try await request.response().items
        while items.hasNextBatch, let next = try await items.nextBatch() { items += next }
        return items.map(AppleMusicPlaylist.init)
    }

    /// The songs of one library playlist, in its order (music videos and the like are left out).
    @concurrent
    static func libraryTracks(in playlist: AppleMusicPlaylist) async throws -> [LibraryTrack] {
        let detailed = try await playlist.item.with([.tracks])
        guard var tracks = detailed.tracks else { return [] }
        while tracks.hasNextBatch, let next = try await tracks.nextBatch() { tracks += next }
        return tracks.compactMap { track in
            guard case let .song(song) = track else { return nil }
            let catalogID = catalogID(of: song)
            return LibraryTrack(fallback: candidate(song, catalogID: catalogID ?? ""), catalogID: catalogID)
        }
    }

    #if os(iOS)
    /// Makes a playlist in the user's library of the catalog songs with these IDs, in this order (a song
    /// twice stays twice), and returns how many went in. IDs the catalog doesn't have are left out. iPhone
    /// and iPad only: MusicKit can't create library playlists on the Mac (docs/research/platform-facts.md, 5).
    /// - Throws: `AppleMusicError.notFound` when none of the songs are in the catalog; otherwise MusicKit's
    ///   own error (`MusicLibrary.Error`).
    @concurrent
    static func createPlaylist(name: String, description: String, author: String, catalogIDs: [String]) async throws -> Int {
        var unique: [String] = []
        var seen: Set<String> = []
        for id in catalogIDs where seen.insert(id).inserted { unique.append(id) }
        var byID: [String: MusicKit.Song] = [:]
        for start in stride(from: 0, to: unique.count, by: 100) {
            let batch = unique[start..<min(start + 100, unique.count)].map { MusicItemID($0) }
            let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, memberOf: batch)
            for song in try await request.response().items { byID[song.id.rawValue] = song }
        }
        let songs = catalogIDs.compactMap { byID[$0] }
        guard !songs.isEmpty else { throw AppleMusicError.notFound }
        try Task.checkCancellation()
        try await MusicLibrary.shared.createPlaylist(name: name, description: description, authorDisplayName: author, items: songs)
        return songs.count
    }
    #endif

    /// The two-letter storefront of the signed-in user ("us", "de").
    @concurrent
    static func storefront() async -> String? {
        try? await MusicDataRequest.currentCountryCode.lowercased()
    }

    // MARK: - Mapping

    /// A MusicKit song as a candidate. `catalogID` replaces the song's own ID: a library song's ID is its
    /// library one ("i.…"), and the catalog ID is what Starhop's songs are keyed by.
    static func candidate(_ song: MusicKit.Song, catalogID: String? = nil) -> CatalogCandidate {
        CatalogCandidate(
            appleMusicId: catalogID ?? song.id.rawValue,
            title: song.title,
            artist: song.artistName,
            album: song.albumTitle,
            artworkURL: song.artwork.flatMap(artworkTemplate),
            durationMs: song.duration.map { Int(($0 * 1000).rounded()) },
            previewURL: song.previewAssets?.first?.url?.absoluteString,
            url: song.url?.absoluteString,
            isrc: song.isrc,
            genres: song.genreNames.filter { $0 != "Music" },
            releaseDate: song.releaseDate,
            explicit: song.contentRating == .explicit
        )
    }

    /// The artwork as a `{w}x{h}` template. A library item's artwork has a URL only MusicKit can read, which
    /// `ArtworkLoader` can't fetch, so those have none.
    static func artworkTemplate(_ artwork: Artwork) -> String? {
        guard let url = artwork.url(width: 100, height: 100)?.absoluteString, url.hasPrefix("http") else { return nil }
        return ArtworkTemplate.make(from: url)
    }

    /// The catalog ID of a library song: `playParameters.catalogId`, or the song's own ID when it's a
    /// catalog one (digits). Nil for a song the catalog doesn't have.
    static func catalogID(of song: MusicKit.Song) -> String? {
        if let parameters = song.playParameters,
           let data = try? JSONEncoder().encode(parameters),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let id = object["catalogId"] as? String, !id.isEmpty {
            return id
        }
        let own = song.id.rawValue
        return !own.isEmpty && own.allSatisfy(\.isNumber) ? own : nil
    }
}
