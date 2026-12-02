# The pair card: "Will these mix?"

**For 1.1.** Written 2026-12-01, late night, by the art director. Art director's calls; Nick may overrule. The share card's sibling (share-card.md): the same 1080 × 1920 picture, the same sky, type and footer, for two songs and the mix check's answer. Free, never behind Pro. Marketing's read: it's the launch-week hook, a question every DJ has asked, with the app's answer.

## What it shows

The card asks the question as its title and answers it underneath, in the app's own words:

| Line | Type | Ink | Where |
|---|---|---|---|
| The question | 24 pt bold | ink1 | baseline 100 pt; two lines, three for very long titles |
| The map band | the two stars and their hop | | 24 pt under the question's last baseline, to 24 pt above the verdict's cap top |
| The verdict | 34 pt semibold | its band's colour, or ink1 for Proven | baseline 420 pt |
| The reason | 17 pt regular, 22 pt apart | ink2 | first baseline 26 pt under the verdict's; three lines at most |
| "Made with" and the wordmark; "Free on the App Store" | as share-card.md | | baselines 536 and 554 pt |

Margins 22 pt, SF Pro, the captions' faint shadow on every line, as the share card. The safe zones hold (the question's cap top at 83 pt or lower).

**The question:** `pairCard.title` "Will %1$@ mix into %2$@?". One line if it fits; else broken before "mix into", so the second song reads whole on line 2 ("Will Glasshouse / mix into Low Orbit?"). A title too long even so wraps under itself to a third line, and the map band's top moves down by that line. Never "…": a name reads whole or isn't drawn.

**The map band:** the share card's layers for a path of two (StarMapSnapshot): the night, the sky, the lane at 3 times, the chart with the hop lit in the two keys' colours (gold for neither), both stars' names on and no others, the chart's mask over the type. The camera frames both stars and both names inside the band, with 30 pt at the sides and 24 pt top and bottom. It takes whatever zoom that needs (far pairs land near 0.4×), up to 1.2× for a near pair, which then sits in the band's middle with its neighbours around it. The two names are drawn at their 1× size at any zoom, so they stay readable when the camera pulls back.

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
| pairCard.share | Share as Image | Try Next row's context menu, the transition page's Share, and the Mac's Transition menu (a share submenu there, so no ellipsis). |

The verdict and reason words are the mix check's own (`mixcheck.band.*`, `mixcheck.reason.*`, `mixcheck.trick.*`).

## Checking it

A Debug flag as the share card's: `-StarhopPairCard <png> -StarhopPairCardSongs "<title>|<title>"`, through the demo store. Cases: Glasshouse into Low Orbit (Proven, 5 points); a Should work, a Needs a trick (a key shift), a Worth a try, a Hard and an Unlikely pair from the demo; a pair with a tempo missing (the basis line); two long titles (the break, then the ellipsis); the same picture from the phone, the iPad and the Mac. The art director gates them against the share card: the same sky, the same type, one gold thing at most.

## The gate (2026-12-01, night): not yet, then passes (46bd376)

At main b5748e6 (ad-m3/build/gate-11/n/pc-*):
- **Near pairs pass:** Glasshouse into Low Orbit (Proven, the star, "Blend"), and two Should works. The phone, the iPad and the Mac draw the same picture. The faint chart under the verdict is the family's 18% mask, so it stays.
- **Far pairs overflow the band.** The card kept the share card's 0.65× zoom floor (`zoomsOutFreely: false`), so the hop and both names ran through the question and the verdict. The fix: no floor on the pair card, so the band always holds both stars and both names, still at most 1.2×. The two names are never drawn smaller than their size at 1×.
- **The reason ends in "…"** when it's long. The three lines are built from the reason's clauses instead: the opening clause first, the basis last, the ones between in order while they fit, and a clause that doesn't fit is left out whole.
- **The re-gate at main 46bd376: passes.**
  - The five far pairs frame inside the band at 0.36× to 0.45×, clear of the type.
  - Every reason reads whole.
  - Glasshouse into Low Orbit is pixel-identical.
  - Kalimba Rain into Low Orbit and Tidewater into Night Ferry now draw their names at 11 pt (was 7 to 9), and that stands.
  - The question's "…" for very long titles is gone from the spec (above): a third line instead.


## When a name won't fit (2026-12-02, for 1.1)

From the lead's code review. A title too long for two 120 pt lines, or one word wider than 120 pt, left its star unnamed. When the question also fell back to "Will these two mix?", the card named neither song: "Riverbank Strobe (Tide Index Extended Remix)" into another long remix showed a nameless question over two nameless stars. The card's whole subject is those two songs, so it must name both, every time.

- **On every card's still sky** (the pair card, the share card's paths and sets, the week card), a name takes up to three lines at 1×, each 120 pt × the card's name scale, centred as now. Three lines hold about 60 characters. The live Star Map keeps "two lines before none" (map-larger-text.md), where names compete for room; a card names only a few stars.
- **A word wider than a line** shrinks to 85%, then breaks between characters (whole-names.md, rule 2). One long word no longer drops its name.
- **The pair card's two stars always carry their names.** A name that still won't go in three lines takes as many lines as it needs, and the camera frames it, as it already frames every name at 1×. So both songs are always named: in the question when it fits three lines (as now), and on their stars.
- **On the path and week cards,** a name past three lines stays unnamed, as now. The path's list and the best-mix line name those songs in type.
- **Not taken:** a wider measure on cards (names would stop reading as the map's names, and two 160 pt names fill a 316 pt band); the names under the question in its own type (that repeats what the question just failed to hold, and pushes the band down).

**The gate:**
- the pair card with the 44-character remix into a 50-character one;
- a single 20-character word;
- a 70-character title;
- the path card and the week card with a 44-character title.

It passes when both songs are named somewhere on every card, there's no "…", every name is at 1×, and no name crosses the question or the verdict.

**The gate (2026-12-02, at main e3ffeb3e): passes.** The cards are from the builder's shots (card-names worktree, build/gate-card-names/).
- Both songs are named on every pair card. The 44 into the 50 takes three lines each. The 70 takes four, on a near pair and a far one, clear of the question and the verdict.
- "Superstratospherical" sets whole, "Wondermoonwalkerwave" at 85%, and "SUPERSTRATOSPHERICAL" breaks between letters.
- No "…" on the sky.
- The card's own type is ruled in share-card.md (the title and the rows, never "…").
- The week card's sky is ruled in week-card.md.
