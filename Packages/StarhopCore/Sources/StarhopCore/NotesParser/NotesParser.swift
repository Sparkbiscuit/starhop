/// Turns DJ notes like "Brand new Chanel slayyyter > Wasted tiesto in Gflat🔥🔥🔥" into song references
/// and links, ported from the web's `parseNotes` (`web/src/lib/notes-parser.ts`) with its tests.
///
/// The rules, as on the web:
/// - ">" (or "->", "=>", "→", "»") chains songs into transitions; a line starting with one carries on
///   from the line before, until a blank line.
/// - "x", "vs", "versus", "×", "+" and "/" pair songs as a mashup, except a bare slash in a short name
///   ("AC/DC").
/// - Each 🔥 rates the transition it follows, up to 5 (the count is kept).
/// - "in Gflat" at the end of a song becomes a key note, "(...)" a note, "(> song?)" a tentative
///   transition, a trailing "?" a tentative one, and "mix " or "/mix" a mix note.
/// - A first line with no separators, in a note of several lines, is the note's title and is skipped, unless
///   it reads as a song: a list marker, or "Title - Artist" in a note with no chains (`titleLineIndex`).
/// - Repeats merge: the same text, or a short form that's a word-prefix of a longer form in the same note
///   ("ritual" and "ritual tiesto").
///
/// Where the Swift parser departs from the web's (which turns every "(...)" into a note and has no marker):
/// - a "(...)" with words after it in its segment, or one of only version words after the song's own words
///   ("Remix", "Extended Mix", "Radio Edit", "feat. Mira Vale", "Mira Vale Remix"), stays in the title, since
///   it's the song's name and helps matching it; any other trailing "(...)" is a note, as on the web;
/// - a last word "mashup" or "mash-up" leaves the name and makes the link into that song a mashup.
public enum NotesParser {
    typealias Scalars = JSText.Scalars

    /// Parses a paste of one or more notes, split by `splitNotes(_:)`.
    public static func parse(_ text: String) -> ParsedNotes {
        parse(notes: splitNotes(text))
    }

    /// Splits a paste of several notes on lines of === or --- (three or more), or on two or more blank
    /// lines. Each note is trimmed, and empty ones are dropped.
    public static func splitNotes(_ text: String) -> [String] {
        let scalars = text.scalars
        return JSText.split(scalars) { NotePatterns.noteSeparatorEnd(scalars, at: $0) }
            .map(JSText.trim)
            .filter { !$0.isEmpty }
            .map(\.string)
    }

