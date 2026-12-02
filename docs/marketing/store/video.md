# The video: App Previews, the social cut and the trailer

Rewritten 2026-12-01, night, by the new art director. The v1 and v2 plans this page used to open with (Say It Slower into Cherry Lights at 120 and 124 BPM, captions on night bands, a 2D trailer, the take table at those tempos) are superseded and cut from here; `git show 42b90e6:docs/marketing/store/video.md` has them.

## What holds for every cut

- **Music v3**, Nick, 2026-11-29: "This is the version we should keep." Human-played Apple Loops and Logic's instruments, chopped and re-sequenced around an 808, with a touch of syncopation. G minor, 126 BPM, 52 s, the drop on bar 13 (22.86 s). The stems, `tempo.json` and the sketches are in the main checkout's `build/music/` (a worktree has none). It can't be made again: never delete it.
- **Social cuts start late and run 25 s at most.** Nick: "if the drop doesn't come in the first 5 seconds of a video they'll scroll." The 25-second edit is `build/music/v3/sketches/starhop-v3-social-25.m4a` (bars 12 to 20, then the G minor button).
- **Captions sit on the picture,** in Starhop Semibold, with nothing behind them but a faint shadow (Nick, twice: "like a powerpoint"). If a frame has no room, move the caption or recrop.
- **The App Previews are the app itself** (App Review 2.3.4): demo-store captures through the take director, no device frame, the drawn sky only around the screen. Pro features carry "(Pro)" (Find a Path, Booth).
- **Every cut ends on the lockup**, round 5b's wordmark with its comet (docs/design/wordmark.md). Social and the trailer add Apple's "Download on the App Store" badge; the App Previews don't.
- **The ads and social cuts show no phone screens in a phone,** and never a phone outline. Real 3D from Blender, one forward flight (below, "The social cut, made").

## The App Previews (storyboard v3)

The board is `storyboard/app-preview-v3.pdf` (Nick said yes, 2026-12-01). The cut list is `Tools/video/preview_cuts.py`, whose docstring has the bars, and the film is `Tools/video/preview/main.swift`. `Tools/video/preview.sh phone|ipad` cuts it into `build/video/preview/`: 29.5 s, 30 fps, H.264, AAC 256k. The music is bars 7 to 20 of the take, then the 25-second edit's button from bar 21; its chord rings to about 29 s, which is why the cut is 29.5 s and not the board's 28.2.

| Bars | On screen |
|---|---|
| 7 to 9 | Jot, Velvet Static into Dovetail: the rating star lights a point every two beats, Save on 9 |
| 10 to 12 | Glasshouse's page; Mixes Into scrolls up across 11; a touch on Low Orbit on 12's third beat |
| 13 | The drop: the Star Map full bleed, its lines drawing on across the bar |
| 14 | One Song on Glasshouse (a still) |
| 15 to 16 | Velvet Static's card, a touch on Path From Here on 15's last beat; the path lights a star a beat on 16 |
| 17 to 18 | Booth, Low Orbit into Kalimba Rain; Mixed In on 18's downbeat |
| 19 to 20 | Friday at Kiln; a push in on its rows across 20 |
| 21 | The Star Map again, pulling back under the lockup; the frame and the music fade out together |

