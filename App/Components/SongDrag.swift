import CoreTransferable
import Foundation

/// A song picked up from the Library to drop on a set: on a set in the sidebar it goes on the end, and on a
/// set's page it goes where it's let go (docs/design/navigation.md, Drag and drop). It travels as the song's
/// own link, starhop://song?id=…, as plain text, so dropped in Notes or Messages it is a link that opens the
/// song, and it never looks like a file to the window's drop-to-import (that one takes file URLs).
struct SongDrag: Transferable, Sendable, Hashable {
    let songID: String

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: \.link) { text in
            guard let songID = SongDrag.songID(in: text) else { throw SongDragError.notASong }
            return SongDrag(songID: songID)
        }
    }

    var link: String { StarhopLink.song(songID).url.absoluteString }

    static func songID(in text: String) -> String? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              case let .song(id) = StarhopLink(url: url) else { return nil }
        return id
    }
}

private enum SongDragError: Error {
    case notASong
}
