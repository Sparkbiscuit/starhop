import Foundation
import MusicKit
import Observation
import os
import StarhopCore

/// Starhop's door to Apple Music (docs/spec/sources.md, "Apple Music"), in the environment for every screen:
/// search the catalog, look a note up in it, read the user's library playlists, and read pasted
/// music.apple.com links.
///
/// - **Search** uses MusicKit's catalog search once the user has allowed Apple Music. Before that, and
///   whenever MusicKit fails (an unsigned simulator build, no connection to Apple's service), it uses the
///   public iTunes Search API through `ITunesClient`: about 20 requests a minute, cached in memory. A MusicKit
///   failure sends every request to iTunes for the next two minutes rather than failing slowly each time.
/// - **Results** are `CatalogCandidate`s with the cover as a `{w}x{h}` template, the preview, the length and
///   the Apple Music link; MusicKit's also carry the ISRC. `Song(candidate:origin:)` makes a library song
///   of one.
/// - **Resolving a note** is `CatalogResolver`, the web's matcher, over this class's search.
/// - **The user's library** (playlists and their songs) needs the user's OK (`requestAccess()`). MusicKit is
///   the only way in; without it these throw `AppleMusicError.needsAccess`.
///
/// - **Saving a set** as a playlist in the user's library (`savePlaylist`, iPhone and iPad) is the one write,
///   and only when they ask for it from a set's Share menu.
///
/// Everything else reads; nothing writes to Starhop's library.
@MainActor @Observable
final class AppleMusic {
    enum Status: Sendable, Hashable {
        /// Not asked yet: `requestAccess()` shows the system's prompt.
        case notDetermined
        case authorized
        /// The user said no. Only Settings can change it.
        case denied
        /// A restriction on this device (Screen Time, a managed device).
        case restricted

        init(_ status: MusicAuthorization.Status) {
            switch status {
            case .notDetermined: self = .notDetermined
            case .authorized: self = .authorized
            case .denied: self = .denied
            case .restricted: self = .restricted
            @unknown default: self = .restricted
            }
        }
    }

    private(set) var status: Status
    /// How many songs each library playlist holds, by playlist ID, as they're counted. MusicKit doesn't say
    /// up front, so a count appears once `songCount(of:)` has read the playlist.
    private(set) var songCounts: [String: Int] = [:]

    @ObservationIgnored private let itunes: ITunesClient
    #if DEBUG
    /// `-StarhopSlowCatalog <ms>`: lookups for imports and the backfill ask this stand-in instead of Apple
    /// Music, so a big import can be tried against a slow, rate-limited catalog with no network.
    @ObservationIgnored private var debugCatalog: SlowCatalog?
    #endif
    @ObservationIgnored private var musicKitBackoffUntil: Date?
    @ObservationIgnored private var searchCache: [String: CachedSearch] = [:]
    @ObservationIgnored private var playlistTracks: [String: Task<[MusicKitCatalog.LibraryTrack], any Error>] = [:]

    private struct CachedSearch {
        let results: [CatalogCandidate]
        let date: Date
    }

    /// How long MusicKit results are kept in memory.
    private static let searchLifetime: TimeInterval = 600
    private static let searchCacheLimit = 200
    /// How long a MusicKit failure sends everything to iTunes.
    private static let musicKitBackoff: TimeInterval = 120

    /// `country` is the storefront the iTunes API reads from before MusicKit says the user's: the device's
    /// region.
    init(country: String? = nil) {
        #if DEBUG
        if let milliseconds = DebugFlags.string("StarhopSlowCatalog").flatMap(Int.init), milliseconds > 0 {
            debugCatalog = SlowCatalog(delay: .milliseconds(milliseconds))
        }
        #endif
        status = Status(MusicAuthorization.currentStatus)
        itunes = ITunesClient(country: (country ?? Locale.current.region?.identifier ?? "us").lowercased())
        if status == .authorized {
            Task { await refreshStorefront() }
        }
    }

    // MARK: - Access