    /// Parses notes that are already separate, one string per note.
    public static func parse(notes: [String]) -> ParsedNotes {
        var refs: [ParsedNotes.Reference] = []
        var links: [ParsedNotes.Link] = []
        var skipped: [ParsedNotes.SkippedLine] = []
        var refCount = 0
        var linkCount = 0

        func makeRef(_ text: Scalars, note: Int, line: Int) -> ParsedNotes.Reference {
            let raw = JSText.trim(text)
            let hints = NotePatterns.dashHints(raw)
            let ref = ParsedNotes.Reference(
                id: "r\(refCount)",
                raw: raw.string,
                query: NotePatterns.query(raw).string,
                titleHint: hints.map { JSText.trim($0.title).string },
                artistHint: hints.map { JSText.trim($0.artist).string },
                note: note,
                line: line,
                hintsMayBeReversed: hints != nil
            )
            refCount += 1
            refs.append(ref)
            return ref
        }
        func addLink(from: String, to: String, kind: TransitionKind, fires: Int, notes: [ParsedNotes.Note], tentative: Bool) {
            links.append(ParsedNotes.Link(
                id: "l\(linkCount)", from: from, to: to, kind: kind,
                rating: min(5, fires), fires: fires, notes: notes, tentative: tentative
            ))
            linkCount += 1
        }

        for (noteIndex, text) in notes.enumerated() {
            let rawLines = NotePatterns.splitLines(text.scalars)
            let lines = rawLines.map { line -> Scalars in
                let unbulleted = NotePatterns.bulletEnd(line).map { Array(line[$0...]) } ?? line
                return JSText.trim(unbulleted)
            }
            let nonEmpty = lines.indices.filter { !lines[$0].isEmpty }
            var previousExit: String?
            let titleLine = titleLineIndex(
                lines: lines, nonEmpty: nonEmpty, firstWasBulleted: nonEmpty.first.map { NotePatterns.bulletEnd(rawLines[$0]) != nil } ?? false
            )
            // Notes repeat the title as the first body line; drop exact repeats.
            var seenLines: Set<String> = []

            for (lineIndex, line) in lines.enumerated() {
                if line.isEmpty {
                    previousExit = nil
                    continue
                }
                if lineIndex == titleLine {
                    skipped.append(.init(note: noteIndex, line: lineIndex, text: line.string, reason: .title))
                    continue
                }
                let lineKey = TextNormalizer.normalize(line.string)
                if seenLines.contains(lineKey), lineIndex <= 1 { continue }
                seenLines.insert(lineKey)

                var parens: [Scalars] = []
                let protectedLine = NotePatterns.protectParentheses(line, into: &parens)
                let segments = JSText.split(protectedLine) { NotePatterns.arrowSeparatorEnd(protectedLine, at: $0) }
                let continues = NotePatterns.startsWithArrow(line)
                var previous: String? = continues ? previousExit : nil

                for (segmentIndex, segmentRaw) in segments.enumerated() {
                    var segment = JSText.trim(segmentRaw)
                    if segment.isEmpty { continue }
                    let fires = segment.filter { $0 == NotePatterns.fire }.count
                    var notesHere: [ParsedNotes.Note] = []
                    var tentative = false

                    // Parentheticals: "(> song?)" is a tentative transition, anything else a note, except a
                    // title's own, which are left as placeholders until the segment is split: one with words
                    // after it ("Lantern Road (Night Bus Edit) mashup"), and one that only names the version
                    // ("Lantern Road (Extended Mix)", "(feat. Mira Vale)", "(Odd Harbour Remix)") after the
                    // song's own words.
                    var tentativeTargets: [Scalars] = []
                    segment = NotePatterns.replacePlaceholders(segment) { index, head, tail in
                        // The web would throw on a placeholder typed into the notes that has no stored
                        // parenthetical; here it's just empty.
                        let inner = index.flatMap { parens.indices.contains($0) ? parens[$0] : nil } ?? []
                        let t = JSText.trim(inner)
                        if let arrow = NotePatterns.arrowLength(t, at: 0) {
                            // .replace(/^(?:->|=>|→|»|>)\s*/, '').replace(/\?+$/, '').trim()
                            var target = Array(t[JSText.skipWhitespace(t, from: arrow)...])
                            while target.last == "?" {
                                target.removeLast()
                            }
                            tentativeTargets.append(JSText.trim(target))
                        } else if !t.isEmpty {
                            if t.first != "?", !inner.contains("("),
                               hasTitleWords(after: tail, parenthetical: inner) || (NotePatterns.isVersionParenthetical(t) && hasTitleWords(before: head)) {
                                return true
                            }
                            notesHere.append(.text(stripLeadingQuestionMarks(t).string))
                        }
                        return false
                    }
                    segment = segment.map { $0 == NotePatterns.fire || isEmojiPart($0) ? " " : $0 }
                    segment = JSText.trim(JSText.collapseWhitespace(segment))

                    // A last word "mashup" isn't part of the name: the link into the song is a mashup. It
                    // can come before a key ("Lantern Road mashup in Gflat") or after one.
                    var markedMashup = false
                    func takeMashupMarker() {
                        guard let start = NotePatterns.trailingMashupMarker(segment) else { return }
                        segment = JSText.trim(Array(segment[..<start]))
                        markedMashup = true
                    }
                    takeMashupMarker()

                    if let hint = NotePatterns.keyHint(segment) {
                        notesHere.append(.key(NotePatterns.prettyKeyText(Array(segment[hint.key]))))
                        segment = JSText.trim(Array(segment[..<hint.start]))
                    }
                    if endsWithQuestionMark(segment) {
                        tentative = true
                        segment = JSText.trim(removingTrailingQuestionMarks(segment))
                    }
                    takeMashupMarker()
                    if segment.first == "/" {
                        segment = Array(segment[JSText.skipWhitespace(segment, from: 1)...])
                    }
                    if JSText.hasToken("mix", in: segment, at: 0), segment.count > 3, JSText.isWhitespace(segment[3]) {
                        notesHere.append(.mix)
                        segment = Array(segment[JSText.skipWhitespace(segment, from: 3)...])
                    }
                    if segment.isEmpty { continue }

                    var parts = JSText.split(segment) { NotePatterns.mashupSeparatorEnd(segment, at: $0) }
                        .map(JSText.trim)
                        .filter { !$0.isEmpty }
                    // "AC/DC" is a name, not a mashup: only split when both sides are real phrases.
                    let bareSlash = NotePatterns.containsBareSlash(segment) && !NotePatterns.containsSpacedMashupWord(segment)
                    if bareSlash, parts.count > 1,
                       parts.contains(where: { JSText.utf16Length($0) < 4 && !JSText.containsWhitespace($0) }) {
                        parts = [segment]
                    }
                    // A title's own parentheses go back into the title now that nothing splits it.
                    parts = parts.map { NotePatterns.restorePlaceholders($0, from: parens) }
                    let partIDs = parts.map { makeRef($0, note: noteIndex, line: lineIndex).id }
                    for i in partIDs.indices.dropFirst() {
                        addLink(
                            from: partIDs[i - 1], to: partIDs[i], kind: .mashup, fires: 0,
                            notes: i == partIDs.count - 1 ? notesHere : [], tentative: tentative
                        )
                    }
                    let entry = partIDs.first
                    let exit = partIDs.last
                    if let previous, let entry {
                        addLink(
                            from: previous, to: entry, kind: markedMashup && partIDs.count == 1 ? .mashup : .transition, fires: fires,
                            notes: partIDs.count > 1 ? [] : notesHere, tentative: tentative
                        )
                    } else if fires > 0, partIDs.count > 1, !links.isEmpty {
                        // A rated mashup with nothing before it: the 🔥 go on the mashup.
                        links[links.count - 1].rating = min(5, fires)
                        links[links.count - 1].fires = fires
                    }
                    for target in tentativeTargets where !target.isEmpty {
                        let ref = makeRef(target, note: noteIndex, line: lineIndex)
                        // The web links from `undefined` when every part was empty; there's nothing to link.
                        if let exit {
                            addLink(from: exit, to: ref.id, kind: .transition, fires: 0, notes: [], tentative: true)
                        }
                    }
                    previous = exit
                    let restIsEmpty = segments[(segmentIndex + 1)...].allSatisfy { JSText.trim($0).isEmpty }
                    if segmentIndex == segments.count - 1 || restIsEmpty {
                        previousExit = exit
                    }
                }
                if !continues, segments.count == 1, JSText.trim(segments[0]).isEmpty {
                    previousExit = nil
                }
            }
        }

        return merged(refs: refs, links: links, skipped: skipped)
    }

