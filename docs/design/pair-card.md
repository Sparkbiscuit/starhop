# The pair card: "Will these mix?"

**For 1.1.** Written 2026-12-01, late night, by the art director. Art director's calls; Nick may overrule. The share card's sibling (share-card.md): the same 1080 × 1920 picture, the same sky, type and footer, for two songs and the mix check's answer. Free, never behind Pro. Marketing's read: it's the launch-week hook, a question every DJ has asked, with the app's answer.

## What it shows

The card asks the question as its title and answers it underneath, in the app's own words:

| Line | Type | Ink | Where |
|---|---|---|---|
| The question | 24 pt bold | ink1 | baseline 100 pt; two lines at most |
| The map band | the two stars and their hop | | 24 pt under the question's last baseline, to 24 pt above the verdict's cap top |
| The verdict | 34 pt semibold | its band's colour, or ink1 for Proven | baseline 420 pt |
| The reason | 17 pt regular, 22 pt apart | ink2 | first baseline 26 pt under the verdict's; three lines at most |
| "Made with" and the wordmark; "Free on the App Store" | as share-card.md | | baselines 536 and 554 pt |

Margins 22 pt, SF Pro, the captions' faint shadow on every line, as the share card. The safe zones hold (the question's cap top at 83 pt or lower).

**The question:** `pairCard.title` "Will %1$@ mix into %2$@?". One line if it fits; else broken before "mix into", so the second song reads whole on line 2 ("Will Glasshouse / mix into Low Orbit?"). A title too long even so is cut at the end of each name with an ellipsis, keeping the question mark.

**The map band:** the share card's layers for a path of two (StarMapSnapshot): the night, the sky, the lane at 3 times, the chart with the hop lit in the two keys' colours (gold for neither), both stars' names on and no others, the chart's mask over the type. The camera frames the two stars with 30 pt at the sides and 24 pt top and bottom, between 0.65× and 1.2×, so a near pair sits at 1.2× in the band's middle with its neighbours around it.

**The verdict and the reason,** exactly as the Song page's Try Next row says them, so the card never explains anything the app doesn't:
- **Should work:** "Should work" in `bandGood`.
- **Needs a trick:** "Needs a trick" in `bandTrick`; the reason starts with the trick as the app names it ("a cut", "a key shift", "ride the pitch"), then the rest.
- **Worth a try:** "Worth a try" in `bandTrick`.
- **Hard:** "Hard" in `bandHard`. **Unlikely:** "Unlikely" in `bandHard`. Shared as honestly as the good ones; "No" is an answer too.
- **Proven** (the pair is a saved transition that's been tested or played): `pairCard.proven` "Proven" in `ink1`, the rating star after it at 30 pt with its points lit (the card's one gold thing), and the reason is the technique ("Echo Out") or nothing. An idea not yet tried shows the mix check's band, not Proven.
- **The reason's basis** ("based on key only" and the rest) stays when the app shows it: a card from missing tempos says so.

**The message** with the image: `pairCard.message` "Will these mix? Made with Starhop:" and the share link for the two songs as a path (share-links.md, `"k": "path"`). The file name: "Glasshouse into Low Orbit.png".

## Where it's offered

1. **The Song page's Try Next rows,** where the mix check answers: the row's context menu (long press; right click on the Mac) gains `pairCard.share` "Share as Image" first, with `square.and.arrow.up`, then a divider and the menu as it is.
2. **The transition page** (TransitionEditor, the sheet): a Share button, `square.and.arrow.up`, in the toolbar's leading group on iPhone and iPad and in the header row on the Mac, as Find a Path's. VoiceOver "Share", help "Share as an image". It shows Proven when the transition has been tried, else its band.
3. **The Mac's Transition menu:** "Share as Image…" for the selected transition.

Not in Jot (it's for catching a mix, quickly) and not in Booth (it's for the night).

## Words (new)

| Key | English | Comment |
|---|---|---|
| pairCard.title | Will %1$@ mix into %2$@? | The pair card's question. The first song, then the second. |
| pairCard.proven | Proven | The pair card's verdict for a transition that's been tested or played. |
| pairCard.message | Will these mix? Made with Starhop: | The text sent with the pair card; the link follows. |
| pairCard.share | Share as Image | Try Next row's context menu, and the Mac's Transition menu with an ellipsis. |

The verdict and reason words are the mix check's own (`mixcheck.band.*`, `mixcheck.reason.*`, `mixcheck.trick.*`).

## Checking it

A Debug flag as the share card's: `-StarhopPairCard <png> -StarhopPairCardSongs "<title>|<title>"`, through the demo store. Cases: Glasshouse into Low Orbit (Proven, 5 points); a Should work, a Needs a trick (a key shift), a Worth a try, a Hard and an Unlikely pair from the demo; a pair with a tempo missing (the basis line); two long titles (the break, then the ellipsis); the same picture from the phone, the iPad and the Mac. The art director gates them against the share card: the same sky, the same type, one gold thing at most.

## The gate (2026-12-01, night): not yet

At main b5748e6 (ad-m3/build/gate-11/n/pc-*):
- **Near pairs pass:** Glasshouse into Low Orbit (Proven, the star, "Blend"), and two Should works. The phone, the iPad and the Mac draw the same picture. The faint chart under the verdict is the family's 18% mask, so it stays.
- **Far pairs overflow the band.** The card kept the share card's 0.65× zoom floor (`zoomsOutFreely: false`), so the hop and both names ran through the question and the verdict. The fix: no floor on the pair card, so the band always holds both stars and both names, still at most 1.2×. The two names are never drawn smaller than their size at 1×.
- **The reason ends in "…"** when it's long. The three lines are built from the reason's clauses instead: the opening clause first, the basis last, the ones between in order while they fit, and a clause that doesn't fit is left out whole.
