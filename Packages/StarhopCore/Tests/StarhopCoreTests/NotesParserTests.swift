import Testing
@testable import StarhopCore

/// A link note as the web writes it: the DJ's words as they are, "In G♭", "Mix".
private func webText(_ note: ParsedNotes.Note) -> String {
    switch note {
    case .text(let text): text
    case .key(let key): "In " + key
    case .mix: "Mix"
    }
}

/// The web test's `pairs` helper: "from > to *rating ? [notes]", with "x" for a mashup.
private func pairs(_ parsed: ParsedNotes) -> [String] {
    func query(_ id: String) -> String {
        parsed.ref(id)?.query ?? "undefined"
    }
    return parsed.links.map { link in
        var text = "\(query(link.from)) \(link.kind == .mashup ? "x" : ">") \(query(link.to))"
        if link.rating > 0 { text += " *\(link.rating)" }
        if link.tentative { text += " ?" }
        if !link.notes.isEmpty { text += " [" + link.notes.map(webText).joined(separator: "; ") + "]" }
        return text
    }
}

/// String arrays equal scalar for scalar. Swift's `==` on strings is canonical equivalence, so "e" plus a
/// combining diaeresis equals "ë"; the parity tests need the exact text.
private func exactlyEqual(_ a: [String], _ b: [String]) -> Bool {
    a.map { Array($0.unicodeScalars) } == b.map { Array($0.unicodeScalars) }
}

/// notes-parser.test.ts, case for case, on Nick's four real notes.
@Suite("Notes parser: the web's cases on real DJ notes")
struct NotesParserWebTests {
    let parsed = NotesParser.parse(notes: NickNotes.notes)

    @Test("Finds the chains, mashups, ratings and notes")
    func chainsMashupsRatingsNotes() throws {
        #expect(pairs(parsed) == [
            "Brand new Chanel slayyyter > Wasted tiesto *3 [In G♭]",
            "Wasted tiesto > ritual tiesto",
            "ritual tiesto > saving up *5",
            "Say my name x get lucky",
            "San frandisco > 3am",
            "3am > messy",
            "Tank > batman theme [Mix]",
            "Danza lucky chops x Danza kuduuro",
            "Danza kuduuro > open hearts",
            "messy > judas",
            "What the hell x language [die right now?]",
            "Radw > joost ?",
            "Kein kokain > pretty fly for a white guy",
            "In your eyes > January",
            "Wayside ninajirachi > dummo loop wavedash",
        ])
        // The 🔥 count is kept even when capped.
        #expect(try #require(parsed.links.first { $0.rating == 5 }).fires == 9)
    }

    @Test("Fixes the first transition rating from the fires")
    func firstRating() throws {
        #expect(try #require(parsed.links.first).rating == 3)
    }

    @Test("Merges repeats and short forms")
    func mergesRepeats() {
        let queries = parsed.refs.map(\.query)
        #expect(queries.filter { $0.lowercased().hasPrefix("ritual") } == ["ritual tiesto"])
        #expect(queries.filter { $0.lowercased().hasPrefix("spring") } == ["Spring ski aggu"])
        #expect(queries.filter { $0.lowercased().hasPrefix("messy") } == ["messy"])
    }

    @Test("Skips the note title and keeps hints")
    func titleAndHints() throws {
        #expect(parsed.skipped.map(\.text) == ["Dj and such"])
        let outside = try #require(parsed.refs.first { $0.query == "Outside tourist" })
        #expect(outside.titleHint == "Outside")
        #expect(outside.artistHint == "tourist")
    }

    @Test("Keeps standalone songs")
    func standaloneSongs() {
        let queries = parsed.refs.map(\.query)
        for song in ["I follow rivers", "Make you mine Madison beer", "Friends now former hero", "Ikkimel", "wanderhure", "fkk", "Gimme love laszewo"] {
            #expect(queries.contains(song), "\(song)")
        }
    }
}

@Suite("Notes parser: the web's edge cases")
struct NotesParserWebEdgeTests {
    @Test("Handles arrows and vs")
    func arrowsAndVs() {
        #expect(pairs(NotesParser.parse(notes: ["A -> B → C", "D vs. E"])) == ["A > B", "B > C", "D x E"])
    }

    @Test("Keeps names with a slash")
    func slashNames() {
        #expect(pairs(NotesParser.parse(notes: ["Back in black AC/DC > Thunderstruck"])) == ["Back in black AC/DC > Thunderstruck"])
    }

    @Test("A lone first line is kept when the note has one line")
    func loneLine() {
        #expect(NotesParser.parse(notes: ["Levels avicii"]).refs.map(\.query) == ["Levels avicii"])
    }
}

