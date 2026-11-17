import Foundation

/// A link to Apple Music that Starhop can read songs from: a song, an album or a playlist on
/// music.apple.com (the web's `parseAppleMusicUrl`). An album link with `?i=` after it is that one song.
public struct AppleMusicLink: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        case playlist
        case album
        case song
    }

    public var kind: Kind
    /// The catalog ID: digits for a song or album, like "pl.u-…" for a playlist.
    public var id: String
    /// The two-letter storefront in the path ("us"), when it has one.
    public var storefront: String?

    public init(kind: Kind, id: String, storefront: String? = nil) {
        self.kind = kind
        self.id = id
        self.storefront = storefront
    }

    /// Reads pasted text. Nil for anything that isn't an Apple Music song, album or playlist link. A link
    /// pasted without "https://" still reads.
    public init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let components = URLComponents(string: candidate), let host = components.host?.lowercased(),
              Self.isAppleMusicHost(host)
        else { return nil }
        let parts = components.path.split(separator: "/").map(String.init)
        guard let marker = parts.firstIndex(where: { Kind(rawValue: $0) != nil }),
              let kind = Kind(rawValue: parts[marker]),
              let tail = parts.last, marker < parts.count - 1
        else { return nil }
        // The old iTunes links write an ID as "id1445881918".
        let last = tail.hasPrefix("id") && Self.isDigits(String(tail.dropFirst(2))) ? String(tail.dropFirst(2)) : tail
        let storefront = parts.first.flatMap { $0.count == 2 ? $0.lowercased() : nil }
        let songID = components.queryItems?.first { $0.name == "i" }?.value.flatMap { $0.isEmpty ? nil : $0 }
        if kind == .album, let songID, Self.isDigits(songID) {
            self.init(kind: .song, id: songID, storefront: storefront)
            return
        }
        // Songs and albums have numeric IDs; a trailing name with no ID isn't a link to anything.
        if kind != .playlist, !Self.isDigits(last) { return nil }
        self.init(kind: kind, id: last, storefront: storefront)
    }

    public init?(_ url: URL) {
        self.init(url.absoluteString)
    }

    private static func isAppleMusicHost(_ host: String) -> Bool {
        ["music.apple.com", "itunes.apple.com"].contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func isDigits(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
