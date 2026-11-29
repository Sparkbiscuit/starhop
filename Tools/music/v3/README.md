# Music v3 tools

- `loop_index.py`: indexes the installed Apple Loops (key, tempo, beats, category) into build/music/v3/loop-index.json.
- `loops.py`: decodes a loop and fits it to a tempo and key; prints each bar's chord, bass and loudness, and each vocal syllable's pitch.
- `kit.py`: cuts one-shots (kicks retuned to the key, vocal syllables).
- `mixer.py`: places loops on a bar grid, runs the channel chain and sends, masters, and measures tilt, low-mids against 2–6 kHz, low width and crest.
- `sketch_a.py`, `sketch_b.py`, `sketch_c.py`: the three sketches. `song.py --bass 808|reese [--chops|--sync] [--short] [--social BAR] [--out DIR] [--stems]`: the combined song, its variants, the social cut, and stems. Run with `--write` to render to build/music/v3/sketches/. The loop cache is cleared after each run unless `--keep-cache` is passed.


All three are built from human-played Apple Loops (chopped, layered, re-sequenced) inside our own arrangement, with kick one-shots tuned to each key. Each moves from a quiet opening to a four-on-the-floor drop and ends on a button.
Master: −14 LUFS, −1.5 dBTP before encoding (−1.2 to −1.4 dB peak in the m4a), limiter ≤3.6 dB, PLR 12.5. Tilt −4.0 to −5.0 dB/oct, 100–300 Hz 6–9 dB over 2–6 kHz, mono below 120 Hz.

**A — "Close" (Fred again.. lean)** · a-close.m4a · G minor, 126 BPM, 41 s
Opens like a voice memo: Oak Felder's "The Way" piano with the sung line through a phone-band filter. It blooms into a drop where a riff chopped from the singer's own syllables is the hook, over the kick, the piano bass and a saturated sub.

**B — "Daylight" (Porter Robinson lean)** · b-daylight.m4a · D major, 124 BPM, 38 s
Filtered Prismatica "Solaris" piano and chimes with a far-off chopped female vocal. It lifts into bright, moving synth chords, a rolling bass and the vocal phrases as the hook, answered by octave-up stutter chops.

**C — "Pressure" (John Summit lean)** · c-pressure.m4a · G# minor, 125 BPM, 41 s
A playful filtered Skyline Heat "Pressure Drop" piano, then a big clean kick and a rolling octave bass that pedals on the root, with pumping chords. The female vocal's D#5 syllables are chopped into a driving 8th-and-16th hook, and the groove keeps riding to the end.
## v3 song (after Nick's notes on A and C): one song, soft into energetic
**starhop-v3-808.m4a** (the main take) and **starhop-v3-reese.m4a** · G minor, 126 BPM, 52 s (the last 3 s are the ring-out). The turn lands on bar 13 (22.86 s); the drop runs to bar 25 (45.7 s), then a G minor button.
C's filtered "Pressure Drop" piano and far-off vocal open with no kick. They hand over to A's "The Way" progression for a 4-bar build (filtered kick, 808 swells, drum build, riser, one beat of air). The drop layers A's syllable riff with C's D5 chop hook over open hats, doubled claps and the piano doubled an octave down. The two takes differ only in the bass: an 808 driven into harmonics plus a saturated mid-bass an octave up, or a Hoover reese over a sine sub. Either way the bass line reads on a phone (−8.4 / −8.7 dB against the mix through a 300 Hz high-pass, where sketches A and C sat at −20 / −22 dB), and 150–500 Hz is level with the sub.
## Approved master and the chops variant
- **Master (approved by Nick):** build/music/v3/master/starhop-v3-808.m4a, a read-only copy; source at commit 7f8496c. `song.py --bass 808` still reproduces it sample for sample. Stems: build/music/v3/stems/starhop-v3-808/.
- **Variant, starhop-v3-808-chops.m4a:** from bar 17 (30.5 s), the song's own chords (The Way piano an octave up) are gated into eighth-note triplets. Offbeats are accented, levels vary, some steps drop out, and the chops are ducked under the kick, wide, and about 6 dB under the piano and hooks. The once-over found no clicks and nothing poking out (drop momentary max 1.4 LU over median); its one fix is that the final G minor hit now rings out over about 3 s instead of stopping. Stems: build/music/v3/stems/starhop-v3-808-chops/.
- Stems run through the master chain and sum back to the mix exactly (24-bit WAV).