/// The TypeScript's own outputs (NotesParserParityData, generated under Node) against the port: every
/// reference, link and skipped line, field for field.
@Suite("Notes parser: parity with the web's TypeScript")
struct NotesParserParityTests {
    @Test("Matches the web on tricky notes", arguments: NotesParityData.cases)
    func parity(_ c: NotesParity) throws {
        let parsed: ParsedNotes
        if let notes = c.notes {
            parsed = NotesParser.parse(notes: notes)
        } else {
            parsed = NotesParser.parse(try #require(c.text))
        }
        let refs = parsed.refs.map { r in
            "\(r.id)|\(r.raw)|\(r.query)|\(r.titleHint ?? "∅")|\(r.artistHint ?? "∅")|\(r.note)|\(r.line)"
        }
        let links = parsed.links.map { l in
            "\(l.id)|\(l.from)|\(l.to)|\(l.kind.rawValue)|\(l.rating)|\(l.fires)|\(l.tentative)|\(l.notes.map(webText).joined(separator: "·"))"
        }
        let skipped = parsed.skipped.map { "\($0.note)|\($0.line)|\($0.text)|\($0.reason.rawValue)" }
        #expect(pairs(parsed) == c.pairs)
        #expect(refs == c.refs)
        #expect(links == c.links)
        #expect(skipped == c.skipped)
        #expect(exactlyEqual(pairs(parsed), c.pairs) && exactlyEqual(refs, c.refs) && exactlyEqual(links, c.links) && exactlyEqual(skipped, c.skipped))
    }

    @Test("splitNotes splits a paste where the web does")
    func splits() {
        for (text, expected) in NotesParityData.splits {
            #expect(exactlyEqual(NotesParser.splitNotes(text), expected), "\(text.debugDescription)")
        }
    }

    @Test("normalize matches util.ts on accents, ligatures, apostrophes, & and scripts it drops")
    func normalize() {
        for (text, expected) in NotesParityData.normalize {
            #expect(TextNormalizer.normalize(text) == expected, "\(text.debugDescription)")
        }
    }
}

/// Where Swift has to choose how to behave.
@Suite("Notes parser: Swift semantics")
struct NotesParserSwiftTests {
    @Test("The fixture is the web's, byte for byte")
    func fixtureIsVerbatim() {
        #expect(NickNotes.notes.count == 4)
        #expect(SHA256.hexDigest(NickNotes.notes.joined(separator: "\u{0}")) == NickNotes.webSHA256)
        #expect(NickNotes.notes.map(\.utf16.count) == [182, 25, 407, 66])
    }

    @Test("Nick's notes give 40 references, 15 links and 1 skipped title")
    func counts() {
        let parsed = NotesParser.parse(notes: NickNotes.notes)
        #expect(parsed.refs.count == 40)
        #expect(parsed.links.count == 15)
        #expect(parsed.skipped.count == 1)
    }

    @Test("Link notes are values, not words: a key, a mix, the DJ's own text")
    func notesAreValues() throws {
        let parsed = NotesParser.parse(notes: NickNotes.notes)
        #expect(try #require(parsed.links.first).notes == [.key("G♭")])
        #expect(parsed.links.contains { $0.notes == [.mix] })
        #expect(parsed.links.contains { $0.notes == [.text("die right now?")] })
        #expect(parsed.skipped.first?.reason == .title)
    }

    @Test("Windows line endings split lines (Swift's String treats \\r\\n as one character)")
    func crlf() {
        let parsed = NotesParser.parse(notes: ["A > B\r\n> C"])
        #expect(pairs(parsed) == ["A > B", "B > C"])
        #expect(parsed.refs.map(\.raw) == ["A", "B", "C"])
    }

    @Test("Length checks count UTF-16 units, as JavaScript's length does")
    func utf16Lengths() {
        // "ab𝄞" is 3 scalars but 4 UTF-16 units, so it's long enough to be a phrase and the slash splits.
        #expect(pairs(NotesParser.parse(notes: ["ab𝄞/Abcdef"])) == ["ab𝄞 x Abcdef"])
        // "a𝄞" is 3 units, short enough to be part of a name.
        #expect(NotesParser.parse(notes: ["a𝄞/Abcdef"]).links.isEmpty)
    }

    @Test("JavaScript's whitespace: U+FEFF counts and U+0085 doesn't")
    func jsWhitespace() {
        #expect(NotesParser.parse(notes: ["A\u{FEFF}> B"]).refs.map(\.raw) == ["A", "B"])
        #expect(NotesParser.parse(notes: ["A\u{85}> B"]).refs.map(\.raw).first == "A\u{85}")
    }