    /// Reads the system's answer again, for when the app comes back from Settings.
    func refreshStatus() {
        let current = Status(MusicAuthorization.currentStatus)
        guard current != status else { return }
        status = current
        searchCache.removeAll()
        if current == .authorized { Task { await refreshStorefront() } }
    }

    /// Shows the system's Apple Music prompt (once; after an answer it only reports it) and updates `status`.
    func requestAccess() async {
        status = Status(await MusicAuthorization.request())
        searchCache.removeAll()
        if status == .authorized { await refreshStorefront() }
    }

    private func refreshStorefront() async {
        if let code = await MusicKitCatalog.storefront() { await itunes.setCountry(code) }
    }

    /// MusicKit is allowed and hasn't just failed.
    private var usesMusicKit: Bool {
        status == .authorized && (musicKitBackoffUntil.map { $0 <= Date() } ?? true)
    }

    /// Notes that MusicKit failed, sending requests to iTunes for a while; a cancelled request rethrows
    /// instead, since nobody is waiting for its answer.
    private func musicKitFailed(_ error: any Error) throws {
        if Self.isCancellation(error) { throw CancellationError() }
        musicKitBackoffUntil = Date().addingTimeInterval(Self.musicKitBackoff)
    }

    private static func isCancellation(_ error: (any Error)?) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    static let log = Logger(subsystem: "com.christoforakis.starhop", category: "catalog")

    // MARK: - Now playing

    #if os(iOS)
    /// The song Apple Music is playing right now, for Jot to offer as From (Nick hears it, opens Starhop and
    /// jots). Nil unless Starhop may read Apple Music and something is playing that the catalog has.
    func nowPlaying() async -> CatalogCandidate? {
        guard MusicAuthorization.currentStatus == .authorized else { return nil }
        let player = SystemMusicPlayer.shared
        guard player.state.playbackStatus == .playing,
              let item = player.queue.currentEntry?.item, case let .song(song) = item,
              let id = MusicKitCatalog.catalogID(of: song)
        else { return nil }
        // The catalog's own copy has the preview and art a library song may lack.
        if let full = await MusicKitCatalog.lookUp(ids: [id]).found.first { return full }
        return MusicKitCatalog.candidate(song, catalogID: id)
    }
    #endif

    // MARK: - Saving playlists

    /// Whether a set can be saved as a playlist in the person's Apple Music library: on iPhone and iPad
    /// (MusicKit can't create library playlists on the Mac, docs/research/platform-facts.md, 5, so the Mac
    /// leaves the action out rather than show one that can't work), and not once they've said no.
    var canSavePlaylists: Bool {
        #if os(iOS)
        status == .authorized || status == .notDetermined
        #else
        false
        #endif
    }

    /// Why a playlist couldn't be saved, in the ways the alert words.
    enum PlaylistSaveFailure: Error, Sendable, Hashable {
        /// Apple Music isn't allowed.
        case needsAccess
        /// The library can't take playlists: Sync Library is off (or no subscription).
        case librarySyncOff
        /// Apple Music refused, threw or didn't answer.
        case failed
    }

    #if os(iOS)
    /// Saves songs, by catalog ID in running order, as a new playlist in the person's Apple Music library,
    /// asking for access first if it hasn't been asked. Returns how many songs went in.
    func savePlaylist(name: String, description: String, catalogIDs: [String]) async -> Result<Int, PlaylistSaveFailure> {
        if status == .notDetermined { await requestAccess() }
        guard status == .authorized else { return .failure(.needsAccess) }
        if await MusicKitPlayback.hasCloudLibraryEnabled() == false { return .failure(.librarySyncOff) }
        do {
            let count = try await MusicKitCatalog.createPlaylist(
                name: name, description: description, author: String(localized: .appName), catalogIDs: catalogIDs
            )
            return .success(count)
        } catch MusicLibrary.Error.permissionDenied {
            return .failure(.needsAccess)
        } catch {
            return .failure(.failed)
        }
    }
    #endif

    // MARK: - Search

