import Foundation

/// Which catalog songs a library already has: the "In library" mark on an import's rows, and the library
/// song a note's line already names.
///
/// A candidate is a library song when it has the same Apple Music ID, else the same ISRC, else the same
/// title and artist (loosely compared: `nameKey(_:)`) with no ID on both sides that says they're different
/// recordings, when exactly one library song is that. Two songs with one name are no guess, and neither is
/// the candidate. That's the order, the same rule and the same name key as the store's source import
/// (`SourceImporter`, `LibrarySongIndex`), so a song marked "In library" is one the import will merge rather
/// than add again, and one that isn't is one it will add. Songs sharing an ID resolve to the smallest ID, as
/// the import's do.
public struct LibraryMembership: Sendable {
    private var byAppleMusicID: [String: Song] = [:]
    private var byISRC: [String: Song] = [:]
    private var byName: [String: [Song]] = [:]

    /// `songs` should be the live ones; a deleted song isn't a member.
    public init(songs: [Song]) {
        // By ID, ties in the order given (a stable sort's): the positions are sorted rather than the songs,
        // since moving 5,000 songs, each a big value, was most of the time Jot's matcher took to build.
        let byID = songs.indices.sorted { a, b in
            songs[a].id != songs[b].id ? songs[a].id < songs[b].id : a < b
        }
        for song in byID.lazy.map({ songs[$0] }) where !song.isDeleted {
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
        let compatible = (byName[key] ?? []).filter { Self.isCompatible($0, candidate) }
        return compatible.count == 1 ? compatible[0] : nil
    }

    public func contains(_ candidate: CatalogCandidate) -> Bool {
        song(for: candidate) != nil
    }

    /// The loose key two titles or two artists meet on: `TextNormalizer.normalize` ("Tiësto" and "TIESTO",
    /// punctuation dropped), or, for text in a script that would drop letters (Japanese, Cyrillic, Greek…),
    /// the same with its letters kept (`MatchText.normalize`), so two names in another script never both
    /// become "" and meet. Empty when the text has no letters or digits. The store's source import uses it
    /// too, so the two always agree.
    public static func nameKey(_ text: String) -> String {
        MatchText.normalize(text)
    }

    private static func nameKey(title: String, artist: String) -> String? {
        let title = nameKey(title)
        guard !title.isEmpty else { return nil }
        return title + "\u{1F}" + nameKey(artist)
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