    /// Merges repeats: the same normalized text, or a short form that's a word-prefix of a longer form in
    /// the same note ("ritual" and "ritual tiesto"). Links follow their merged references; self-links and
    /// repeated links go. Order is kept throughout, and each pass sees the merges made before it, as on the web.
    private static func merged(
        refs: [ParsedNotes.Reference], links: [ParsedNotes.Link], skipped: [ParsedNotes.SkippedLine]
    ) -> ParsedNotes {
        // Each query is normalized once, up front. The web normalizes inside the pairwise loop below, which
        // on a note of a couple of thousand lines is millions of NFKD passes: 16 seconds in a release build.
        let queries = refs.map { TextNormalizer.normalize($0.query) }
        var canonical: [String: String] = [:]
        // `isMerged[i]` is `canonical[refs[i].id] != nil`, without hashing an ID in the pairwise loop.
        var isMerged = [Bool](repeating: false, count: refs.count)
        var byNormalized: [String: String] = [:]
        for i in refs.indices {
            if let hit = byNormalized[queries[i]] {
                canonical[refs[i].id] = hit
                isMerged[i] = true
            } else {
                byNormalized[queries[i]] = refs[i].id
            }
        }
        // Normalized text is plain ASCII, so a UTF-8 count is JavaScript's length and `hasPrefix` its startsWith.
        let lengths = queries.map(\.utf8.count)
        // Only references in the same note can merge this way; each list keeps the references' order.
        var sameNote: [Int: [Int]] = [:]
        for i in refs.indices {
            sameNote[refs[i].note, default: []].append(i)
        }
        for i in refs.indices where !isMerged[i] {
            let short = refs[i].titleHint.map(TextNormalizer.normalize) ?? queries[i]
            let shortLength = short.utf8.count
            let prefix = short + " "
            for j in sameNote[refs[i].note, default: []] where j != i && !isMerged[j] {
                // on.length > n.length && on.startsWith(n + ' ')
                if lengths[j] > shortLength, queries[j].hasPrefix(prefix) {
                    canonical[refs[i].id] = refs[j].id
                    isMerged[i] = true
                    break
                }
            }
        }
        func resolve(_ id: String) -> String {
            var current = id
            // Merges never form a cycle (a merged reference is never a target); the bound is a guard.
            for _ in 0...refs.count {
                guard let next = canonical[current] else { break }
                current = next
            }
            return current
        }

        struct LinkKey: Hashable {
            let kind: TransitionKind
            let from: String
            let to: String
        }
        var seenLinks: Set<LinkKey> = []
        var outLinks: [ParsedNotes.Link] = []
        for link in links {
            let from = resolve(link.from)
            let to = resolve(link.to)
            if from == to { continue }
            guard seenLinks.insert(LinkKey(kind: link.kind, from: from, to: to)).inserted else { continue }
            var resolved = link
            resolved.from = from
            resolved.to = to
            outLinks.append(resolved)
        }
        return ParsedNotes(refs: refs.filter { canonical[$0.id] == nil }, links: outLinks, skipped: skipped)
    }

    // MARK: - Small patterns

