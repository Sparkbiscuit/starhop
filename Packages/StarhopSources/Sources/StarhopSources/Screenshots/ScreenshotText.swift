import Foundation
import StarhopCore

/// The small rules for one piece of read text: tidying what Vision returns, and telling a song's words from
/// the screen's furniture.
enum ScreenshotText {
    // MARK: - Tidying

    /// Tidies what Vision read: spaces collapsed, a sidebar's leading bullet and the more button's trailing
    /// dots gone ("Glasshouse Summer (Extended Mix) ..."), a Cyrillic or Greek lookalike inside a Latin word
    /// put right ("ВРМ", "ЗА"), and "(teat." read back as "(feat.".
    static func clean(_ raw: String) -> String {
        var words = raw.replacingOccurrences(of: "\u{00A0}", with: " ")
            .split(whereSeparator: \.isWhitespace).map(String.init)
        while let first = words.first, first.allSatisfy({ bullets.contains($0) }) {
            words.removeFirst()
        }
        if let first = words.first, let mark = first.first, bullets.contains(mark), first.count > 1 {
            words[0] = String(first.dropFirst())
        }
        while words.count > 1, let last = words.last, isDotRun(last) {
            words.removeLast()
        }
        words = words.map(latinLookalikes)
        var text = words.joined(separator: " ")
        for (misread, meant) in [("(teat.", "(feat."), ("(Teat.", "(Feat."), ("(teat ", "(feat. ")] {
            text = text.replacingOccurrences(of: misread, with: meant)
        }
        return text
    }

    /// Takes a cut title's "…" or "..." off its end: true when there was one.
    static func removeTruncation(_ text: inout String) -> Bool {
        for mark in ["\u{2026}", "..."] where text.hasSuffix(mark) && text.count > mark.count {
            text = String(text.dropLast(mark.count)).trimmingCharacters(in: .whitespaces)
            return true
        }
        return false
    }

    /// Enough letters or digits to be words: not the status bar's glyphs ("..І •") or a stray badge letter.
    static func isMeaningful(_ text: String) -> Bool {
        let alphanumerics = text.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.count
        if alphanumerics >= 2 { return true }
        return text.count == 1 && text.first?.isNumber == true
    }

    static let bullets: Set<Character> = ["•", "·", "・", "●", "◦", "‧", "∙", "⋅"]

    /// The more button's dots, as Vision reads them: "...", "•••", "…•・", "..0".
    static func isDotRun(_ word: String) -> Bool {
        let marks = Set<Character>([".", "\u{2026}", "⋯", "o", "O", "0", ":"]).union(bullets)
        return word.count >= 2 && word.allSatisfy { marks.contains($0) } && word.contains { !"oO0".contains($0) }
    }

    /// A word that mixes Latin letters with Cyrillic or Greek ones that look the same: Vision's misreading
    /// of "BPM" or "3A". A word all in Cyrillic is left alone.
    static func latinLookalikes(_ word: String) -> String {
        let lookalikes: [Character: Character] = [
            "А": "A", "В": "B", "Е": "E", "К": "K", "М": "M", "Н": "H", "О": "O", "Р": "P", "С": "C", "Т": "T",
            "Х": "X", "а": "a", "е": "e", "о": "o", "р": "p", "с": "c", "х": "x", "у": "y", "З": "3", "І": "I",
            "Α": "A", "Β": "B", "Ε": "E", "Κ": "K", "Μ": "M", "Ν": "N", "Ο": "O", "Ρ": "P", "Τ": "T", "Χ": "X",
        ]
        let hasLatinOrDigit = word.contains { $0.isASCII && ($0.isLetter || $0.isNumber) }
        let hasLookalike = word.contains { lookalikes[$0] != nil }
        guard hasLookalike else { return word }
        let foreignLetters = word.filter { !$0.isASCII && $0.isLetter && lookalikes[$0] == nil }
        // All lookalikes and no other foreign letters: a short code like "ВРМ" or "ЗА".
        guard hasLatinOrDigit || (foreignLetters.isEmpty && word.count <= 4) else { return word }
        return String(word.map { lookalikes[$0] ?? $0 })
    }

