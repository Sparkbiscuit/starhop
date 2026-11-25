import Foundation

/// How cards and rows show a song's names (docs/design/m0-screens.md, DisplayTitle): a featured artist
/// credited in the title moves to the artist line, so "Wasted (feat. Matthew Koma)" by "Tiësto" shows as
/// "Wasted" by "Tiësto, Matthew Koma". Display only: the stored title never changes, and the Song page
/// header keeps it.
///
/// It moves a credit in round or square brackets that starts with "feat.", "ft." or "featuring" (any case),
/// or with a lowercase "with", Apple Music's spelling for a credit. A capitalised "(With Me)" is part of the
/// title, so it stays. Anything else is left alone.
public enum DisplayTitle {
    public struct Parts: Sendable, Hashable {
        public let title: String
        public let artists: String

        public init(title: String, artists: String) {
            self.title = title
            self.artists = artists
        }
    }

    public static func split(_ song: Song) -> Parts {
        split(title: song.title, artist: song.artist)
    }

    public static func split(title: String, artist: String) -> Parts {
        // A credit is in brackets: most titles have none, and skip the pattern.
        guard title.utf8.contains(where: { $0 == UInt8(ascii: "(") || $0 == UInt8(ascii: "[") }) else {
            return Parts(title: title, artists: artist)
        }
        var remaining = title
        var credits: [String] = []
        while let match = firstCredit(in: remaining) {
            credits.append(match.names)
            remaining.removeSubrange(match.range)
        }
        guard !credits.isEmpty else { return Parts(title: title, artists: artist) }

        let cleanTitle = remaining
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
        // A title that was only a credit keeps its stored text rather than going blank.
        guard !cleanTitle.isEmpty else { return Parts(title: title, artists: artist) }

        var artists = artist
        for names in credits where !artist.localizedCaseInsensitiveContains(names) {
            artists = artists.isEmpty ? names : artists + ", " + names
        }
        return Parts(title: cleanTitle, artists: artists)
    }

    private struct Credit {
        let range: Range<String.Index>
        let names: String
    }

    /// Round or square brackets around a credit word and at least one name.
    nonisolated(unsafe) private static let creditPattern =
        /[\(\[]\s*(?:(?i:feat\.|ft\.|featuring)|with)\s+([^\)\]]+?)\s*[\)\]]/

    private static func firstCredit(in title: String) -> Credit? {
        guard let match = title.firstMatch(of: creditPattern) else { return nil }
        // Take the space before the bracket too, so "Wasted (feat. X)" leaves "Wasted", not "Wasted ".
        var lower = match.range.lowerBound
        if lower > title.startIndex, title[title.index(before: lower)] == " " {
            lower = title.index(before: lower)
        }
        return Credit(range: lower..<match.range.upperBound, names: String(match.output.1))
    }
}
