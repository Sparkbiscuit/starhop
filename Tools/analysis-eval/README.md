# analysis-eval

The analyzer's measuring tool and its gate (docs/plans/analyzer.md, step 2; targets in docs/spec/bpm-key.md). A Swift package, built on the app's own `StarhopAnalysis`, so what it measures is what ships.

- `analysis-eval features <audio dir>` reads audio through the analyzer and writes one JSON line per track.
- `analysis-eval score <set>` joins a set's labels with its cached feature lines and prints every metric in the plan's section 2, with the count behind each percentage, by split (tuning, held-out) and by genre.
- `recorded.json` holds the last scores. `swift test` fails on a drop of more than 2 points in key exact, or 1 point in BPM (strict or folded), in any split.

## The limit

**Cached features gate only what runs after them.** `swift test` never touches audio: it re-scores the feature lines in `data/` against the labels. That catches a change to pooling, ranking, a reranker or the scoring itself. It cannot catch a change to the DSP (decoding, tempo, chroma, templates), because the cached lines don't change when the code does.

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
