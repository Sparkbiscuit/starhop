# The week card: "This week in Starhop"

**For 1.1.** Written 2026-12-01, night, by the art director. Art director's calls; Nick may overrule. Marketing's sixth ask, for Learning in Public: a DJ posts their week of practice, as people post a run or a book. It's the share card's sibling (share-card.md): the same 1080 × 1920 picture, the same sky, type, margins, safe zones and footer, for the mixes saved in the last seven days. Free, never behind Pro.

## What it counts

Only what the library already records, in the seven days ending today (now minus 7 × 24 h, so Monday's card isn't a one-day week):
- **Transitions saved:** transitions created in the window and not deleted (`createdAt`), ideas included.
- **Of them, tried:** those whose status is now tested or played. The library doesn't record when a mix was tried, so this counts this week's saves as they stand now. It never claims a mix from an older week was tried this week.
- **Songs added** (`addedAt`) and **sets made** (`createdAt`).
- **The best new mix:** the highest-rated transition created in the window, ties to the newest. Only when one is rated three points or more.

No streaks, goals, levels or totals since the start. It's a week of work, said plainly, never a score (the ledger: no gamification; the star means the rating, and only the rating).

## What it shows

| Line | Type | Ink | Where |
|---|---|---|---|
| "This week in Starhop" | 24 pt bold | ink1 | baseline 100 pt |
| The dates, "Nov 25 to Dec 1" | 17 pt | ink2 | 26 pt under it |
| The map band | the whole library's sky | | 24 pt under the dates, to 24 pt above the count's cap top |
| The count, "12 transitions saved" | 34 pt semibold | ink1 | baseline 420 pt |
| What else, "5 tried · 8 new songs · 1 set" | 17 pt | ink2 | 26 pt under the count; parts that are zero are left out |
| The best new mix, "Best new mix: Glasshouse into Low Orbit" and the rating star at 17 pt with its points lit | 17 pt, the titles semibold | ink1, the label ink2 | 22 pt under; left out when there isn't one |
| "Made with" and the wordmark; "Free on the App Store" | as share-card.md | | baselines 536 and 554 pt |

All type has the captions' faint shadow, as on the share card.

