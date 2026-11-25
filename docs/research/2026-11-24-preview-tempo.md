# Preview tempos far off: Strobe and Opus, 2026-11-24

The art director's first-use walk (docs/design/desk/2026-11-24-first-use-walk.md, "For the lead" 1) found two well-known progressive house songs with preview tempos far off: Strobe (deadmau5) read 176 against about 128, and Opus (Eric Prydz) read 89 against about 126. The set's tempo chips then said "−30% ½". Neither ratio (1.375 and 0.71) is an octave, so the octave model alone can't fix them. This note says why each happened, what the error kinds look like on preview-length audio at large, and what changed (analyzer version 4).

## Summary

- **Opus** is a drumless 30 seconds with no beat to find. Pulse clarity 0.03, confidence 0.24, three candidates scored alike. The answer is noise. **Fixed:** a preview's tempo is no longer stored under confidence 0.40, so Opus gets no BPM and its chips go quiet.
- **Strobe** is a drumless 30 seconds with a strong, regular pulse that isn't the beat: an accent every 0.341 s, and nothing at all at 128's 0.469 s. The analyzer reads that pulse faithfully and confidently (0.83). No candidate is near 128, so no prior or octave rule can reach it. **Not fixed.** A "no drums" test would catch it, but the numbers to back one aren't there yet (below).
- On preview-length audio at large, the wrong tempos are mostly fast tracks folded to half (the octave model's job), then a few 2/3 locks, then a small set of drumless clips read as tempos no ratio explains. Only the last kind has a weak beat, and that's what the new floor removes.

## The two songs, measured

The analyzer's own clip pipeline (`analysis-eval features`, release build, AudioToolbox decode, tempo range 78 to 156) on the songs' current Apple previews. The previews were fetched for this diagnosis into `build/` (ignored), analyzed and deleted; they are evaluation material only, like previews-71's, and train nothing.

| Preview | Read | Confidence | Pulse | Candidates | Off-beat at the reading (full / low) | Kick concentration | Onsets/s | Mean flux |
|---|---|---|---|---|---|---|---|---|
| Strobe, the extended and single versions (10:33, 10:37) | **176** | 0.83, 0.84 | 0.77, 0.74 | 176, 88, 117.3 | 0.03 / 0.16 | 5.4 | 3.2 to 3.5 | 0.031 to 0.042 |
| Strobe (Club Edit) | 128 | 0.77 | 0.94 | 128, 64, 85.4 | 0.16 / 0.71 | 2.6 | 4.4 | 0.123 |
| Strobe (Radio Edit) | 128 | 0.81 | 0.61 | 128, 64, 85.3 | 0.64 / 0.39 | 3.1 | 8.3 | 0.088 |
| Opus, the album version (9:03) | **89.3** | 0.24 | 0.03 | 89.3, 178.6, 79.5 (scores 0.037, 0.036, 0.036) | 0.86 / 0.88 | 1.9 | 3.8 | 0.071 |
| Opus (Four Tet Remix) | 126 | 0.76 | 0.89 | 126, 63, 84 | 0.44 / 0.28 | 3.0 | 6.6 | 0.171 |

The previews that read right come from sections with a kick. The two that read wrong come from the long drumless builds these nine and ten minute tracks are known for.

**Strobe, why 176.** An autocorrelation of the clip's onset strength has its peaks at 0.341 s (0.58), 0.682 s (0.73), 1.022 s (0.60) and 1.364 s (0.86), and about zero at 0.469 s, where a 128 beat would be. In the first eight seconds the strong onsets land 0.337 to 0.342 s apart. So the clip carries one even pulse at 176 BPM (88 at the fold), from a filtered arpeggio with no drums: the low band (the kick's) barely repeats (0.17 to 0.23 at its best lag, against 0.50 in the Club Edit's preview), and the band above 3 kHz holds 5 to 6% of the onset strength, against 14% or more in every previews-71 song. The comb search picked 88 inside 78 to 156, and the fast-tempo rule doubled it to 176 because the off-beat was stronger than the beat at 88. The harness files 176 against 128 under x4/3 (it's within 4% of 1.333), but it isn't a 4/3 lock: a true one would sit at 170.7, the pulse measures 175 to 176, and nothing in the clip repeats at 128.

**Opus, why 89.** Nothing in the clip repeats. Pulse clarity is 0.03 (a drum loop reads 0.6 to 0.9), and the three candidates score within 3% of each other. 89 against 126 is 0.71, which no simple ratio explains.

