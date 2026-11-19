# Mix check

"Can these two songs mix?" goes beyond Camelot. Two layers, in this order:

1. **Proven:** the pair is a saved transition. Show your rating and notes. Never score it.
2. **Predicted:** a band with one plain line of reasons.

| Band | Score |
|---|---|
| Should work | 0.75 and up |
| Needs a trick | 0.5 to 0.75 (say which: pitch, key shift, a cut; it always names one) |
| Worth a try | 0.5 to 0.75 with no trick to name: genre and era, or an unsure key, hold it back |
| Hard | 0.3 to 0.5 |
| Unlikely | under 0.3, hidden from suggestions |

Example line: "126 to 128 BPM (+1.6%), 8A to 9A, energy up one." For Needs a trick and Worth a try the line leads with what set the band (the tempo for pitch, "works if you pitch it down a semitone" for a key shift, the clash or the leap for a cut, "another genre, 10 years apart" for Worth a try), then the rest in this order, so a line cut short still explains its band (desk 2026-11-18-mixcheck).

Mixgraph already markets a "chemistry score", so this serves the map. Don't lead the marketing with it, and make no "AI" claims anywhere.

## Factors

### Tempo (a gate)
Take the best of ×1, ×2 and ×½: `r = bpmB × m / bpmA`, and `p = |r − 1| × 100` is the pitch change in percent. The score is piecewise linear:

| Pitch change p | Score |
|---|---|
| up to 2% | 1.0 |
| 2% to 4% | falls to 0.6 |
| 4% to 16% | falls to 0 (0.5 at 6%, 0.3 at 10%, 0.15 at 13%) |

Up to 13% a tempo change is a pitch ride: it can cost a pair Should work, but never hides it. The band there is what the rest of the pair scores, at best "Needs a trick: pitch", even where the score has fallen further. Past 13% the tempo gates the score as above. Why: Nick's links jump 11 to 13% (brand new chanel$ 126 into Wasted 112, Ritual 115 into Saving Up 130), and the first line, which reached 0 at 10%, hid the kind of pair he plays (2026-11-17).

Half or double time multiplies the score by 0.9 and adds the label "half time" or "double time". Above the user's maximum pitch (default 6%), the band can't be better than "Needs a trick".

### Key (weight 0.45)
Base scores on the Camelot wheel:

| Relation | Score |
|---|---|
| Same key | 1.0 |
| ±1, or relative | 0.9 |
| +2, or diagonal | 0.7 |
| +7 (up a semitone) | 0.6 |
| −2 or −7 | 0.5 |
| Anything else | 0.2 |

- **Pitch-shift options.** Also score B shifted ±1 and ±2 semitones (one semitone is 7 steps on the wheel), at −0.1 per semitone. If that wins, say so: "works if you pitch B down a semitone".
- **Without key lock** (a setting; the default assumes key lock on), the tempo change moves B's key by `round(−12 × log2(r))` semitones, where `r` is B's BPM over A's: B is played at A's tempo, so a faster B is slowed down and its key drops (`MixCheckFactors.key`).
- **Weight by confidence.** `effective = c × score + (1 − c) × 0.6`, where c is the lower of the two songs' key confidences. From 0.5 up, c counts as 1: preview estimates land around 0.6, and the weighting held every pair of them under Should work (on Nick's library, none of 992 pairs). The line ends "keys estimated" when either key is a preview estimate, instead of the band dropping for it (2026-11-18). The eval's own order is no worse for it: hit@10 0.333 either way, mean rank 15.8 to 15.7.
- **Cuts.** For cut, drop and spinback transitions the key weight is halved; they matter for party rap and pop.

### Energy (weight 0.2)
Score the change against the intended slope at that spot in the set: `exp(−((ΔE − slope)²) / (2 × 1.2²))`.
- The slope comes from the set's energy shape, or from position (build in the first two thirds, then hold).
- A standalone pair uses a slope of 0.

### Your graph (weight 0.2)
- **Shared neighbours:** an Adamic-Adar sum over songs that neighbour both A and B in your transitions, normalized to 0 to 1.
- A two-song bridge A→x→B counts as at least 0.8.
- A saved B→A counts as at least 0.6.

