# analysis-eval

The analyzer's measuring tool and its gate (docs/plans/analyzer.md, step 2; targets in docs/spec/bpm-key.md). A Swift package, built on the app's own `StarhopAnalysis`, so what it measures is what ships.

- `analysis-eval features <audio dir>` reads audio through the analyzer and writes one JSON line per track.
- `analysis-eval score <set>` joins a set's labels with its cached feature lines and prints every metric in the plan's section 2, with the count behind each percentage, by split (tuning, held-out) and by genre.
- `recorded.json` holds the last scores. `swift test` fails on a drop of more than 2 points in key exact, or 1 point in BPM (strict or folded), in any split.

## The limit

**Cached features gate only what runs after them.** `swift test` never touches audio: it re-scores the feature lines in `data/` against the labels. That catches a change to ranking, a reranker or the scoring itself. It cannot catch a change to the DSP (decoding, tempo, chroma, templates), because the cached lines don't change when the code does.

**Whole-file keys are ranked by the build, not read from the line.** A file line carries `keyFeatures`, the very numbers the pipeline ranks its key from, so scoring answers each file line's key with `FullTrackAnalyzer.rankKey` over them (`FeatureLine.rankedByThisBuild`): the template order with its top five reordered by the key reranker (analyzer version 5). That is what the pipeline would answer for the same audio today, so a ranking change is measured on the cache and a line's own `key` fields only say what the build that made it answered. Clip lines have no features and are scored as made. The report says which it did, or a NOTE when the reranker didn't load.

**A DSP change needs the audio on this Mac to refresh the cache:**

1. Change the analyzer.
2. `analysis-eval features <audio dir> --set <set>` rewrites `data/<set>/features.jsonl`.
3. `swift test` now holds the new lines to `recorded.json`. A drop fails.
4. If the change is a win (tuning up without held-out down, docs/spec/bpm-key.md), `analysis-eval score <set> --record` and commit lines and record together.

`score` prints a NOTE when the cache was made by an older `Analyzer.version` than the build. It can't see a DSP change that didn't bump the version.

The audio is never in the repo, and a Mac without it can still run every test.

## Commands

From the repo root. Time-limit long runs with `Tools/time-limit.sh`, one `swift` command at a time, scratch under `build/`:

```
swift build -c release --package-path Tools/analysis-eval --scratch-path build/analysis-eval-release
build/analysis-eval-release/release/analysis-eval score previews-71
build/analysis-eval-release/release/analysis-eval score previews-71 --songs
build/analysis-eval-release/release/analysis-eval features <audio dir> --set previews-71
swift test --package-path Tools/analysis-eval --scratch-path build/analysis-eval-build
```

Run `features` from a release build: the clip analyzer takes about 110 ms a clip there, and the timings in the lines are meant for that.