## Error kinds on preview-length audio

From the harness's cached feature lines (`Tools/analysis-train/tempo_report.py`, the same classes as analysis-eval's tempo error table: correct within 2%, a ratio within 4% of it, else other). "GiantSteps, first 30 s" is the GiantSteps clips read through the clip pipeline at preview length (step 4a's `features-clip30.jsonl`, all 1,186 clips, 661 with a tempo label): Beatport dance excerpts that the dataset's authors describe as problem cases, so a robustness test rather than a sample. Evaluation only, never trained on.

| Kind | previews-71 tuning (59) | previews-71 held-out (12) | GiantSteps 30 s tuning (539) | GiantSteps 30 s held-out (122) | Median confidence / pulse (GiantSteps tuning) |
|---|---|---|---|---|---|
| correct | 54 (91.5%) | 11 (91.7%) | 391 (72.5%) | 92 (75.4%) | 0.77 / 0.72 |
| x2 | 2 | | 14 | 1 | 0.84 / 0.61 |
| x1/2 | 2 | 1 | 97 (18.0%) | 23 (18.9%) | 0.85 / 0.65 |
| x3/2 | | | | | |
| x2/3 | | | 17 (3.2%) | 3 | 0.74 / 0.59 |
| x4/3 | | | 4 | | 0.74 / 0.64 |
| x3/4 | | | 1 | | 0.17 / 0.01 |
| other | 1 | | 15 (2.8%) | 3 | **0.62 / 0.23** |

What the kinds are:

- **x1/2 is the fold, not a mis-lock.** Every one of the 123 (120 in GiantSteps, 3 in previews-71) is a track published at 156 or faster (drum and bass, Blinding Lights' kind) read inside 78 to 156. That is the convention working as designed; strict BPM counts it wrong. The octave model (plan 3.5) is for exactly this. The app reads at the same range as the harness: both queues pass the user's synced `tempoFoldRange`, but nothing in the app changes it yet, so every library reads at the default 78 to 156.
- **x2** is half of half-time music read at full time (8 of 17 published in range, 9 below 78).
- **x2/3 and x4/3** are confident locks onto a three-beat grouping (127 read 84, 129 read 86.7), at ordinary confidence and pulse. A floor can't see them.
- **Where the truth sits among the three candidates.** For every x1/2 and x2 reading it's the second candidate (111 of 111 on GiantSteps' tuning split): the second candidate is the octave. For the other kinds it's the second or third in 11 of 37. So a reranker over the tempo candidates, at preview length, is the octave model plus a choice among 3:2 rivals that reaches 11 songs in 539. (Whole files look the same: 114 of 114 octave errors in second place, 4 of 17 others in second or third.)
- **other** is about half the drumless kind: 7 of GiantSteps' 15 have a pulse under 0.25 and 5 under 0.05, against a median of 0.72 for correct readings. Opus is one of these. The rest have a clear pulse that isn't the beat, Strobe's kind.

## What changed: analyzer version 4

**A preview stores no tempo when the beat is weak.** `Analyzer.minPreviewTempoConfidence` is 0.40. Below it, `AnalysisResult.estimates()` keeps the key and energy, withholds the BPM, and says the preview was read with no tempo (`AnalyzerEstimates.noTempo`). Whole files are unchanged: their windows already drop beatless stretches, and the file table records a file with no tempo.

**Why 0.40.** On the tuning splits (both sets together), by confidence band:

| Confidence | Not even folded right | Correct | Octave |
|---|---|---|---|
| under 0.30 | 2 | 2 | 0 |
| 0.30 to 0.35 | 3 | 0 | 0 |
| 0.35 to 0.40 | 2 | 1 | 0 |
| 0.40 to 0.45 | 2 | 2 | 0 |
| 0.45 to 0.50 | 0 | 1 | 0 |
| 0.50 to 0.55 | 1 | 2 | 0 |

Below 0.40, nonsense outnumbers right seven to three; from 0.40 up, right wins every band. The floor sits where withholding stops paying. (The floor was chosen when 1,119 of GiantSteps' clips were in, where the split below 0.40 was six to two; the rest arrived later and left it there. The held-out readings were listed once, with everything else, in the first look at the errors, before the bands were drawn; the floor was chosen from the tuning table.)

**The numbers, before and after.** The analyzer's readings didn't change, so every BPM and key metric in `recorded.json` and every cached feature line still holds, with identical counts (previews-71: strict 65/71, folded 70/71, key exact 27/46, before and after). What changed is what a song stores, which the harness now prints for preview sets as "Stored tempos":

| Set and split | Stored, before | Stored, after | Stored and not even folded right, before | After | Correct tempos withheld |
|---|---|---|---|---|---|
| previews-71 tuning | 59/59 | 59/59 | 1 | 1 | 0 |
| previews-71 held-out | 12/12 | 12/12 | 0 | 0 | 0 |
| GiantSteps 30 s tuning | 539/539 | 529/539 | 37 | **30** | 3 |
| GiantSteps 30 s held-out | 122/122 | 121/122 | 6 | **5** | 0 |
| Opus (album preview) | 89.3 | **none** | | | |
| Strobe (extended and single previews) | 176 | 176 | | | |

So: tuning wins (seven nonsense tempos gone for three right ones), held-out wins by one nonsense tempo and loses none, and previews-71 doesn't move at all. About 1.7% of GiantSteps' 30-second clips and none of previews-71's lose their tempo.

**No re-read.** A stored preview tempo keeps the confidence its reading gave it, so the weak ones are cleared in place rather than by fetching every preview again (the coordinator's call, 2026-11-24: it saves a few hundred preview downloads per library). At each launch, before the preview queue looks for work, `SongRepository.clearWeakPreviewTempos` removes a live song's BPM where it's a preview estimate with a confidence above 0 and under 0.40, and moves `updatedAt` so sync carries it. A confidence of 0 is unknown (a web backup that carried none) and stays; another source's tempo and the user's override are never touched. Nothing matches a second time, so the pass is a no-op after the first launch. No floor moved (`Analyzer.versions` is still bpm 1, key 1, energy 2), and a song left with no BPM isn't fetched again for it: `wantsPreviewAnalysis` and its SQL twin count a preview estimate of its key or energy, at or above the BPM floor, as the tempo having been looked for. New readings under the floor never store a tempo (`AnalyzerEstimates.noTempo`), and a later raise of the BPM floor looks again. Nick's enriched seed has 32 preview tempos, every one with a confidence and none under 0.40, so it loses nothing.

What only a person can check: on a device with the walk's library, Opus should show no BPM a few seconds after launch, its set chips should go quiet, and the Library's "Reading BPM and key" line shouldn't come back for it on the next launch.

## Tried and dropped

| Idea | Result on tuning |
|---|---|
| A dance prior: when the winner is under 100 and a rival between 110 and 140 scores within 10 to 20% of it, take the rival | Worse. Of 63 such songs, 12 right become wrong, 42 fast tracks folded to half become 2/3 errors, and 4 become right |
| Gating on pulse clarity instead of confidence | Worse: pulse under 0.15 withholds 10 nonsense for 7 right; confidence under 0.40, 7 for 3 |
| A floor of 0.45 or 0.50 | Each step above 0.40 withholds as many right tempos as wrong ones |
| Low mean spectral flux (Strobe is 0.031 and 0.042) | Of 1,257 preview-length clips only one is under 0.05, and it read right. One song isn't evidence for a rule |
| The share of onset strength above 3 kHz (Strobe 0.05 and 0.06, every previews-71 song 0.14 or more) | Promising, but measured on 71 previews only. GiantSteps' audio was deleted once its features were cached, as the dataset rules require, so it couldn't be checked on dance music, where dark, filtered mixes are common |

## What would fix Strobe, and what it needs

Strobe's kind is a confident pulse with no drums under it. Telling it apart needs a percussion measure the analyzer doesn't compute yet: the share of onset strength above 3 kHz, or the low band's periodicity at the read tempo, both cheap to add to `OnsetEnvelope`. Before it gates anything it should be measured on a few hundred preview-length dance clips:

1. Add the measure to `AnalysisFeatures` (it changes no reading, so no version bump on its own) so feature lines carry it.
2. Read previews-300 (step 4b) and GiantSteps' 30 seconds again when their audio is next on this Mac.
3. Ship a "no drums, no tempo" rule only if it withholds Strobe's kind without taking right tempos on tuning, and doesn't lose on held-out.

Until then, a whole file or a DJ app's value is what puts Strobe right. The fold errors, which are most of the rest, are the octave model's; the one step 6 trained from synthetic loops doesn't beat the off-beat rule yet (`Tools/analysis-train/MODEL.md`).