    @Test("Emoji and their joiners and variation selectors are dropped; 🔥 counts")
    func emoji() throws {
        let parsed = NotesParser.parse(notes: ["A ❤️ > B 👨‍👩‍👧 🔥🔥"])
        #expect(parsed.refs.map(\.raw) == ["A", "B"])
        #expect(try #require(parsed.links.first).fires == 2)
    }

    @Test("A placeholder typed into the notes doesn't crash (the web throws)")
    func strayPlaceholder() {
        #expect(pairs(NotesParser.parse(notes: ["A \u{27E6}0\u{27E7} > B"])) == ["A > B"])
        #expect(pairs(NotesParser.parse(notes: ["A > B (x) \u{27E6}5\u{27E7}"])) == ["A > B [x]"])
        #expect(pairs(NotesParser.parse(notes: ["A \u{27E6}99999999999999999999999\u{27E7} > B"])) == ["A > B"])
    }

    @Test("A tentative target with nothing before it makes no link (the web links from undefined)")
    func tentativeWithoutSource() {
        let parsed = NotesParser.parse(notes: ["/ / (> b)"])
        #expect(parsed.refs.map(\.raw) == ["b"])
        #expect(parsed.links.isEmpty)
    }

    @Test("A pasted string is split into notes first")
    func parseText() {
        let parsed = NotesParser.parse("Set one\nA > B\n\n\nC > D")
        #expect(pairs(parsed) == ["A > B", "C > D"])
        #expect(parsed.skipped.map(\.text) == ["Set one"])
        #expect(parsed.refs.map(\.note) == [0, 0, 1, 1])
    }

    @Test("A note of 1,000 lines parses in well under five seconds")
    func bigNote() {
        // Merging normalized every pair's text: about 12 seconds for this note in a debug build, and 16
        // seconds in release for 2,000 lines. Normalizing once per reference brings it under half a second.
        let note = (0..<1000)
            .map { "Song number \($0) artist\($0 % 7) > Other tune \($0) - dj\($0)" }
            .joined(separator: "\n")
        let clock = ContinuousClock()
        let started = clock.now
        let parsed = NotesParser.parse(notes: [note])
        let elapsed = clock.now - started
        #expect(parsed.refs.count == 2000)
        #expect(parsed.links.count == 1000)
        #expect(elapsed < .seconds(5), "took \(elapsed)")
    }

    @Test("Short forms merge along a chain, and a prefix only merges within its note (the web's output)")
    func shortFormsMerge() {
        // "ritual" becomes "ritual tiesto", which becomes "ritual tiesto remix"; the second note's "ritual"
        // follows by exact text. "Wasted - tiesto" has the title hint "Wasted" but sits in another note.
        let parsed = NotesParser.parse(notes: [
            "ritual > Wasted\nritual tiesto > x y z\nritual tiesto remix", "ritual > b", "Wasted - tiesto > c",
        ])
        #expect(parsed.refs.map(\.id) == ["r1", "r3", "r4", "r6", "r7", "r8"])
        #expect(parsed.refs.map(\.query) == ["Wasted", "x y z", "ritual tiesto remix", "b", "Wasted tiesto", "c"])
        #expect(pairs(parsed) == [
            "ritual tiesto remix > Wasted", "ritual tiesto remix > x y z", "ritual tiesto remix > b", "Wasted tiesto > c",
        ])
    }

    @Test("Empty input gives nothing")
    func empty() {
        #expect(NotesParser.parse("") == ParsedNotes(refs: [], links: [], skipped: []))
        #expect(NotesParser.parse(notes: []) == ParsedNotes(refs: [], links: [], skipped: []))
        #expect(NotesParser.splitNotes(" \n\n\n ").isEmpty)
    }
}

/// Paste Notes' review turned "Lady (Hear Me Tonight) mashup" into the song "Lady mashup", with the
/// parenthesised words as the link's note (art director's walk, 2026-11-24). The titles here are invented.
///
/// The rules: a "(...)" with words after it in its segment is part of the title, since a note goes after
/// the song; a key ("in Gflat"), 🔥 or "?" after it are decorations, not words. A "(...)" of only version
/// words ("Remix", "Extended Mix", "Radio Edit", "feat. Mira Vale", "Mira Vale Remix") after the song's own
/// words is part of the title too: it names the version and helps matching it; any other parenthetical after
/// the song is a note. A last word "mashup" (or "mash-up") isn't part of the name: it makes the link into
/// that song a mashup, as "x" does. The web treats every parenthetical as a note.
@Suite("Notes parser: a title's own parentheses and a trailing mashup")
struct NotesParserTitleTests {
    private func parse(_ note: String) -> ParsedNotes {
        NotesParser.parse(notes: [note])
    }

