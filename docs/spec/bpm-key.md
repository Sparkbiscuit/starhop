# BPM and key on every song

Nick, 2026-11-15: "Having BPM and key/camelot is a nonnegotiable, no matter how one gets their music. Regardless of source, irrespective of dj app use, a song that shows up in our app needs to have that analysis and it needs to be incredibly good."

The full research is in `docs/research/bpm-key-program.md`. This is the spec.

## The promise, stated honestly

Every song has a BPM and a key, with a visible source and an honest confidence, and wrong keys that clash stay at 12% or less.

- **BPM** can be excellent.
- **Key has a ceiling across the whole industry:**

  | Tool | Exact key |
  |---|---|
  | Mixed In Key | about 85-89% |
  | Traktor | about 75% |
  | rekordbox | about 70% |
  | Serato | about 62% |
  | djay | about 62% |
  | Best published models | 67-76% |

  So we get there with several sources that agree, a better analyzer, and fast correction, not one magic number.
- **Today's web analyzer on 30-second previews:**
  - BPM within 2% on about 92% of songs (98% allowing double or half time)
  - exact key 50-62%
  - the true key in its top three about 85-90%

  (`web/tools/analyzer-eval/RESULTS.md`)

## Sources, best first

Every value records its source and date.

| Tier | Source | Notes |
|---|---|---|
| 0 | You: typed, tap tempo, or picked from the candidates | Locks the value |
| 1 | The user's DJ software | djay library (Mac), rekordbox XML (`AverageBpm`, `Tonality`), Mixed In Key tags (TKEY/TBPM, "8A - 126" in the comment), Traktor NML (`TEMPO BPM`, `MUSICAL_KEY` 0 to 23), Serato (BPM in the "Serato Autotags" GEOB frame, key in TKEY), Engine DJ (`m.db`) |
| 2 | Community (1.1) | The shared knowledge base, only when two or more independent DJs agree |
| 2 | Starhop's full-track analysis of local files | |
| 3 | Bare file tags of unknown origin | ID3 TBPM/TKEY, MP4 `tmpo` (whole numbers only), Vorbis BPM/INITIALKEY; Apple's user-typed `beatsPerMinute` |
| 4 | GetSongBPM | **Left out of 1.0** (2026-11-28): no code calls it, and the source is kept on the ladder only so a stored value would still read (docs/research/2026-11-28-presubmission.md). Free with a required backlink; email them about paid-app use before adding it. A weak vote only |
| 4 | An estimate from the Apple preview | Last resort, labelled "estimated", in memory only, behind a switch (legal.md) |

**v1 tier 1 readers:** djay, rekordbox XML, and file tags (Mixed In Key and Serato). Traktor NML and Engine are Later. The Serato, Traktor, Engine and iTunesLibrary field details are from memory, so check each against real files when building its reader.

## Combining

- **Key.** Each source spreads its belief over the 24 keys with a confusion model: its error mass goes about 40% to the relative key, 25% to a fifth, 10% to the parallel key and 25% elsewhere. Sources from one family count once (all preview-derived values are one family). Multiply and normalize; the confidence is the winner's share.
- **BPM.** Fold every candidate into one octave, cluster within 1.5%, take the heaviest cluster, and use the best DJ source's exact value.
- **Octave** (×2 or ½). The user's own DJ software wins because it matches the decks; otherwise the analyzer's off-beat rule decides.
- **Display.**
  - If the user's DJ software has a value, show that, with a small marker if other sources disagree.
  - When sources split between relative major and minor, show the higher tier and add "or 8B". The mix check treats the pair as near-equivalent, since the Camelot number is the same.
- **The mix check** uses the full belief, not just the winner.

## The analyzer (StarhopAnalysis)

1. **v1: port** `web/src/lib/audio/analyze.ts`, `dsp/` and `fft.ts` to Swift on Accelerate (vDSP).
   - Parity test first: the Swift output matches the TypeScript output on the evaluation set within tolerance.
   - Then run it on full tracks: analyze several windows, pool them, and skip intros and breakdowns.
   - Target about one second per full track on an iPhone.
