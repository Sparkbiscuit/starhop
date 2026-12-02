import Testing
import StarhopCore

/// docs/design/rows.md, The saved line at large sizes: the technique and the note give way whole, from the end.
@Suite("A set's saved line: its parts give way whole, from the end")
struct SavedLinePartsTests {
    @Test("The note shortens a word at a time, then goes; then the technique goes whole")
    func techniqueAndNote() {
        #expect(SavedLineParts.candidates(fact: "Echo Out", note: "warm-up into the first peak") == [
            "Echo Out, warm-up into the first peak",
            "Echo Out, warm-up into the first\u{2026}",
            "Echo Out, warm-up into the\u{2026}",
            "Echo Out, warm-up into\u{2026}",
            "Echo Out",
            "",
        ])
    }

    /// The Nick pass's line: "In G♭" was cut to "I". It reads whole or not at all: "In…" read as noise (the gate after
    /// nickfix-c), so a shortened note keeps two words at least.
    @Test("A note ends in an ellipsis only after two whole words at least, else it's left out")
    func noteAlone() {
        #expect(SavedLineParts.candidates(fact: nil, note: "In G\u{266D}") == ["In G\u{266D}", ""])
        #expect(SavedLineParts.candidates(fact: nil, note: "In G\u{266D} minor") == ["In G\u{266D} minor", "In G\u{266D}\u{2026}", ""])
        // One word: whole or nothing.
        #expect(SavedLineParts.candidates(fact: nil, note: "Spinback!") == ["Spinback!", ""])
        #expect(SavedLineParts.candidates(fact: "Blend", note: "Spinback!") == ["Blend, Spinback!", "Blend", ""])
    }

    @Test("A technique alone shows whole or not at all")
    func techniqueAlone() {
        #expect(SavedLineParts.candidates(fact: "Drop Swap", note: nil) == ["Drop Swap", ""])
        #expect(SavedLineParts.candidates(fact: "Drop Swap", note: "  ") == ["Drop Swap", ""])
        #expect(SavedLineParts.candidates(fact: nil, note: nil) == [""])
    }

    @Test("The ellipsis follows a word, not the comma or dash that joined it to the next")
    func joinersGo() {
        let candidates = SavedLineParts.candidates(fact: nil, note: "warm-up, then - the peak")
        #expect(candidates == ["warm-up, then - the peak", "warm-up, then - the\u{2026}", "warm-up, then\u{2026}", ""])
        // A dash isn't a word: "Blend -" cut is "Blend", one word, so it's no candidate.
        #expect(SavedLineParts.candidates(fact: nil, note: "Blend - into the peak") == [
            "Blend - into the peak", "Blend - into the\u{2026}", "Blend - into\u{2026}", "",
        ])
    }

    @Test("A long note is tried whole, then at 20 words down to 2")
    func longNote() {
        let words = (1...30).map { "w\($0)" }
        let candidates = SavedLineParts.candidates(fact: nil, note: words.joined(separator: " "))
        // Whole, then 20 words down to 2, then nothing.
        #expect(candidates.count == 1 + (SavedLineParts.mostNoteWords - SavedLineParts.fewestNoteWords + 1) + 1)
        #expect(candidates[0] == words.joined(separator: " "))
        #expect(candidates[1] == words.prefix(20).joined(separator: " ") + "\u{2026}")
        #expect(candidates[19] == "w1 w2\u{2026}")
        #expect(candidates.last == "")
    }
}
