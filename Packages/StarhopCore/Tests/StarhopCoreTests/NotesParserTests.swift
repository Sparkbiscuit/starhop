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