    // MARK: - Parentheses that are the title's

    @Test("A title's own parentheses stay in the title when the line says mashup")
    func parenthesesBeforeMashup() throws {
        let parsed = parse("Lantern Road (Night Bus Edit) mashup")
        #expect(parsed.refs.map(\.query) == ["Lantern Road (Night Bus Edit)"])
        #expect(parsed.refs.map(\.raw) == ["Lantern Road (Night Bus Edit)"])
        #expect(parsed.links.isEmpty)
    }

    @Test("The same inside a chain: the title whole, the link a mashup, no note")
    func parenthesesInAChain() throws {
        let parsed = parse("Paper Comets > Lantern Road (Night Bus Edit) mashup")
        #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road (Night Bus Edit)"])
        #expect(pairs(parsed) == ["Paper Comets x Lantern Road (Night Bus Edit)"])
        let link = try #require(parsed.links.first)
        #expect(link.kind == .mashup)
        #expect(link.notes.isEmpty)
    }

    @Test("Words after a parenthetical make it part of the title, with no mashup in sight")
    func parenthesesWithWordsAfter() {
        let parsed = parse("Lantern Road (Night Bus Edit) Odd Harbour > Paper Comets")
        #expect(parsed.refs.map(\.query) == ["Lantern Road (Night Bus Edit) Odd Harbour", "Paper Comets"])
        #expect(pairs(parsed) == ["Lantern Road (Night Bus Edit) Odd Harbour > Paper Comets"])
    }

    @Test("A title's parentheses aren't split by a slash or an x inside them")
    func separatorsInsideTheTitle() {
        let parsed = parse("Paper Comets > Lantern Road (Night Bus x Odd Harbour / Edit) mashup")
        #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road (Night Bus x Odd Harbour / Edit)"])
        #expect(parsed.links.count == 1)
    }

    @Test("A title's parentheses and a key, a rating or a question mark after the mashup word")
    func parenthesesWithDecorations() throws {
        let keyed = parse("Paper Comets > Lantern Road (Night Bus Edit) mashup in Gflat 🔥🔥🔥")
        #expect(keyed.refs.map(\.query) == ["Paper Comets", "Lantern Road (Night Bus Edit)"])
        #expect(pairs(keyed) == ["Paper Comets x Lantern Road (Night Bus Edit) *3 [In G♭]"])
        let tentative = parse("Paper Comets > Lantern Road (Night Bus Edit) mashup?")
        #expect(pairs(tentative) == ["Paper Comets x Lantern Road (Night Bus Edit) ?"])
    }

    // MARK: - A trailing mashup

    @Test("A last word mashup, lowercase or as mash-up, isn't part of the name and makes the link a mashup")
    func trailingMashup() throws {
        for word in ["mashup", "mash-up"] {
            let parsed = parse("Paper Comets > Lantern Road \(word)")
            #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road"], "\(word)")
            #expect(pairs(parsed) == ["Paper Comets x Lantern Road"], "\(word)")
            #expect(parsed.links.first?.kind == .mashup, "\(word)")
        }
    }

    @Test("The marker takes the key and the rating either side of it, and keeps the transitions around it")
    func markerWithKeysAndChains() throws {
        let before = parse("Paper Comets > Lantern Road mashup in Gflat")
        #expect(pairs(before) == ["Paper Comets x Lantern Road [In G♭]"])
        let after = parse("Paper Comets > Lantern Road in Gflat mashup")
        #expect(pairs(after) == ["Paper Comets x Lantern Road [In G♭]"])
        // The next hop is an ordinary transition out of the mashup's song.
        let chain = parse("Paper Comets > Lantern Road mashup 🔥🔥 > Odd Harbour")
        #expect(pairs(chain) == ["Paper Comets x Lantern Road *2", "Lantern Road > Odd Harbour"])
        // A continuation line carries on from the line before.
        let carried = parse("Paper Comets > Odd Harbour\n> Lantern Road mashup")
        #expect(pairs(carried) == ["Paper Comets > Odd Harbour", "Odd Harbour x Lantern Road"])
    }

    @Test("With a mashup separator already there, the marker only leaves the name")
    func markerBesideSeparator() {
        let parsed = parse("Paper Comets x Lantern Road mashup")
        #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road"])
        #expect(pairs(parsed) == ["Paper Comets x Lantern Road"])
    }

    @Test("A first song with the marker leaves the name; there's no link into it to mark")
    func markerOnTheFirstSong() {
        let parsed = parse("Lantern Road mashup > Paper Comets")
        #expect(parsed.refs.map(\.query) == ["Lantern Road", "Paper Comets"])
        #expect(pairs(parsed) == ["Lantern Road > Paper Comets"])
    }