**Room above the footer** (the gate, 2026-12-02): the best new mix keeps at least 24 pt between the bottom of its last line and "Made with"'s cap top. When it needs more room (three lines under what else, the long-title demo), the count, what else and the best new mix rise together and the map band's bottom rises with them, still 24 pt above the count's cap top. The title, the dates, the band's top and the footer never move. The best new mix takes at most three lines, stepping down to 15 pt before a fourth (`WeekCardColumn`). **Past three lines at 15 pt** (2026-12-02, the lead's code review): it stays at 15 pt and takes the lines it needs, up to five, and the count, what else and the band rise with it by the same rule. It is never merged into a last line that `Text` cuts. A pair that won't go in five lines leaves the best-mix line out whole, as a week without one does; its two stars stay lit. Gate: two 45-character titles (four lines), 24 pt clear of "Made with".

**The map band** is the share card's layers (StarMapSnapshot), framed on the whole library at Fit:
- **Every star and line,** dimmed to 25%.
- **This week's new stars and transitions** at full strength: stars in their key colours, transitions lit as a path in their keys' colours with the lane at 3×.
- **Names:** the best new mix's two stars only, and only when each name fits on one line. Otherwise neither is drawn; the stars stay lit, and the best-mix line names both songs whole right below (2026-12-02, the card-names gate). The two stars of a mix are neighbours, and at the whole library's zoom two long names stacked into one block of five or six lines across this week's bright lines and stars. Never smaller than at 1×, as on the pair card: the whole library frames at about 0.6×, where they measured 7 pt (the gate, 2026-12-02), so the camera zooms out until they fit between the margins at 11 pt (`CardCamera`'s `namesKeepSize`).
- **The night and the sky** are the share card's own layers (`CardSky`). The whole library zooms far out (the picture at about 0.17× against a path card's 0.5×), so the night's dust keeps a path card's size and spacing there, not shrunk with the chart (the gate, 2026-12-02: at the chart's zoom it went under a pixel and the card sat on flat black). A long set's card gets the same.

A first week, where everything is new, is all lit, and that's the point.

The gold: the rating star on the best new mix is the card's one gold thing.

## Where it's offered

- **The Library's … menu,** after its sort options, behind a divider: `weekCard.share` "Share This Week" with `square.and.arrow.up`.
- **The Mac's File menu,** under Share: "Share This Week", a ShareLink submenu, so no ellipsis.
- **Only when the week has at least one transition saved.** Otherwise the item isn't there: no dead control, no "0 transitions".
- **Not in the sample sky:** nothing shares from it (sample-sky.md).
- **No Sunday prompt, notification, banner or badge.** Marketing can tell people it's there. The app never nudges anyone to post.

**The message** with the image: `weekCard.message` "My week in Starhop:" and the App Store link with `ct=weekcard`. It carries no share link: a week isn't a set. The file name is "Starhop week to Dec 1.png".

## Words (new)

| Key | English | Comment |
|---|---|---|
| weekCard.title | This week in Starhop | The week card's title. |
| weekCard.dates | %1$@ to %2$@ | The week's first and last day, as "Nov 25" and "Dec 1" (the locale's short month and day). |
| weekCard.saved | %lld transitions saved | The count, plural: "1 transition saved". |
| weekCard.tried | %lld tried | Of this week's saved transitions, how many are tested or played now. |
| weekCard.songs | %lld new songs | Plural. |
| weekCard.sets | %lld sets | Plural: "1 set". |
| weekCard.best | Best new mix: %1$@ into %2$@ | The highest-rated transition saved this week. |
| weekCard.share | Share This Week | The Library's … menu and the Mac's File menu. |
| weekCard.message | My week in Starhop: | The text with the image; the App Store link follows. |

The parts of "what else" are joined with " · " in the reader's list style.

## Checking it

A Debug flag like the share card's: `-StarhopWeekCard <png>`, with `-StarhopWeekCardNow yyyy-MM-dd` to set today, through the demo store. The demo's dates may need spreading for a real-looking week, with a made-up spread, never Nick's library. Cases:
- a typical week (12 saved, 5 tried, a set, a best mix at 4 points);
- a first week (everything new);
- a quiet week (1 saved, nothing else; no best mix line);
- long titles in the best mix (it wraps under itself, never "…");
- the same picture from the phone, the iPad and the Mac.

The art director gates it against the share card: the same sky, the same type, one gold thing.

## The gate (2026-12-01, night): not yet

At main a53e960 (ad-m3/build/gate-11/m/wk-*). The layout passes: title, dates, the count, what else, the best mix with its star, the quiet and first weeks. Five fixes:
1. **The sky:** draw the share card's sky layers behind the band; the card was on flat black.
2. **Names on the sky:** two lines, never "…".
3. **The best mix's names:** never smaller than at 1×.
4. **A long best mix:** at least 24 pt above "Made with"; the band gives up the room, the footer and the title never move.
5. **The demo flag:** `-StarhopWeekCardWeek demo` wrote nothing.
- **The re-gate at main ec0b1b2: passes.** The sky's dust never draws finer than on a route card, so a whole-library sky keeps its ground. Names take two lines, never "…". The best mix's names are at 1× (11 pt). A long best mix lifts the count, at least 24 pt clear of the footer. The demo flag moves the demo's dates up to the card's day.

- **The card-names gate at main e3ffeb3e: the best-mix line passes, the sky's names change.** Two 45s go in three lines a point smaller. Two wide 45s take four lines at 15 pt, 24 pt clear of "Made with". A pair past five lines leaves the line out whole, with the stars lit. On the sky, the best mix is named only when each name fits one line (Names, above).
- **The re-gate at main 6ad4b04c: passes.** week-44 and week-45-45-four-lines leave the names off the sky; the best-mix line names both songs whole.
