# Whole names: no "…" in a name

**For 1.1 (part) and 1.2 (the rest).** Written 2026-12-02, early, by the art director, from Codex's read-only audit (build/codex/ellipsis-audit-report.md in the main checkout, at 7202dde). The house rule (art-bar.md, the store gate): a name reads whole or isn't drawn. A song's title, an artist, a set's name. A note the person wrote may still end where the app cuts it; it's theirs, and its full text is a tap away.

## The rule, in order

When a row's text doesn't fit:
1. **The facts move first.** Key, BPM, rating and marks go on a line of their own under the names, instead of beside them.
2. **The title wraps** at word breaks, with no line cap. A single unbroken token wider than the row shrinks to 85%, then breaks between characters. That's the one case allowed to break inside a word.
3. **Secondary text gives way whole.** An artist credit wraps to two lines. If it would need a third, it's left out entirely, never cut, and VoiceOver still reads it. A relation line ("Key +1, ≈+0.8%") keeps whole clauses, like Try Next's reasons (ReasonClauseSelection).
4. **The row grows.** Taller rows are the cost, and they're fine: a DJ reads every word of a name they're about to play.

## In 1.1 (cut Thursday 18:00)

Four screens. Each change stays inside its rows, and each screen is gated on the phone at the default size and AX1, with the audit's two long titles (37 and 34 characters) and a long artist credit.

| Audit # | Where | Do |
|---|---|---|
| 10 | Paste Notes and Read Screenshots: Link Them in Order rows (PasteNotesReview.swift:401, 405), and the review's song rows (:166, :193, :197) | When From → Into won't fit on one line, use the stacked branch at every size: From on the first line with the rating at its trailing edge, then → Into under it, each title wrapping whole. The song rows' titles wrap whole and their artists follow rule 3. The source line is the person's own text, so it wraps to two lines and may end there. |
| 6 | The Song page: Mixes Into and Comes From (TransitionRow.swift:114, 118), and Try Next's title and artist (SongDetail.swift:339, 343) | Rules 1 to 3. The facts go below when the name doesn't fit beside them. |
| 5 | The transition page's header (TransitionHeader.swift:76, 80) | Two lines per side. If either side still doesn't fit, switch to the stacked header (From over Into) the AX sizes already use, each side wrapping whole. |
| 9 | Jot: the picked From and Into chips, and the results (JotSheet.swift:1319, 1329, 1393, 1438–1472) | Chips: the title wraps whole, the facts move under it, and the artist follows rule 3. Results: the same; fewer rows above the keyboard is the accepted cost. An "Add …" row shows what was typed, whole. |

## In 1.2, with a density pass

The Library rows on iPhone, the iPad and Mac Library table, the song picker, set rows, the live Star Map's names at the default size (120 pt in Constellations, 96 in the Wheel), and Booth's Could Work and options. These set the density of the whole app and Booth's four layouts. Each needs its own spec for how many rows a screen shows, and a measured pass on every device. The live map takes map-larger-text.md's "two lines before none" at the default size too.