    @Test("A song that is just Mashup, or a name that ends in it, is a song")
    func mashupAsAName() {
        let alone = parse("Paper Comets > Mashup")
        #expect(alone.refs.map(\.query) == ["Paper Comets", "Mashup"])
        #expect(pairs(alone) == ["Paper Comets > Mashup"])
        let part = parse("Paper Comets > Lantern Road Mashups")
        #expect(part.refs.map(\.query) == ["Paper Comets", "Lantern Road Mashups"])
        let joined = parse("Paper Comets > Lantern Roadmashup")
        #expect(joined.refs.map(\.query) == ["Paper Comets", "Lantern Roadmashup"])
        let inside = parse("Paper Comets > Mashup Lantern Road")
        #expect(inside.refs.map(\.query) == ["Paper Comets", "Mashup Lantern Road"])
    }

    // MARK: - Look-alikes that keep working

    @Test("A real note in parentheses after the title is still the link's note")
    func trailingNote() throws {
        let parsed = parse("Paper Comets > Lantern Road (long blend)")
        #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road"])
        #expect(pairs(parsed) == ["Paper Comets > Lantern Road [long blend]"])
        #expect(try #require(parsed.links.first).notes == [.text("long blend")])
    }

    // MARK: - Version parentheticals are the song's

    /// A trailing "(...)" made only of version words names the version of the song and helps matching it, so
    /// it stays in the title; any other parenthetical stays a note.
    @Test("A trailing parenthetical of version words in Title Case belongs to the song")
    func versionParentheses() {
        for version in [
            "Remix", "Extended Mix", "Radio Edit", "Club Mix", "Dub", "Dub Mix", "VIP", "VIP Mix", "Rework", "Bootleg", "Original Mix",
            "Original", "Instrumental", "Acapella", "A Cappella", "Version", "Live", "Extended", "Radio", "Edit",
            "2011 Remaster", "Remastered 2024", "EXTENDED MIX", "Radio Edit, Club Mix", "Reprise",
        ] {
            let parsed = parse("Paper Comets > Lantern Road (\(version))")
            #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road (\(version))"], "\(version)")
            #expect(pairs(parsed) == ["Paper Comets > Lantern Road (\(version))"], "\(version)")
            #expect(parsed.links.first?.notes.isEmpty == true, "\(version)")
        }
    }

    @Test("A remixer's name before Remix, Edit and the other credits is part of the version; so is feat. with names")
    func creditedVersions() {
        for version in [
            "Mira Vale Remix", "Odd Harbour Edit", "Juno Park Extended Mix", "Mira Vale & Odd Harbour Remix",
            "Juno Park Rework", "Odd Harbour VIP Mix", "Tiësto Dub Mix", "feat. Mira Vale", "ft. Odd Harbour", "ft Juno Park & Mira Vale",
            "featuring Mira Vale", "Feat. Mira Vale", "Radio Edit feat. Mira Vale", "Mira Vale Remix ft. Odd Harbour",
        ] {
            let parsed = parse("Paper Comets > Lantern Road (\(version))")
            #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road (\(version))"], "\(version)")
            #expect(parsed.links.first?.notes.isEmpty == true, "\(version)")
        }
    }

    @Test("Any other parenthetical stays a note, version-looking words in a sentence included")
    func otherParenthesesStayNotes() {
        for note in [
            "chill", "long blend", "cold start", "too long", "Remix it later", "play after the drop", "Remix?", "maybe feat", "feat.",
            "feat", "2011", "Mira Vale", "smooth mix", "long mix", "quick edit", "2 min mix", "the mix", "live", "cover", "dub",
            "extended mix", "mira vale remix", "a cappella", "rEmIx", "One Two Three Four Five Six Remix", "Live at the roof", "Mashup of the two", "slow",
        ] {
            let parsed = parse("Paper Comets > Lantern Road (\(note))")
            #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road"], "\(note)")
            #expect(parsed.links.first?.notes == [.text(note)], "\(note)")
        }
    }

    @Test("A version and a note together: the version stays in the title, the note goes on the link")
    func versionAndNote() {
        let parsed = parse("Paper Comets > Lantern Road (Radio Edit) (long blend)")
        #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road (Radio Edit)"])
        #expect(pairs(parsed) == ["Paper Comets > Lantern Road (Radio Edit) [long blend]"])
        let reversed = parse("Paper Comets > Lantern Road (long blend) (Radio Edit)")
        #expect(reversed.refs.map(\.query) == ["Paper Comets", "Lantern Road (Radio Edit)"])
        #expect(pairs(reversed) == ["Paper Comets > Lantern Road (Radio Edit) [long blend]"])
        let twice = parse("Paper Comets > Lantern Road (Radio Edit) (feat. Mira Vale)")
        #expect(twice.refs.map(\.query) == ["Paper Comets", "Lantern Road (Radio Edit) (feat. Mira Vale)"])
    }

