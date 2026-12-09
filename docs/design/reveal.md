# The reveal and Share My Sky (1.2: B10)

**For 1.2.** Written 2026-12-09 by the art director, from docs/plans/1.2.md (B10), docs/design/1.2-art-director.md and marketing's bet 1 (docs/marketing/1.2-input.md). Art director's calls; Nick may overrule, and decision 4 ("Made with Starhop") is his. Nothing is built until Nick has seen the plan.

**What it is:** the first time an import fills your sky, it draws itself, says up to three true things about your library, and offers Share My Sky. It's one moment on the Star Map itself, with no sheet and no takeover. The motion follows nebula-moments.md's rule: it's the sky, never where you're working.

## When

- **Once,** the first time an import (any way in: a playlist, a file, a backup, Paste Notes, Read Screenshots, Add a Song's batch) leaves the library holding **8 or more songs**. A sky needs stars; with fewer, it waits for the import that crosses 8.
- **It plays when the Star Map is next on screen** with nothing over it: after the import's done page, its Open Set, or the plans sheet.
- **The Sample Sky** plays the motion and the facts about the sample, with no Share. A sample isn't anyone's sky.
- **Never under the UI tests and shots** unless `-StarhopReveal YES`, which plays it on the demo library.

## The motion (about 3 s; `Motion.standard`, and its rule 8 sequence)

1. **0 to 0.3 s:** the map's chrome (the nameplate, the view control) fades to 0. The Links arrangement is framed at Fit.
2. **0.3 to 1.5 s:** the stars arrive key by key, round the wheel from 1A, 0.08 s apart.
   - Each star fades in at its own place from 140% size and 0 opacity, settling to its size with a little overshoot (`spring(duration: 0.5, bounce: 0.15)`).
   - Its key colour is lit from the first frame.
3. **1.4 to 2.4 s:** the saved transitions draw along their own curves from the from-star to the to-star, heaviest rating first, 0.4 s each, overlapping.
4. **2.4 s on:** the facts arrive one at a time, 0.35 s apart, each fading up 8 pt.
5. **At the end:** the chrome returns, except the nameplate.

- **A tap anywhere before the end** jumps to the final frame, with the facts showing. A tap after the end, or any scroll or pinch, ends the moment, and the facts fade out.
- **Reduce Motion:** the sky cross-fades in at once (0.3 s), and the facts follow without moving.

## The facts

At most three, chosen in this order from what's true of the library. None is shown when it would be trivial (a count under 3).

| Fact | When | Words |
|---|---|---|
| A pair that should mix and has never been joined | Try Next's top "Should work" between two of the person's songs, with no transition either way | "Never played together, should mix: Glasshouse > Low Orbit" |
| The home key | The most common key holds at least 5 songs | "Home key 8A (est.): 23 songs" ("(est.)" whenever any of those keys is an estimate, as they nearly always are) |
| The tempo band | At least 60% of songs within 8 BPM of each other | "Most of it sits at 120 to 128 BPM" |
| The longest run | A chain of saved transitions at least 4 songs long | "Your longest run: 9 songs" |

- **Type:**
  - Each fact is a line of `ink1` body, with its number or name in semibold. There's no adjective and no "you're a…".
  - They're left-aligned at the screen margin, stacked from just above the view control upward, with 12 pt between them.
  - There's no plate behind them (captions-on-content). The sky behind them falls back to 30%.
- **Each fact is a door,** marked by a trailing `›` in `ink2`:
  - the pair opens Check a Pair's verdict (doors.md, A7), where Jot It is one tap;
  - the home key opens Keys, with 8A's slice lit;
  - the tempo band opens the Library sorted by BPM, scrolled to the band;
  - the run lights it as a path.

## Share My Sky

- **The button:** under the facts, "Share My Sky", the moment's one gold fill. It's a 44 pt capsule in `starGold` with `goldInk` words, as the done pages' Open Set is.
- **The card** is the share card's family (share-card.md): 1080 × 1920, always the night, and the safe zones.
  - **The sky:** the whole library in the constellations arrangement, from the card's own `NetworkModel`, with no names on the map. The lane and path layers aren't used.
  - **The title:** "My sky" (24 pt bold, `ink1`). The subtitle reads "212 songs, 46 mixes" (15 pt, `ink2`).
  - **Under the map band:** the facts, the same lines as on screen, without their `›`.
  - **The footer:** "Made with Starhop" and the short link with `?ct=sky`, if Nick says yes (decision 4). Without them, the footer is the link alone.
  - **File name:** `My sky.png`.
- **Afterwards,** Share My Sky stays in the Star Map's ⋯ menu as its second door. It makes the same card from the library as it is then, with the facts recomputed.

## Strings (new)

"Never played together, should mix: %1$@ > %2$@" · "Home key %@ (est.): %lld songs" · "Home key %@: %lld songs" · "Most of it sits at %1$lld to %2$lld BPM" · "Your longest run: %lld songs" · "Share My Sky" · "My sky" · "%1$lld songs, %2$lld mixes"

## Shots and checks

- Five stills of the motion (0.3, 0.9, 1.6, 2.4 and 3.0 s) on the demo library, and a recording.
- The end state with three facts on iPhone, at Large and AX3.
- iPad landscape.
- A library with no transitions (two facts).
- The card.
- The template test (art-gaps.md): if the end state reads as a stats screen, the facts are too many or too loud.