2. **v1: a small key reranker** of our own: under 100k parameters, Core ML, over pooled chroma, bass chroma and the template scores. Plus a logistic classifier for the tempo octave. This targets our real situation: the right key is already in the top three 85-90% of the time. Published precedent: arXiv 2611.02408, which lifted a chroma analyzer from 52% to 67% exact this way.
3. **1.1: a small CNN** (0.5 to 1M parameters, 2 to 4 MB) if the reranker plateaus below 72% exact on full tracks.

**Licences:**

| Item | Licence | Use |
|---|---|---|
| Essentia, madmom models | Non-commercial or AGPL | Not usable |
| libKeyFinder, aubio | GPL | Not usable |
| Beat This! | MIT | Fine later, for beat grids |
| GiantSteps audio | Not redistributable | Evaluate on it; don't train on it |

**Training data:** testers' own files labelled where two or more DJ tools agree (features only leave the device, with consent), FMA audio with FMAKv2 labels (check that label licence), and pitch-shift augmentation.

## Targets (v1), measured by Tools/analysis-eval

| Metric | Full tracks | Previews |
|---|---|---|
| BPM within 2%, octave-folded | 98% | 98% |
| BPM within 2%, strict | 93% | 93% |
| Key exact | 70% | 62% |
| Key MIREX weighted | 0.77 | |
| Key in top two | 88% | |
| Key in top three | | 90% |
| Clash (not exact, relative or fifth) | 12% or less | |

- **Later:** 75% exact and 0.80 MIREX on full tracks.
- **"DJ-grade"** means at least 70% exact, 0.77 MIREX and 98% folded BPM on the full-track set.
- **"Verified"** means two independent families agree.

**Ground truth:**
- One vote per independent family, as in RESULTS.md, confirmed at two or more votes and twice the runner-up.
- Grow from 46 confirmed keys to at least 300 full tracks and 300 previews, genre-balanced (dance, pop, hip-hop, German party rap).
- Keep a frozen held-out set that runs rarely.

**The CI gate:**
- Cached features live in the repo, never audio.
- A drop of more than 2 points in key exact or 1 point in BPM fails.
- A change must win on the tuning set without losing on held-out.

## UX

- **Glyph style.** Solid means verified or from your DJ software, outlined means one source, dotted means an estimate. No percentages; the confidence number isn't a calibrated probability.
- **Tap a BPM or key** for a small panel:
  - the source line ("djay, Nov 12", "Community, 4 DJs", "Estimated from preview")
  - the top three keys as Camelot chips, where one tap picks and locks
  - ½ and ×2 buttons
  - tap tempo
- **A disagreement marker** appears only when sources conflict.
- **Corrections** are tier 0 at once. With the user's opt-in they also feed the community knowledge base (1.1), where they count only when someone else agrees.

## Shared knowledge base (1.1, opt-in)

- **Store:** a CloudKit public database keyed by ISRC.
- **Record:** one `Observation` per user per song: ISRC, BPM, octave flag, key 0 to 23, source class (djay, rekordbox, Mixed In Key, full-track, manual), analyzer version and a duration bucket. No titles, artwork or Apple IDs.
- **Writes:** one vote per iCloud account (the record name is a hash of the user record ID and the ISRC). Creator-only write, world read. Clients aggregate locally.
- **Consensus:** publish "Community" values only when two or more accounts agree, or one account agrees with a compatible local estimate. Preview estimates are never uploaded. Outliers are dropped against the cluster.
- **Privacy:** it's pseudonymous (CloudKit stamps a creator), so it's opt-in, with a plain sentence in settings and the privacy policy.
- **Before building:**
  - Read Algoriddim's EULA, because republishing djay-derived values goes further than a local import.
  - Confirm CloudKit public-database quotas (see research/platform-facts.md).
- **Value:** this is the only route to DJ-grade values for a streaming-only iPhone user, and it improves as more DJs use Starhop.

## The gap to name in the first test build

At launch, a streaming-only iPhone user with no DJ software on a Mac gets preview estimates (62% exact key target) until the community base fills. Booth mode and the mix check say "estimated" there, and one-tap correction is the fix.
