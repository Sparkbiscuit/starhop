import Foundation

/// Which catalog songs a library already has: the "In library" mark on an import's rows, and the library
/// song a note's line already names.
///
/// A candidate is a library song when it has the same Apple Music ID, else the same ISRC, else the same
/// title and artist (loosely compared, as `TextNormalizer` does) with no ID on both sides that says they're
/// different recordings. That's the order, and the same rule, as the store's source import
/// (`SourceImporter`), so a song marked "In library" is one the import will merge rather than add again.
public struct LibraryMembership: Sendable {
    private var byAppleMusicID: [String: Song] = [:]
    private var byISRC: [String: Song] = [:]
    private var byName: [String: [Song]] = [:]

    /// `songs` should be the live ones; a deleted song isn't a member.
    public init(songs: [Song]) {
        for song in songs where !song.isDeleted {
            if let id = song.appleMusicId, !id.isEmpty, byAppleMusicID[id] == nil { byAppleMusicID[id] = song }
            if let isrc = song.isrc.map(SongID.normalizedISRC), !isrc.isEmpty, byISRC[isrc] == nil { byISRC[isrc] = song }
            if let key = Self.nameKey(title: song.title, artist: song.artist) { byName[key, default: []].append(song) }
        }
    }

    /// The library song `candidate` is, or nil.
    public func song(for candidate: CatalogCandidate) -> Song? {
        if !candidate.appleMusicId.isEmpty, let song = byAppleMusicID[candidate.appleMusicId] { return song }
        let isrc = candidate.isrc.map(SongID.normalizedISRC) ?? ""
        if !isrc.isEmpty, let song = byISRC[isrc] { return song }
        guard let key = Self.nameKey(title: candidate.title, artist: candidate.artist) else { return nil }
        return byName[key]?.first { Self.isCompatible($0, candidate) }
    }

    public func contains(_ candidate: CatalogCandidate) -> Bool {
        song(for: candidate) != nil
    }

    private static func nameKey(title: String, artist: String) -> String? {
        let title = MatchText.normalize(title)
        guard !title.isEmpty else { return nil }
        return title + "\u{1F}" + MatchText.normalize(artist)
    }

    /// False when an ID both sides have differs: two catalog songs, or two recordings.
    private static func isCompatible(_ song: Song, _ candidate: CatalogCandidate) -> Bool {
        func differs(_ a: String?, _ b: String?) -> Bool {
            guard let a, let b, !a.isEmpty, !b.isEmpty else { return false }
            return a != b
        }
        return !differs(song.appleMusicId, candidate.appleMusicId)
            && !differs(song.isrc.map(SongID.normalizedISRC), candidate.isrc.map(SongID.normalizedISRC))
    }
}
