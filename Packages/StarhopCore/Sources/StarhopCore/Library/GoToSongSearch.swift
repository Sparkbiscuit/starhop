import Foundation

/// Go to Song's results for a query, best first (docs/design/m0-screens.md, Map, Go to Song). Return picks
/// the first, so the song whose name you typed has to be there.
///
/// A query that reads as a key ("8A", "Am") puts that key's songs first, and a number every song within 3
/// BPM of it, nearest first. Then the songs whose names hold the query, ignoring case and accents
/// (`LibraryQuery.fold`), in tiers by where it's found:
///
/// 1. the title, exactly ("Spring");
/// 2. the start of the title ("Spring" for "spr");
/// 3. the start of a word in the title ("Pretty Fly" for "fly");
/// 4. anywhere in the title;
/// 5. the start of a word in the artists ("Tiësto" for "ties");
/// 6. anywhere in the artists ("The Offspring" for "spring");
/// 7. anywhere in the stored title or artist, the way it matched before tiers (a featured credit's
///    brackets, say).
///
/// The title and artists are the ones the cards show (`DisplayTitle`), so "Matthew Koma" in "Wasted (feat.
/// Matthew Koma)" counts as an artist. Inside a tier songs keep the order they're given in. An empty query
/// matches nothing (the sheet shows Recent instead).
public enum GoToSongSearch {
    public static func results(_ songs: [Song], query: String) -> [Song] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        var first: [Song] = []
        if q.count >= 2, let key = Camelot.parseKey(q) {
            first = songs.filter { $0.effectiveKey == key }
        } else if let bpm = Double(q.replacingOccurrences(of: ",", with: ".")), bpm > 0 {
            first = songs.filter { song in song.effectiveBPM.map { abs($0 - bpm) <= LibraryQuery.bpmTolerance } ?? false }
                .sorted { abs(($0.effectiveBPM ?? 0) - bpm) < abs(($1.effectiveBPM ?? 0) - bpm) }
        }
        let firstIDs = Set(first.map(\.id))
        let folded = normalized(q)
        var tiers = [[Song]](repeating: [], count: Tier.allCases.count)
        for song in songs where !firstIDs.contains(song.id) {
            if let tier = tier(of: song, query: q, folded: folded) {
                tiers[tier.rawValue].append(song)
            }
        }
        return first + tiers.joined()
    }

    /// Where a song's names hold the query, best first.
    enum Tier: Int, CaseIterable {
        case exactTitle
        case titlePrefix
        case titleWordPrefix
        case titleSubstring
        case artistWordPrefix
        case artistSubstring
        case storedName
    }

    static func tier(of song: Song, query: String, folded: String) -> Tier? {
        if !folded.isEmpty {
            let names = names(title: song.title, artist: song.artist)
            let title = names.title
            if title == folded { return .exactTitle }
            if title.hasPrefix(folded) { return .titlePrefix }
            if startsWord(folded, in: title) { return .titleWordPrefix }
            if title.contains(folded) { return .titleSubstring }
            let artists = names.artists
            if startsWord(folded, in: artists) { return .artistWordPrefix }
            if artists.contains(folded) { return .artistSubstring }
            if names.storedTitle.contains(folded) || names.storedArtist.contains(folded) { return .storedName }
        }
        // What matched before the tiers, so no song that was found goes missing.
        if song.title.localizedStandardContains(query) || song.artist.localizedStandardContains(query) {
            return .storedName
        }
        return nil
    }

    /// A song's names as the tiers read them, `normalized`: the title and artists the cards show, then the
    /// stored ones.
    struct Names: Sendable {
        let title: String
        let artists: String
        let storedTitle: String
        let storedArtist: String
    }

    /// Remembered by title and artist (`NameMemo`), so a keystroke over a big library looks the names up
    /// rather than folding every one again.
    static let names = NameMemo { title, artist in
        let parts = DisplayTitle.split(title: title, artist: artist)
        return Names(
            title: normalized(parts.title), artists: normalized(parts.artists),
            storedTitle: normalized(title), storedArtist: normalized(artist)
        )
    }

    /// `LibraryQuery.fold`, with runs of spaces made one, so "cops & robbers" and "Cops & Robbers" (both
    /// "cops and robbers") meet.
    static func normalized(_ text: String) -> String {
        LibraryQuery.fold(text)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// `needle` starts a word of `haystack`: it's found at the start, or right after a character that
    /// isn't a letter or a digit.
    static func startsWord(_ needle: String, in haystack: String) -> Bool {
        var searchStart = haystack.startIndex
        while let range = haystack.range(of: needle, range: searchStart..<haystack.endIndex) {
            if range.lowerBound == haystack.startIndex { return true }
            let before = haystack[haystack.index(before: range.lowerBound)]
            if !(before.isLetter || before.isNumber) { return true }
            searchStart = haystack.index(after: range.lowerBound)
        }
        return false
    }
}
