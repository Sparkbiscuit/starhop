# Share Tonight (1.2: B11)

**For 1.2.** Written 2026-12-09 by the art director, from docs/plans/1.2.md (B11) and docs/design/1.2-art-director.md. Art director's calls; Nick may overrule, and decision 4 ("Made with Starhop") is his. Nothing is built until Nick has seen the plan. It needs art-gaps 21 first, so a long lit route never stacks names.

**What it is:** a Booth night as a picture, to post the way DJs post a tracklist after a gig. The picture is the route you actually played across your own sky, the place and the date, then the tracklist. It's free, and never behind Pro, like the other cards.

## Where

- **Booth's End sheet:** "Share Tonight" (`square.and.arrow.up`, `ink1`, the sheet's row style) goes under Save as a Set, which stays the primary.
- **Recent Nights:** each night's row gets Share, beside Save as a Set and Resume.
- A night where nothing was mixed in has no Share, as it isn't kept.

## The card

It's the share card's **set layout** (share-card.md), with the night's played order as its set. These are its departures:
- **The title** is the place, if one was typed ("Kiln"). Otherwise it's the night's day ("Friday night").
- **The subtitle** is the date and the count: "Fri, Dec 12 · 14 songs, 2h 10m".
- **The map band** lights the route in played order, as Booth's constellation draws it:
  - mixes saved before tonight are solid;
  - pairs first played tonight are dashed;
  - with no names on the map, as for a set.
- **The list** numbers the songs in played order, title then artist, as the set card's list does. A night longer than 16 songs shows the first 15 and "+ 6 more". The card never shrinks its type to fit.
- **The footer** carries "Made with Starhop" and the link with `?ct=night`, if Nick says yes (decision 4). Without them, it's the link alone.
- **File name:** `Kiln, Dec 12.png`, or `Friday night, Dec 12.png`.

## The place

Before the share sheet, a short sheet shows the card as it will be, with one field above it: "Where was it?" (placeholder "Add the place", optional).
- What's typed becomes the title, live on the card.
- Share opens the system share sheet with the card.
- The place is kept with the night, so Recent Nights and Save as a Set can use it too. A set saved from that night is named "Kiln, Dec 12" in place of "Dec 12 night".
- Nothing is read from location.

## Strings (new)

"Share Tonight" · "Share" · "Where was it?" · "Add the place" · "%@ night" (the weekday, e.g. "Friday night") · "%1$@ · %2$lld songs, %3$@" · "+ %lld more"

## Shots and checks

- The End sheet with Share Tonight.
- Recent Nights' Share.
- The place sheet, empty and typed.
- Cards for a 6-song night, a 14-song night, and a 22-song night with "+ 7 more".
- A night with dashed new pairs.
- The art-gaps 21 check on the 22-song card's map band.
