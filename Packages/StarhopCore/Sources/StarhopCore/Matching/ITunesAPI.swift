import Foundation

/// A catalog artwork URL as a template: Apple's artwork URLs end in a size like `100x100bb.jpg`, and the app
/// asks for the size it draws (`ArtworkLoader` fills `{w}` and `{h}`).
public enum ArtworkTemplate {
    /// `url` with its trailing size, such as `/100x100bb.jpg`, made `/{w}x{h}bb.jpg`. A URL with no size in it
    /// comes back as it is.
    public static func make(from url: String) -> String {
        url.replacing(/\/\d+x\d+(bb)?\.(jpg|png|webp)$/, with: "/{w}x{h}bb.jpg")
    }
}

/// The public iTunes Search API (`web/src/lib/itunes.ts`): no sign-in, about 20 requests a minute. It's how
/// Starhop searches the Apple Music catalog before the user has allowed Apple Music, and whenever MusicKit
/// can't. This holds the requests it takes and what its answers become; `ITunesClient` sends them.
public enum ITunesAPI {
    // MARK: - Requests

    public static func searchURL(term: String, limit: Int = 25, country: String = "us") -> URL? {
        url("search", [("term", term), ("entity", "song"), ("limit", String(limit)), ("country", country)])
    }

    /// Songs by catalog ID, in one request (the API takes up to 200 IDs; `ITunesClient` sends 150).
    public static func lookupURL(ids: [String], country: String = "us") -> URL? {
        url("lookup", [("id", ids.joined(separator: ",")), ("country", country), ("entity", "song")])
    }

    /// The catalog songs with an ISRC. The API documents lookups by ID, UPC and others; ISRC works, and a
    /// request it doesn't answer is simply no result.
    public static func lookupURL(isrc: String, country: String = "us") -> URL? {
        url("lookup", [("isrc", isrc), ("country", country), ("entity", "song")])
    }

    /// Artists named like `phrase`, the first step of an artist's songs.
    public static func artistSearchURL(phrase: String, country: String = "us") -> URL? {
        url("search", [("term", phrase), ("entity", "musicArtist"), ("limit", "3"), ("country", country)])
    }

    /// An artist's songs, newest first (the lookup, unlike the search, includes new releases).
    public static func artistSongsURL(artistID: String, country: String = "us") -> URL? {
        url("lookup", [("id", artistID), ("entity", "song"), ("limit", "200"), ("sort", "recent"), ("country", country)])
    }

    /// An album's songs.
    public static func albumSongsURL(albumID: String, country: String = "us") -> URL? {
        url("lookup", [("id", albumID), ("entity", "song"), ("country", country), ("limit", "200")])
    }

    private static func url(_ endpoint: String, _ items: [(String, String)]) -> URL? {
        let query = items.map { name, value in "\(escaped(name))=\(escaped(value))" }.joined(separator: "&")
        return URL(string: "https://itunes.apple.com/\(endpoint)?\(query)")
    }

    /// Everything but letters, digits and `-._~` is escaped, so a title with "&", "+" or "#" in it arrives whole.
    private static func escaped(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? text
    }

    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    // MARK: - Answers

    /// One row of an answer. A row that isn't a song (an album or artist row) or won't read is skipped,
    /// never an error.
    struct Entry: Decodable {
        var wrapperType: String?
        var kind: String?
        var trackId: Int?
        var trackName: String?
        var artistName: String?
        var artistId: Int?
        var collectionName: String?
        var artworkUrl100: String?
        var trackTimeMillis: Int?
        var previewUrl: String?
        var trackViewUrl: String?
        var primaryGenreName: String?
        var releaseDate: String?
        var trackExplicitness: String?

        /// The song, when the row has its ID, name and artist.
        var candidate: CatalogCandidate? {
            guard let trackId, let trackName, let artistName else { return nil }
            let genre = primaryGenreName.flatMap { $0.isEmpty ? nil : $0 }
            return CatalogCandidate(
                appleMusicId: String(trackId),
                title: trackName,
                artist: artistName,
                album: collectionName,
                artworkURL: artworkUrl100.map(ArtworkTemplate.make(from:)),
                durationMs: trackTimeMillis,
                previewURL: previewUrl,
                url: trackViewUrl.map(ITunesAPI.withoutTrackingParameter),
                genres: genre.map { [$0] } ?? [],
                releaseDate: WebDateText.date(releaseDate),
                explicit: trackExplicitness == "explicit"
            )
        }
    }

    private struct Response: Decodable {
        var results: [Lossy]?

        struct Lossy: Decodable {
            let entry: Entry?

            init(from decoder: any Decoder) throws {
                entry = try? Entry(from: decoder)
            }
        }
    }

    private static func entries(in data: Data) throws -> [Entry] {
        try JSONDecoder().decode(Response.self, from: data).results?.compactMap(\.entry) ?? []
    }

    /// The songs of a search: tracks of kind `song`.
    public static func searchResults(in data: Data) throws -> [CatalogCandidate] {
        try entries(in: data).filter { $0.wrapperType == "track" && $0.kind == "song" }.compactMap(\.candidate)
    }

    /// The songs of a lookup (by ID, ISRC, artist or album): every track in it.
    public static func lookupResults(in data: Data) throws -> [CatalogCandidate] {
        try entries(in: data).filter { $0.wrapperType == "track" }.compactMap(\.candidate)
    }

    /// The artist an artist search found for `phrase`: one whose name is the phrase, else (for a phrase of
    /// five or more letters) the first whose name starts with it. Compared as lowercase ASCII letters and
    /// digits. The web takes whichever of the two comes first; an exact name wins here.
    public static func artistID(in data: Data, matching phrase: String) throws -> String? {
        let wanted = comparable(phrase)
        guard !wanted.isEmpty else { return nil }
        let artists = try entries(in: data).compactMap { entry -> (id: Int, name: String)? in
            guard let id = entry.artistId, let name = entry.artistName else { return nil }
            return (id, comparable(name))
        }
        if let exact = artists.first(where: { $0.name == wanted }) { return String(exact.id) }
        guard wanted.count >= 5 else { return nil }
        return artists.first { $0.name.hasPrefix(wanted) }.map { String($0.id) }
    }

    private static func comparable(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.decomposedStringWithCompatibilityMapping.unicodeScalars {
            if (0x0300...0x036F).contains(scalar.value) { continue }
            for lowered in scalar.properties.lowercaseMapping.unicodeScalars where lowered.isASCII {
                if ("a"..."z").contains(lowered) || ("0"..."9").contains(lowered) { out.append(lowered) }
            }
        }
        return String(out)
    }

    /// A song link without the `uo=4` the store adds to tell where the click came from.
    static func withoutTrackingParameter(_ link: String) -> String {
        guard let mark = link.firstIndex(of: "?") else { return link }
        let base = link[..<mark]
        let kept = link[link.index(after: mark)...]
            .split(separator: "&", omittingEmptySubsequences: true)
            .filter { !$0.hasPrefix("uo=") }
        return kept.isEmpty ? String(base) : base + "?" + kept.joined(separator: "&")
    }
}
