import Foundation
import StarhopCore

extension Song {
    /// Title and artists as cards and rows show them, with a featured credit moved to the artist line.
    /// Remembered per title and artist (`DisplayTitle.cached`), and filled off the main actor as the library
    /// reads its songs.
    var display: DisplayTitle.Parts {
        DisplayTitle.cached(self)
    }

    /// The song on Apple Music: the stored link, or one built from the catalog ID.
    var appleMusicURL: URL? {
        if let url, let link = URL(string: url) { return link }
        guard let appleMusicId, !appleMusicId.isEmpty else { return nil }
        return URL(string: "https://music.apple.com/song/\(appleMusicId)")
    }

    /// True when the song has a preview to stream. Without one, preview buttons are disabled.
    var hasPreview: Bool {
        previewURL.flatMap(URL.init(string:)) != nil
    }
}
