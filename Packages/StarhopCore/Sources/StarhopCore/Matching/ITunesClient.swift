import Foundation

/// Asks the public iTunes Search API for songs, politely: the web's `itunes.ts` queue and cache.
///
/// - Requests go through a `RequestThrottle` (a burst of 12, then one every 3.1 seconds).
/// - Answers are kept in memory by URL, so the same search twice is one request, and two searches for the
///   same thing at once share it. A failed request isn't kept.
/// - A 403 or 429 means the service is busy: every request waits (20 seconds, then 40, 60 and 80) and the
///   request is tried again, four times in all, then `Failure.busy`. An answer that isn't JSON (the service
///   sometimes sends a web page when it's overloaded) waits 30 seconds and tries again the same way.
public actor ITunesClient: CatalogSource {
    public enum Failure: Error, Equatable, Sendable {
        /// The service stayed busy through every try.
        case busy
        /// Any other status that isn't a success.
        case status(Int)
    }

    /// Sends a request. The default is `URLSession.shared`; tests send their own answers.
    public typealias Fetch = @Sendable (URL) async throws -> (Data, HTTPURLResponse)

    /// The storefront the catalog is read from, as the two letters of a country ("us", "de").
    public private(set) var country: String

    private let fetch: Fetch
    private let throttle: RequestThrottle
    private let cooldownStep: Duration
    private let badAnswerCooldown: Duration
    private let cacheLimit: Int
    private var cache: [URL: Task<Data, any Error>] = [:]
    private var cacheOrder: [URL] = []

    /// How many tries one request gets when the service is busy: the first and three more.
    static let tries = 4
    /// IDs per lookup request.
    static let lookupBatch = 150

    public init(
        country: String = "us",
        throttle: RequestThrottle = RequestThrottle(),
        cooldownStep: Duration = .seconds(20),
        badAnswerCooldown: Duration = .seconds(30),
        cacheLimit: Int = 300,
        fetch: Fetch? = nil
    ) {
        self.country = country
        self.throttle = throttle
        self.cooldownStep = cooldownStep
        self.badAnswerCooldown = badAnswerCooldown
        self.cacheLimit = max(1, cacheLimit)
        self.fetch = fetch ?? Self.sessionFetch
    }

    public func setCountry(_ code: String) {
        let trimmed = code.trimmingCharacters(in: .whitespaces).lowercased()
        if trimmed.count == 2 { country = trimmed }
    }

    // MARK: - CatalogSource

    public func search(_ term: String, limit: Int = 25) async throws -> [CatalogCandidate] {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = ITunesAPI.searchURL(term: trimmed, limit: limit, country: country) else { return [] }
        return try ITunesAPI.searchResults(in: await data(for: url))
    }

    public func songs(isrc: String) async throws -> [CatalogCandidate] {
        let code = SongID.normalizedISRC(isrc)
        guard !code.isEmpty, let url = ITunesAPI.lookupURL(isrc: code, country: country) else { return [] }
        return try ITunesAPI.lookupResults(in: await data(for: url))
    }

    public func songs(byArtist phrase: String) async throws -> [CatalogCandidate] {
        guard let search = ITunesAPI.artistSearchURL(phrase: phrase, country: country),
              let artistID = try ITunesAPI.artistID(in: await data(for: search), matching: phrase),
              let songs = ITunesAPI.artistSongsURL(artistID: artistID, country: country)
        else { return [] }
        return try ITunesAPI.lookupResults(in: await data(for: songs))
    }

    // MARK: - More than the resolver asks

    /// Songs by catalog ID, in the order the service answers (not the order asked), 150 to a request. A
    /// `storefront` (a link's, say) asks that country's catalog instead of the client's.
    public func songs(ids: [String], storefront: String? = nil) async throws -> [CatalogCandidate] {
        var found: [CatalogCandidate] = []
        for start in stride(from: 0, to: ids.count, by: Self.lookupBatch) {
            let batch = Array(ids[start..<min(start + Self.lookupBatch, ids.count)])
            guard let url = ITunesAPI.lookupURL(ids: batch, country: storefront ?? country) else { continue }
            found += try ITunesAPI.lookupResults(in: await data(for: url))
        }
        return found
    }

    /// An album's songs. A `storefront` asks that country's catalog instead of the client's.
    public func songs(inAlbum albumID: String, storefront: String? = nil) async throws -> [CatalogCandidate] {
        guard let url = ITunesAPI.albumSongsURL(albumID: albumID, country: storefront ?? country) else { return [] }
        return try ITunesAPI.lookupResults(in: await data(for: url))
    }

    // MARK: - Requests

    private func data(for url: URL) async throws -> Data {
        if let existing = cache[url] { return try await existing.value }
        let task = Task { try await self.load(url) }
        remember(task, for: url)
        do {
            return try await task.value
        } catch {
            forget(url)
            throw error
        }
    }

    private func load(_ url: URL) async throws -> Data {
        var attempt = 0
        while true {
            try await throttle.acquire()
            let (data, response) = try await fetch(url)
            switch response.statusCode {
            case 403, 429:
                await throttle.cooldown(cooldownStep * (attempt + 1))
            case 200..<300:
                if (try? JSONSerialization.jsonObject(with: data)) != nil { return data }
                await throttle.cooldown(badAnswerCooldown)
            default:
                throw Failure.status(response.statusCode)
            }
            attempt += 1
            if attempt >= Self.tries { throw Failure.busy }
        }
    }

    private func remember(_ task: Task<Data, any Error>, for url: URL) {
        cache[url] = task
        cacheOrder.append(url)
        while cacheOrder.count > cacheLimit {
            cache[cacheOrder.removeFirst()] = nil
        }
    }

    private func forget(_ url: URL) {
        cache[url] = nil
        cacheOrder.removeAll { $0 == url }
    }

    private static let sessionFetch: Fetch = { url in
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}