    /// Songs in the Apple Music catalog for free text, best first (what a search field sends). Empty text is
    /// no results. MusicKit when it's allowed, else (or when it fails) the iTunes Search API; this throws only
    /// when both fail, with the iTunes error.
    func search(_ term: String, limit: Int = 25) async throws -> [CatalogCandidate] {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        #if DEBUG
        // The demo store (store screenshots): nothing asks the catalog, so a made-up song never matches a real one.
        if DebugFlags.isDemoStore { return [] }
        #endif
        if usesMusicKit {
            let key = "\(trimmed.lowercased())\n\(limit)"
            if let cached = searchCache[key], Date().timeIntervalSince(cached.date) < Self.searchLifetime {
                return cached.results
            }
            do {
                let results = try await MusicKitCatalog.search(trimmed, limit: limit)
                if searchCache.count >= Self.searchCacheLimit { searchCache.removeAll() }
                searchCache[key] = CachedSearch(results: results, date: Date())
                return results
            } catch {
                try musicKitFailed(error)
            }
        }
        return try await itunes.search(trimmed, limit: limit)
    }

    // MARK: - Resolving notes

    /// Looks a line of notes up in the catalog: with an ISRC, that song; else the note's text, ranked by the
    /// web's matcher, with a look at the artist's own songs for a release the search hasn't indexed. Never
    /// throws: a lookup that couldn't be made is `didFail`.
    func resolve(_ reference: ParsedNotes.Reference, isrc: String? = nil, artistFallback: Bool = true) async -> CatalogResolution {
        await resolver.resolve(reference, isrc: isrc, artistFallback: artistFallback)
    }

    /// Resolves every note, three at a time, and reports each as it's done with its index in `references`.
    /// `isrcs` gives each reference's ISRC, by index, when it has one (a CSV row, a file's tag): that's
    /// looked up first. A lookup that takes over a minute is reported as failed; with `stopAfterFailures`, a
    /// service that fails that many in a row stops the batch (the notes never asked are left unreported);
    /// `artistFallback` false makes each note one request (see `CatalogResolver.resolve`).
    func resolve(
        _ references: [ParsedNotes.Reference],
        isrcs: [String?] = [],
        stopAfterFailures: Int? = nil,
        artistFallback: Bool = true,
        onUpdate: @escaping @MainActor (Int, CatalogResolution) -> Void
    ) async {
        await resolver.resolve(
            references, isrcs: isrcs, stopAfterFailures: stopAfterFailures, artistFallback: artistFallback
        ) { index, resolution in
            await onUpdate(index, resolution)
        }
    }

    /// The resolver over this catalog (or, in Debug builds with `-StarhopSlowCatalog`, a stand-in).
    private var resolver: CatalogResolver {
        #if DEBUG
        if let standIn = debugCatalog { return CatalogResolver(source: standIn) }
        #endif
        return CatalogResolver(source: Source(music: self))
    }

    /// The catalog backfill's way in (`CatalogBackfillQueue`): lookups by ID and the import's own matcher.
    struct BackfillSource: CatalogBackfillSource {
        let music: AppleMusic

        func lookUp(ids: [String]) async -> CatalogLookup {
            await music.lookUp(ids: ids)
        }

        /// A short pause before each, so a library's worth of searches is a steady trickle, never a burst.
        /// (Through the iTunes API the client's own throttle spaces them further.)
        func resolve(_ reference: ParsedNotes.Reference, isrc: String?, artistFallback: Bool) async -> CatalogResolution {
            try? await Task.sleep(for: .milliseconds(300))
            return await music.resolve(reference, isrc: isrc, artistFallback: artistFallback)
        }
    }

    /// What `CatalogResolver` asks. A struct the resolver can hold off the main actor; each answer comes from
    /// this class.
    private struct Source: CatalogSource {
        let music: AppleMusic

        func search(_ term: String, limit: Int) async throws -> [CatalogCandidate] {
            try await music.search(term, limit: limit)
        }

        func songs(isrc: String) async throws -> [CatalogCandidate] {
            try await music.songs(isrc: isrc)
        }

