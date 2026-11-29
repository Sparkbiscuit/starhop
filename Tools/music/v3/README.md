# Music v3 tools

- `loop_index.py`: indexes the installed Apple Loops (key, tempo, beats, category) into build/music/v3/loop-index.json.
- `loops.py`: decodes a loop and fits it to a tempo and key; prints each bar's chord, bass and loudness, and each vocal syllable's pitch.
- `kit.py`: cuts one-shots (kicks retuned to the key, vocal syllables).
- `mixer.py`: places loops on a bar grid, runs the channel chain and sends, masters, and measures tilt, low-mids against 2–6 kHz, low width and crest.
- `sketch_a.py`, `sketch_b.py`, `sketch_c.py`: the three sketches. `song.py --bass 808|reese`: the combined song. Run with `--write` to render to build/music/v3/sketches/. The loop cache is cleared after each run unless `--keep-cache` is passed.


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