    @Test("A version keeps its place beside a key, a rating, a question mark and the mashup word")
    func versionWithDecorations() {
        let keyed = parse("Paper Comets > Lantern Road (Extended Mix) in Gflat 🔥🔥")
        #expect(keyed.refs.map(\.query) == ["Paper Comets", "Lantern Road (Extended Mix)"])
        #expect(pairs(keyed) == ["Paper Comets > Lantern Road (Extended Mix) *2 [In G♭]"])
        let tentative = parse("Paper Comets > Lantern Road (Remix)?")
        #expect(pairs(tentative) == ["Paper Comets > Lantern Road (Remix) ?"])
        let mashup = parse("Paper Comets > Lantern Road (Remix) mashup")
        #expect(pairs(mashup) == ["Paper Comets x Lantern Road (Remix)"])
        // In a chain, each hop's version stays with its own song.
        let chain = parse("Paper Comets (Radio Edit) > Lantern Road (Dub) > Odd Harbour (feat. Mira Vale)")
        #expect(chain.refs.map(\.query) == ["Paper Comets (Radio Edit)", "Lantern Road (Dub)", "Odd Harbour (feat. Mira Vale)"])
        #expect(chain.links.count == 2 && chain.links.allSatisfy { $0.notes.isEmpty })
    }

    @Test("A version with no song before it names nothing")
    func versionWithoutASong() {
        #expect(parse("(Remix)").refs.isEmpty)
        #expect(parse("Paper Comets > (Remix)").refs.map(\.query) == ["Paper Comets"])
        #expect(parse("(Remix) (Extended Mix)").refs.isEmpty)
    }

    @Test("A real note after a title that has a version in its own words is still the note")
    func trailingNoteAfterVersionWords() {
        let parsed = parse("Paper Comets > Lantern Road Remix (long blend)")
        #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road Remix"])
        #expect(pairs(parsed) == ["Paper Comets > Lantern Road Remix [long blend]"])
    }

    @Test("A key, a rating, a question mark or more parentheses after a note don't turn it into the title")
    func decorationsAfterANote() {
        #expect(pairs(parse("Paper Comets > Lantern Road (long blend) in Gflat")) == ["Paper Comets > Lantern Road [long blend; In G♭]"])
        #expect(pairs(parse("Paper Comets > Lantern Road (long blend) 🔥🔥")) == ["Paper Comets > Lantern Road *2 [long blend]"])
        #expect(pairs(parse("Paper Comets > Lantern Road (long blend)?")) == ["Paper Comets > Lantern Road ? [long blend]"])
        #expect(pairs(parse("Paper Comets > Lantern Road (long blend) (cold start)")) == ["Paper Comets > Lantern Road [long blend; cold start]"])
        let tentative = parse("Lantern Road (> Odd Harbour?)")
        #expect(pairs(tentative) == ["Lantern Road > Odd Harbour ?"])
    }

    @Test("Parentheses that are empty, start with a question mark or nest still go where they went")
    func oddParentheses() {
        #expect(pairs(parse("Paper Comets > Lantern Road (   ) mashup")) == ["Paper Comets x Lantern Road"])
        #expect(parse("Paper Comets > Lantern Road (   ) mashup").refs.map(\.query) == ["Paper Comets", "Lantern Road"])
        #expect(parse("Paper Comets > Lantern Road (?? maybe) mashup").refs.map(\.query) == ["Paper Comets", "Lantern Road"])
        #expect(parse("Paper Comets > Lantern Road (> Odd Harbour?) mashup").refs.map(\.query) == ["Paper Comets", "Lantern Road", "Odd Harbour"])
    }
}


/// The review's probe of the version-parenthetical and mashup-marker change (2026-11-25): cases that parsed
/// well before it and broke, each checked here against the parser and, where a library song is in play, the
/// matcher. The titles are invented. The rules: only a parenthetical written like a release credit stays in
/// the title; a note before a mashup separator is still a note; the dash split ignores trailing versions; and
/// only a lowercase "mashup" or "mash-up" is the marker.
@Suite("Notes parser: lowercase notes, mashup separators, dashes and capitalised Mashup")
struct NotesParserRegressionTests {
    private func parse(_ note: String) -> ParsedNotes {
        NotesParser.parse(notes: [note])
    }

