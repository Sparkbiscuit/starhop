import Foundation

/// What the Library's search field asks for (docs/design/m0-screens.md, Library, Search).
///
/// Words match the start of any word in the song's title or artist, ignoring case and accents, so
/// "tiesto" finds "Tiësto" and "laszewo" finds "Łaszewo". Every word has to match somewhere.
///
/// A query that reads as a key ("8A", "08A", "1m", "Am", "F#m", "B flat minor") also matches every song in
/// that key, and a plain number ("128", "127.5") every song within 3 BPM of it. Those are added to the
/// name matches rather than replacing them, so typing "Em" on the way to "Eminem", or "2014" for
/// "Danza 2014", never hides the song you're after. A lone note letter ("a", "E") is only ever a word:
/// it's how most names start.
///
/// It returns values only; the app draws the results.
public struct LibraryQuery: Sendable, Hashable {
    /// How far from the asked tempo a song can be and still match, in BPM, either way.
    public static let bpmTolerance = 3.0

    /// The query's words, folded (`LibraryQuery.fold`).
    public let words: [String]
    /// The key the query reads as, if it reads as one.
    public let key: MusicalKey?
    /// The tempo the query reads as, if it's a plain number.
    public let bpm: Double?

    public init(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        words = Self.words(in: trimmed)
        key = Self.searchKey(trimmed)
        bpm = Self.searchBPM(trimmed)
    }

    /// True when there's nothing to search for: every song matches.
    public var isEmpty: Bool {
        words.isEmpty && key == nil && bpm == nil
    }

    public func matches(_ song: Song) -> Bool {
        if isEmpty { return true }
        if let key, song.effectiveKey == key { return true }
        if let bpm, let songBPM = song.effectiveBPM, (songBPM - bpm).magnitude <= Self.bpmTolerance { return true }
        return matchesName(song)
    }

    /// The songs that match, in the order given.
    public func filter(_ songs: [Song]) -> [Song] {
        isEmpty ? songs : songs.filter(matches)
    }

    // MARK: - Names

    /// Every query word starts a word of the title or the artist.
    func matchesName(_ song: Song) -> Bool {
        guard !words.isEmpty else { return false }
        let haystack = Self.nameWords(title: song.title, artist: song.artist)
        return words.allSatisfy { word in haystack.contains { $0.hasPrefix(word) } }
    }

    /// The words of a song's title, then its artist, folded; remembered by title and artist (`NameMemo`), so
    /// a keystroke over a big library looks them up rather than folding every name again.
    static let nameWords = NameMemo { title, artist in
        words(in: title) + words(in: artist)
    }

    /// Lowercase, without accents, with the letters that don't decompose spelled out ("ł" as "l", "ß" as
    /// "ss"), "&" read as "and", and apostrophes dropped so "hes" finds "HE'S".
    public static func fold(_ text: String) -> String {
        var folded = ""
        folded.reserveCapacity(text.count)
        let base = text.lowercased().folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        for character in base {
            switch character {
            case "ł": folded += "l"
            case "ø": folded += "o"
            case "đ", "ð": folded += "d"
            case "ı": folded += "i"
            case "ß": folded += "ss"
            case "æ": folded += "ae"
            case "œ": folded += "oe"
            case "þ": folded += "th"
            case "&": folded += " and "
            case "'", "\u{2018}", "\u{2019}", "`": break
            default: folded.append(character)
            }
        }
        return folded
    }

    /// The folded words of `text`: runs of letters and digits.
    static func words(in text: String) -> [String] {
        fold(text)
            .split { !($0.isLetter || $0.isNumber) }
            .map(String.init)
    }

    // MARK: - Keys and tempos

    /// The key `text` reads as, except a bare note letter, which is a word.
    static func searchKey(_ text: String) -> MusicalKey? {
        let squeezed = text.filter { !$0.isWhitespace }
        if squeezed.count == 1, let letter = squeezed.lowercased().first, ("a"..."g").contains(letter) {
            return nil
        }
        return Camelot.parseKey(text)
    }

    /// A plain positive number of up to three whole digits, with "." or "," before any decimals.
    static func searchBPM(_ text: String) -> Double? {
        let parts = text.replacingOccurrences(of: ",", with: ".").split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count),
              let whole = parts.first, (1...3).contains(whole.count), whole.allSatisfy(\.isASCIIDigitCharacter),
              parts.count == 1 || (!parts[1].isEmpty && parts[1].allSatisfy(\.isASCIIDigitCharacter)),
              let value = Double(parts.joined(separator: ".")), value > 0 else { return nil }
        return value
    }
}

private extension Character {
    var isASCIIDigitCharacter: Bool {
        ("0"..."9").contains(self)
    }
}