| Command | What it does |
|---|---|
| `features <dir> [--pipeline clip\|file] [--set NAME] [--decoder auto\|audiotoolbox\|f32] [--out FILE] [--partial] [--merge] [--clip-seconds N] [--cache FILE]` | One line per audio file; the file's name without its extension is the track id. With `--set`, only the set's labelled songs, written to `data/NAME/features.jsonl`; a folder that lacks some of them writes nothing unless `--partial`. Without `--set`, lines go to `--out` or stdout. Exit 2 when any file failed or was missing. `--pipeline file` reads whole files (below). `--merge` (with `--set`) reads only the labelled songs the folder has and adds their lines to the set's cache, replacing a line with the same id: for sets read in batches, because their audio can't be held at once (`fetch/datasets.py`). `--clip-seconds N` (clip pipeline) keeps only the first N seconds of each file, to read a longer clip at preview length (30 s is an Apple preview). `--cache FILE` (with `--set`) names the file in `data/NAME/` the lines go to, so a set can keep a second reading of the same audio beside `features.jsonl`; `score <set> --features data/<set>/<file>` scores it (it can't be recorded). |
| `score [<set>] [--songs] [--record] [--features FILE] [--labels FILE]` | The report. `--songs` adds every song with truth, answer and verdict. `--features` scores another file instead of the cache (for comparing decoders; it can't be recorded). `--labels` reads the truth from a file outside `data/` (below). `--record` writes the scores to `recorded.json`. |
| `sets` | Lists the sets under `data/`. |

`--decoder auto` reads a file with `PreviewDecoder` (AudioToolbox, the app's own, in memory) when it can, and the `.f32` otherwise. The clip pipeline reads the first 45 seconds, as the app reads a preview.

`--pipeline file` hands each file's URL to `FullTrackAnalyzer.analyze`, which decodes it from start to end with AVFoundation, as the app reads an import (so `--decoder` doesn't apply). It reads `m4a`, `mp3`, `wav`, `aif`, `aiff`, `caf`, `aac`, `flac` and `mp4`, and runs the files one at a time. A file that won't read is named with its typed reason (`protected`, `damaged`, `tooLong`, `silent`, `timedOut`, ...) on stderr, and the rest still run. Run it from a release build: the debug build is many times slower.

**Labels outside the repo.** `score --labels FILE` takes a `labels.json` from anywhere (put it under `build/`, which is ignored) and scores it against `--features FILE`, or against the `features.jsonl` beside it. `<set>` may be left out; if it's given it must match the file's `set`. It writes nothing under `data/`, `--record` refuses it, and nothing in `RecordedTests` sees it, so labels that must stay private (a person's own files) never reach the gate or the repo. Files with no label are listed as `ignored, no label` in the report and never scored:

```
analysis-eval features <audio dir> --pipeline file --out build/datasets/<set>/features.jsonl
analysis-eval score --labels build/datasets/<set>/labels.json
```

## What's in `data/`

Labels and cached features per set, never audio. One folder a set:

```
data/<set>/labels.json      the truth
data/<set>/features.jsonl   one feature line per labelled song
```

### labels.json

```json
{
  "set": "previews-71",
  "kind": "preview",
  "about": "where the labels came from, and what to know before trusting them",
  "tracks": [
    {"id": "1709178108", "artist": "Dom Dolla", "title": "Saving Up", "genre": "dance", "split": "tuning",
     "bpm": 130, "bpmDisputed": false, "key": "Eb minor", "keyConfirmed": false}
  ]
}
```

- `kind` is `preview` (30 second clips) or `file` (whole tracks). It picks the targets a report prints.
- `id` is the audio file's name without its extension, and the feature line's `id`.
- `split` is `tuning` or `heldout`, fixed before the first run and never moved. Run held-out rarely. A set that trains a model (fma-keys) also has `train`: those songs get a column of their own and are left out of the pooled column, the genre table and the targets, so a trained model never scores itself. Extra fields in a track (`licence`, `licenceCode`) are ignored by the harness.
- `genre` is `dance`, `pop`, `hip-hop` or `german-rap` (German party rap), and a set may add others (previews-71 has `rock`). A report always lists the four.
- `bpm` is the published tempo as published, not folded. `bpmDisputed: true` leaves the song out of the BPM metrics.
- `key` is words ("Eb minor", "C# major"), read by `Camelot.parseKey`. `keyConfirmed: false` leaves the song out of the headline key metrics (docs/spec/bpm-key.md: two votes and twice the runner-up). Either of `bpm` and `key` may be absent, not both.
- A label that repeats an id, names another split, or has a key that won't read fails the test run.

### features.jsonl

One compact JSON object per line, keys sorted, in the label order. Format 1. A reader ignores fields it doesn't know, so a pipeline can add fields without a format bump. Scoring reads only `bpm`, `key`, `keyConfidence`, `keyCandidates`, `analysisMs` and `decodeMs`.

| Field | Meaning |
|---|---|
| `format` | 1 |
| `id` | The label's id |
| `pipeline` | `clip`: `Analyzer.analyze` over the first 45 seconds. `file`: `FullTrackAnalyzer.analyze` over the whole file |
| `decoder` | `audiotoolbox` (`PreviewDecoder`, the app's own), `f32` (the web harness's ffmpeg decode: raw interleaved stereo float, 44.1 kHz) or `avfoundation` (the whole-file analyzer's own reader) |
| `analyzerVersion` | `Analyzer.version` when the line was made |
| `seconds`, `sampleRate`, `tempoRange` | Audio analyzed, its rate, the tempo fold `[lower, upper)` |
| `bpm`, `bpmConfidence`, `bpmCandidates` | The tempo, a ranking signal (not a probability), and `[{bpm, score}]`: the best first, then the double or half and the strongest rival |
| `beatOffset` | Seconds from the start to the first beat |
| `key`, `keyConfidence`, `keyCandidates` | `{tonic, mode}` with tonic 0 for C up to 11 and mode `major` or `minor`; a ranking signal; `[{key, score}]` best first (three from the clip pipeline) |
| `tuningCents`, `energy`, `webEnergy`, `loudness` | As `AnalysisResult` |
| `measures` | `AnalysisFeatures` by name (`lufs`, `peakLoudness`, `lowLevel`, `brightness`, `onsetRate`, `fluxMean`, `pulseClarity`, `doubleRatio`, `offbeatRatio`, `lowOffbeatRatio`, `kickConcentration`, `lowShare`, `midShare`, `highShare`, `crestDB`, `tuningStrength`, `bpm`) |
| `keyFeatures` | Optional, for the whole-file pipeline: the reranker's inputs (below). Clip lines leave it out; file lines carry it |
| `decodeMs`, `analysisMs` | Wall time, in milliseconds to a tenth. Machine-dependent: reported, never gated |

`keyFeatures` is the plan's section 3.5 table, every array starting at C:

```json
"keyFeatures": {
  "chroma": [12 numbers, pooled, tuning-corrected, summing to 1],
  "bassChroma": [12 numbers, 50 to 250 Hz, summing to 1],
  "chromaSpread": [12 numbers, spread across the kept windows],
  "templateScores": [24 numbers: the 12 major keys from C, then the 12 minor keys from C],
  "tuningStrength": 0.5
}
```

The clip analyzer keeps its chroma internal, so clip lines don't carry `keyFeatures`; `Tools/analysis-train` (step 6) trains on lines that do. The value is `StarhopAnalysis.KeyFeatures`, from `FullTrackAnalyzer.analyzeWithKeyFeatures`: its `chroma` and `templateScores` are the pooled chroma and the 24 profile scores that picked the line's key, from the same computation, so a model sees what the app will. The 61-input order the plan gives is `chroma`, `bassChroma`, `templateScores`, `chromaSpread`, `tuningStrength`. A change to how any of them is made is a DSP change: refresh the cache from audio.

### recorded.json

Counts only, per set and split (`all`, `tuning`, `heldout`): songs, songs with a tempo, strict and folded BPM hits, confirmed keys, exact, top two, top three, and each other relation. A percentage is never stored, so it can't drift from its count. The gate also fails when a count changes (songs, tempos, confirmed keys), because the percentages can't then be compared: re-record on purpose. Timings aren't recorded.

## The metrics

`score` prints the plan's section 2, each as hits/total and a percentage, against the target for the set's kind (previews: 98% folded, 93% strict, 62% exact, 90% top three; whole files: 98%, 93%, 70% exact, 0.77 MIREX, 88% top two, clash 12% or less):

- **BPM within 2%, folded:** the detected tempo, or its double or half, within 2% of the published one.
- **BPM within 2%, strict:** the detected tempo as detected.
- **Key exact, MIREX, top two, top three, clash:** over songs with a confirmed key. MIREX weights 1 exact, 0.5 a fifth, 0.3 the relative, 0.2 the parallel. A clash is a key that isn't exact, relative or a fifth, so the parallel counts as one. The "top" ranks are the answer first, then the candidates in order. A clip with no key (confidence 0) is wrong, never exact.
- **Tempo errors:** a table beside the metrics, by split. Each counted tempo is `correct` (within 2%, the metric's own tolerance), or the detected tempo is a simple multiple of the published one within 4% of that multiple: `x2` and `x1/2` (an octave), `x3/2` and `x2/3`, `x4/3` and `x3/4`; anything else is `other`. `score --songs` lists each song's class and the ratio detected over published, so an `other` can be read for the number it is near (176 against 128 is 1.375, which lands in `x4/3`).
- **Time per track:** mean and max analysis time. The whole-file target (about 1 s on an iPhone) needs a device.
- Below the metrics: the count of each relation, and RESULTS.md's "every key label" row (unconfirmed keys included).
- **Stored tempos** (preview sets only): what a song would get. A preview keeps its tempo only at `Analyzer.minPreviewTempoConfidence` or more (analyzer version 4; docs/research/2026-11-24-preview-tempo.md), so the table counts, by split, the tempos stored and how many of those are wrong (strict, and not even folded), and the tempos withheld and how many of those were right. The BPM rows above still judge every tempo the analyzer read, so the gate never moves them.

The target column is judged on the pooled numbers. A set this small swings by several points a song (previews-71 has 46 confirmed keys and 6 in held-out), so read the counts.

## Adding a set

1. `data/<set>/labels.json`, with the splits fixed before any run.
2. `analysis-eval features <audio dir> --set <set>`, with the audio in `build/datasets/` (ignored), never in the repo.
3. `analysis-eval score <set> --record`, and commit the labels, the lines and `recorded.json`.

A set with cached features and no record fails a test, so none can slip past the gate.

## Whole-file features (step 1)

The whole-file analyzer is the second pipeline in `Sources/AnalysisEval/Extraction.swift` (`Extraction.fileLine`, `Extraction.runFiles`): call `FullTrackAnalyzer.analyze` on the file, build a `FeatureLine` with `pipeline: "file"` and `decoder: "avfoundation"`. Scoring, the gate and the format don't change. A set of whole tracks has `"kind": "file"` in its labels.

On a file line, `sampleRate` is 44100 (what the analyzer decodes at, before it decimates by four), `seconds` is the length it read, and `analysisMs` is the whole call, decoding included: the analyzer does both in one pass, so `decodeMs` is left out. The target of about 1 s a track is that number, on a device.

File lines carry `keyFeatures` (`Extraction.fileLine` calls `FullTrackAnalyzer.analyzeWithKeyFeatures`: the same result `analyze` gives, plus the reranker's inputs, at the cost of reading each window's bass chroma too).

## Public datasets (step 4a)

Two public sets, with their licences read and recorded in `data/LICENCES.md` before anything was fetched. Read that file first: it says what each set may be used for.

| Set | Labels | Use | Splits |
|---|---|---|---|
| `giantsteps` | GiantSteps+ key labels (CC BY-SA 4.0) and the crowdsourced tempo labels, for Beatport two-minute clips | Evaluation only. Never trained on | `tuning` and `heldout`: held out when sha256 of `giantsteps-v1/<id>` mod 6 is 0 |
| `fma-keys` | FMAKv2 key labels (CC BY 4.0), FMA tracks whose own licence allows commercial use | Training (CC BY, CC0 and public domain only), tuning and held-out evaluation (CC BY-SA tracks evaluate only) | `train`, `tuning`, `heldout`, by artist, so no artist spans splits; evaluation artists capped at 12 tracks |

`fetch/datasets.py` (Python standard library only, run with `-I`) builds both sets and keeps the rules of the plan's section 2:

```
python3 -I Tools/analysis-eval/fetch/datasets.py labels giantsteps      # data/giantsteps/labels.json, audio-md5.json
python3 -I Tools/analysis-eval/fetch/datasets.py labels fma-keys        # data/fma-keys/labels.json, attribution.json
swift build -c release --package-path Tools/analysis-eval --scratch-path build/analysis-eval-release
python3 -I Tools/analysis-eval/fetch/datasets.py fetch giantsteps --eval build/analysis-eval-release/release/analysis-eval
python3 -I Tools/analysis-eval/fetch/datasets.py fetch fma-keys   --eval build/analysis-eval-release/release/analysis-eval
python3 -I Tools/analysis-eval/fetch/datasets.py prune fma-keys         # drop labelled tracks that never got features
python3 -I Tools/analysis-eval/fetch/datasets.py status
```

- **Audio is written only under `build/datasets/`**, and labels and feature lines only under `data/`; the script refuses any other path. Everything under `build/datasets/`, labels and archives included, counts toward a 6 GB cap, checked before each download. It records the most it ever held in `build/datasets/<set>/peak-bytes.txt`.
- **Audio is deleted as soon as its features are cached.** `fetch` takes a batch, runs `analysis-eval features ... --pipeline file --merge` under `Tools/time-limit.sh`, checks the lines are in `data/<set>/features.jsonl`, and deletes the batch. It resumes: ids that already have lines aren't fetched again.
- **giantsteps audio:** the datasets' authors' own server (`www.cp.jku.at`), each clip against the md5 their repo publishes, with Beatport as the fallback their own script uses; the few GiantSteps+ clips neither repo lists come out of Zenodo's `audio.zip` by range request. Each batch is read twice while it is on disk: the whole-file pipeline into `features.jsonl`, and its first 30 seconds through the clip pipeline into `features-clip30.jsonl`, so tempo and key at preview length can be compared with the whole-file numbers on the same audio.
- **fma-keys audio:** single tracks out of FMAK's Zenodo zips (39 GB in all) by HTTP range requests: the zip's central directory, then the one member, never an archive whole. The member's CRC is checked as it is read.
- **Nothing downloaded is executed or imported.** Archives are read with `zipfile` and `tarfile`, and a member's own name never becomes a path.
- A track that can't be fetched or read is logged in `build/datasets/<set>/failed.txt`; `prune` then removes it from the labels before any score, and no other track's split moves.
- `fma-keys` carries `data/fma-keys/attribution.json`: artist, title, licence and link for every `train` track, as CC BY asks, for step 6's model card and the app's acknowledgements.

## giantsteps and fma-keys, the first records (2026-11-24 and 25)

Analyzer version 3, release build, run niced on a Mac whose load average was 30 to 120, so the timings are only for scale. Counts are over confirmed keys and counted tempos; the targets are the whole-file ones in the plan's section 2.

**giantsteps** (1,186 two-minute clips; 661 with a tempo, 445 with a confirmed key). "Whole" is the whole-file pipeline over the 2-minute clip; "30 s" is the clip pipeline over its first 30 seconds (`features-clip30.jsonl`, scored with `score giantsteps --features data/giantsteps/features-clip30.jsonl`, not recorded):

| | Target | Whole (recorded) | 30 s |
|---|---|---|---|
| BPM within 2%, folded | 98% | 640/661 96.8% | 618/661 93.5% |
| BPM within 2%, strict | 93% | 503/661 76.1% | 483/661 73.1% |
| Key exact | 70% | 244/445 54.8% | 211/445 47.4% |
| Key MIREX | 0.77 | 0.636 | 0.584 |
| Key in top two | 88% | 340/445 76.4% | 321/445 72.1% |
| Key in top three | none | 373/445 83.8% | 365/445 82.0% |
| Clash | 12% or less | 148/445 33.3% (81 are the parallel key) | 160/445 36.0% |

Tuning and held-out agree to within noise (whole strict 408/539 and 95/122, key exact 207/377 and 37/68).

Tempo errors, as `score` prints them (correct within 2%, a ratio within 4% of it):

| | Correct | x2 | x1/2 | x3/2 | x2/3 | x4/3 | x3/4 | other |
|---|---|---|---|---|---|---|---|---|
| giantsteps, whole (661) | 503 | 12 | 125 | 0 | 10 | 4 | 0 | 7 |
| giantsteps, 30 s (661) | 483 | 15 | 120 | 0 | 20 | 4 | 1 | 18 |
| previews-71, real Apple previews (71) | 65 | 2 | 3 | 0 | 0 | 0 | 0 | 1 |

What the errors are:

- **x1/2 is the range ceiling, not a preview problem.** 123 of the 125 whole-file halvings (118 of 120 at 30 s) are clips published at 157 BPM or more (drum and bass, hardstyle): 169 clips, of which 45 read right. The analyzer folds into 78 to 156 unless its off-beat rule says otherwise. For clips published inside 78 to 156 (482 of them) strict is 458/482 = 95.0% whole and 437/482 = 90.7% at 30 s.
- **At 30 s the in-range errors double** (45 against 24) and spread: x2/3 goes from 10 to 20 and `other` from 7 to 18. The x2/3 ones are a lock on two thirds of the tempo (127 read as 84, 125 as 82.7, 132 as 88).
- **The right tempo is usually in the answer.** When strict is wrong, the published tempo is the second or third `bpmCandidates` entry within 2% in 141 of 158 whole-file cases (89%), 149 of 178 at 30 s (84%), and 5 of 6 on previews-71. Top-three tempo is 97.4% whole, 95.6% at 30 s, 70/71 on previews-71. A tempo reranker has room.
- previews-71 holds neither of the art director's two songs (Strobe read 176 for about 128, 1.375, which lands in x4/3 here; Opus read 89 for about 126, 0.706, which is `other`), so they can't be reproduced from the cache.

**fma-keys** (461 whole tracks, keys only; train 305, tuning 83, held out 73; pooled leaves out train):

| | Target | Pooled (152) | Tuning (81) | Held-out (71) | Train (294) |
|---|---|---|---|---|---|
| Key exact | 70% | 82/152 53.9% | 44/81 54.3% | 38/71 53.5% | 177/294 60.2% |
| Key MIREX | 0.77 | 0.646 | 0.659 | 0.631 | 0.700 |
| Key in top two | 88% | 111/152 73.0% | 57/81 70.4% | 54/71 76.1% | 232/294 78.9% |
| Key in top three | none | 129/152 84.9% | 70/81 86.4% | 59/71 83.1% | 255/294 86.7% |
| Clash | 12% or less | 38/152 25.0% | 17/81 21.0% | 21/71 29.6% | 60/294 20.4% |

The template order scores about 54% on the evaluation tracks and 60% on the training ones: the 6-point gap is the split's artists, not anything learned. A model has to beat 54.3% on tuning to count.

## Version 5: the key reranker (2026-11-25)

The whole-file keys of both sets re-recorded with the key reranker (`Tools/analysis-train/MODEL.md`), ranked from the cached `keyFeatures` (The limit, above). Nothing else in the record moved. Template order, then reranked:

| | giantsteps tuning | giantsteps held-out | fma-keys tuning | fma-keys held-out | fma-keys train |
|---|---|---|---|---|---|
| Key exact | 207 to 265 of 377 | 37 to 47 of 68 | 44 to 51 of 81 | 38 to 44 of 71 | 177 to 206 of 294 |
| Key MIREX | 0.634 to 0.767 | 0.647 to 0.729 | 0.659 to 0.747 | 0.631 to 0.707 | 0.700 to 0.771 |
| Key in top three | 319 to 341 | 54 to 55 | 70 to 74 | 59 to 63 | 255 to 265 |

Pooled, giantsteps' key exact is 312/445 (70.1%), meeting the whole-file target, and fma-keys' 95/152 (62.5%). The train column is the model scoring songs it learned from, so it isn't evidence.

## previews-71, the first record

- **Labels:** converted on 2026-11-18 from `web/tools/analyzer-eval/ground-truth.json` (a test checks they still agree: tempo, key, confirmed, split). Genres were assigned by artist by hand: 42 dance, 17 pop, 6 hip-hop, 6 rock, none German party rap.
- **Audio:** the web harness's local cache, in the main checkout at `web/tools/analyzer-eval/cache/` (71 `.m4a` previews and the same 71 as `.f32`, about 785 MB, gitignored). If it's gone, `node web/tools/analyzer-eval/fetch.ts` fetches the 71 previews again (public Apple preview clips, URLs in ground-truth.json, needs curl and ffmpeg). Never commit them.
- **Cache:** `features.jsonl` was made from the `.m4a` files through `PreviewDecoder`, the path the app takes.

| | RESULTS.md (web, ffmpeg decode) | Swift, on the same ffmpeg samples (`--decoder f32`) | Swift, app decoder (`audiotoolbox`, the cache and the record) |
|---|---|---|---|
| BPM strict | 65/71 | 65/71 | 65/71 |
| BPM folded | 70/71 | 70/71 | 70/71 |
| Key exact, confirmed | 28/46 | 28/46 | **27/46** |
| Key top three | 41/46 | 41/46 | 42/46 |
| MIREX, tuning / held-out | 0.720 / 0.533 | 0.720 / 0.533 | 0.708 / 0.533 |

On the ffmpeg samples the Swift analyzer reproduces every number in RESULTS.md. Through the app's decoder the key winner moves on three songs. The two decodes differ in length (29.98 s from ffmpeg, 30.02 s from AudioToolbox), so the analysis frames land in different places; which of the two is right, and whether alignment is the whole cause, hasn't been looked into. One song matters for the headline: bad guy, G minor (exact) on the ffmpeg samples and G major (the parallel) through AudioToolbox. The others are Don't You Worry Child (G sharp minor, wrong, becomes B minor, relative to the truth) and Lose Yourself (D minor becomes D major, an unconfirmed key). No BPM verdict moves (Get Lucky reads 116.1 and 116, both inside 2%). So 28/46 and 27/46 come from one analyzer on two decodes, and one song in 46 is the size of the decoder's effect.