        func songs(byArtist phrase: String) async throws -> [CatalogCandidate] {
            try await music.songs(byArtist: phrase)
        }
    }

    private func songs(isrc: String) async throws -> [CatalogCandidate] {
        let code = SongID.normalizedISRC(isrc)
        guard !code.isEmpty else { return [] }
        #if DEBUG
        if DebugFlags.isDemoStore { return [] }
        #endif
        if usesMusicKit {
            do {
                return try await MusicKitCatalog.songs(isrc: code)
            } catch {
                try musicKitFailed(error)
            }
        }
        return try await itunes.songs(isrc: code)
    }

    /// An artist's songs, for the resolver's new-release fallback. Only the public index lags, so MusicKit,
    /// whose search is current, has no use for it.
    private func songs(byArtist phrase: String) async throws -> [CatalogCandidate] {
        #if DEBUG
        if DebugFlags.isDemoStore { return [] }
        #endif
        guard !usesMusicKit else { return [] }
        return try await itunes.songs(byArtist: phrase)
    }

    // MARK: - Links

    /// The songs a pasted music.apple.com link names: one song, an album's songs, or a catalog playlist's.
    /// Songs and albums work without Apple Music access (through the iTunes API); a playlist needs it.
    /// - Throws: `AppleMusicError.notAppleMusicLink` for any other URL, `.needsAccess` for a playlist link
    ///   with no access, and `.notFound` when Apple Music has nothing there.
    func candidates(fromLink url: URL) async throws -> [CatalogCandidate] {
        guard let link = AppleMusicLink(url) else { throw AppleMusicError.notAppleMusicLink }
        let found: [CatalogCandidate]
        switch link.kind {
        case .song:
            let lookup = await lookUp(ids: [link.id], storefront: link.storefront)
            try Task.checkCancellation()
            if lookup.found.isEmpty, let error = lookup.error { throw error }
            found = lookup.found
        case .album:
            found = try await albumSongs(id: link.id, storefront: link.storefront)
        case .playlist:
            guard usesMusicKit else { throw AppleMusicError.needsAccess }
            do {
                found = try await MusicKitCatalog.songs(inCatalogPlaylist: link.id)
            } catch {
                try musicKitFailed(error)
                throw error
            }
        }
        guard !found.isEmpty else { throw AppleMusicError.notFound }
        return found
    }

    /// Catalog songs by ID, MusicKit first, then the iTunes API for whatever it didn't return or couldn't
    /// answer. Never throws: every batch that answered is kept (`CatalogLookup`), and `failedIDs` are the ones
    /// neither could answer. IDs that aren't catalog IDs are never asked. Failures go to the log.
    func lookUp(ids: [String], storefront: String? = nil) async -> CatalogLookup {
        #if DEBUG
        if DebugFlags.isDemoStore { return CatalogLookup() }
        #endif
        var seen: Set<String> = []
        let asked = ids.filter { SongID.isCatalogID($0) && seen.insert($0).inserted }
        guard !asked.isEmpty else { return CatalogLookup() }
        var lookup = CatalogLookup()
        if usesMusicKit {
            lookup = await MusicKitCatalog.lookUp(ids: asked)
            if Self.isCancellation(lookup.error) { return lookup }
            if !lookup.failedIDs.isEmpty {
                let reason = lookup.error.map { String(describing: $0) } ?? "no answer"
                Self.log.error("MusicKit couldn't look up \(lookup.failedIDs.count) of \(asked.count) songs: \(reason, privacy: .public)")
                if lookup.didFail { musicKitBackoffUntil = Date().addingTimeInterval(Self.musicKitBackoff) }
            }
        }
        let missing = lookup.unanswered(of: asked)
        guard !missing.isEmpty, !Task.isCancelled else { return lookup }
        let more = await itunes.lookUp(ids: missing, storefront: storefront)
        if !more.failedIDs.isEmpty, !Self.isCancellation(more.error) {
            let reason = more.error.map { String(describing: $0) } ?? "no answer"
            Self.log.error("The iTunes lookup couldn't answer for \(more.failedIDs.count) of \(missing.count) songs: \(reason, privacy: .public)")
        }
        return CatalogLookup(found: lookup.found + more.found, failedIDs: more.failedIDs, error: more.error ?? lookup.error)
    }