### Genre and era (weight 0.15)
`0.6 × genre overlap (Jaccard over genres and tags) + 0.4 × exp(−year gap / 8)`. Cross-genre is often the point, so the weight stays low.

### Vocals and intro/outro
Only where real data exists: tags, rekordbox cues, local-file analysis (M2). Otherwise leave the factor out; never guess.

## Combining

`predicted = tempo × weighted mean of the available factors`.
- Missing factors drop out and the weights renormalize.
- The line says what it was based on: "based on tempo and key only".

## Learning on the device

- A small logistic regression over the factor scores, plus flags for half/double time and key shift.
- **Positives:** saved transitions, weighted by rating (rating 0 counts as 0.5).
- **Negatives:** five sampled unsaved pairs per positive, at weight 0.2.
- An L2 penalty pulls toward the default weights; it relaxes as transitions add up, and holds the defaults until about 50 exist. If 40% of your saves break Camelot, the key weight falls.
- Retrain in the background when transitions change (milliseconds). The weights sync in Settings.
- **Phasing:** v1 ships the fixed weights; learning comes in 1.1, once evaluation shows it helps.

## Where it shows

- The song page: "Mixes Into" (proven), then "Could Work Next" (predicted, top 10).
- The transition picker, sorted best first.
- Between rows in a set.
- Booth mode: proven first, then predicted.
- The Library's "fits the selected song" filter: the tight list. Proven, Should work, and Needs a trick within the maximum pitch (6%); pitch rides past it stay in Try Next and Booth's Could Work, not here (2026-11-18: on Nick's library, from 11.8 songs a fit on average to 5.9, Language from 17 to 6).
- The path-finder: costs favour proven, highly rated transitions; predicted edges appear only as dashed "untried" hops when no proven path exists.

## Evaluation (do this before shipping)

- **Data:** `/Users/nichris/Desktop/Starhop/DJ notes.segue.json`, plus Nick's djay history and later imports.
- **Test:** hide 20% of the saved transitions at random, ten times. For each hidden pair (A, B), rank every song in the library as a next song after A and record whether B lands in the top 10 (hit@10) and its rank.
- **Baseline:** plain Camelot relation plus BPM distance (the web's `compatScore`).
- **Ship rule:** if the mix check doesn't beat the baseline on hit@10, ship the baseline with the same explanations.
- **Then:** three to five DJs rate 50 pairs blind, and we check that the bands agree with them.
- The harness lives in `Tools/mixcheck-eval/` with a CI test that fails if hit@10 drops below the last recorded value.

### First run (2026-11-17)

- **Data:** `DJ notes.enriched.segue.json` (the plain file has no BPM, key or energy): 32 songs, 14 transitions, so 3 hidden a fold and 30 held-out pairs. Songs A already links to are left out of every ranking.
- **Result:** the baseline found 13 of 30 in its top 10 (0.433, mean rank 14.5); the mix check 10 (0.333, mean rank 15.4). Taking out genre, energy or the graph, or treating every key as sure, left it at 0.333.
- **Why:** the tempo gate. Nick's real links jump 11 to 13% in tempo (brand new chanel$ 126 into Wasted 112, Ritual 115 into Saving Up 130), which the gate scores 0, so they tie with every impossible pair.
- **Shipped:** by the rule, lists sort in the baseline's order (`MixCheck.shippedRanking`) and show the mix check's bands and line. Thirty pairs is small; rerun `swift run --package-path Tools/mixcheck-eval mixcheck-eval --ablate` as the library grows, and before changing the gate.

### Second run: the pitch ride (2026-11-17)

- **Change:** the tempo line reaches 0 at 16% instead of 10%, and up to 13% the band is the rest of the pair's, at best Needs a trick: pitch (the table above).
- **Result, same folds:** the baseline and the shipped order are unchanged, 0.433 (mean rank 14.5). The mix check's own order stays at 0.333, its mean rank 15.4 before and 15.8 after: its score still falls steeply past 4%, so Nick's 11 to 13% links still rank low by score. What changed is that they're no longer hidden, and the band names the trick. `recorded.json` holds this run.
