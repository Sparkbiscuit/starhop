import Foundation

/// Song IDs (docs/spec/data-model.md, "Song IDs").
///
/// A song's ID is stable and is its CloudKit record name. It's chosen in this order, so two devices that
/// add the same song converge on one record:
/// 1. `am:<Apple Music catalog ID>` when the song is in the catalog
/// 2. `isrc:<ISRC>` when there's an ISRC but no catalog match
/// 3. `file:<fingerprint>` for a local file with neither
/// 4. `local:<UUID>` for placeholders and songs typed in by hand
///
/// When a song gains a better ID it's re-keyed (the web's `replaceTrack`); `isUpgrade(from:to:)` says when.
public enum SongID {
    public enum Scheme: String, Sendable, Hashable, CaseIterable {
        case appleMusic = "am"
        case isrc
        case file
        case local

        /// The text before the value, colon included.
        public var prefix: String {
            rawValue + ":"
        }

        /// 0 is the most preferred.
        public var rank: Int {
            switch self {
            case .appleMusic: 0
            case .isrc: 1
            case .file: 2
            case .local: 3
            }
        }
    }

    /// How much of each end of a file the fingerprint reads: the first and last 256 KB.
    public static let fingerprintSampleByteCount = 256 * 1024

    public static func appleMusic(_ catalogID: String) -> String {
        Scheme.appleMusic.prefix + catalogID
    }

    /// The ISRC is normalized first (`normalizedISRC`), so "US-RC1-76-07839" and "usrc17607839" meet.
    public static func isrc(_ isrc: String) -> String {
        Scheme.isrc.prefix + normalizedISRC(isrc)
    }

    public static func file(fingerprint: String) -> String {
        Scheme.file.prefix + fingerprint
    }

    /// A new placeholder ID. The UUID is written in lowercase.
    public static func local(_ uuid: UUID = UUID()) -> String {
        Scheme.local.prefix + uuid.uuidString.lowercased()
    }

    /// The best ID for what's known about a song, in the order above. Empty strings count as missing.
    public static func preferred(appleMusicId: String?, isrc: String?, fileFingerprint: String?) -> String {
        if let catalogID = appleMusicId.nonEmpty {
            return appleMusic(catalogID)
        }
        if let code = isrc.map(normalizedISRC).nonEmpty {
            return Self.isrc(code)
        }
        if let fingerprint = fileFingerprint.nonEmpty {
            return file(fingerprint: fingerprint)
        }
        return local()
    }

    /// The scheme of an ID, or nil for text that isn't a song ID.
    public static func scheme(of id: String) -> Scheme? {
        Scheme.allCases.first { scheme in
            id.hasPrefix(scheme.prefix) && id.count > scheme.prefix.count
        }
    }

    /// The part after the scheme's prefix, such as the catalog ID of an `am:` ID.
    public static func value(of id: String) -> String? {
        guard let scheme = scheme(of: id) else { return nil }
        return String(id.dropFirst(scheme.prefix.count))
    }

    /// True when moving a song from `old` to `new` is a step up the order, such as a placeholder that
    /// got matched or a file song found on Apple Music.
    public static func isUpgrade(from old: String, to new: String) -> Bool {
        guard let newScheme = scheme(of: new) else { return false }
        guard let oldScheme = scheme(of: old) else { return true }
        return newScheme.rank < oldScheme.rank
    }

    /// ISRCs are twelve letters and digits, often written with hyphens or spaces and in either case.
    /// This keeps the letters and digits and uppercases them.
    public static func normalizedISRC(_ isrc: String) -> String {
        String(String.UnicodeScalarView(isrc.uppercased().unicodeScalars.filter { scalar in
            scalar.isASCII && (("A"..."Z").contains(scalar) || ("0"..."9").contains(scalar))
        }))
    }

    /// A local file's fingerprint: its size in bytes, a hyphen, then the first 16 hex characters of SHA-256
    /// over its first and last 256 KB (`head` then `tail`; for a file under 512 KB, pass the whole file as
    /// `head` and nothing as `tail`). Reading the file is the caller's job, in StarhopSources.
    public static func fileFingerprint(byteCount: Int, head: some Sequence<UInt8>, tail: some Sequence<UInt8>) -> String {
        "\(byteCount)-" + SHA256.hexDigest(Array(head) + Array(tail)).prefix(16)
    }
}

private extension Optional where Wrapped == String {
    /// The string, or nil when it's nil or empty.
    var nonEmpty: String? {
        switch self {
        case let .some(text) where !text.isEmpty: text
        default: nil
        }
    }
}