    private func albumSongs(id: String, storefront: String?) async throws -> [CatalogCandidate] {
        if usesMusicKit {
            do {
                let songs = try await MusicKitCatalog.songs(inAlbum: id)
                if !songs.isEmpty { return songs }
            } catch {
                try musicKitFailed(error)
            }
        }
        return try await itunes.songs(inAlbum: id, storefront: storefront)
    }

    // MARK: - The user's playlists

    /// The user's library playlists, A to Z.
    /// - Throws: `AppleMusicError.needsAccess` before they've allowed Apple Music; otherwise MusicKit's own
    ///   error (the library can't be read in an unsigned build).
    func playlists() async throws -> [AppleMusicPlaylist] {
        guard status == .authorized else { throw AppleMusicError.needsAccess }
        playlistTracks.removeAll()
        return try await MusicKitCatalog.libraryPlaylists()
    }

    /// How many songs `playlist` holds, read once (it's the playlist's whole song list) and kept in
    /// `songCounts`. Nil when it couldn't be read.
    func songCount(of playlist: AppleMusicPlaylist) async -> Int? {
        if let known = songCounts[playlist.id] { return known }
        guard let tracks = try? await tracks(of: playlist) else { return nil }
        songCounts[playlist.id] = tracks.count
        return tracks.count
    }

    /// The songs of a library playlist, in its order, as catalog songs: each library song is swapped for its
    /// catalog version (preview, ISRC, artwork, link), as the web does. A song the catalog can't give keeps
    /// what the library says. A song with no catalog ID (a file the user uploaded) has an empty
    /// `appleMusicId`, and becomes a `local:` song. Repeats within the playlist are dropped.
    func songs(inPlaylist playlist: AppleMusicPlaylist) async throws -> [CatalogCandidate] {
        guard status == .authorized else { throw AppleMusicError.needsAccess }
        let tracks = try await tracks(of: playlist)
        songCounts[playlist.id] = tracks.count
        var ids: [String] = []
        var seenIDs: Set<String> = []
        for case let id? in tracks.map(\.catalogID) where seenIDs.insert(id).inserted {
            ids.append(id)
        }
        // Every batch the catalog answered counts; a song it couldn't give keeps what the library says, and
        // the catalog backfill (CatalogBackfillQueue) looks it up again after the import, by ID or by name.
        let lookup = await lookUp(ids: ids)
        try Task.checkCancellation()
        let catalog = Dictionary(lookup.found.map { ($0.appleMusicId, $0) }, uniquingKeysWith: { first, _ in first })
        Self.log.info("Playlist of \(tracks.count) songs: \(ids.count) with a catalog ID, \(catalog.count) found in the catalog, \(lookup.failedIDs.count) failed")
        var seen: Set<String> = []
        var songs: [CatalogCandidate] = []
        for track in tracks {
            let song = track.catalogID.flatMap { catalog[$0] } ?? track.fallback
            let key = song.appleMusicId.isEmpty
                ? "name:" + TextNormalizer.normalize(song.title) + "|" + TextNormalizer.normalize(song.artist)
                : "am:" + song.appleMusicId
            if seen.insert(key).inserted { songs.append(song) }
        }
        return songs
    }

    /// A playlist's library songs, read once however many ask (the count, then the songs).
    private func tracks(of playlist: AppleMusicPlaylist) async throws -> [MusicKitCatalog.LibraryTrack] {
        if let task = playlistTracks[playlist.id] { return try await task.value }
        let task = Task { try await MusicKitCatalog.libraryTracks(in: playlist) }
        playlistTracks[playlist.id] = task
        do {
            return try await task.value
        } catch {
            playlistTracks[playlist.id] = nil
            throw error
        }
    }
}
