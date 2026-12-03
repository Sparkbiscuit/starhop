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

The Library rows on iPhone, the iPad and Mac Library table, the song picker, set rows (and the iPad sidebar's set names at accessibility sizes, "Lon…" at AX5), the live Star Map's names at the default size (120 pt in Constellations, 96 in the Wheel), and Booth's Could Work and options, and the transition page's Keys row ("Tidewater (Extended Night Version) plays in" wraps; under N8 the name would cut inside the sentence). These set the density of the whole app and Booth's four layouts. Each needs its own spec for how many rows a screen shows, and a measured pass on every device. The live map takes map-larger-text.md's "two lines before none" at the default size too.

## The gate (2026-12-02, morning): not yet

At main 6c1d23bb, from the builder's shots (whole-names worktree, build/whole-names/: the phone at default and AX1, the iPad's inspector, the long-names fixture). The core passes: on all four screens, every title and artist reads whole or is left out whole, with no "…". Paste Notes' Link Them in Order stacks well, and the transition header and its stacked form read whole on both devices. (The iPad Library table still cuts at the default size; that's the 1.2 pass.) Two rulings and five fixes:

**Rulings (the lead's questions):**
- **Artist credits are two lines or none at every size,** accessibility sizes included, as rule 3 and the nameplate say. At the default size Velvet Static's seven-artist credit is left out, and at AX1 it runs four lines on the phone and five in the iPad's Try Next. A bigger text size shouldn't show more than the default does. The whole credit is on the song's own page, and VoiceOver reads it everywhere.
- **The facts line aligns with the names.** Under the names it's a line of words, not a column. The key code starts at the names' leading edge, at its own width (KeyBadge's fixed minimum width and trailing alignment are for trailing columns only), then the BPM. Today it starts 18 pt in at the default size and 27 pt at AX1. The accessibility-size rows that already do this get the same fix.

**Fixes:**
1. **One order in every row, at every size:** the title, the artists, the facts line (key, BPM, then the flames or rating star), then the relation or the reason. Try Next and Jot's chips already read this way. On the Song page, Mixes Into and Comes From put the relation before the facts at the default size, and at AX1 put the facts first and the star on a line of its own. Jot's Best Matches put the relation before the facts.
2. **Jot's Best Matches: the relation always takes its own line.** Night Ferry's "Key −1, ≈0.0%" runs on after its artist, and at AX1 it reads as one name, "Glass Harbor Key −1".
3. **The facts move below only when what's drawn doesn't fit.** Velvet Static's credit is left out and its title is short, yet its facts sit below (Try Next and Jot, default size). Measure the row without the left-out credit.
4. **Paste Notes' idea row:** with no artist, the status ("Idea") sits right under the title. Today an empty line holds the artist's place, at both sizes.
5. **Jot at accessibility sizes:** "Into" sits tight under the relation line (the chips) and under the arrow (the results). Leave 12 pt above it.

Already in hand: "Mashu / p" at AX1 (the builder).

**The re-gate:** I shoot it myself from main, on the phone at the default size, AX1 and AX3, and the iPad's inspector at AX1, with the long-names fixture.

**The re-gate at main 5f300d1a: passes.** From the builder's UI-test shots (whole-names worktree, build/whole-names/, the long-names fixture): the phone at the default size, AX1 and AX3, and the iPad's inspector at AX1.
- Every row reads title, artists, facts, then relation or reason, at every size.
- The facts start at the names' edge.
- Credits take two lines or none at every size (Velvet Static's is left out at all three).
- Facts sit beside the title when what's drawn fits.
- Jot's relation has its own line, the idea row has no empty line, Into has its 12 pt, and Mashup is whole.
- No "…" in a name on the four screens. The 1.2 density pass takes the rest.

## N8 (2026-12-02, evening)

The Nick pass is right that this spec runs against Nick's own rule. N8 (nick-ledger.md, 2026-11-16) and art-bar.md rule 1 say "one line over a wrap; a name ends in an ellipsis". I wrote "a name reads whole or isn't drawn" from the store frames' gate, and carried it into the app's rows without checking the ledger. The lead has put it to Nick.
- **If he keeps N8:** these four screens' rows go back to one line with "…" for 1.1. Key and BPM sit in one trailing column, and the facts don't move below the names. Kept from this work: the one row order, Jot's relation on its own line, and the idea row's empty line gone.
- **The cards and the map's sky keep whole names either way.** They aren't rows. A card is a picture for people with no tap to finish a cut name, and on the map a cut label is itself a finding (N12).

**Nick kept N8 (the lead, 2026-12-02 evening).** The builder works from "If he keeps N8" above. Two rulings for it:
- **The transition page's header is the page's focus title.** Each side's title takes up to two lines, then ends in "…". Its artists take one line, scaled to 0.95 first, then "…" (N8's focus-card exception; art-bar.md rules 1 and 10). Below accessibility sizes the header is always side by side: the switch to the stacked form when a name doesn't fit goes, so the page keeps one shape whatever the pair. At accessibility sizes the stacked form stays as it passed at 5f300d1a.
- **At accessibility sizes these rows stay as they passed at 5f300d1a:** one column, the title wrapping at word breaks, the credit two lines or none, and the facts as a line of words under the names, starting at their edge, in the one row order. That's 1.0's own accessibility-size form (the Library's SongRow: "names over the badge and BPM, wrapping instead of truncating"; TransitionRow and Paste Notes did the same), so N8 changes these rows only below AX1. One line at every size would leave a name about nine characters at AX5, and four beside a trailing column: less than 1.0 shows.

**Frame 10 (Read Screenshots) fits on one line.** Measured in SF Pro at 17 pt on the 6.3" phone (402 pt), in 1.0's one-line Link Them in Order row: the widest pair, "Copper Sun → Morning Platform", needs 252 of the 340 pt the names get, and the widest song title or artist needs 132 of 288. The 6.9" phone and the iPad are wider. The reshoot confirms it.

**The N8 gate at 518ec9da (worktree-agent-ab42ff29fee4c81df): passes with one fix.** From the builder's shots (build/n8-names/, the long-names fixture): the phone at the default size, AX1 and AX3; the iPad's inspector at the default size and AX1; the AX5 facts shots.
- Below AX1 every title and artist on the four screens takes one line and ends in "…", with key and BPM in one trailing column. The one row order, Jot's relation line, the idea row and Into's 12 pt hold.
- The transition header is side by side at every size below AX1: titles two lines, then "…"; artists one line.
- At AX1 and AX3 the rows are 5f300d1a's, unchanged.

**The fix:** with one short name and one long, the header's two key-and-BPM lines sit at different heights (`-transition-short-default`: Low Orbit's "8A 124" sits about a line above Glasshouse's "9A 125", on the phone and the iPad). Both sides' facts share one line, set by the taller side's names; the names stay top-aligned under the art. One shot of `-transition-short-default` on each device confirms it.

**The builder's five flags:**
1. Velvet Static's credit now ends in "…" at the default size instead of being left out: right under N8, which cuts artists rather than dropping them.
2. Try Next's title takes one line, as Mixes Into and Comes From do above it on the same page. 25c0a48c's two lines predate this; N8 keeps two for a focus card's title only.
3. About 13 to 16 characters of a title in the iPad's inspector: what N8 gives in that column. The 1.2 density pass takes the inspector's width.
4. The Keys row's "Tidewater (Extended Night Version) plays in" wraps: a sentence with a name in it, outside the four screens, as it was before. Left for 1.2 (the name would cut inside the sentence: "Tidewater (Extended Ni… plays in").
5. Paste Notes reading "(Extended Night Version)" as a note: the parser, older than this work, and it reads sensibly. Not an art item.

Accepted without a shot of my own: ee66b283's unknown-stat dash in ink2 (the accessibility audit's contrast fix).

**The header fix at 9f4783ae: passes.** `-transition-short-default` on the phone and the iPad: Low Orbit's "8A 124" and Glasshouse's "9A 125" share one line, the short side's names top-aligned under its art. N8 is through the gate for 1.1.
