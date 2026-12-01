# The wordmark

How Starhop signs off: the trailer's and the social cut's end cards, the App Preview's last frame, and anywhere else the name stands alone. Nick on the trailer's stand-in (the word with a gold arc and a green and a pink dot over it), 2026-11-29: "I do not like this logo one bit... It does not look good at all, especially in comparison to everything else around it and about the app." The stand-in is gone. Nick picked on 2026-11-29: plain A is the logo, and A5 is the videos' sign-off in motion (the last section).

**The wordmark now (2026-12-01):** round 5b, "One stroke", signed off by Nick as the permanent wordmark everywhere: the videos, the promotional materials and the app's About. The final files are in [wordmark/final](wordmark/final/README.md). Plain A and A5 are retired. The rounds below are the record of how it got there.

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

[round2/wordmarks.pdf](wordmark/round2/wordmarks.pdf) (and `.png`), made by `Tools/promo/identity/build.sh 2`. A's lockup stays: One hop beside the name, the line under it. What makes it Starhop's own lives inside the letters ([research.md](wordmark/research.md): what 18 comparable apps do, and where A1 to A4 sit). Nothing sits on top: no swoosh, dot, ring or glow. Round 1's A leads the sheet for comparison, and every version is shown on the end card at the badge's scale, then small on dark and on light.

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

Nick on round 2 (2026-11-29): he likes A1 but isn't sold, and plain A is the fallback. He asked for one more mock-up: A1's r turning into a shooting star's trail, the star itself the full stop after the word, "our own stars, not some classic four-pointed BS", and careful not to look AI-made.

## Round 3, 2026-11-29: A5, the shooting star

[round3/wordmarks.pdf](wordmark/round3/wordmarks.pdf) (and `.png`), made by `Tools/promo/identity/build.sh 3`. Plain A and A1 sit beside A5, each on the end card at the badge's scale and small on dark and on light at 30 and 12 points. Then the two readings that failed, and the sign-off in four stills.

