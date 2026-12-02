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
            "Echo Out, warm-up\u{2026}",
            "Echo Out",
            "",
        ])
    }

    /// The Nick pass's line: "In G♭" was cut to "I". It reads whole, or "In…", or not at all; never a part of a word.
    @Test("A note alone ends in an ellipsis only after a whole word, else it's left out")
    func noteAlone() {
        #expect(SavedLineParts.candidates(fact: nil, note: "In G\u{266D}") == ["In G\u{266D}", "In\u{2026}", ""])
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
        #expect(candidates == ["warm-up, then - the peak", "warm-up, then - the\u{2026}", "warm-up, then\u{2026}", "warm-up\u{2026}", ""])
    }

    @Test("A long note is tried whole, then at 20 words and fewer")
    func longNote() {
        let words = (1...30).map { "w\($0)" }
        let candidates = SavedLineParts.candidates(fact: nil, note: words.joined(separator: " "))
        #expect(candidates.count == 1 + SavedLineParts.mostNoteWords + 1)
        #expect(candidates[0] == words.joined(separator: " "))
        #expect(candidates[1] == words.prefix(20).joined(separator: " ") + "\u{2026}")
        #expect(candidates[20] == "w1\u{2026}")
        #expect(candidates.last == "")
    }
}