## The syncopation variant (Nick passed on the chops, 2026-11-29)
- **starhop-v3-808-sync.m4a** (`song.py --bass 808 --sync`). The kick stays four-on-the-floor, and nothing else changes from the master.
- **Drop:**
  - Bass and piano push in a sixteenth early at 26.6 s (bar 15), 29.5 s (mid-bar 16), 34.3 s (bar 19) and 41.9 s (bar 23).
  - They push an eighth early into the bar-21 lift at 38.1 s; at 41.0 s (mid-bar 22) only the bass pushes.
  - Pushed bass notes tie over the kick, with their sub pulled down where the kick lands. The piano either runs ahead and rejoins the grid at its next gap, or, where it is too busy, strikes the next chord early as a short stab.
  - Ghost claps on offbeat sixteenths are placed by hand (bars 14, 15, 17–20, 22, 23). Each drop bar gets one to three hat accents on the sixteenths the open-hat loop leaves empty, never the same pattern twice running.
  - Six vocal chops slide a sixteenth off their spots (bars 11, 14, 16, 18, 20, 22).
- **Before the drop:**
  - The first vocal phrase leans in a sixteenth early (3.7 s), and its answer lays back a sixteenth (5.8 s).
  - The second vocal enters an eighth late (11.7 s).
  - The bass swell into bar 11 comes an eighth early (18.8 s).
- **Ending:** the chops variant's ring-out, about 3 s.
- **Checks:**
  - The only new transients are two of the intended ghost claps, and the piano edits are click-free.
  - Momentary max is −11.0, the same as the master; the limiter peaks at 2.9 dB against the master's 2.4.
  - −14.1 LUFS, −1.1 dB peak.
- **Stems:** build/music/v3/stems/starhop-v3-808-sync/. `song.SYNC_OFF` drops parts of the variant for A/B checks.

## Sync take locked; the social cut (2026-11-29)
- **Master:** Nick kept the sync take. It is now build/music/v3/master/starhop-v3-808-sync.m4a, with read-only stems in master/stems/starhop-v3-808-sync/. The old starhop-v3-808.m4a stays beside it as the fallback.
- **starhop-v3-social.m4a** (`song.py --bass 808 --sync --social 12`) is an edit of the finished master, so it is the same mix:
  - It starts on bar 12 with a 2 ms entry, the drop lands at 1.9 s, and it runs 31.4 s to the end of the ring-out.
  - Stems are in build/music/v3/stems/starhop-v3-social/ and are cut identically.
- **Why bar 12, not bar 11:** at bar 11 the bass swell pushed in an eighth early is already sounding, and the far vocal is mid-word. At bar 12 the bass and vocal are silent before the cut, and the kick, bass and vocal chops all start on the downbeat.
- **Loudness:** −12.7 LUFS integrated, −1.1 dB peak. It is louder than the full song's −14 only because the quiet intro is gone; platforms turn it down to their own level.

## The 25-second social cut (2026-11-29)
- **starhop-v3-social-25.m4a** (`song.py --bass 808 --sync --short --social 12`): 23.8 s with silence at the end, and the sound is gone by about 21 s.
- **How it was made:** a re-render, not an audio splice. The arrangement leaves out bars 21–24, so bar 20 (the D chord) runs into the G minor button, a V–i cadence.
  - A splice would have cut into the bass note pushed into bar 21 and kept bar 20's early hint of the Eb chord.
  - The snare fill moves from bar 24 to bar 20, and bar 20's pushes and ghost claps are left out, as on the full take's fill bar.
  - It uses the full take's master gain (`mix(fixed_gain_db=...)`), so the level matches. Bars 12–19 are the same mix as the social cut; bar 20 and the ending differ only by the fill.
- **Bar map** (seconds in this file → in the full sync take):

  | In this file | What | Full take |
  |---|---|---|
  | 0.00 | bar 12, the build's last bar | 20.95 |
  | 1.90 | the drop, bar 13 | 22.86 |
  | 9.52 | the vocal hook comes in, bar 17 | 30.48 |
  | 15.24 | the fill bar, bar 20 | 36.19 |
  | 17.14 | **the edit:** the G minor button | 45.71 |
  | ~21 | the ring-out is gone | — |

  Before 17.14 s, add 20.95 to get the full take's time; from 17.14 s on, add 28.57.
- **Checks:**
  - The transition is clean: high-frequency peaks at the button match the full take's.
  - −12.9 LUFS, −1.2 dB peak.
- **Stems:** build/music/v3/stems/starhop-v3-social-25/.
- **Reproducibility:** afconvert's AAC encode varies slightly from run to run. Check reproducibility on the mix or the stems, not on m4a bytes: the sync take re-renders to its locked stems within −121 dB, which is 24-bit rounding.