    private static let library = [
        song("Saving Up", "Dom Dolla", apple: "1"),
        song("Ritual", "Tiësto, Jonita Gandhi", apple: "2"),
        song("Lantern Road", "Mira Vale", apple: "3"),
        song("Paper Comets", "Odd Harbour", apple: "5"),
    ]

    private static func song(_ title: String, _ artist: String, apple: String) -> Song {
        Song(id: SongID.preferred(appleMusicId: apple, isrc: nil, fileFingerprint: nil), title: title, artist: artist, appleMusicId: apple)
    }

    /// The library title a note's reference resolves to.
    private func matched(_ raw: String, in note: String) -> String? {
        let matching = NoteMatching(librarySongs: Self.library)
        guard let ref = parse(note).refs.first(where: { $0.raw == raw }) else { return nil }
        return matching.libraryMatch(for: ref).song?.title
    }

    @Test("A lowercase descriptive parenthetical is a note, not a version")
    func lowercaseNotes() throws {
        for note in ["smooth mix", "long mix", "quick edit", "2 min mix", "the mix", "live", "cover", "dub", "vip", "extended mix"] {
            let parsed = parse("Paper Comets > Lantern Road (\(note))")
            #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road"], "\(note)")
            #expect(parsed.links.first?.notes == [.text(note)], "\(note)")
        }
        #expect(matched("Saving Up", in: "Ritual > Saving Up (smooth mix)") == "Saving Up")
        #expect(matched("Saving Up", in: "Saving Up (long mix) > Ritual") == "Saving Up")
        #expect(matched("Saving Up", in: "Ritual > Saving Up (quick edit)") == "Saving Up")
    }

    @Test("Tonight's versions still stay in the title")
    func versionsHold() {
        for version in ["Extended Mix", "Mira Vale Remix", "Odd Harbour Edit", "Live", "VIP", "feat. Mira Vale"] {
            let parsed = parse("Paper Comets > Lantern Road (\(version))")
            #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road (\(version))"], "\(version)")
        }
    }

    @Test("A note before a mashup separator is the link's note, not the title's")
    func noteBeforeSeparator() throws {
        for separator in ["x", "vs", "+", "/", "×"] {
            let parsed = parse("Ritual (long blend) \(separator) Saving Up")
            #expect(parsed.refs.map(\.query) == ["Ritual", "Saving Up"], "\(separator)")
            #expect(parsed.links.first?.kind == .mashup, "\(separator)")
            #expect(parsed.links.first?.notes == [.text("long blend")], "\(separator)")
        }
        #expect(matched("Ritual", in: "Ritual (long blend) x Saving Up") == "Ritual")
        // A version before the separator is still the title's.
        let version = parse("Ritual (Extended Mix) x Saving Up")
        #expect(version.refs.map(\.query) == ["Ritual (Extended Mix)", "Saving Up"])
        // And words after a note with no separator in between still make it the title's.
        #expect(parse("Lantern Road (Night Bus Edit) Odd Harbour > Paper Comets").refs.first?.query == "Lantern Road (Night Bus Edit) Odd Harbour")
    }

    @Test("A note before a trailing lowercase mashup is a note; a title's own parenthetical stays")
    func noteBeforeMashupMarker() throws {
        let parsed = parse("Paper Comets (so good) mashup > Lantern Road")
        #expect(parsed.refs.map(\.query) == ["Paper Comets", "Lantern Road"])
        let atEnd = parse("Paper Comets > Lantern Road (so good) mashup")
        #expect(atEnd.refs.map(\.query) == ["Paper Comets", "Lantern Road"])
        #expect(atEnd.links.first?.kind == .mashup)
        #expect(atEnd.links.first?.notes == [.text("so good")])
        let keyed = parse("Paper Comets > Lantern Road (so good) mashup in Gflat")
        #expect(keyed.refs.map(\.query) == ["Paper Comets", "Lantern Road"])
        let own = parse("Paper Comets > Lantern Road (Hear Me Tonight) mashup")
        #expect(own.refs.map(\.query) == ["Paper Comets", "Lantern Road (Hear Me Tonight)"])
        #expect(own.links.first?.kind == .mashup)
    }

