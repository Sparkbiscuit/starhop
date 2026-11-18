import Foundation
import StarhopCore

/// The catalog a heard song is looked up in: `AppleMusic` in the app, a fake in tests.
public protocol HeardSongCatalog: Sendable {
    /// The catalog's song with this ID; nil when it isn't there or Apple Music couldn't be asked.
    func song(appleMusicID: String) async -> CatalogCandidate?
    /// A song looked up the way imports look one up (`CatalogResolver`): its ISRC first, then its title and
    /// artist.
    func resolve(_ reference: ParsedNotes.Reference, isrc: String?) async -> CatalogResolution
}

/// A heard song as Jot holds it: the library's song when he has it, else a new one to add on Save.
public struct HeardSong: Sendable, Hashable {
    public var song: Song
    /// True when `song` is the library's own (its ID is the library's).
    public var isInLibrary: Bool
    /// The song's page in Apple Music, for the link every match on Apple Music must show (DPLA 3.3.6(E)).
    /// Nil when it isn't on Apple Music.
    public var appleMusicURL: URL?

    public init(song: Song, isInLibrary: Bool, appleMusicURL: URL?) {
        self.song = song
        self.isInLibrary = isInLibrary
        self.appleMusicURL = appleMusicURL
    }
}

/// Turns what Shazam named into Starhop's song (docs/design/listen.md, Matched), in the order a source import
/// matches songs (`SourceImporter`): the library's song by Apple Music ID, then by ISRC, then by title and
/// artist (`NoteMatching`'s sure match). Otherwise the catalog's song, by ID, or by ISRC then title and
/// artist as imports resolve a note; it joins the library on Save. A song the catalog can't give keeps
/// Shazam's own words, under an `isrc:` ID when there's an ISRC.
public enum HeardSongResolver {
    /// The library's song for a match, without asking the catalog.
    public static func librarySong(for match: HeardMatch, in songs: [Song]) -> Song? {
        let live = songs.filter { !$0.isDeleted }
        if let id = match.appleMusicID, let song = live.first(where: { $0.appleMusicId == id }) {
            return song
        }
        if let isrc = match.isrc.map(SongID.normalizedISRC), !isrc.isEmpty,
           let song = live.first(where: { $0.isrc.map(SongID.normalizedISRC) == isrc }) {
            return song
        }
        let title = match.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        return NoteMatching(librarySongs: live).libraryMatch(for: reference(for: match)).song
    }

    /// The song for a match: the library's, else the catalog's, else Shazam's own words.
    public static func resolve(
        _ match: HeardMatch, library songs: [Song], catalog: some HeardSongCatalog, at date: Date = Date()
    ) async -> HeardSong {
        if let song = librarySong(for: match, in: songs) {
            return HeardSong(song: song, isInLibrary: true, appleMusicURL: link(for: song, match: match))
        }
        let origin = SongOrigin(kind: .search, raw: reference(for: match).raw)
        var candidate: CatalogCandidate?
        if let id = match.appleMusicID {
            candidate = await catalog.song(appleMusicID: id) ?? shazamCandidate(match, appleMusicID: id)
        } else {
            let resolution = await catalog.resolve(reference(for: match), isrc: match.isrc)
            // Shazam names one record: a search that had to guess may have found another.
            if let choice = resolution.choice, resolution.confidence == .exact { candidate = choice }
        }
        if var candidate {
            if candidate.isrc == nil { candidate.isrc = match.isrc }
            let song = Song(candidate: candidate, origin: origin, at: date)
            // The catalog's ID or ISRC can find a library song Shazam's own didn't.
            let have = songs.first { have in
                guard !have.isDeleted else { return false }
                if let id = song.appleMusicId, have.appleMusicId == id { return true }
                if let isrc = song.isrc, have.isrc.map(SongID.normalizedISRC) == isrc { return true }
                return false
            }
            if let have {
                return HeardSong(song: have, isInLibrary: true, appleMusicURL: link(for: have, match: match))
            }
            return HeardSong(song: song, isInLibrary: false, appleMusicURL: link(for: song, match: match))
        }
        let isrc = match.isrc.map(SongID.normalizedISRC).flatMap { $0.isEmpty ? nil : $0 }
        let song = Song(
            id: SongID.preferred(appleMusicId: nil, isrc: isrc, fileFingerprint: nil),
            title: match.title, artist: match.artist, isrc: isrc,
            artworkURL: match.artworkURL?.absoluteString,
            origin: SongOrigin(kind: .manual, raw: origin.raw), addedAt: date
        )
        return HeardSong(song: song, isInLibrary: false, appleMusicURL: nil)
    }

    /// The Apple Music link for a song: its own when it's on Apple Music, else the one Shazam gave with an
    /// Apple Music ID. Nil when neither says it's on Apple Music.
    static func link(for song: Song, match: HeardMatch) -> URL? {
        if song.appleMusicId != nil, let url = song.url.flatMap(URL.init(string:)) { return url }
        if song.appleMusicId != nil || match.appleMusicID != nil { return match.appleMusicURL }
        return nil
    }

    /// A catalog song made of Shazam's own fields, for when the catalog can't be asked.
    static func shazamCandidate(_ match: HeardMatch, appleMusicID: String) -> CatalogCandidate {
        CatalogCandidate(
            appleMusicId: appleMusicID, title: match.title, artist: match.artist,
            artworkURL: match.artworkURL?.absoluteString, url: match.appleMusicURL?.absoluteString, isrc: match.isrc
        )
    }

    /// The search a match makes: "Title Artist", with the two as hints, as a CSV row's is.
    static func reference(for match: HeardMatch) -> ParsedNotes.Reference {
        let title = match.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = match.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        return ParsedNotes.Reference(
            id: "shazam", raw: artist.isEmpty ? title : "\(title) - \(artist)",
            query: artist.isEmpty ? title : "\(title) \(artist)", titleHint: title,
            artistHint: artist.isEmpty ? nil : artist, note: 0, line: 0
        )
    }
}
