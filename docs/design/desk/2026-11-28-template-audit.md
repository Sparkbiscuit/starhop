# Template audit, 2026-11-28

**Verdict:** six screens beyond Booth carry the same template furniture Nick called out (art-bar.md rule 16, nick-ledger.md N41). Ranked by how many store frames show it and how loudly. Nothing here changes until Booth lands; each fix follows Booth's language (type and stars on black, keys as coloured codes, no boxes, no rails, no pills).

Read from the store frames in build/storeshots/out (iPhone, 6.9", iPad, site), the onboarding and plans shots in shots/, and site/styles.css.

| # | Screen | Store frames | What's template | What it becomes |
|---|---|---|---|---|
| 1 | **Set page** | iPhone 06, iPad 03, 6.9" 06 | A key-coloured rail down the list's leading edge (the "set rows" rail rule 13 used to exempt); a tinted key chip on every row; a row of tinted mix-check chips under every row ("Key +1", "≈+0.9%"); the flow chart in a bordered card. The busiest frame in the set. | Each row led by its star in the gutter, as Booth's options. The order numbers stay (they're the set's own). Key as its coloured code. The mix-check line as Booth's reason line: words, the band word in its colour, no chips. The chart sits on the night with no card. |
| 2 | **Song page** (and the iPad and Mac inspector) | iPhone 03, iPad 06, 6.9" 03 | The stat strip is a bordered box with dividers; Show in Star Map is a filled box; each Mixes Into row is a bordered card with chips. The key is a tinted chip. | The four numbers as type on the night in fixed columns, the key in its colour, no box and no dividers. Show in Star Map as a word with the hop glyph. Mixes Into rows as Booth's option rows (star, title, key, BPM, flames). |
| 3 | **One Song** (and the map's node cards) | iPhone 05, 6.9" 05 | Node cards are allowed as objects (rule 16), but each carries a key-coloured bar along its bottom edge (a rail turned sideways) and a tinted key chip. | Keep the cards; drop the bottom bar and the chip. The star sits by the artwork, the key is its coloured code, and the line into the card already carries the key colour. |
| 4 | **Jot** | iPhone 07, 6.9" 07 | From and Into as two bordered boxes, joined by a vertical key-colour rail with a tinted "Relative ≈+0.8%" chip on it; "12B" and "Mashup" as pills. | From and Into as two song lines, each led by its star, with a hop arc between the stars (Booth's Mixed In language). The relation as words. Played key and Mashup as plain toggles in words. |
| 5 | **Onboarding page 4** | none (first launch) | Five rows, each in its own surface card. | Five rows as type with their glyphs, grouped by space, as Booth's options. |
| 6 | **Library** | iPhone 10, iPad 06, 6.9" 10 | A tinted key chip on every row. Otherwise clean. | The key as its coloured code in its fixed column. |
| 7 | **Plans screen** | none | StoreKit's own picker cards are the system's and stay. Our parts: gold icons on every row, a gold title on each plan card, and the gold ring. Too much gold rather than template. | Row glyphs in `ink2`; the gold only on Try It Free. |
| 8 | **Store frame "Pro" tag** (my design, 78d1190) | iPhone 02, 04; iPad 02, 04 | A surface3 capsule under the caption: a stock pill. | "Pro" in the caption's own type at the end of the line, in goldText, no capsule. visual-system.md changes with it. |
| 9 | **Site** | site | The key list as pills (`.keys li`), the Pro tag pill, and the pricing table in a bordered card. | Keys as coloured codes in a row, Pro as goldText, the table on the night with hairline rules only. |
| 10 | **Star Map nameplate** | iPhone 02, iPad 02 | An object card, allowed. Only the tinted key chip inside it. | The key as its coloured code. |

Not template, kept: system search fields, toolbars, glass controls over content, sheets, the Paste Notes review list, StoreKit's own controls, the store frames' layout.

**The order I'd fix them in, after Booth:** 1 and 2 together (they share the row and the key), then 3 and 10 (the key code everywhere at once), then 4, 6, 8, 9, 5, 7. The key code (no chip) is one shared component (`KeyBadge`), so changing it once clears most of 1, 2, 3, 6 and 10.
