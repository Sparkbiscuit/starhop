# The wordmark

How Starhop signs off: the trailer's and the social cut's end cards, the App Preview's last frame, and anywhere else the name stands alone. Nick on the trailer's stand-in (the word with a gold arc and a green and a pink dot over it), 2026-11-29: "I do not like this logo one bit... It does not look good at all, especially in comparison to everything else around it and about the app." The stand-in is gone; the storyboards' end cards say "Wordmark TBD" until he picks.

## Round 1, 2026-11-29

[round1/wordmarks.pdf](wordmark/round1/wordmarks.pdf) (and `.png`), made by `Tools/promo/identity/build.sh`. Four directions, each on the trailer's end card over the galaxy with Apple's badge at its real scale (9% of the frame's height), then small on dark and on light at 30 and 12 points of cap height.

| | Direction | What it is |
|---|---|---|
| A | Icon and name | The One hop icon (Xcode's own render) beside "Starhop", "Know what to play next" under the name, as Apple signs off an app. The icon carries the colour; the type stays plain white. |
| B | Icon over name | The icon centred over the name: the App Store's own order, icon first. The quietest end card. |
| C | The word | Type only: "Starhop" in Starhop Semibold, spaced by hand for display: 10 units tighter a pair, the h let in 24 under the r's arm, the a 6 closer to the t. Nothing added. |
| D | The word, lowercase | Type only, all lowercase, the same spacing: less a name on a box, more a sign. |

All four are the face Nick picked (F2, face.md) and the icon he picked (One hop, icon.md). No dots, no glow, no ring, no symmetry: nothing that isn't type or the icon.

Tried and dropped before the sheet:
- **A hop drawn into the word.** One stroke of the face's own pen leaving the t's flag, over "ar", landing on the h. In gold it read as a handle stuck on the word, the stand-in again; in white, as a swash that cost the word its compactness. Neither was to the bar.

Next: Nick picks one (or a pairing: A or B where the icon fits, C where only the name does). Then the end cards, the App Preview's sign-off and the site's header take it.

Nick on round 1 (2026-11-29), after the lead recommended A with B as the quiet alternative: he likes A, but "A is fine, just a bit plain isn't it".

## Round 2, 2026-11-29

[round2/wordmarks.pdf](wordmark/round2/wordmarks.pdf) (and `.png`), made by `Tools/promo/identity/build.sh 2`. A's lockup stays: One hop beside the name, the line under it. What makes it Starhop's own lives inside the letters, the way strong consumer marks own their names with one or two drawn details in their own type. Nothing sits on top: no swoosh, dot, ring or glow. Round 1's A leads the sheet for comparison, and every version is shown on the end card at the badge's scale, then small on dark and on light.

| | Version | The detail |
|---|---|---|
| A | Round 1, as it was | For comparison. |
| A1 | The hop | The r's arm is the icon's gold arc. It leaves the r's stem steeply and flattens as it lands on the h, so Star hops to hop. It's drawn with the face's own pen and thins into the h as the face's joins do. The h's ascender runs on above it, so the h stays an h and the pair doesn't read as an n. |
| A2 | The bar | The t's crossbar drawn on the hop's arc: it rises left to right, as the t's slanted top already leans. |
| A3 | The lean | The quietest. The h's ascender and the p's foot are cut on the t's 24 degree slant, so every free stem end rises to the right, the way the hop goes. One rule carried through, nothing added. |
| A4 | The gold line | Round 1's word, with "Know what to play next" in the gold of the icon's hop. The word's night-to-white tone was left out: a gradient on the name is an effect, and the gold line already carries the icon's colour. |

**The sign-off, moving** (the sheet's last section: four stills, closer views of the end card, drawn with A1):
1. 0.0 s: cut to the end card a bar before the last beat. One hop shows with its gold path still dark.
2. 0.2 to 0.7 s: the hop draws from the blue star to the gold one, easing out.
3. 0.7 s, on the beat: it lands and the gold star lights. Starhop rises into place over 0.4 s, and its own hop draws from r to h just behind.
4. 1.2 s to the end: the line, then the badge, 0.15 s apart; hold 2 s or more. The social cut keeps the same timing, framed square.

Motion is where most of the personality lives. With A2, A3 or A4 the sign-off is the same, without the name's own hop.

**The art director's pick: A1, with A3 as the quiet alternative.** A1 is the one detail that says what the app does, and at 26 points its arm rhymes with the icon's arc beside it. A2 reads but is the weakest of the three: a tilted bar is a known move, and at small sizes it reads as a slanted t rather than a hop.

**How it's built.** `Tools/promo/identity/letters.py` (run in the face's venv) builds each word in font units. The letters come from the face's own code (r4.py's contours at F2's settings), placed with round 1's spacing, with the one letter changed. It writes SVG path data to `build/identity/r2/words.json`, which `round2.swift` draws. The stills' icon without its gold is One hop's own document with the Hop and Light layers left out, rendered by ictool. The font itself is unchanged: these are the wordmark's letters, not the face's.

Tried and dropped:
- The t's top drawn on the hop: convex it read as a bump, concave as a thorn, overhanging as a pennant.
- The r's arm running over its shoulder into the h: a lump where it turned up.
- The h's top hooked like the f: it read as "fn".
- The h's shoulder springing low, as the hop: it stopped being an h.
- `letters.py --preview out.svg --tried` shows the near misses: a higher landing, a lower or steeper bar, and the lean on the h alone.

Next: Nick picks. Then the end cards, the App Preview's sign-off, the site's header and the storyboards' "Wordmark TBD" slots take it, and the sign-off gets built as motion for the trailer and social cuts.