    /// Whether a title's words come after a parenthetical, given the text after it in its segment. Other
    /// parentheticals, 🔥, emoji, question marks and a key at the end ("in Gflat") aren't words: they go after
    /// a note too ("Lantern Road (long blend) in Gflat 🔥"). "mashup" is.
    private static func hasTitleWords(after tail: Scalars, parenthetical inner: Scalars) -> Bool {
        var rest = NotePatterns.stoppingAtMashupSeparator(tail)
        rest = NotePatterns.replacePlaceholders(rest) { _, _, _ in false }
        rest = rest.map { $0 == NotePatterns.fire || $0 == "?" || isEmojiPart($0) ? " " : $0 }
        rest = JSText.trim(JSText.collapseWhitespace(rest))
        if let hint = NotePatterns.keyHint(rest) {
            rest = JSText.trim(Array(rest[..<hint.start]))
        }
        // Only the marker word after it: the parenthetical is the song's own when it reads like a name
        // ("Lady (Hear Me Tonight) mashup"), a note when it doesn't ("Lady (so good) mashup").
        if NotePatterns.isBareMashupMarker(rest) {
            return NotePatterns.readsLikeTitle(inner)
        }
        return !rest.isEmpty
    }

    /// Whether the song's own words come before a parenthetical, given the text before it in its segment:
    /// a version in parentheses on a segment with nothing else ("(Remix)" alone) names no song. Other
    /// parentheticals, 🔥, emoji and question marks aren't words.
    private static func hasTitleWords(before head: Scalars) -> Bool {
        var rest = NotePatterns.replacePlaceholders(head) { _, _, _ in false }
        rest = rest.map { $0 == NotePatterns.fire || $0 == "?" || isEmojiPart($0) ? " " : $0 }
        return !JSText.trim(JSText.collapseWhitespace(rest)).isEmpty
    }

    /// `hasSeparators`: arrows, a mashup separator or a 🔥.
    private static func hasSeparators(_ line: Scalars) -> Bool {
        NotePatterns.containsArrow(line) || NotePatterns.containsMashup(line) || line.contains(NotePatterns.fire)
    }

    /// The index of a note's title line, or -1. The web's rule is that a first line with no separators, in a
    /// note of several lines, is the title. Swift narrows it so a pasted list's first song isn't lost: a line
    /// that reads as a song is a song, so a bulleted or numbered first line, and one written "Title -
    /// Artist" or "Artist - Title" (a dash with a space beside it), stay in the list. The exception is a
    /// note that chains songs with arrows or slashes somewhere else (the notes this rule was written for,
    /// a title and then the chains): there a dashed first line is still a title, as on the web.
    private static func titleLineIndex(lines: [Scalars], nonEmpty: [Int], firstWasBulleted: Bool) -> Int {
        guard nonEmpty.count > 1, let first = nonEmpty.first, !hasSeparators(lines[first]) else { return -1 }
        if firstWasBulleted { return -1 }
        if NotePatterns.dashHints(lines[first]) != nil, !nonEmpty.dropFirst().contains(where: { hasSeparators(lines[$0]) }) {
            return -1
        }
        return first
    }

    /// `EMOJI = /[\p{Extended_Pictographic}\u{FE0F}\u{200D}]/gu`.
    private static func isEmojiPart(_ scalar: Unicode.Scalar) -> Bool {
        scalar == "\u{FE0F}" || scalar == "\u{200D}" || JSText.isExtendedPictographic(scalar)
    }

    /// `/\?\s*$/.test(text)`.
    private static func endsWithQuestionMark(_ text: Scalars) -> Bool {
        var end = text.count
        while end > 0, JSText.isWhitespace(text[end - 1]) {
            end -= 1
        }
        return end > 0 && text[end - 1] == "?"
    }

    /// `text.replace(/\?+\s*$/, '')`: the last run of question marks and any whitespace after it.
    private static func removingTrailingQuestionMarks(_ text: Scalars) -> Scalars {
        var end = text.count
        while end > 0, JSText.isWhitespace(text[end - 1]) {
            end -= 1
        }
        var start = end
        while start > 0, text[start - 1] == "?" {
            start -= 1
        }
        return start < end ? Array(text[..<start]) : text
    }

    /// `text.replace(/^\s*\?+|\s+$/g, '')`: leading question marks (with any whitespace before them) and
    /// trailing whitespace. Whitespace after the question marks stays, as on the web.
    private static func stripLeadingQuestionMarks(_ text: Scalars) -> Scalars {
        var start = 0
        let firstMark = JSText.skipWhitespace(text, from: 0)
        var afterMarks = firstMark
        while afterMarks < text.count, text[afterMarks] == "?" {
            afterMarks += 1
        }
        if afterMarks > firstMark {
            start = afterMarks
        }
        var end = text.count
        while end > start, JSText.isWhitespace(text[end - 1]) {
            end -= 1
        }
        return Array(text[start..<end])
    }
}
