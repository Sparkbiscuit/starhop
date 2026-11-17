import Foundation
import MusicKit

/// One of the user's playlists in their Apple Music library, as the import screen lists it. MusicKit doesn't
/// say how many songs a library playlist has; `AppleMusic.songCounts` fills that in as playlists are opened.
struct AppleMusicPlaylist: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    /// The cover, drawn with MusicKit's `ArtworkImage`: library artwork has no URL a web request can fetch.
    let artwork: Artwork?
    /// The MusicKit playlist, to read its songs.
    let item: MusicKit.Playlist

    init(_ playlist: MusicKit.Playlist) {
        id = playlist.id.rawValue
        name = playlist.name
        artwork = playlist.artwork
        item = playlist
    }
}

/// Why an Apple Music request couldn't be answered, in the few ways a screen words.
enum AppleMusicError: Error, Equatable, Sendable {
    /// The request needs the user's OK first: their library, or a catalog playlist.
    case needsAccess
    /// The text isn't a link to an Apple Music song, album or playlist.
    case notAppleMusicLink
    /// Apple Music has nothing at that link.
    case notFound
}