**The star** is drawn as the Star Map draws one (`StarMapRenderer.drawStars`), in the app's StarGold (F7B83D):
- On the night: a white-hot middle to 30%, its glow at 70%, the gold at the rim, and a soft bloom 4.5 times the core across, its opacity 0.26 at the middle.
- Under 6 points across (the map's smallest star), or at 12 points of cap height: the gold alone, with no bloom.
- On light: the full stop in GoldText (8D5E04).
- No points, no spikes, no flare.
- Its core is the face's own full stop (187 units across), so at 12 points it is a full stop.

**Three readings tried:**
1. *One trail, r to full stop* (the arm running on over "hop" and down into the star): round 1's handle again, a stroke laid over the word and crossing the h. Failed.
2. *The arm as a fading trail* (the arm thinning to nothing short of the h): it reads as a horn, and the eye can't join it to a star at the far end. Failed.
3. *A1 and a star full stop*: the arm is the launch, the full stop is the landing, and the path over "hop" is left to the eye. This is A5.

**The sign-off:**
1. 0.0 s: the name is in, its r a bare stem; a star kindles at the stem.
2. 0.1 to 0.4 s: the star climbs out of the r, drawing the arm in the face's own pen.
3. 0.4 to 0.8 s: the arm lands on the h; the star carries on alone over "hop", with nothing drawn behind it.
4. 0.8 s, on the beat: it lands as the full stop; then the line and the badge.

**The full stop lives only in the drawn mark.** The App Store name, the app's own name, and every alt text and accessibility label stay "Starhop". VoiceOver and Siri say just the name, never "Starhop period".

**The art director's verdict.** On the night, at the end card's size and in motion, A5 holds: the star is ours, nothing sparkles, and the flight is the best moment on the sheet. Small and on light, though, it's a gold full stop after a word: a common template move, and the template test a logo has to pass at every size. So A5 shouldn't be the logo. The logo stays A1 (or plain A, if Nick isn't won over), and A5 becomes the trailer's and the social cuts' sign-off on the night, with the star landing as the full stop in the last frame.

Next: Nick picks the logo (A1 or plain A), and whether the shooting-star sign-off closes the videos.

## Nick's pick, 2026-11-29

Nick, through the lead: "Logo as plain A, in the trailer with motion we can use A5. I totally agree."

- **The logo is plain A**: One hop beside "Starhop" in the face, with "Know what to play next" under the name where there's room. No arm, no full stop. It goes on every still: the site's header, the App Preview's last frame, every end card that holds, and the storyboards.
- **A5 is the sign-off, in motion only:** in the trailer and the social cut. The star climbs out of the r drawing the arm, flies over "hop" and lands as the full stop on the beat. The arm and the full stop exist only there.
- **The usage rule** (research.md): the lockup or the icon alone, never the word alone.
- **The name stays "Starhop" wherever it's text:** the App Store, the app, alt text and VoiceOver.

**The frame that holds settles to plain A, by a cut.** A5 lands and holds a beat. On the next downbeat the video cuts to the end card: plain A, smaller and higher, with the line, the badge and the price line under it. Why:
1. The end card is the frame people pause on and screenshot, and one a platform may take as the cover. It should be the logo they see everywhere else.
2. "Know what to play next" (the App Store subtitle) has no full stop. "Starhop." over it would punctuate one line and not the other.
3. It's a cut, so the arm and the star never fade away in place. A star going out just after it lands reads as an undo. A new card at a new size and place, with the badge arriving, reads as the next card.

As the storyboards v3 now have it:

| | The sign-off (A5) | The end card (plain A) |
|---|---|---|
| Trailer, 16:9 | Bar 26 (47.6 s): cut in on One hop lit and the name, its r a bare stem. The star climbs on beat 2 and lands on beat 4. | Bar 27's downbeat (49.5 s), the ring-out's first beat. Holds 2.5 s and fades at 52 s. |
| Social cut, 9:16 | The button, 17.14 s; it lands on beat 4. Above the apps' bottom bars. | The next downbeat, 19.05 s. Holds to 23.8 s. |
| App Preview | None: the store's own frames end still. | 26.7 s, the ring-out: plain A and its line, no badge, in the clear sky between the top bar and the map, where no song's name is. |

`Tools/promo/storyboard/board.swift` draws both as round3.swift does, from letters.py's outlines and Xcode's render of One hop (`Tools/promo/identity/build.sh assets` makes them).

Plain A's other stills, made 2026-11-29 (the lead's yes; on the branch, not deployed or posted until Nick has seen them):
- **The site's header**, on every page: One hop at 32px beside the face's drawn word, `site/img/starhop.svg` (`letters.py --site`), its caps 12px tall: the round 3 sheet's 12pt tile. The word's alt text is "Starhop", so the link reads "Starhop". It was the icon at 28px and the name set live in the system font. Preview: [wordmark/site-header.png](wordmark/site-header.png), the bar at 1280 and at 390 wide.
- **The social cover** (`Tools/promo/logo.swift`, drawn in `site.swift`): plain A small above the 4:5 window, where it was the name alone in New York Bold grey.
- **The site's share card** (`site/og.png`, drawn by `openGraphCard` in `Tools/storeshots/compose.swift`; `Tools/site/make-icons.sh` remakes it): plain A with its line, at 40px of cap height, straight on the og sky's clear left side. The 82% night band behind it is gone (Nick: no plates or bands behind words). It was the icon stacked over "Starhop" in SF Bold, round 1's B in the wrong type.

Every still use now takes plain A.


**The videos' sign-off changed, 2026-12-01.** Nick: "let's not do the A5 with motion. Let's just do the static logo, and ensure that it doesn't get smaller and shift up." The social cut now brings plain A into focus on the button, at the size the sign-off had, and holds it with the badge and the price line under it. Nothing moves, and there's no cut to a second card. A5 is out of the videos.

## Round 4, 2026-12-01: Midflight

Nick, on a frame of that sign-off (20.15 s, the star at the tip of A1's arm with its short gold trail): "what do you think about using my first screenshot (or something similar to it) as the logo/wordmark? Not the star as a period, but midflight coming off the R?"

[round4/wordmarks.pdf](wordmark/round4/wordmarks.pdf) (and `.png`), made by `Tools/promo/identity/build.sh 4`, and [round4/social-end-card.png](wordmark/round4/social-end-card.png): the social cut's end card with plain A beside A6. The sheet has plain A, then the moment held still in three ways. Each is on the trailer's end card at the badge's scale, then small on dark and on light at 30 and 12 points.

| | Version | What it is |
|---|---|---|
| | Your frame, as it flew | A1's whole arm, the star at its tip and the motion's trail behind it. Held still, the trail makes a comet: the shooting-star glyph every star app has. |
| A6 | Midflight | The same flight a beat earlier. The r's arm is drawn 65% of the way up, the star is at its head, mid-air between "Star" and "hop", and the h is plain. The arm is the path it has flown, so nothing trails it. |
| A7 | Off the arm | Your frame without the trail: A1's whole arm, and the star just past it. Held still, the star sits over the h's top and reads as an accent, "Starḣop", with nothing tying it to the r. Dropped. |

**The star** is A5's: a Star Map star in the app's gold, its core the face's own full stop (187 units across), with a white-hot middle and a soft bloom on the night. On light, and under 6 points across, it's the gold alone.

**The art director's verdict.** Your frame doesn't survive being held still: the trail makes it a comet, and without the trail the star reads as an accent on the h. A6 is the first star mark that holds as a still. It says the name (a star leaving "Star" in mid-air before "hop"), it's our star, and nothing about it is symmetric. Use it on the night at end-card size and up. At 12 points, and on light, it shrinks to a dot at the end of the r's arm, so plain A stays for those.

**If Nick picks A6:** the videos' end card takes it, still (the film draws it with `LOGO=A6`, made the default once picked), and so do the App Preview's last frame, the site's hero and the social cover. Plain A stays in the site's header, on light, and anywhere the name is under about 20 points of cap height. The name stays "Starhop" wherever it's text. If he doesn't, plain A stays everywhere, as it is.

### Round 4, frame by frame

Nick on round 4: "If we had this frame but just a hair later (when the shooting star is slightly further along), what would it look like? Can you give me a comparison with the shooting star at different points in flight as compared to the plain A?"

[round4/frames.pdf](wordmark/round4/frames.pdf) (and `.png`), made by `Tools/promo/identity/build.sh 4b`. Plain A, then the sign-off held at seven instants from his frame on: 20.15, 20.19, 20.23, 20.27, 20.31, 20.36 and 20.43 s. Each is drawn with the film's own flight: the star climbs A1's arm in 0.22 s, drawing it, then arcs over "hop", with its trail the last 0.14 s of its way. Each row has the end card up close, then the lockup at 30 and 12 points on the night and on light.

What the frames show:
- **20.15 to 20.23:** the star sits on the h's top corner, a ball on the letter, with the trail lying along the arm.
- **20.27 to 20.31:** the star is clear of the h and rising, and the trail bends up off the arm's end. This is the clearest "coming off the r", and 20.31 is the art director's pick of the trailed frames.
- **20.36 and on:** the star is over "op" and the trail comes loose from the letters. It's a comet flying over the word, the most generic of the seven.

Every trailed frame turns into a gold squiggle at 12 points, so plain A stays the small size whichever is picked.

Nick on the frames, with 20.31 and 20.36 marked up: "The arc of the shooting star does not align with the r it supposedly shoots off. I've highlighted the path it should have followed in red ... it originates inside the stalk of the h and jumps upwards at an awkward angle that doesn't track the r's arm whatsoever", and "The star/trail look kind of plain/low-quality compared to the rest of the logo". He also said a star wordmark can't fall back to plain A when small, "because the letter r is visibly different". Then, on a first try that redrew the r's arm to climb clear over the h: "whatever ski jump flick you're doing with the R does not look good at all. So, I actually liked the shape of the R in the other logos, it's just the comet's path that I was concerned about."

## Round 5, 2026-12-01: The comet's way

[round5/comet.pdf](wordmark/round5/comet.pdf) (and `.png`), made by `Tools/promo/identity/build.sh 5`. Plain A, then the comet drawn three ways. Each row has the end card up close, then the lockup at 30 and 12 points on the night and on light.

**The way.** The r keeps A1's arm, landing on the h, as in the frames he marked. The comet flies that arm's own arc on through the top of the h and out over "op", his red line (`letters.py`, `hop_flight`, written to `words.json` as `hop.flight`). It is A1's centreline, carried on as one cubic that leaves at the arm's angle and eases out a little above the parabola's own course. Left to itself, that course tops out at the cap height and reads as an overline. The h hides the way where it crosses, so the trail leaves the h's right side just where the arm goes into its left side. The arm can't launch the star clear over the h: the h's stem is too close, and every arm steep enough to clear it stopped reading as an r (the ski jump).

**The star and trail** are one shape now: a ribbon that tapers from the star's width to a point at the h, with a smooth fade along it. Round 4 drew the trail as stepped round-capped strokes behind a blurred ball. The star is 120 units across, a little under the stem, where round 4's was a small bloom.

| | Version | What it is |
|---|---|---|
| B | Flat | Crisp gold vector: the tapering ribbon fading in, the star a solid disc. It's the one-colour version, used on light, in one-colour print, and where nothing glows. |
| C | Lit | A white-hot core runs up the trail into the star, the star has a white middle with gold at the rim, and a soft light sits round it, as the Star Map draws its stars. On the night only. Shown over the o (his red line) and just clear of the h. |
| D | Stardust | The trail in fine grain, as the icon draws its hop, ending in the icon's warm glow. On the night only. |

**Small sizes.** Under 20 points of cap height the comet is left off and the word keeps A1's r, as `words.json`'s `hop`. It's never plain A, so the r is the same at every size.

**The art director's pick: C, over the o.** It is the only one of the three with light in it, and the logo needs that: the gold says "star" without any glyph, and the white-hot core ties it to the app's own stars. B is the same mark for light grounds and one colour. D is the closest to the icon, but its grain turns to fizz at the sizes the lockup mostly lives at. Against plain A: C says the name (the r's arm hops through the h and becomes a star) and it is ours, where plain A is only a good typeface. Plain A is simpler, and it stays the better choice if the comet has to work in places that can't hold two versions.

### Round 5b, 2026-12-01: One stroke (signed off)

Nick on round 5: "That looks great, much better. However, I need you to take the R's arm and I need you to narrow it as it approaches the star's trail, such that it looks like the star's trail is not separate from the R, but actually both coming from and a part of the R's arm. Then I need you to make a gradient from the R's white or black to the star's yellow as we approach it, such that the R itself is untouched, but there's not a perceptible transition point between the R and the star ... Stardust is the way to go for sure stylistically btw, on both light and dark."

[round5/mark.pdf](wordmark/round5/mark.pdf) (and `.png`), made by `Tools/promo/identity/build.sh 5b`: the mark up close on the night and on light, then plain A and the mark at two points in flight.

**The mark** is one stroke, drawn by `Tools/promo/identity/comet.swift`, which the film shares:
- **The arm.** A1's arm, on A1's own line, at the nib's own width off the stem. Between x 1700 and 1900 it narrows to 64 units, on a smoothstep that starts and ends level, and it holds that width on into the h. That's `letters.py` `comet_arm`, written to `words.json` as `comet.arm`, with the fade's ends and the neck as `comet.fade`. The first tries tapered to the arm's end, to 21 units and then 52. Nick: "The R narrows a bit too much now", then "The top of the R is pinching just slightly too much, which gives it a rounded curve that starts to face down, which in turn lends itself to the same improper path jumping off effect that we had with the trail earlier." A taper still closing at the h turned the arm's top edge down just as the widening trail turned its own up. Now both edges are parallel to the line where it goes behind the h, and the trail holds the same width until it's clear of the h, so the edges run straight on through.
- **The fade.** From x 1780 the arm's ink turns to the band's gold by the h. The r's stem and the start of its arm are untouched.
- **Behind the h.** The stroke passes behind the h, and the trail leaves the h's far side at the same width and gold, solid.
- **The trail.** It loosens into the icon's stardust as it grows into the star: grain a point or so across at any size, over a soft band.
- **The star.** The icon's warm glow and a white-hot middle, on the night and on light.
- **The colours.** On the night: white, the icon's pale gold (FFD98A), its grain, a white-hot star with the icon's warm glow. On light: the word's ink (0E1220), then the night's star as little changed as white allows. It has the same make-up (a near-white middle, a gold rim, a warm light round it, pale grain), each gold a step richer: F0B23C, F7C04A, FFD878, E19A22, glow FFA22E. The first light version was a bead in GoldText's darker golds. Nick: "the dark-text star/trail needs to be more luminous to read as more star, less yellow blob ... the star itself actually shouldn't change much, only to the degree that it needs to to be clearly readable against the white background."

**Small sizes.** Under 10 points of cap height the comet is left off and the word is `comet` (the stem and the narrowing arm) in the word's ink. The r is the same shape at every size; plain A is retired with it. Between 10 and 20 points the comet is optically sized (`comet.swift`): at 10 the star is 30% bigger, and its white middle and darker rim move toward the middle gold, so on light it reads as a gold bead, not a ring; at 20 and over nothing changes. (Until the sweep after the sign-off the floor was 20 points. Nick, 2026-12-01: "Ideally, the comet goes everywhere it possibly can." At 12 points, 2x, it still reads as a comet on both grounds.)

**Where it goes.** The star sits over the o, where his red line takes it. The videos' end card takes the mark, still (`Tools/video/film`, `drawLogo`). Then the App Preview's last frame, the site's hero and header, the social cover and the store art follow, each held for Nick as usual.

**Signed off, 2026-12-01.** Nick: "Done, signed off. That should now be our permanent word mark everywhere that it would appear, including the videos, the promotional materials, and even the About section in the app." Plain A is retired. The final files are in [wordmark/final](wordmark/final/README.md).

**The sweep, 2026-12-01.** The comet now goes everywhere a logo appears, each piece held for Nick and nothing deployed or posted. Every one is the lockup (One hop beside the mark), as the sheet sets it:
- the share card (`site/og.png`, compose.swift's `openGraphCard`), at 40px of cap height with its line;
- the site's header on every page (`site/img/starhop@2x.png` and `@3x`, from `round5b --site`), at 12px of cap height, optically sized; it was the word alone in an SVG;
- the social cover (`Tools/promo/logo.swift`, `drawLogo`), at 30;
- the storyboards v3's cards (`Tools/promo/storyboard/board.swift`), the sign-off frames now the shot;
- the film's end card, with the shot (`Tools/video/film`);
- the app's About header, at 20 points (the lead builds it from the final files).

