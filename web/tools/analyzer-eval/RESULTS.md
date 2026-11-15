# Analyzer evaluation results

Analyzer version 1, evaluated 2026-11-15 on 71 iTunes preview clips (about 30 s each, AAC decoded to 44.1 kHz stereo float).

## Summary

| Metric | Tuning set (59 songs) | Held-out set (12 songs) | Target |
|---|---|---|---|
| BPM within 2% of published tempo | 54/59 = 91.5% | 11/12 = 91.7% | 90% |
| BPM within 2% allowing double/half | 58/59 = 98.3% | 12/12 = 100% | |
| Key exact, songs with a confirmed key | 25/40 = 62.5% | 3/6 = 50.0% | 65% |
| Key MIREX weighted, confirmed key | 0.720 | 0.533 | 0.75 |
| True key among the top 3 candidates, confirmed key | 36/40 = 90.0% | 5/6 = 83.3% | |
| Key exact, all songs (including disputed labels) | 32/59 = 54.2% | 5/12 = 41.7% | |
| Key MIREX weighted, all songs | 0.636 | 0.500 | |
| Analysis time per clip (Node 26, Apple Silicon) | mean 169 ms, max 205 ms | mean 171 ms, max 191 ms | under 400 ms |

Tempo meets the target on both sets. Key does not: it falls a little short on the tuning set and clearly short on the held-out set. The held-out key sample is tiny (6 confirmed songs, so each song is 17 points), and the tuning figure is the top of a range, not a stable point: neighbouring parameter settings scored 22 to 27 of 40 (55% to 68%). A fair expectation for the top key on a new preview is 50% to 60% exact, with the true key among the three candidates more than 80% of the time.

Across runs the slowest clip took between 205 and 276 ms. A cold first call (JIT not warmed up) took about 175 to 195 ms. Stage costs on a warm run: waveform about 50 ms, chroma about 45 ms, onset envelope about 25 ms, loudness about 23 ms, decimation about 19 ms, tempo about 4 ms.

## How to reproduce

    node tools/analyzer-eval/fetch.ts          # download + decode previews into cache/ (needs curl, ffmpeg)
    node tools/analyzer-eval/eval.ts           # both sets; --split tuning|heldout, --features for raw measurements
    node tools/analyzer-eval/sweep.ts '[{"keyMaxHz":1500}]'        # key parameter sweeps, tuning set only
    node tools/analyzer-eval/sweep-tempo.ts '[{"combSeconds":4}]'  # tempo parameter sweeps, tuning set only
    npx vitest run src/lib/audio               # synthetic-signal unit tests

## Ground truth

ground-truth.json holds, per song, the published BPM and key with source URLs. Values were collected by web search on 2026-11-15; many of these sites block direct fetches, so a number of values were read from search-result snippets of the listed pages.