    // MARK: - What it is

    static func kind(of text: String) -> Cell.Kind {
        if isDuration(text) { return .duration }
        if isFurniture(text) { return .chrome }
        if bpm(text) != nil, text.contains(".") || text.contains(",") { return .bpm }
        if text.count <= 5, key(text) != nil { return .key }
        if let value = Int(text.trimmingCharacters(in: CharacterSet(charactersIn: "."))), text.count <= 4 {
            return (60...200).contains(value) && !text.hasSuffix(".") ? .bpm : .number
        }
        return .text
    }

    /// 3:41, 05:59, 1:02:33.
    static func isDuration(_ text: String) -> Bool {
        text.wholeMatch(of: /-?\d{1,2}:\d{2}(:\d{2})?/) != nil
    }

    /// Text no song is: the time and date in the status bar, a note's date, counts and lengths ("24 songs,
    /// 1 hr 32 min"), "Updated Tuesday", a date column's 2026-11-02.
    static func isFurniture(_ text: String) -> Bool {
        let lower = text.lowercased()
        // The status bar's "9:41 Tue 1 Dec"; a tracklist's "00:00 Artist - Title" is a song.
        if lower.firstMatch(of: /^\d{1,2}:\d{2}\b/) != nil, dashSplit(withoutTimestamp(text)) == nil { return true }
        if lower.firstMatch(of: /^\d{4}[-\/.]\d{1,2}[-\/.]\d{1,2}$/) != nil { return true }
        if lower.firstMatch(of: /^\d{1,2}[\/.]\d{1,2}[\/.]\d{2,4}$/) != nil { return true }
        if lower.firstMatch(of: /^(mon|tue|wed|thu|fri|sat|sun)[a-z]*\.? \d{1,2}/) != nil { return true }
        if lower.firstMatch(of: /\b\d{1,2}\.? (jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?,? \d{4}\b/) != nil { return true }
        if lower.firstMatch(of: /\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.? \d{1,2},? \d{4}\b/) != nil { return true }
        if lower.firstMatch(of: /\bat \d{1,2}[:.]\d{2}\b/) != nil { return true }
        if lower.hasPrefix("updated ") || lower.hasPrefix("last updated") { return true }
        return isCount(lower)
    }

    /// A count or a length and nothing else: "24 songs, 1 hour 32 minutes", "1 hr 12 min", "1h 12m". One
    /// number with a long unit ("24 Hours", "7 Seconds") is left alone: it could be a title.
    static func isCount(_ lower: String) -> Bool {
        let items: Set<String> = ["song", "songs", "track", "tracks", "titles", "item", "items"]
        let units: Set<String> = ["hour", "hours", "minute", "minutes", "second", "seconds"]
        let shortUnits: Set<String> = ["hr", "hrs", "h", "min", "mins", "m", "sec", "s"]
        let joiners: Set<String> = ["and", "about", "over", "total"]
        let tokens = lower.split { $0 == " " || $0 == "," || $0 == "•" || $0 == "·" }.map(String.init)
        let numbers = tokens.count { $0.allSatisfy(\.isNumber) }
        let packed = tokens.count { $0.wholeMatch(of: /\d+(h|m|min|hr|s)/) != nil }
        guard numbers + packed > 0, tokens.allSatisfy({ token in
            items.contains(token) || units.contains(token) || shortUnits.contains(token) || joiners.contains(token)
                || token.allSatisfy(\.isNumber) || token.wholeMatch(of: /\d+(h|m|min|hr|s)/) != nil
        }) else { return false }
        return tokens.contains { items.contains($0) || shortUnits.contains($0) } || numbers + packed >= 2
    }

    /// The app's own words: buttons, tabs, a sidebar's sections, a search field's placeholder. A row of
    /// these with nothing under it isn't a song.
    static func isChromeWords(_ text: String) -> Bool {
        chromeWords.contains(text.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)))
    }

    static let chromeWords: Set<String> = [
        "play", "shuffle", "add", "edit", "browse", "search", "home", "new", "radio", "library", "your library", "create",
        "premium", "not playing", "playlists", "playlist", "collection", "histories", "history", "tags", "devices", "files",
        "recordings", "apple music", "recently added", "artists", "albums", "songs", "done", "cancel", "sort", "filter",
        "download", "downloaded", "follow", "following", "share", "more", "back", "shuffle play", "play all", "see all",
        "add songs", "add to playlist", "add to this playlist", "made for you", "liked songs", "explore", "for you",
        "listen now", "now playing", "queue", "up next", "playing next", "music", "settings", "notes", "folders", "select",
        "smart playlists", "genres", "composers", "compilations", "music videos", "downloaded music", "matched", "sync",
    ]

    /// A heading after which the songs aren't the list's own: Spotify's "Recommended Songs", "You might
    /// also like".
    static func endsList(_ text: String) -> Bool {
        let lower = text.lowercased()
        return ["recommended", "you might also like", "suggested songs", "more like this", "similar songs", "based on what"]
            .contains { lower.hasPrefix($0) }
    }

    // MARK: - Tables

    /// What a table header's cell names, or nil when it isn't a column name.
    static func headerColumn(_ text: String) -> TableReading.Column? {
        let name = text.lowercased().trimmingCharacters(in: .whitespaces)
        switch name {
        case "title", "track title", "track", "song", "name", "song title", "track name", "titel": return .title
        case "artist", "artists", "artist name", "performer", "interpret", "künstler": return .artist
        case "bpm", "tempo": return .bpm
        case "key", "musical key", "initial key", "tonart": return .key
        case "#", "no.", "no", "nr.", "time", "duration", "length", "album", "genre", "date added", "added", "rating",
             "comment", "comments", "plays", "play count", "label", "year", "energy", "remixer", "composer", "date",
             "played", "start time", "dauer", "länge":
            return .other
        default: return nil
        }
    }

    /// A BPM as shown in a column: "124.00", "124,0", "122".
    static func bpm(_ text: String) -> Double? {
        guard text.wholeMatch(of: /\d{2,3}([.,]\d{1,2})?/) != nil,
              let value = Double(text.replacingOccurrences(of: ",", with: ".")), (50...250).contains(value) else { return nil }
        return value
    }

    /// A key as shown, tidied ("8A", "F#m", "Ebm"), when it reads as one.
    static func key(_ text: String) -> String? {
        let tidy = text.replacingOccurrences(of: " ", with: "")
        guard !tidy.isEmpty, tidy.count <= 5, Camelot.parseKey(tidy) != nil else { return nil }
        if let first = tidy.first, first.isNumber { return tidy.uppercased() }
        return tidy.prefix(1).uppercased() + tidy.dropFirst()
    }

    // MARK: - Lines

    /// The line as written, its list number gone, when Paste Notes reads a link from it and should get it whole:
    /// a transition, an arrow between songs ("1. Overpass > Firelight", "Night Ferry -> Sundial", "Weekender →
    /// Satellite Hearts?"), and a mashup written as Paste Notes writes one, " x ", " vs ", " + " or " / " between
    /// songs with no dash ("5. Low Orbit x Last Tram Home"). With a dash between artist and title, the same
    /// separators join a collaboration's artists ("Mira Vale x Odd Harbour - Lantern Road"): that line is one song
    /// by both (`PasteLine.song`), so nil.
    static func noteLink(_ raw: String) -> String? {
        let text = listNumber(raw)?.rest ?? raw
        if isTransition(text) { return text }
        return dashSplit(text) == nil && !NotesParser.parse(notes: [text]).links.isEmpty ? text : nil
    }

    /// Whether Paste Notes reads a transition from the line: an arrow between songs, or a "(> song?)" idea. An
    /// arrow into a song marked "mashup" ("Overpass > Firelight mashup") is still an arrow.
    static func isTransition(_ text: String) -> Bool {
        func hasTransition(_ text: String) -> Bool {
            NotesParser.parse(notes: [text]).links.contains { $0.kind == .transition }
        }
        // The marker turns its arrow's link into a mashup; without it the arrow reads as the transition it is.
        let unmarked = text.replacing(/\s+mash-?up\b/, with: "")
        return hasTransition(text) || (unmarked != text && hasTransition(unmarked))
    }

    /// A list number at the start of a line ("1. ", "01 ", "12) ") and the rest.
    static func listNumber(_ text: String) -> (number: Int, rest: String)? {
        guard let match = text.wholeMatch(of: /(\d{1,3})(?:[.)]\s*|\s+)(.+)/),
              let number = Int(match.1) else { return nil }
        let rest = String(match.2).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? nil : (number, rest)
    }

    /// A tracklist line without the time it starts at: "00:00 Artist - Title", "[1:02:33] Artist - Title".
    static func withoutTimestamp(_ text: String) -> String {
        guard let match = text.wholeMatch(of: /[\[(]?\d{1,2}:\d{2}(?::\d{2})?[\])]?\s+(.+)/),
              dashSplit(String(match.1)) != nil else { return text }
        return String(match.1)
    }

    /// The two sides of "A - B" (a hyphen, en dash or em dash with a space on each side), at the first one.
    static func dashSplit(_ text: String) -> (String, String)? {
        for separator in [" - ", " \u{2013} ", " \u{2014} "] {
            guard let range = text.range(of: separator) else { continue }
            let left = text[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
            let right = text[range.upperBound...].trimmingCharacters(in: .whitespaces)
            if !left.isEmpty, !right.isEmpty { return (left, right) }
        }
        return nil
    }

    /// "Title, Artist" on one line ("Lantern Road, Mira Vale"): one comma between two short runs of words in
    /// title case, three words or more in all, and no sentence's end. A sentence with a comma ("yes, doors at
    /// 10", "Free plan, 12 of 20 transitions.") isn't one, nor is a greeting ("Hey, Theo").
    static func isTitleCommaArtist(_ text: String) -> Bool {
        let sides = text.components(separatedBy: ", ")
        guard sides.count == 2, let last = text.last, !".!?:;".contains(last) else { return false }
        let words = sides.map { $0.split(separator: " ") }
        guard words.allSatisfy({ (1...6).contains($0.count) }), words[0].count + words[1].count >= 3 else { return false }
        return words.allSatisfy { side in
            side.enumerated().allSatisfy { index, word in
                guard let first = word.first(where: { $0.isLetter || $0.isNumber }) else { return true }
                let bare = word.lowercased().trimmingCharacters(in: .punctuationCharacters)
                return first.isUppercase || first.isNumber || (index > 0 && smallWords.contains(bare))
            }
        }
    }

    /// Words a title-case name leaves lower case: "Night of the Year", "Café de Flore", "feat. Ines Okafor".
    static let smallWords: Set<String> = [
        "a", "an", "and", "as", "at", "by", "de", "del", "der", "des", "di", "du", "el", "en", "et", "feat", "for", "from",
        "ft", "in", "la", "le", "les", "of", "on", "or", "the", "to", "und", "van", "von", "vs", "with", "x", "y",
    ]

    /// A sentence: four words or more ending in ".", "!" or "?". A settings group's footer ("Nothing to
    /// restore on this Apple Account.") is one; an artist's name isn't.
    static func isSentence(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let last = trimmed.last, ".!?".contains(last) else { return false }
        return trimmed.split(separator: " ").count >= 4
    }

    /// A line that stops mid-phrase, so the next line carries it on: a dash, "&", "," or "feat." at its end,
    /// or a bracket left open.
    static func continues(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if ["-", "\u{2013}", "\u{2014}", "&", ",", "(", "feat.", "ft.", "x"].contains(where: { trimmed.hasSuffix($0) }) { return true }
        return trimmed.count { $0 == "(" } > trimmed.count { $0 == ")" }
    }

    /// The artist alone from a secondary line that adds more after a dot: "Mira Vale · Lantern Road".
    static func artistOnly(_ text: String) -> String {
        for separator in [" · ", " • ", " \u{2014} "] {
            if let range = text.range(of: separator) {
                return text[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
            }
        }
        return text
    }

    /// Letters and digits only, lowercased and without accents: for comparing rows read twice.
    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init).joined()
    }
}
