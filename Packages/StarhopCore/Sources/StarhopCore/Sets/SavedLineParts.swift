import Foundation

/// The end of a set's saved line, after the relation and the rating: the technique and the note's first line
/// (docs/design/rows.md, The saved line at large sizes). What the line may keep, longest first, as Try Next's
/// reasons keep theirs (`ReasonClauseSelection`). The parts give way whole, from the end:
/// - the note shortens a word at a time, ending in "…" after the last whole word, while at least two whole words are
///   left ("Echo Out, warm-up into…"); then it goes. One word and "…" read as noise ("In…"; the gate after nickfix-c);
/// - then the fact, the technique, goes whole: it shows whole or not at all.
///
/// The relation and the rating star are the line's own and never go, so they aren't here. The last candidate is
/// nothing (""). At xxxLarge "In G♭" had been cut to "I" with no ellipsis (the Nick pass, 2026-12-02).
public enum SavedLineParts {
    /// The most of a note's words the line tries short of the whole note: a longer note is tried whole, then at this
    /// many words and fewer, so a row never weighs more than about this many candidates.
    public static let mostNoteWords = 20

    /// Between the technique and the note, as the line has always joined them.
    public static let separator = ", "

    /// The fewest words a shortened note keeps before its "…".
    public static let fewestNoteWords = 2

    /// "Echo Out, warm-up into the first peak", then "Echo Out, warm-up into the first…" down to "Echo Out,
    /// warm-up into…", then "Echo Out", then "". Empty parts are left out.
    public static func candidates(fact: String?, note: String?) -> [String] {
        let fact = (fact?.trimmingCharacters(in: .whitespacesAndNewlines)).nonEmptyText
        let note = (note?.trimmingCharacters(in: .whitespacesAndNewlines)).nonEmptyText
        var notes: [String] = []
        if let note {
            notes.append(note)
            let words = note.split(whereSeparator: \.isWhitespace)
            if words.count > fewestNoteWords {
                for count in stride(from: min(words.count - 1, mostNoteWords), through: fewestNoteWords, by: -1) {
                    guard let cut = Self.cut(words.prefix(count).joined(separator: " ")),
                          Self.wordCount(cut) >= fewestNoteWords else { continue }
                    let shortened = cut + "\u{2026}"
                    if notes.last != shortened { notes.append(shortened) }
                }
            }
        }
        var candidates = notes.map { note in fact.map { $0 + separator + note } ?? note }
        if let fact { candidates.append(fact) }
        candidates.append("")
        return candidates
    }

    /// The words in `text` with a letter or a digit in them: a dash between two words isn't one.
    private static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).filter { $0.contains { $0.isLetter || $0.isNumber } }.count
    }

    /// Words with what joined them to the next taken off their end ("peak," and "peak -" read "peak"), so "…"
    /// follows a word; nil when nothing's left but those marks.
    private static func cut(_ words: String) -> String? {
        let joiners = CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",;:-\u{2013}\u{2014}"))
        var end = words.endIndex
        while end > words.startIndex, let scalar = words[words.index(before: end)].unicodeScalars.first,
              joiners.contains(scalar) {
            end = words.index(before: end)
        }
        let kept = String(words[..<end])
        return kept.isEmpty ? nil : kept
    }
}