- BPM: the value the tempo sites agree on, as published (171 for Blinding Lights, 77 for God's Plan), not folded.
- Key: the first collection round leaned on tunebat, songbpm, musicstax and songdata, which all mirror Spotify's audio features and so repeat the same mistakes. A second round added sources independent of Spotify (Wikipedia, Hooktheory, Musicnotes, Beatport, audiokeychain, mixgraph). The key is then decided by vote with one vote per independent source family (the four Spotify mirrors share one vote). A key counts as confirmed when it has at least two votes and at least twice the votes of the runner-up; everything else is marked keyDisputed and left out of the headline key numbers. 46 of 71 songs have a confirmed key. The vote rule was fixed before looking at how it changed the scores.
- Even confirmed keys are soft. Published sources split between relative major and minor for many pop and dance songs (Summer: G major or E minor; Save the World: C major or A minor), and that is the analyzer's most common error too.
- Split: every sixth song by list position is held out, assigned before any analyzer run. The held-out set was run once, after the tempo and key code was frozen. After that run only the energy heuristic was changed, which does not affect BPM or key (the numbers above were re-checked and are identical).
- Versions: Jungle is the extended version, Call on Me is the full-length original from the remixes EP, Feel So Close is the radio edit. Poker Face was dropped because the iTunes search returned only remixes.

## Methods chosen

Everything runs on a mono mix decimated to about 11 kHz (windowed-sinc FIR, factor 4 at 44.1 kHz), except loudness and the waveform, which use the full-rate signal.

Tempo
- Onset envelope: 256-sample Hann STFT, hop 64 (5.8 ms), 24 mel-spaced bands, log(1 + 200 x), positive differences against two frames back, local mean (0.8 s) removed, half-wave rectified. A second envelope uses only bins below 160 Hz (kick).
- Pulse search: autocorrelation of the envelope, then for every 0.1 BPM in [bpmMin, bpmMax) the mean autocorrelation at integer multiples of the beat period out to 8 s, with extra weight on the 1, 2, 4, 8 multiples. A two-beat comb, discounted to 0.9, lets syncopated tracks still score. A very mild log-normal prior (centre 120 BPM, sigma 2 octaves) only breaks near-ties.
- Refinement: fine search (0.01 BPM) of a comb over all lags out to about 20 s on the unsmoothed autocorrelation, then snap to an integer when within 0.15 BPM and the beat grid fits at least 97% as well.
- Beat phase: slide the grid over full-band plus low-band envelope; beatOffset is the first beat at or after 0. On synthetic kicks the offset error is about 1 ms.
- Octave: the grid starts at the slowest octave in range. It moves to double time when the off-beats are as strong as the beats (ratio 0.95 or more) and the doubled tempo is inside the range. Above bpmMax (up to 190 BPM) it doubles only when the off-beat is clearly stronger than the beat in the full band or the low band (ratio 1.25 or more), which is what a backbeat at the fast level looks like.
- Downbeat: the beat slot (of four) with the strongest low-band accents, returned only when it stands out; otherwise null. There is no ground truth for this in the evaluation, so it is unverified.

Key
- 4096-sample Hann STFT at 11 kHz (372 ms window, 93 ms hop), 50 Hz to 3 kHz.
- Median over 5 frames per bin to remove drum hits, then spectral peaks with parabolic interpolation.
- Tuning: circular mean of the peaks' deviation from equal temperament; the chroma grid is shifted by it.
- Each peak votes for its own pitch class and, with weights 0.6^n, for the classes of the fundamentals it could be the 2nd to 4th partial of. Peaks above 750 Hz are weighted by 750/f.
- Chroma summed over the clip (louder frames count more), correlated with the 24 rotations of the Krumhansl-Kessler profiles.

Loudness, energy, waveform
- Loudness: ITU-R BS.1770 K-weighting and gating (400 ms blocks, 75% overlap, -70 LUFS absolute and -10 LU relative gates). A full-scale 997 Hz sine reads -3.0 LUFS in one channel and 0.0 LUFS in both, as the standard says.
- Energy: hand-set mix of loudness, onset activity (onsets per second, discounted when the onsets are soft), share of energy above 2 kHz, pulse clarity and tempo. On these previews: Dreams 2, Someone Like You 3, Shape of You and Can't Feel My Face 6, One Kiss and Latch 7, I'm Good and Clarity 8, Scary Monsters and Losing It 9.
- Waveform: 720 buckets; peak over both channels, RMS of the mono mix, band RMS through 4th-order crossovers at 200 Hz and 2 kHz.

## Tried and not kept

Key (tuning set, confirmed keys; differences of two or three songs are within noise at this sample size)
- Profiles: Krumhansl 25/40 exact, MIREX 0.72 at the final settings. With the same chroma, Shaath, EDMA, bgate and braw scored 19 to 22 of 40 and Temperley 15 of 40. With a 1.8 kHz cutoff braw was best (23/40), so the ranking is not stable.
- Full band to 4 kHz without the high-frequency taper: 18 to 20 of 40, with twice as many fifth errors. Upper partials of the tonic vote for the dominant.
- Hard cutoffs instead of the taper: 1500 Hz gave 27/40 but 1200 Hz and 1800 Hz gave 22/40, so the taper (25/40 at 500, 750 and 1000 Hz alike) was kept as the steadier choice.
- No sub-harmonic votes (peaks vote only for themselves): 20/40.
- 8192-sample window: worse (21/40).
- Squared magnitudes, square-root magnitudes, per-frame normalization, chroma compression, per-segment voting, a bass-note bonus for the tonic, overtone suppression at the peak level, local noise-floor subtraction: none gave a repeatable gain.
- Skipping the tuning correction: slightly worse.

Tempo
- A stronger tempo prior (sigma 1 octave or less) pulled 87 BPM tracks to 116 (3:2 errors). With sigma 0.6 six songs broke.
- Refining the period by following autocorrelation peaks at doubling lags was fragile (Can't Feel My Face drifted to 106.4); the fine comb search replaced it.
- Comb length 4 s: one more error (Firework at 82.7). 12 s: no change. Onset lag, compression and band count made no difference to any song.
- Using the autocorrelation ratio between the fast and slow level as the double-time cue: it is near 0.9 for almost every track and separates nothing. The off-beat strength ratio is what is used.

## Known failure modes

- Double/half tempo. Inside [78, 156) there is one octave to choose from, so most tracks cannot go wrong. Outside it the decision is a judgment call: As It Was and Watercolour (both published at 174) and Lose Yourself (171) came out at half, Baddadan (published at 88) came out at 175, and God's Plan (77) is reported as 154.4 because 77 is below the default range. The double-time rule was set on about ten tuning songs and confirmed on one held-out song (Waiting All Night), so treat it as weak. Slow tracks with strong off-beat accents (reggae skank, off-beat open hats between 80 and 95 BPM) could be doubled wrongly. bpmCandidates always carries the half or double alternative.
- Live drummers. Tempo drifts, so the result is a clip average and is not snapped to an integer (Back In Black 91 against a published 94, Dreams 120.9, Mr. Brightside 147.9). Pulse clarity and confidence drop.
- Key: relative major/minor swaps (6 of 40 on the tuning set), fifth errors (4 of 40), and tracks where a short preview holds one chord or a drum-heavy section (Show Me Love, HUMBLE., Still D.R.E.). keyConfidence separates right from wrong only weakly: about 5 in 10 right below 0.6 raw margin and about 2 in 3 above, so it is reported inside 0.45 to 0.75 and should not be shown as a precise probability.
- Previews are excerpts. Energy, loudness and sometimes key describe the 30 s that Apple chose, which can be a breakdown or an intro (Billie Jean rates 3, Levels 6).
- Energy never reached 10 and rarely goes below 3 on this set; most club tracks land on 6 to 8.
- Silence or clips shorter than about 2.5 s return bpm 0 with bpmConfidence 0.

## Full output

```
* = key disputed between web sources (excluded from the headline key metrics)

== TUNING SET (59 songs) ==
song                                         truth             detected          key rel   bpm      err%   cB    cK    E   LUFS   ms
Dom Dolla - Saving Up                        Eb min* 130       Eb min 130        exact     ok       0.0    0.70  0.70  7   -8.6   181
Dom Dolla - Rhyme Dust                       G maj* 128        G maj 128         exact     ok       0.0    0.82  0.60  6   -8.9   205
Dom Dolla - San Frandisco                    A min 125         C min 125         wrong     ok       0.0    0.70  0.57  8   -8.9   179
Fred again.. - Marea (we've lost dancing)    F min 123         F min 123         exact     ok       0.0    0.81  0.55  6   -10.3  172
Fred again.. - Jungle                        C# min 134        E maj 134         relative  ok       0.0    0.76  0.55  4   -15.3  154
Tiësto - The Business                        Ab min 120        G# min 120        exact     ok       0.0    0.77  0.75  6   -7.7   164
Tiësto - Lay Low                             C# min* 122       C# min 122        exact     ok       0.0    0.62  0.68  8   -7.9   170
Calvin Harris - One Kiss                     A min 124         A min 124         exact     ok       0.0    0.77  0.66  7   -6.7   174
Calvin Harris - Feel So Close                G maj 128         G maj 128         exact     ok       0.0    0.74  0.75  7   -5.7   171
Calvin Harris - This Is What You Came For    A min 124         A min 124         exact     ok       0.0    0.80  0.65  8   -5.6   156
FISHER - Losing It                           D maj* 125        Ab maj 125        wrong     ok       0.0    0.76  0.66  9   -9.8   158
Chris Lake - Turn Off the Lights             B min* 125        E min 125         fifth     ok       0.0    0.79  0.73  6   -12.0  154
John Summit - Where You Are                  A min 126         A min 126         exact     ok       0.0    0.71  0.75  8   -7.1   170
Daft Punk - One More Time                    B min* 123        D maj 122.9       relative  ok       -0.1   0.75  0.63  7   -11.6  169
Daft Punk - Around the World                 G maj 121         E min 121.3       relative  ok       0.2    0.77  0.63  7   -10.3  170
Daft Punk - Get Lucky                        F# min 116        F# min 116.1      exact     ok       0.1    0.87  0.56  6   -10.1  169
Avicii - Levels                              C# min 126        G# min 126        fifth     ok       0.0    0.80  0.54  6   -11.0  166
Avicii - Wake Me Up                          B min 124         D maj 124         relative  ok       0.0    0.75  0.54  8   -7.3   168
David Guetta - I'm Good (Blue)               G min 128         G min 128         exact     ok       0.0    0.73  0.75  8   -6.2   169
Swedish House Mafia - Don't You Worry Child  D maj 129         G# min 129        wrong     ok       0.0    0.77  0.69  7   -10.2  169
Swedish House Mafia - Save the World         C maj 127         C maj 127         exact     ok       0.0    0.83  0.62  5   -12.4  172
Disclosure - Latch                           F min* 122        Ab maj 122        relative  ok       0.0    0.79  0.58  7   -7.4   168
Disclosure - When a Fire Starts to Burn      G maj* 124        G# min 124        wrong     ok       0.0    0.79  0.48  7   -9.0   170
Robin S. - Show Me Love                      A min 120         F maj 120.2       wrong     ok       0.2    0.73  0.63  6   -12.3  168
Darude - Sandstorm                           E min 136         E min 136.1       exact     ok       0.1    0.70  0.59  9   -9.3   171
Martin Garrix - Animals                      F min* 128        F min 128         exact     ok       0.0    0.80  0.75  6   -9.0   167
Zedd - Clarity                               Ab maj 128        Ab maj 128        exact     ok       0.0    0.82  0.59  8   -7.0   169
Peggy Gou - (It Goes Like) Nanana            C min 130         C min 130         exact     ok       0.0    0.79  0.59  6   -9.9   167
MEDUZA - Piece of Your Heart                 Bb min* 124       Bb min 124        exact     ok       0.0    0.76  0.75  7   -7.2   169
Skrillex - Scary Monsters and Nice Sprites   G min* 140        Bb maj 140        relative  ok       0.0    0.76  0.60  9   -5.7   169
deadmau5 - Ghosts 'n' Stuff                  Bb min* 128       Bb min 128        exact     ok       0.0    0.80  0.62  5   -11.5  164
Benny Benassi - Satisfaction                 Bb min* 130       B maj 130         wrong     ok       0.0    0.95  0.57  8   -5.1   167
Dua Lipa - Don't Start Now                   B min 124         B min 124         exact     ok       0.0    0.80  0.56  7   -8.0   170
Dua Lipa - Physical                          A min 147         A min 147         exact     ok       0.0    0.71  0.71  8   -6.3   168
The Weeknd - Blinding Lights                 F min* 171        Eb maj 171        wrong     ok       0.0    0.89  0.55  8   -8.7   168
The Weeknd - Starboy                         A min 186         A min 186         exact     ok       0.0    0.73  0.69  8   -8.5   166
The Weeknd - Can't Feel My Face              A min 108         A min 108         exact     ok       0.0    0.95  0.74  6   -8.5   167
Lady Gaga - Just Dance                       C# min 119        E maj 119         relative  ok       0.0    0.77  0.63  7   -8.0   171
Taylor Swift - Shake It Off                  G maj 160         G maj 160         exact     ok       0.0    0.86  0.65  8   -8.0   172
Billie Eilish - bad guy                      G min 135         G min 135         exact     ok       0.0    0.89  0.54  6   -9.7   169
Harry Styles - As It Was                     A maj 174         A maj 87          exact     octave   0.0    0.78  0.55  6   -5.7   172
Mark Ronson - Uptown Funk                    D min 115         F maj 115         relative  ok       0.0    0.95  0.54  5   -12.9  170
Ed Sheeran - Shape of You                    C# min 96         F# min 96         fifth     ok       0.0    0.95  0.61  6   -7.3   171
Katy Perry - Firework                        Ab maj 124        Eb maj 124        fifth     ok       0.0    0.75  0.63  8   -8.2   170
Rihanna - We Found Love                      F# maj 128        Eb min 128        relative  ok       0.0    0.84  0.59  8   -8.4   170
Pendulum - Watercolour                       F min 174         F min 87          exact     octave   0.0    0.70  0.68  6   -11.8  168
Chase & Status - Baddadan                    C# maj* 88        F maj 175         wrong     octave   -0.6   0.83  0.55  8   -3.5   172
Sigma - Nobody to Love                       Ab maj 175        Eb maj 175        fifth     ok       0.0    0.86  0.71  8   -8.4   174
Kendrick Lamar - HUMBLE.                     C# min 150        Ab maj 150        wrong     ok       0.0    0.83  0.71  6   -9.0   168
Drake - God's Plan                           E min* 77         C min 154.4       wrong     octave   0.3    0.90  0.59  5   -12.5  168
Travis Scott - goosebumps                    E min 130         E min 130         exact     ok       0.0    0.84  0.54  6   -7.6   170
Dr. Dre - Still D.R.E.                       Bb min 94         A min 93.4        wrong     ok       -0.6   0.95  0.75  7   -8.2   169
JAY-Z - Empire State of Mind                 F# maj* 87        Eb min 86.6       relative  ok       -0.5   0.95  0.55  7   -6.1   172
Nirvana - Smells Like Teen Spirit            F min* 117        F min 118         exact     ok       0.9    0.79  0.56  8   -6.7   173
Queen - Another One Bites the Dust           E min* 110        F min 109.9       wrong     ok       -0.1   0.95  0.72  5   -11.5  170
AC/DC - Back In Black                        A maj 94          A maj 91          exact     wrong    -3.2   0.76  0.66  5   -9.0   171
The Killers - Mr. Brightside                 C# maj 148        Db maj 147.9      exact     ok       -0.1   0.80  0.72  9   -7.5   172
Fleetwood Mac - Dreams                       C maj 120         C maj 120.9       exact     ok       0.8    0.82  0.57  2   -19.2  168
Red Hot Chili Peppers - Californication      A min 96          A min 96          exact     ok       0.0    0.83  0.75  5   -6.7   168
-- TUNING SET metrics
BPM within 2%:            54/59 = 91.5%
BPM allowing x2 / /2:     58/59 = 98.3%
Key exact (undisputed):   25/40 = 62.5%
Key MIREX (undisputed):   0.720
Truth among top 3 keys:   36/40 = 90.0%
Key relations:            wrong 5, exact 25, relative 6, fifth 4
Key exact (all, incl. *): 32/59 = 54.2%   MIREX 0.636
Analysis time:            mean 169 ms, max 205 ms

== HELD-OUT SET (12 songs) ==
song                                         truth             detected          key rel   bpm      err%   cB    cK    E   LUFS   ms
Fred again.. - Delilah (pull me out of this) Bb maj* 134       G min 134         relative  ok       0.0    0.72  0.70  7   -9.4   173
Calvin Harris - Summer                       G maj 128         G maj 128         exact     ok       0.0    0.77  0.69  8   -6.2   173
John Summit - Shiver                         E min* 127        A maj 127         wrong     ok       0.0    0.79  0.66  6   -8.5   165
David Guetta - Titanium                      C min* 126        Bb maj 126        wrong     ok       0.0    0.87  0.56  9   -5.9   171
Eric Prydz - Call on Me                      Bb maj* 126       Bb maj 126.3      exact     ok       0.2    0.74  0.74  5   -13.9  167
CamelPhat - Cola                             Bb maj 122        Bb min 122        parallel  ok       0.0    0.78  0.67  7   -8.3   166
Dua Lipa - Levitating                        B min 103         B min 103         exact     ok       0.0    0.95  0.69  6   -7.0   168
Lady Gaga - Bad Romance                      A min* 119        E min 119         fifth     ok       0.0    0.77  0.59  6   -8.5   170
Adele - Someone Like You                     A maj 135         C# min 135        wrong     ok       0.0    0.41  0.59  3   -11.5  168
Rudimental - Waiting All Night               F# min 175        E maj 175         wrong     ok       0.0    0.85  0.54  8   -7.7   170
Eminem - Lose Yourself                       D min* 171        D min 85.7        exact     octave   0.2    0.80  0.55  5   -9.7   191
Michael Jackson - Billie Jean                F# min 117        F# min 117        exact     ok       0.0    0.79  0.75  3   -17.9  176
-- HELD-OUT SET metrics
BPM within 2%:            11/12 = 91.7%
BPM allowing x2 / /2:     12/12 = 100.0%
Key exact (undisputed):   3/6 = 50.0%
Key MIREX (undisputed):   0.533
Truth among top 3 keys:   5/6 = 83.3%
Key relations:            exact 3, parallel 1, wrong 2
Key exact (all, incl. *): 5/12 = 41.7%   MIREX 0.500
Analysis time:            mean 171 ms, max 191 ms
```