**Canvases.** iPhone 6.9", 886 × 1920, from `starhop-shots-max` (1320 × 2868). iPad 13", 1200 × 1600, from `starhop-ipad13` in portrait (2064 × 2752). The screen floats on the app's own nebula, and the top and bottom bars fade into the sky behind the map at the end, so the lockup sits in clear sky. Touches are drawn circles; Mixed In is a drag along the fader. The Duo has no preview slot and uses the iPhone's. **The Mac gets no preview for 1.0.1** (art director's call, 2026-12-01; Nick may overrule): its capture needs his Mac awake and unlocked through a whole shoot, its canvas is a new cut, and the iPhone and iPad previews carry the store. Revisit after 1.0.1.

### The motion (2026-12-01, night)

Nick on the first cuts: "They could be a little bit more polished ... a little motion design skill", within what Apple allows. The footage stays the app's own capture, untouched (App Review 2.3.4); the craft is all in the frame (`Tools/video/preview/main.swift`, "Motion"):
- **A cut between screens is a hop.** The old screen lifts away; the new one comes in along a short arc from below and lands 0.32 s after the downbeat, with no overshoot and a real shutter (six samples across half a frame).
- **Into and out of the Star Map, the window morphs,** as the app grows a card into the focus. On the drop the page grows to the frame, landing on the beat, and the map shows through it. On bar 14 the map pulls back into One Song's screen.
- **The sky flies forward and takes the song's colour.** It surges 1.6% on each cut into a sky shot, over its slow drift. Its colour washes to the key of the song on screen: 12A on Jot, 9A on Glasshouse, 12A to 8A as the route lights, 10A on Booth (swelling once on Mixed In), 7B on the set.
- **Captions come in a word at a time** from the beat, each rising a third of its size over 0.42 s, 45 ms apart. The old caption leaves in the 0.12 s before its cut, so no frame shows two (art-bar.md rule 8). Round a morph it leaves before the window starts to grow, and the next waits 0.24 s for the pull-back, so a caption never sits on the app's own title.
- **The lockup takes the comet's shot,** as the social cut's end card does: the star leaves the r 0.42 s after bar 21 and brakes to rest.
- `FRAMES=a-b build/video/preview-film <cuts.json>` renders only those frames, for a quick look at one cut.

**Passed 2026-12-01, late night,** and filed as `video/app-preview-iphone-69.mp4` (886 × 1920, 12 MB) and `video/app-preview-ipad-13.mp4` (1200 × 1600, 16 MB), 29.5 s each. Nick's go was for the polished cut ("flex ... and then go for it"). Two app-side items the frames show go to art-gaps.md for after 1.0.1: 16, the fader's cap over the key code, and 17, Booth's rows over the reason line on Mixed In for four frames. The takes keep the demo's old long titles (the library's four were shortened after, 5de3b91); none is cut in any frame.

**Full screen for 1.1 (2026-12-02).** App Review rejected 1.0.1 under Guideline 2.3.4: the preview "includes framing around the video screen capture of the app". Previews must be the capture itself, full screen, with text overlays allowed. The same takes are now cut full screen (`preview_cuts.py`, `FULL`; `FRAMED=1` still cuts the floated version, for the site or social only):
- Every shot is the whole capture filling the frame. There's no floated screen, no nebula round it and no feathered bars at the end.
- A cut is a zoom through on the beat: the old shot pushes in 5% over its last 0.12 s, and the new one settles from 105% over 0.3 s, with a shutter. Both always fill the frame.
- Captions sit straight on the screen, only where it has room, with the same faint shadow. A screen with no room runs without one: on the iPhone the song page, One Song and the set; on the iPad the song page, the map's drop (names nearly everywhere at Fit) and the set. "(Pro)" stays on Find a Path and Booth (Guideline 2.3.2).
- Booth's caption on the iPhone waits half a beat past Mixed In, so it never sits on Up Next's name on the band. The iPad's route caption waits until the map has framed the route. Jot's leaves a beat after Save, before the sheet closes onto the map.
- The lockup sits in the map's clear sky under its bar, over the 45% dim.
- The poster frame stays at 12 s: the Star Map, captioned on the iPhone.
- **Nick said yes (2026-12-02, through the lead)**, and the cuts are filed over `video/app-preview-iphone-69.mp4` and `video/app-preview-ipad-13.mp4`. The lead uploads them to the 1.1 version as IPHONE_67 and IPAD_PRO_3GEN_129, with the poster at 00:00:12:00. Nick: re-cuts like this, which keep an approved film within Apple's rules, don't need his approval.


### The takes

Each take is recorded by `Tools/video/take.sh [--no-build] <phone|ipad> <take> -- <flags>` on the demo store, which adds `-StarhopDemoStore YES -StarhopNoTips YES -StarhopPro pro -StarhopAppearance dark`, takes the shots lock, makes a throwaway launch, records, and reports the sync flash, beat 0 and the longest gap. Copy each take to `build/video/raw/<device>/` in the art director's worktree. Check the iPad is in portrait first: take.sh records whatever orientation it was left in.

| Take | AFTER (s) | Flags (the iPad's; the phone's are the same without `-sidebarVisibility hidden`) |
|---|---|---|
| `sky-arrive` | 16 | `-sidebarVisibility hidden -StarhopMapMode links -StarhopTake sky-arrive -StarhopTakeBPM 126` |
| `song` | 21 | `-StarhopSection library -StarhopSort bpm -StarhopTakeLead 5 -StarhopTake song -StarhopTakeBPM 126` |
| `route` | 13 | `-sidebarVisibility hidden -StarhopMapMode links -StarhopNetworkSelect "Velvet Static" -StarhopRouteHopSeconds 0.4762 -StarhopTake route -StarhopTakeBPM 126` |
| `jot-flames` | 16 | `-sidebarVisibility hidden -StarhopMapMode links -StarhopJot "Velvet Static\|Dovetail" -StarhopJotNote "Swap the hats first, then the bass on the drop" -StarhopTake jot-flames -StarhopTakeBPM 126` (the name is 1.0's; it records the rating star) |
| `booth-mix` | 22 | `-StarhopBooth "Friday at Kiln" -StarhopBoothMixed 5 -StarhopBoothUpNext "Kalimba Rain" -StarhopBoothClock "11:41 PM" -StarhopTake booth-mix -StarhopTakeBPM 126` |
| `set-kiln` | 11 | `-sidebarVisibility hidden -StarhopSet "Friday at Kiln"` |
| One Song (still) | | A plain launch with `-sidebarVisibility hidden -StarhopMapMode onesong -StarhopFocus Glasshouse`, about 13 s, saved as `onesong-glasshouse.png` (`Tools/promo/review/gate-shots.sh` takes it). Through take.sh it draws no tree on shots-max. |

**The take director** (`App/Debug/TakeDirector.swift`, Debug only) performs each take with the app's own model calls on a beat clock: `-StarhopTake <name>`, `-StarhopTakeBPM <bpm>`, `-StarhopTakeLead <seconds>` (default 3; 5 gives a slow launch room). Two beats before beat 0 it flashes the screen white for 50 ms, since `recordVideo` writes a frame only when the screen changes; the edit finds beat 0 from that flash. `-StarhopRouteHopSeconds` sets the route's draw-on to a hop a beat (0.4762 at 126), and `-StarhopBoothUpNext <title>` names Up Next. Booth's cap starts 0.15 s before the drop (`faderTravel`). Never hand taps or `recordVideo` alone.

### The gate

At full size, frame by frame round each downbeat:
- every action lands on its beat's frame, and every caption change on a downbeat;
- the flash is outside every used frame;
- the demo library only, the status bar at 9:41, dark, no system blue, every label whole (no "…");
- with the sound off, every caption reads and the story holds;
- under 30 s, ending on the lockup.

## The trailer (after 1.0.1)

50 s, at 16:9 and 9:16, on the social cut's pipeline: a Blender galaxy and one forward flight, as Nick directed for the social cut (below). It has no board yet. Write one to that direction (the old 2D plan, with parallax layers and one 3D fold, is gone), then show Nick an EEVEE or low-resolution preview before the Cycles final.

## The social cut, made (2026-11-30)

`build/video/social/starhop-social.mp4`: 1080 × 1920, 30 fps, 24.9 s, H.264 high (CRF 16, BT.709), AAC 256k. **Held for Nick**; nothing is posted, and the file isn't in git.

### The second cut, on Nick's notes

Nick on the first render (23.8 s): "Pacing is rushed, so text doesn't get a readable amount of time"; the movement round the stars "is not nearly smooth or intentional enough, and it actually doesn't move enough to get close to the path when that lights up"; "2 or so more seconds before the drop, to establish"; and, the sky apart, the motion design read as "default claude", short of the app. So the cut was rebuilt, not retimed:

- **Room before the drop.** The music opens one beat before bar 11, on the sync take, and joins the approved edit at bar 12 (`Tools/video/music.py`): the drop moves from 1.90 s to 4.29 s. The camera glides in over the disc for that time, and the build is the app's own: the Jot sheet rises on bar 11's third beat, a flame is set on each beat of bar 12, Save on the beat of air before the drop.
- **Four captions, each up 3.5 to 5.3 s**, where there were six at about 1.9: "Never lose a mix that worked", "Your transitions, mapped", "Your next mix, mid-set", "Find the way to any request". Try Next's line went; the end card's "Know what to play next" says it. One size for all four (the widest fits on one line), straight on the picture with a faint shadow.
- **One camera move, never a cut** until the end card. Each stage takes over from the last with an ease that starts and lands. The view never moves faster than about two of its own widths a second (measured off the camera's path; the first cut's glide into Booth was three, its cuts infinite). Where nothing happens, on the sheet and on Booth while you read, the camera all but holds: "Nothing moves when nothing happened" (art-bar.md).
- **The camera rides the route.** When the path is found it dives to Glasshouse and follows the light hop by hop, close behind and above it, on a path smoothed over 0.3 s each way so it surges and settles with each hop instead of jolting; then it cranes up over the whole route into the sign-off.
- **The app's pieces move as the app moves them.** The Jot sheet is the demo capture itself (`Tools/video/sprites.py` lifts its flames and Save's word out so they can animate): each flame set with FlameRating's replace and the symbol's bounce, Save pressed to 97% and replaced by a checkmark. Booth is drawn to its redesign (booth.md): type on black, songs led by their key-coloured stars, no card, rail, chip or pill, the out cue gold because Now is within 30 s of it. Mixed In draws its arc in 0.3 s, then Glasshouse rises into Now on Booth's spring (0.4 s, damping 0.85) and "Pick what's next" takes its place, the arc resting at 40% with no Up Next. Request types "Velvet" on the sixteenths, finds Velvet Static, and shows "Path to Velvet Static, 3 hops". The springs and eases are the app's (Motion.swift, Booth's).
- **The lens is the one transition.** Words and pieces come into focus and go out of it, as the sky does behind them: soft behind the sheet; almost black behind Booth, the one place the night goes black because the room is; back in focus as the path is found; out of focus again for A5.
- **The map is traced, not shown.** On the drop the gold hop draws Velvet Static to Dovetail, and the map's lines draw outward from it across the galaxy, each from its nearer star, as the camera pulls back; names come up as the wave reaches them, in the quiet half of the frame. The route lights in its keys' colours with its lane of cloud (nebula-moments.md).
- **Gone:** the glass cards, tinted key chips and pills, overshooting pops, twinkling, and every star pulsing on every kick. The sky answers three hits only: the drop, Mixed In and the button.

### The third cut: rendered, and flying forward

Nick on the second cut: "still just... fine". The galaxy "doesn't look like it was made in Blender. It looks like it was just made out of plain code"; Booth's frame "looks pretty AI, especially the Mixed In part at the bottom and the caption under Glasshouse"; and the camera should have momentum: "don't backtrack the camera… keep moving forward", like "an FPV drone… much more cinematic and smooth… as if we're actually flying along this disc of stars." He chose a Booth redesign for the app and the video, and Cycles overnight for the final, with a low-res preview first.

- **The galaxy is rendered in Blender** (`Tools/video/blender/sky.py`, Nick's Steam Blender 5.3, headless). One procedural volume makes the disc: two log-spiral arms, warped twice, banks of gas cut into ridged filaments, voids, dust lanes on the arms' inner edges, hot patches and a warm core, coloured round the key wheel so the flight runs blue, violet, pink, then the warm core. About 30,000 dust points, 141 song stars with white-hot cores, key-coloured halos and their own light, the map's lines as lit tubes that draw on, Cycles' depth of field and motion blur, AgX and a bloom.
- **One forward flight** (`Tools/video/flight.py`): in along arm 0's inner edge from r 11.8 to past r 1.7. Speed, height, a gimbal tilt and a bank from the turn rate (11° at most); the eye holds the story's stars, but never more than 38° off the travel, so it only ever looks ahead. To go down the camera pitches down and follows; it never reverses, orbits back or pulls out to where it was. `flight.py --probe` checks it: 0 reversals, 0 frames looking more than 60° off the travel.
- **The story's stars are placed on the way**, each where the camera finds it in open sky: Velvet Static and Dovetail for the drop, Tidewater and Glasshouse above Booth's type (upper left and upper right, 10 to 12 s), and the route's Night Ferry, Ferris Wheel and Satellite Hearts each mid-frame as its hop's light lands. Satellite Hearts stays under the logo through the sign-off.
- **Booth is Booth v3.1** (booth.md): the sky above is its map; a cue sheet with a time column; Mixed In a crossfader that works as a springy two-state toggle. On Mixed In the hop draws gold in the sky and the camera takes it toward Glasshouse. The ratings were the tally then; since 2026-12-01 they're the rating star ("The rating star", below).
- **Request** now types "Satellite" and finds Satellite Hearts, "Path to Satellite Hearts, 3 hops", by Night Ferry and Ferris Wheel.
- The map's lines step back to 30% while Booth's type is up, and a gold hop settles to a quarter of its light a second after it lands, so no beam is left across the type.

### The fourth pass: steadier, with more drive (2026-11-30, night)

Nick on the third cut's preview: the camera is "not energetic enough. It's a fine line", and should be "less wobbly"; the fader and other UI "happen way too fast to be perceptible as what they're meant to be"; the sky is "missing a little full-height energy and pizazz".

- **Steadier.** The look used to cut between seven holds, each swinging off the travel and back. Now there are four long ones, and the subject glides from star to star inside them. Half a second of smoothing on every axis, and the sign-off's last star tilts the look without turning it, because looking steeply down, a turn spins the frame. Measured: direction reversals in the look went from 8 to 2 (pitch 9 to 3), and the fastest turn from 95°/s (the end's spin) to 22°/s.
- **More drive.** Lower (0.46 over the disc for the open, was 0.62) and faster where it was slowest: the open, Booth and Request. The path is the arm, rim to core, so speed is a budget. The sign-off gives some back, because the path curls tighter near the core. The bank commits to the arm's turn: up to 14°, was 11°.
- **Full height.** A sparser, thicker layer of dust (16,000 points, 0.6 deep) that the camera flies inside, so specks pass above it as well as below. And the gas billows up in places, to 2.2 times its depth. Taller gas everywhere, and high veils, were tried and turned the sky to haze.
- **Readable UI.** Mixed In takes a beat to pull, snaps on the hook, and holds lit for half a second before Up Next rises; the cap springs home after it. Tally strokes draw in 0.26 s (was 0.16). Mixed In's gold hop in the sky settles half a second after it lands (the drop's still holds for the map), so it isn't left bright behind Glasshouse's title.

### The fifth pass: the hops on the drop (2026-12-01)

Nick on the fourth pass's preview: "The most visually impressive part is the hopping between songs, and it's saved til the end for some reason. It needs to be right during/after the drop, synced to the beat." And for the logo: "let's not do the A5 with motion. Let's just do the static logo, and ensure that it doesn't get smaller and shift up."

- **The drop is the run.** The saved hop lights on the drop, Velvet Static to Dovetail, and the light runs on through the demo library's saved mixes: Dovetail to Iron Bloom, Iron Bloom to Overpass, Overpass to Signal Fire. That's a real chain (make_demo.py's links, part of the Friday at Kiln set) that steps one key round the wheel each hop, 12A, 12B, 1A, 2A, 3A, so the light changes colour as it goes. A hop every two beats, each leaving on a beat and landing on the next, the star flashing as it lands and its name and key coming up beside it. The camera chases it low over the arm, its fastest stretch (1.5 a second at 0.5 over the disc); each star is about 1.3 ahead as the light leaves it, on alternate sides, so every hop crosses the frame. The gimbal's smoothing takes out the side to side, so the camera holds its line while the light zigzags. Then the camera lifts over the map on bar 15 as its lines trace out.
- **The request's route is lit from above.** It used to be the chase. Now the camera rises from Booth through Request, and the route lights below it, Glasshouse to Night Ferry, Ferris Wheel and Satellite Hearts. It keeps the same beat, one hop per two beats, each landing on the next beat. Glasshouse sits further on, so the route leaves it in frame.
- **The logo stays put.** On the button, the lockup with its line comes into focus where it stays, at the size the sign-off had; Apple's badge comes in a beat later, then the price line. Nothing grows, shrinks or shifts, and there's no cut to a second card. A5's flight is out of the videos. Since 2026-12-01 the lockup carries round 5b's wordmark, and its one motion is the comet's shot (below).
- Measured: no reversal of travel, look reversals 2 (pitch 3), the fastest turn 22°/s.

### The beat map

| Time (s) | Bar | What happens |
|---|---|---|
| 0.00 | 10, beat 4 | The kick. Low over a spiral arm, flying in toward the run's five stars. "Never lose a mix that worked", a word every 32nd note. |
| 1.43 | 11, beat 3 | Jot a Transition rises; the lens pulls to it and the sky goes to soft discs. |
| 2.38 to 3.57 | 12 | The rating's star lights a point on beats 1, 2, 3 and the and of 3. |
| 3.81 | 12, beat 4 | Save. |
| 4.29 | 13 | The drop. The camera flies through the sheet and the caption, streaking past the lens in 0.3 s, and the saved hop lights, Velvet Static to Dovetail. "Your transitions, mapped". |
| 5.24, 6.19, 7.14 | 13 to 14 | The light runs on through the saved mixes, each hop on the beat: Iron Bloom, Overpass, Signal Fire. The camera chases it. |
| 8.10 | 15 | The camera lifts over the map as its lines trace out; a few of the library's names. |
| 10.00 | 16 | Down over Tidewater and Glasshouse; Booth comes into focus under them. "Your next mix, mid-set". |
| 11.43 | 16, beat 4 | The thumb pulls Mixed In's fader for a beat, slowing against its detent. |
| 11.90 | 17 | The vocal hook: it snaps over to Mixed In. The hop draws gold and the camera takes it; Mixed In holds lit, then Glasshouse rises into Now (12.45) and the cap springs home. |
| 13.81 | 18 | Request: "Satellite", Satellite Hearts, a path of 3 hops. "Find the way to any request". |
| 15.71, 16.67, 17.62 | 19 to 20 | The route lights hop by hop below the rising camera. |
| 19.52 | 21 | The button: up over Satellite Hearts, the sky soft. The lockup comes into focus where it stays, and 0.28 s later the comet's star leaves the r and brakes to a stop; the badge on the next beat, then the price line. |
| 21.43 to 24.9 | 22 | The end card held, unchanged, through the ring-out; black by 24.9. |

### How it's made

`Tools/video/build.sh` (`PREVIEW=1` for 540 × 960 at 20 samples, about 2 hours; the final is 1080 × 1920 at 32 samples, about 10 hours, and resumes where it stopped):
- `flight.py` lays out the galaxy and the flight: `build/video/flight.json` (cameras, stars, dust, lines, beats) and `flight-scene.json` (the same stars in the storyboards' shape, for the compositor).
- `blender/sky.py` renders the sky to `build/video/sky/`, film frame n as Blender frame n + 1.
- `sprites.py` cuts the Jot sheet from the demo capture; `music.py` makes the 24.9 s mix from the music v3 stems.
- `film/` draws the app's pieces, the names on the stars, the captions and the logo over the sky, on the flight's own cameras, so every name sits on its star. Then the encode, 1 dB under the mix.

The second cut's checks still apply: every point of the star, press and hop on its beat, no caption up less than 3.4 s, only demo songs and artists, no box, chip or plate on the app's pieces.

## The end card's shot (2026-12-01)

The end card draws the wordmark Nick picked (docs/design/wordmark.md, round 5b) and puts it in motion, at his ask: "the star shooting off the R and settling into its final position with a speed ramp down akin to a sort of time stop effect ... to have a bit of dynamic energy whilst still freezing mid-air". Tools/video/film main.swift, `shot`:
- **19.52, the button.** The logo comes into focus as before, the word with the r's arm in plain white.
- **19.65 to 19.80.** The gold comes up the r's arm to the h.
- **19.80.** The star leaves from behind the h, streaked along its way, and brakes on an exponential: half its way in the first 0.1 s and nine tenths by 0.35 s. It creeps to rest by 20.90.
- **From 20.90.** It's sharp and still for the rest of the card, the mark exactly as the sheets draw it (Tools/promo/identity/comet.swift, which the film compiles).

## The rating star (2026-12-01)

Nick, on the preview: the tally "doesn't read as much of anything except weird little vertical lines". The rating is now one star, lit a point at a time (docs/design/rating-mark.md, D), and the app takes the same mark with 1.0.1:
- **The Jot sheet.** One 50 pt star where the flames' row started. A point lights from the star's middle out to its tip on each beat of the build, 0.26 s each, and the star gives a 6% bounce as it takes it. By Save it's four points of five.
- **Booth.** Up Next's "Blend, 32 bars" is followed by the star with four points lit, 19.5 pt.
- `ratingStar` in `Tools/video/film/ui.swift` draws both. The seams are cut, so the sheet and the sky show through.

The App Previews and the trailer (above) are captures of the app itself, so they show whatever the app ships with: flames in 1.0, the star from 1.0.1.

## The PC render (2026-12-01)

The sky is the only long step. The Mac takes about 60 s a frame at the final's 1080 × 1920 and 32 samples, about 12½ hours for 747 frames, and Nick needs the Mac during the day. So it can render on Nick's home PC instead: an RTX 3090 on OptiX, with the same Steam Blender 5.3, which should take about 4 to 6 hours. The compositor and the encode stay on the Mac (CoreGraphics), a few minutes.
- **The kit:** `Tools/video/pc/make-kit.sh` packs `build/video/starhop-sky-pc.zip` (0.7 MB): `sky.py`, `flight.json`, "Render Starhop sky.bat", `render.ps1` and a README for whoever runs it.
- **What the .bat does:**
  - finds Steam's Blender in any Steam library and checks it's 5.3;
  - checks the drive has room and keeps the PC awake;
  - renders into `frames\`, restarting Blender after a crash at the first missing frame;
  - stops with a plain message if Blender sees no GPU;
  - packs `starhop-sky-frames.zip` (about 1.6 GB) for the trip back.
- **sky.py picks the GPU itself** (`--device auto`): Metal on a Mac, else OptiX, then CUDA, HIP or oneAPI. It stops with `NO_GPU` rather than render on the CPU.
- **Back on the Mac:** unzip the frames to `build/video/sky-pc`, then run `SKY=build/video/sky-pc COMP_ONLY=1 Tools/video/build.sh`. `flight.py` rebuilds the same `flight.json` byte for byte, so the app's pieces land where the PC's stars are.
- **Checked on the Mac:**
  - `render.ps1` parses in PowerShell 7.7;
  - its loop ran against a stand-in Blender that crashed at frame 120 and picked up there;
  - its no-GPU stop works;
  - `sky.py`'s device choice works on the Mac (Metal) and stops cleanly when none is found.
- **Not checked:** the Windows-only parts (the registry, the keep-awake call, `tar.exe`). They fail safe or fall back.

## The final (2026-12-01, night)

Nick's PC rendered the sky (747 frames, 1080 × 1920, 32 samples, OptiX). Back on the Mac they went to `build/video/sky-pc`. Its frames match the Mac's preview sky frame for frame: the same mean colour within 1%, and opaque. `flight.py` rebuilds the kit's `flight.json` except for four star names (the demo's shortened titles), and the compositor draws names, not the sky, so every name still sits on its star. Composited with `SKY=build/video/sky-pc COMP_ONLY=1 Tools/video/build.sh`, about a minute.

Two motion passes in the compositor (`Tools/video/film`), on Nick's "flex the motion" for the App Previews:
- **Through the glass on the drop.** The camera flies on through the Jot sheet and the first caption. Each grows about the sheet's middle as 1 over a distance that closes at a constant rate from just before the beat, so it leaves on the beat and only speeds up, reaching 10× in 0.3 s. It's summed over a 180° shutter in 12 samples (`focusZoom`), so it streaks outward as it passes the lens, and the caption is thrown off the top. Before this, the sheet blurred to 1.35× and the caption stayed sharp across the drop.
- **Captions a word at a time.** Each word comes into focus a 32nd note after the last (60 ms at 126 BPM) and rises a sixth of its size as it sharpens, as the App Previews' captions do. Each caption still goes out of focus as one. The words sit where the whole line would set them.

Nick said yes to posting it ("Yes, go for it", 2026-12-01, night), and it went to the marketing session. The files aren't in git; copies are in the main checkout's `build/video/social/final/`:
- `build/video/social/starhop-social.mp4`: the master, CRF 16, 27.8 MB.
- `starhop-social-phone.mp4`: CRF 21, 14.7 MB, for sending.

Both are 24.9 s, H.264 High BT.709 with AAC 256k, at -14.1 LUFS with a true peak of -2.0 dBTP.