    @Test("A version after Title - Artist leaves the artist hint clean, and the song still matches")
    func dashWithVersion() {
        for version in ["Extended Mix", "Radio Edit", "Mira Vale Remix"] {
            let parsed = parse("Ritual > Lantern Road - Mira Vale (\(version))")
            let ref = parsed.refs[1]
            #expect(ref.titleHint == "Lantern Road", "\(version)")
            #expect(ref.artistHint == "Mira Vale", "\(version)")
            #expect(ref.query == "Lantern Road Mira Vale (\(version))", "\(version)")
            #expect(matched(ref.raw, in: "Ritual > Lantern Road - Mira Vale (\(version))") == "Lantern Road", "\(version)")
        }
        let stacked = parse("Lantern Road - Mira Vale (Radio Edit) (Dub) > Ritual").refs[0]
        #expect(stacked.artistHint == "Mira Vale")
        // A note in parentheses isn't a version: it was never in the reference.
        let plain = parse("Lantern Road - Mira Vale > Ritual").refs[0]
        #expect(plain.titleHint == "Lantern Road" && plain.artistHint == "Mira Vale")
        // Nothing but a version: no dash, no hints.
        #expect(parse("Lantern Road (Extended Mix) > Ritual").refs[0].titleHint == nil)
    }

    @Test("A capitalised Mashup at the end of a title is part of the title")
    func capitalisedMashup() {
        for title in ["The Mashup", "Bootie Mashup", "Lantern Road Mashup", "Lantern Road MASHUP", "Lantern Road Mash-Up"] {
            let parsed = parse("Paper Comets > \(title)")
            #expect(parsed.refs.map(\.raw) == ["Paper Comets", title], "\(title)")
            #expect(parsed.links.first?.kind == .transition, "\(title)")
        }
        let lower = parse("Paper Comets > Bootie mashup")
        #expect(lower.refs.map(\.query) == ["Paper Comets", "Bootie"])
        #expect(lower.links.first?.kind == .mashup)
    }
}

/// A pasted list's first line (2026-11-28). The web reads a first line with no separators, in a note of several
/// lines, as the note's title. A list pasted from Exportify, Music or a notes app starts with a song, though, so
/// a line that reads as a song is a song: a list marker, or "Title - Artist" with no chains elsewhere in the
/// note. The names here are invented.
@Suite("Notes parser: a pasted list's first line")
struct NotesParserFirstLineTests {
    private func parse(_ note: String) -> ParsedNotes {
        NotesParser.parse(notes: [note])
    }

    @Test("A list of Title - Artist lines keeps its first song")
    func dashedList() {
        let parsed = parse("Lantern Road - Mira Vale\nPaper Comets - Ode Lane\nRitual - The Sevens")
        #expect(parsed.skipped.isEmpty)
        #expect(parsed.refs.map(\.raw) == ["Lantern Road - Mira Vale", "Paper Comets - Ode Lane", "Ritual - The Sevens"])
        #expect(parsed.refs.first?.titleHint == "Lantern Road" && parsed.refs.first?.artistHint == "Mira Vale")
    }

    @Test("Artist - Title lines and an en dash read the same")
    func artistFirstAndEnDash() {
        let parsed = parse("Mira Vale – Lantern Road\nOde Lane - Paper Comets")
        #expect(parsed.skipped.isEmpty)
        #expect(parsed.refs.count == 2)
    }

    @Test("A bulleted or numbered first line is a list item, not a title")
    func bulletedList() {
        for first in ["- Lantern Road", "• Lantern Road", "1. Lantern Road", "2) Lantern Road"] {
            let parsed = parse("\(first)\nPaper Comets\nRitual")
            #expect(parsed.skipped.isEmpty, "\(first)")
            #expect(parsed.refs.map(\.raw) == ["Lantern Road", "Paper Comets", "Ritual"], "\(first)")
        }
    }

    @Test("A plain first line above a list is still its title")
    func plainTitle() {
        let parsed = parse("Friday warmup\nLantern Road - Mira Vale\nPaper Comets - Ode Lane")
        #expect(parsed.skipped.map(\.text) == ["Friday warmup"])
        #expect(parsed.skipped.first?.reason == .title)
        #expect(parsed.refs.count == 2)
    }

    @Test("A title with a dash is still a title when the note chains songs below it")
    func dashedTitleAboveChains() {
        let parsed = parse("Friday - warmup\nRitual > Lantern Road\nLantern Road > Paper Comets")
        #expect(parsed.skipped.map(\.text) == ["Friday - warmup"])
        #expect(parsed.links.count == 2)
    }

    @Test("A single line is a song whatever it looks like")
    func singleLine() {
        let parsed = parse("Lantern Road - Mira Vale")
        #expect(parsed.skipped.isEmpty)
        #expect(parsed.refs.count == 1)
    }

    @Test("Nick's notes are unchanged: their one title is still skipped")
    func nicksNotesUnchanged() {
        let parsed = NotesParser.parse(notes: NickNotes.notes)
        #expect(parsed.skipped.map(\.text) == ["Dj and such"])
        #expect(parsed.refs.count == 40 && parsed.links.count == 15)
    }
}
