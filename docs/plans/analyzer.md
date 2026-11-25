# The analyzer: whole files, a key reranker, and numbers against the targets

M2 item 2 (docs/milestones.md): the full-track analyzer for local files, plus the key reranker and octave classifier in Core ML, measured against the v1 targets in docs/spec/bpm-key.md. Written 2026-11-18 for the 2026-11-19 sprint. A lead can hand each step below to an agent as its brief.

## Summary for Nick

- Today Starhop reads BPM, key and energy from the 30-second Apple preview. This plan makes it read your own music files from start to end, and adds a small model that picks the key better.
- **It only helps songs you have as files** (MP3, M4A, WAV, AIFF, FLAC, without copy protection). Apple Music streams can't be read by any app. Your djay songs are all Apple Music, so they keep djay's values and the preview estimates.
- Nothing has been measured on whole files yet. The first job is the measuring tool, so every later claim has a number.
- The first slice can ship tomorrow: import music files, and each gets BPM, key and energy read from the whole file.
- The model follows once there's data to train it on. That takes a second day at least.
- Four questions at the end are yours.

## 1. Where things stand

### What exists

| Piece | Where | State |
|---|---|---|
| The clip analyzer | `Packages/StarhopAnalysis` (`Analyzer`, `DSP/`, `Energy`) | The web analyzer on Accelerate. BPM and key are the web's code step for step. Energy is v2. `Analyzer.version` is 2 |
| In-memory decoder | `PreviewDecoder` (AudioToolbox) | Reads at most 45 seconds, from bytes in memory. Not for whole files |
| The preview queue | `App/Analysis/PreviewAnalysisQueue.swift` | Two at a time, utility priority, writes through `SongRepository.applyEstimates` with source `previewEstimate` |
| The ladder | `ValueSource`, `ResolvedValue.keeping`, `Song.applyingEstimates` | `fullTrackAnalysis` already exists as a source, tier 2. It's stored and synced. Nothing produces it yet |
| Per-measure versions | `AnalyzerVersions` (bpm 1, key 1, energy 2) | A version bump re-reads only the measure that changed |
| File import | `StarhopSources/Files/AudioFileReader`, `App/Import/` | Reads tags, length and a fingerprint inside the security scope. Keeps no bookmark, so the file can't be opened again later |
| The harness | `web/tools/analyzer-eval` (TypeScript), `Tools/analysis-eval/web-reference.ts`, `ParityTests.swift` | The web harness has the only recorded scores. The Swift parity suite is opt-in and its output goes to `build/`, which is ignored, so no Swift numbers are recorded |

### What isn't there

- **No whole-file analysis.** No decoder for it, no queue, no stored file location.
- **No gate.** docs/spec/bpm-key.md and architecture.md describe `Tools/analysis-eval` recording scores and failing on a drop. That tool holds only `web-reference.ts` and two djay probes. Tools/mixcheck-eval is the working model to copy.
- **No whole-file dataset.** Every recorded number is from 30-second previews.
- **No consensus engine.** The spec's "Combining" (each source spreading belief over 24 keys) isn't built. A song stores one value per measure, and a better tier replaces a worse one. This plan keeps that. The reranker's top three go in the value's `candidates`.
- **No Core ML anywhere,** and no Python training tool. `coremltools` isn't installed on this Mac (Python is 3.14.7).

### The numbers on record

From `web/tools/analyzer-eval/RESULTS.md`: analyzer version 1, 2026-11-15, 71 previews, 46 with a confirmed key. The Swift port runs the same BPM and key code, and its parity test demands identical values on the same samples. No run of it is recorded.

| Metric | Tuning (59 songs, 40 keys) | Held-out (12 songs, 6 keys) | Pooled | v1 preview target |
|---|---|---|---|---|
| BPM within 2%, folded | 58/59 = 98.3% | 12/12 = 100% | 70/71 = 98.6% | 98% |
| BPM within 2%, strict | 54/59 = 91.5% | 11/12 = 91.7% | 65/71 = 91.5% | 93% |
| Key exact | 25/40 = 62.5% | 3/6 = 50.0% | 28/46 = 60.9% | 62% |
| Key in top three | 36/40 = 90.0% | 5/6 = 83.3% | 41/46 = 89.1% | 90% |
| Key MIREX weighted | 0.720 | 0.533 | not recorded | none for previews |
| Clash (not exact, relative or fifth) | 5/40 = 12.5% | 3/6 = 50% | 8/46 = 17.4% | none for previews |

The clash rows are worked out here from RESULTS.md's relation counts. The harness doesn't print them. It doesn't print "top two" either.

Read these with care. RESULTS.md says so itself: 46 keys is about plus or minus 14 points, the held-out set has 6 keys, and nearby settings scored 55% to 68% on the tuning set. A fair reading is "previews are near their targets on BPM and a little short on key". Whole files: unknown.

One more recorded fact: the same preview decoded two ways can flip an octave (WANDERHURE read 160, then 80; commit c5b3cd2). So the octave rule is fragile, which is what the octave classifier is for.

## 2. The v1 targets, and how each gets measured

Targets from docs/spec/bpm-key.md. The tool is `Tools/analysis-eval`, rebuilt in step 2.

| Metric | Whole files | Previews | How it's computed |
|---|---|---|---|
| BPM within 2%, folded | 98% | 98% | Detected against truth, also at double and half |
| BPM within 2%, strict | 93% | 93% | Detected against truth as published |
| Key exact | 70% | 62% | Songs with a confirmed key only |
| Key MIREX weighted | 0.77 | | 1 exact, 0.5 fifth, 0.3 relative, 0.2 parallel |
| Key in top two | 88% | | Truth among the first two candidates |
| Key in top three | | 90% | Truth among the three candidates |
| Clash | 12% or less | | Not exact, relative or fifth |
| Time per track | about 1 second on an iPhone | under 400 ms per clip | Release build. The iPhone number needs a device |

Every report also splits by genre (dance, pop, hip-hop, German party rap) and by set (tuning, held-out), and prints the count behind each percentage.

### The datasets

| Name | What | Have it? | Licence | Use |
|---|---|---|---|---|
| **previews-71** | `web/tools/analyzer-eval/ground-truth.json`: 71 chart songs, published BPM and key with source links, one vote per source family | Yes, committed. The audio cache is local and ignored | Labels are facts gathered from public pages. Audio is Apple's previews, never committed | Preview targets today |
| **previews-300** | The same rule, grown to 300 songs, balanced over the four genres | Missing | Same | Preview targets. Step 4b |
| **giantsteps** | GiantSteps Key (about 600 two-minute dance clips with key labels) and GiantSteps Tempo. Counts from memory | Missing | The audio isn't redistributable (spec). The label licence needs a check | Whole-file targets for dance, evaluation only. Never trained on. Audio stays in `build/datasets`, ignored |
| **fma-keys** | Free Music Archive tracks under Creative Commons licences, with FMAKv2 key labels | Missing | The audio is CC, per track. The FMAKv2 label licence is unchecked (spec) | Training, and a whole-file check outside dance. Step 4a checks the licence before anything is fetched |
| **synthetic** | Chord loops and drum patterns from `Tests/.../Synth.swift`, in all 24 keys | The generator exists | Ours | Training top-up, octave cases, tests |
| **nick-local** | Nick's own DRM-free files, labelled where djay and the file's own tags agree | Depends on Nick (question 1) | His files. Features and scores stay in `build/`, never committed, never in a brief or a commit message | Local evaluation in his genres only. Not training |

**What's missing, plainly:** there is no legal, shareable set of whole commercial tracks in Nick's genres, and there won't be. Chart audio can't be redistributed. So the plan is:

1. **Dance:** GiantSteps, evaluation only. It's the benchmark the published numbers in the spec use, so our number will be comparable.
2. **Other genres:** FMA tracks with labels, as far as FMA has them. FMA is thin on chart pop and has no German party rap.
3. **Nick's genres on whole files:** only his own files can measure this, on this Mac, with nothing committed. If he has none, that slice stays preview-only until testers arrive, and the plan says so in every report.
4. **A second label family, cheaply:** djay Pro is installed and can analyze any local file. Reading its values back (the importer already does) gives one family for any file on this Mac. With the dataset's own label, that's the "two families agree" rule. rekordbox would add a third, and installing it is Nick's call (question 3).

**Rules for every dataset step:**
- Audio lives only under `build/datasets/` (ignored). Cached features and labels for public sets live in `Tools/analysis-eval/data/`. Never audio in the repo.
- A held-out split is fixed before the first run and runs rarely: once per TestFlight cut at most.
- Disk: at most 6 GB of audio at once, deleted once features are cached. Nick's Mac had 58 GB free this morning.
- Preview-derived features are for evaluation only. The shipped model isn't trained on Apple's previews (docs/spec/legal.md: nothing allows analyzing them, so we don't lean on them further).

## 3. The design

### 3.1 Reading a whole file

A new `FullTrackAnalyzer` in StarhopAnalysis. One call per file, safe from any thread:

```swift
public enum FullTrackAnalyzer {
    public static func analyze(
        _ url: URL, tempoRange: Range<Double>, progress: (@Sendable (Double) -> Void)? = nil
    ) async throws(FullTrackError) -> AnalysisResult
}
```

**Decoding.** `AVAssetReader` with one `AVAssetReaderTrackOutput`, asking for 44.1 kHz stereo 32-bit float whatever the file holds. One pass from start to end, no seeking (seeking in variable-rate MP3s lands off the mark). The caller holds the security scope.

**Memory, by design rather than by luck:**
- Each decoded buffer (about a second) is mixed to mono, decimated to 11,025 Hz and appended. Six minutes is about 16 MB.
- The analysis stops at 15 minutes of audio (about 40 MB). A longer file is a recorded mix with no single BPM or key: it fails as "too long".
- Full-rate stereo is kept only for the loudest 30 seconds so far (two 30-second blocks at most, about 21 MB). Loudness and energy read that block with the code previews use, so a file's energy and a preview's stay comparable.
- Peak under 100 MB per file. One file at a time on iPhone and iPad, two on the Mac.

**Analysis.**
- Cut the decimated signal into 30-second windows, 15 seconds apart.
- Drop windows that are much quieter than the track's loud stretches or have no clear pulse. That skips intros, outros and breakdowns.
- **BPM:** each kept window votes. Fold into one octave, cluster within 1.5%, take the heaviest cluster, refine on the longest run of agreeing windows. (The spec's combining rule, applied inside one track.)
- **Key:** sum the kept windows' chroma, louder windows counting more, then the 24 template scores as today. Also keep a bass chroma (50 to 250 Hz) for the reranker.
- **Octave:** the off-beat rule as today, until the classifier lands.
- A 30-second file must give the same BPM and key as `Analyzer.analyze` on the same samples. That's a test, so previews and files can't drift apart.

**Failures are typed,** never a crash and never a hang: no audio track, copy-protected (`hasProtectedContent`), unreadable or damaged, too long, silent, cancelled. Each read is raced against a deadline (`Deadline`, as MusicKit calls are): AVFoundation can stall on a file iCloud hasn't downloaded.

**Speed.** Target about a second per track on an iPhone (spec). Decoding six minutes of AAC is most of that, so the honest budget is two seconds, measured in a Release build. The Mac number comes from a test. The iPhone number needs Nick's phone.

### 3.2 The queue: off the main actor, kind to the battery

`App/Analysis/FullTrackAnalysisQueue.swift`, the same shape as `PreviewAnalysisQueue`: a small `@MainActor @Observable` face for the UI, and `@concurrent` static work that never touches the main actor.

- Utility priority. Starts a few seconds after the library opens.
- Stops taking new files when Low Power Mode is on, when the device runs hot (`thermalState` serious or worse), or when the app leaves the foreground on iPhone and iPad. The file in flight finishes under a background task, or is cancelled at 25 seconds and goes again later.
- No background processing task in v1. Files are read while the app is open. A 500-file library is about 15 minutes on a phone.
- Whole files come before previews for the same song: a song with a file on this device skips its preview fetch.
- Timed at 2,000 files in a test with a stub analyzer, so the bookkeeping itself is never the slow part (lesson of 2026-11-18, the 2,000-star layout).

### 3.3 Where results go, and who wins

**No new storage for the values.** They go in the song's `bpm`, `key` and `energy` as `ResolvedValue`s with source `fullTrackAnalysis`, the analyzer version, and the top three candidates. They sync like any value, so a file read on the Mac fills the song on the iPhone.

**Precedence, as the ladder already has it** (`ValueSource.tier`, tested):

| Tier | Source | Against a whole-file reading |
|---|---|---|
| 0 | Your own correction | Always wins. Stored apart, never touched |
| 1 | djay, rekordbox, Mixed In Key, Serato | Wins. The whole-file reading is dropped for that measure |
| 2 | Whole-file reading | |
| 2 | Community (1.1) | Same tier, different source: whichever is there stays |
| 3 | Bare file tags, Music app, playlist export, web backup | Replaced by the whole-file reading |
| 4 | Preview estimate | Replaced |

`SongRepository.applyEstimates` already does all of this. The queue passes `Analyzer.valueSource(fullTrack: true)`.

**Two fixes this needs:**
1. **Versions per pipeline.** Keep one counter (`Analyzer.version`, stamped on every value), and add a second set of floors, `Analyzer.fullTrackVersions`, beside `Analyzer.versions` (previews). Version 3 is the first whole-file pipeline. A change to whole-file windows or the model then never re-reads previews, and the reverse.
2. **`Song.wantsPreviewAnalysis` counts any analyzer value as stale** when the preview floor passes it, whole-file ones included. The preview queue would then fetch a preview on every launch that the ladder refuses. Count only `previewEstimate` values as stale, and skip songs whose three measures are tier 2 or better.

**What's local, in a new table** (step 5; the data model already says bookmarks and file paths are local only, never synced):

`localFile`: file fingerprint (key), song ID, bookmark data, display name, last seen, the analyzer version last tried, and the outcome (done, or which failure). One GRDB migration, v5. It touches no library row. On the Mac, security-scoped bookmarks need the sandbox entitlement `com.apple.security.files.bookmarks.app-scope`. It's a plain sandbox key with no portal step.

### 3.4 Re-reading when the analyzer improves

- On launch, the queue asks the store for files where the version last tried is below a floor in `Analyzer.fullTrackVersions`, and the song could take the result: a measure is missing, or is tier 2 to 4 and not overridden.
- It resolves the bookmark. A stale one is refreshed. A missing file is marked "file not found" and waits, with no alert.
- `applyEstimates` replaces a whole-file value only when its version is below the floor. A device on an older build never writes over a newer reading (`keeping` already refuses a lower version, and sync keeps the raw value).
- Each file is tried once per version. A failure is tried again only when the version rises or the user asks.
- Re-reads are quiet, as preview re-reads are: the Library's progress line shows only songs that have no BPM or key yet.
- A device without the file does nothing. The new value arrives by sync.

### 3.5 The key reranker and the octave classifier

**The idea.** The right key is already in the analyzer's top three about 85 to 90% of the time on previews. A small model learns which of the candidates is right from the shape of the chroma. The spec's precedent went from 52% to 67% exact this way.

**Features: made by the app's own Swift code, never rebuilt in Python.** `FullTrackAnalyzer` exposes a `KeyFeatures` value, and the harness writes it out as JSON lines. Training reads those lines. What the model learns from and what it later sees are then the same numbers by construction.

| Features | Count |
|---|---|
| Pooled chroma, tuning-corrected, scaled to sum 1 | 12 |
| Bass chroma (50 to 250 Hz), same scaling | 12 |
| The 24 template scores | 24 |
| Spread of chroma across the kept windows | 12 |
| Tuning strength | 1 |

**The key model.** 61 inputs, two hidden layers (128 and 64), 24 outputs with softmax. About 18,000 weights, well under the spec's 100,000. The app takes the model's order within the template's top five, stores the top three as candidates, and maps the winner's share into the same 0.45 to 0.75 confidence band as today (it still isn't a probability, and the UI shows none).

**The octave model.** Logistic regression over what the tempo code already measures: `doubleRatio`, `offbeatRatio`, `lowOffbeatRatio`, `kickConcentration`, `pulseClarity`, `onsetRate`, `fluxMean`, brightness and the folded BPM. One output: report this tempo, or its double. It only acts when the doubled tempo is allowed by the user's tempo range, and the user's DJ software still wins (spec).

**Training data.**
- fma-keys features (if step 4a clears the label licence), split into training and tuning.
- Pitch-shift for free: rotate the chroma and the label together. Twelve times the data with exact labels, and no audio work.
- Synthetic loops for keys FMA is thin on.
- Octave labels: tracks whose published BPM sits outside 78 to 156, from giantsteps tempo's public labels (labels only, if their licence allows) and fma. This set will be small. If it's under about 200 examples, the classifier ships only if it beats the off-beat rule on held-out. Otherwise the rule stays.
- Never GiantSteps audio or features (spec), never Apple previews, never Nick's files.
- Testers' files with consent are in the spec but need a consent screen and a privacy change. That's 1.1, not this plan.

**Where training runs.** `Tools/analysis-train/`, Python, never in the app:
- `requirements.txt` pins numpy, PyTorch (or scikit-learn if it's enough) and coremltools. The virtual environment lives in `build/analysis-train-venv` (ignored).
- `train_key.py` and `train_octave.py` read the feature lines, train with a fixed seed, print tuning scores, and write `KeyReranker.mlpackage` and `TempoOctave.mlpackage`.
- `export.sh` compiles each with `xcrun coremlcompiler compile` and copies the compiled `.mlmodelc` folders into the package.
- A model card (`Tools/analysis-train/MODEL.md`): data, counts, seed, scores, date. The weights are ours.
- Risk: coremltools may not support Python 3.14 yet. If it doesn't, the tool pins an older Python inside its environment. That's a download an agent does, and the lead should know.

**Size.** Both models together under 500 KB compiled. Checked by a test.

**How the app loads them.**
- The compiled `.mlmodelc` folders are committed as copied resources of StarhopAnalysis (`resources: [.copy(...)]`). `swift test` can't compile Core ML models, but it can load compiled ones, so the package tests run the real model.
- Loaded once, lazily, with `MLModel(contentsOf:)` and `computeUnits = .cpuOnly`: the model is tiny, and CPU-only gives the same answer on every device, which the gate needs.
- No generated class. Inputs and outputs are named arrays, wrapped in one small `KeyReranker` type that's safe to share across tasks.
- Each model's metadata carries the analyzer version it belongs to. A test checks that it matches `Analyzer.version`, so a new model can't ship without the bump that triggers re-reading.
- If a model fails to load, the analyzer uses the template order, logs it, and stamps the value one version lower, so the next good launch reads it again.

**Previews.** The reranker is tried on preview features too (step 10). It ships there only if it wins on the preview tuning set without losing on held-out, because it would re-read every preview in every library.

### 3.6 What the UI shows

The art director designs it (a brief to docs/design, with shots through the usual gate). These are the states to design for. Words are placeholders.

**On a song (the stat strip on the Song page, the Library row, the Star Map's "No key yet" cluster):**

| # | State | Notes |
|---|---|---|
| 1 | Waiting to be read | The file is known on this device and queued |
| 2 | Reading now | No per-song percentage needed; a file takes a second or two |
| 3 | Read from the whole file | A new source line, distinct from "from your files" (tags) and from "estimated". One source, so the outlined glyph (spec) |
| 4 | Read, but a better source is showing | Nothing changes on screen. Listed so nobody designs a marker we can't back up yet |
| 5 | Read again after an update | Quiet. The value may change; no badge |
| 6 | Couldn't read: copy-protected | Old iTunes purchases, Apple Music downloads. Needs plain words: nothing is wrong with the file, no app can read it |
| 7 | Couldn't read: not audio, or damaged | |
| 8 | Couldn't read: too long | Over 15 minutes. A mix, not a song |
| 9 | Read, but no tempo found | Ambient, spoken word. Key and energy may still be there |
| 10 | File not found | Moved, renamed, or the drive is unplugged. An action: Locate File |
| 11 | File still in iCloud | Not downloaded yet. It waits, with no error |
| 12 | The file is on another device | A song that came by sync. No state at all if the value came with it |

**For the whole library (the Library's progress line and ring, `LibraryWork`):**

| # | State | Notes |
|---|---|---|
| 13 | Reading files, N of M | A third stage beside "finding in Apple Music" and "reading BPM and key". Order: finding, files, previews |
| 14 | Paused: Low Power Mode | |
| 15 | Paused: the device is hot | |
| 16 | Finished, some couldn't be read | A count, and a way to see which. No toast (art-bar rule 13) |

**Actions to place:** Read Again (a failed song), Locate File (state 10), and the existing corrections, which always win.

**In the import sheet:** nothing waits. Import closes the sheet as today, and the reading shows in the Library.

## 4. Steps

Sizes are agent-hours of work, tests included. The model for each follows HANDOFF.md's routing. "Done" is tests that pass, and what couldn't be checked is said out loud.

Rules for every brief: branch from origin/main in a worktree after the lead pushes main. Time limits only through `Tools/time-limit.sh`. Every `xcodebuild` gets `-derivedDataPath`. New strings go in the catalog and `Tools/strings/approved.txt`. Test file readers on files a test writes with AVFoundation, not only on strings (lesson of 2026-11-17).

| # | Step | Size | Model | Needs |
|---|---|---|---|---|
| 1 | Whole-file decoder and windowed analysis in StarhopAnalysis | 4 h | Opus | nothing |
| 2 | `Tools/analysis-eval`: the Swift harness, recorded scores, the gate | 4 h | Sonnet | nothing (uses step 1's features when they land) |
| 3 | The app's queue and write path, this session's files only | 3 h | Opus | 1 |
| 4a | Dataset licences checked, fetch scripts, giantsteps and fma features cached | 4 h | Sonnet | 2's feature format |
| 4b | previews-71 grown to previews-300 | 6 h | Sonnet, Haiku for lookups | nothing |
| 5 | Bookmarks, the `localFile` table, re-reading on a version rise | 4 h | Opus | 3 |
| 6 | `Tools/analysis-train` and the first trained models | 5 h | Opus | 2, 4a |
| 7 | Core ML in the package, version bump, scores recorded | 3 h | Opus | 1, 6 |
| 8 | The octave classifier wired in, or dropped on the numbers | 2 h | Sonnet | 6, 7 |
| 9 | The UI states, to the art director's design | 4 h | lead, with the art director | 3 (5 for states 10 and 11) |
| 10 | The reranker tried on previews | 1 h | Sonnet | 7, 4b |
| 11 | The report against every target, and Fable's look before the cut | 1 h | Fable | all |

About 41 agent-hours. That's close to the research plan's 12 agent-days for the same three pieces, at this project's pace.

### What "done" means, step by step

**1. Whole-file decoder and windowed analysis** *(first slice)*
- Decodes files the tests write: AAC in M4A, ALAC, WAV, AIFF, mono and stereo, 44.1, 48 and 96 kHz. MP3 and FLAC from two tiny fixture files made from synthetic audio.
- A synthetic six-minute track with a quiet, beatless intro and a breakdown in another key returns the body's BPM and key.
- A 30-second file gives the same BPM and key as `Analyzer.analyze` on the same samples.
- An instrumented counter proves no more than two 30-second blocks are ever held at full rate, and the decimated signal stops at 15 minutes.
- Each failure is its own typed error: no audio, protected (a stub asset), damaged, too long, silent. Cancelling mid-file returns promptly and leaves nothing behind.
- A Release timing test on this Mac records seconds per six-minute file. The iPhone time can't be checked without a device.

**2. The harness and the gate**
- A Swift package like Tools/mixcheck-eval: `analysis-eval features <audio dir>` writes feature lines; `analysis-eval score <set>` prints every metric in section 2, with counts, by genre and by split.
- `Tools/analysis-eval/data/` holds labels and cached features for public sets. No audio.
- `recorded.json` holds the last scores. `RecordedTests` fails on a drop of more than 2 points in key exact or 1 point in BPM (spec).
- First record: previews-71 through the Swift analyzer. It should match RESULTS.md (65/71 strict, 70/71 folded, 28/46 exact). If it doesn't, that's a finding to report before anything else builds on it.
- Limit to state in its README: cached features only gate what runs after them (pooling, the models). A change to the DSP needs the audio on this Mac to refresh the cache.

**3. The queue and write path** *(first slice)*
- After Import in the file import sheet, each imported file is read while its security scope is still held, and the result is written to the song it landed on (matched by file fingerprint, whatever ID the song took).
- Store tests: a whole-file value replaces a preview estimate and a bare tag, never a djay value, never an override; an edit made during the read survives.
- Queue tests with a stub analyzer: one at a time on iPhone, pauses on Low Power Mode and heat, cancel on background, 2,000 files timed.
- `wantsPreviewAnalysis` fix from 3.3, with tests. `Analyzer.fullTrackVersions` added, version 3.
- A minimal state on screen: the Library's progress line counts files, and the Song page says the value came from the whole file. The full state table waits for step 9.
- One UI test: import a fixture file, see its BPM and key.
- Limit: no bookmark yet. Quit mid-read and the rest stay unread until the files are imported again. Say so in What to Test.

**4a. Datasets**
- Before any fetch: read and record the licences of the GiantSteps labels and the FMAKv2 labels in `Tools/analysis-eval/data/LICENCES.md`. If one doesn't allow our use, stop and tell the lead.
- Fetch scripts that write only under `build/datasets/`, stay under 6 GB, and delete audio once features are cached.
- Splits fixed and committed before the first score.
- Done when `analysis-eval score giantsteps` and `score fma-keys` print whole-file baselines and they're recorded.

**4b. previews-300**
- 229 more songs by RESULTS.md's rule: one vote per source family, confirmed at two votes and twice the runner-up. At least 60 per genre, German party rap included.
- Every sixth song held out, assigned before any run.
- Done when the harness scores it and the confirmed-key count is at least 200.

**5. Bookmarks and re-reading**
- Migration v5 adds `localFile`. A test opens a v4 library and finds every library row unchanged, `updatedAt` included.
- The table is in no sync record type (a test lists the synced tables).
- Bookmarks are made at import and resolved at launch; stale and missing ones take their states.
- Raising a floor in `fullTrackVersions` in a test re-reads exactly the files whose values are older, once each, and leaves overrides and tier 1 values alone.
- The Mac sandbox entitlement is in project.yml. Needs a signed Mac build to prove; `smoke-mac.sh` covers launch only.

**6. The training tool**
- Done 2026-11-25 on analyzer-step6: the scores and decisions are in `Tools/analysis-train/MODEL.md`. The key reranker beats the template order on both tuning splits (fma-keys 54.3% to 63.0% exact, GiantSteps 54.9% to 70.3%); the octave model wins on GiantSteps and loses on previews-71, so the off-beat rule stays. A tempo candidate reranker comes down to the octave model at preview length, so it wasn't built.
- `Tools/analysis-train/` trains both models from feature lines with a fixed seed, twice in a row to the same scores.
- Unit tests for the chroma rotation (a rotated example keeps its label's relation) and for the export (the Core ML model's outputs match the Python model's on 100 examples within 1e-4).
- Done when a key model beats the template order on the fma tuning split and on giantsteps tuning, with the numbers in MODEL.md. If it doesn't beat it, the step reports that and nothing ships.

**7. Core ML in the package**
- Done 2026-11-25 on analyzer-step6: analyzer version 5. Held-out, run once: fma-keys 38 to 44 of 71 exact, GiantSteps 37 to 47 of 68; the numbers are in `Tools/analysis-train/MODEL.md`. Every imported file is read once more for its key, quietly, at the whole-file queue's pace.
- `swift test` in StarhopAnalysis loads the committed models and matches the 100 reference outputs.
- Version bump to 5 (4 went to the preview tempo floor on 2026-11-24, docs/research/2026-11-24-preview-tempo.md), with only the whole-file key floor raised. The metadata test passes (step 6 stamps the model's `analyzerVersion` as the current version plus one). The size test passes.
- The load-failure path is tested with a missing resource.
- `recorded.json` is updated in the same commit. The change must win on tuning without losing on held-out (spec).

**8. The octave classifier**
- Shipped only if it beats the off-beat rule on held-out strict BPM. Either way the decision and the numbers go in MODEL.md.

**9. The UI states**
- The art director's design doc first, then every state in 3.6 reachable through a debug launch flag so it can be shot.
- UI tests for a file that reads, one that's protected and one that's missing. The accessibility audit passes on the new rows.
- The art director's gate from shots on all three devices.

**10. Previews**
- A harness run only. Ships to previews only on a win on previews-300 tuning with no loss on held-out.

**11. The report**
- One table in docs/status.md: every target in section 2, the measured number, the count behind it, and which sets couldn't be measured.
- "DJ-grade" is claimed only if whole-file exact is 70% or more, MIREX 0.77 or more and folded BPM 98% or more on the held-out sets.

### What runs in parallel

```
Morning, all at once:   1 (decoder)   2 (harness)   4b (previews-300)   art director's states doc
When 1 lands:           3 (queue)  ->  first TestFlight slice
When 2 lands:           4a (datasets)
When 3 lands:           5 (bookmarks)     9 (UI states)
When 2 and 4a land:     6 (training)  ->  7 (Core ML)  ->  8 (octave), 10 (previews)  ->  11 (report)
```

Steps 1, 2 and 4b touch different folders and can't collide. Step 3 and step 5 both touch the store and the app, so they run one after the other. Steps 6 to 8 are the long pole: they wait on data.

### The first slice for tomorrow's TestFlight build

**Steps 1 and 3:** import music files, and each one gets BPM, key and energy read from the whole file, on iPhone, iPad and Mac.

- About 7 agent-hours, two agents in sequence, both Opus (a decoder and a queue are concurrency code).
- Step 2 runs beside them. If its baseline lands before the cut, the build's notes can carry a first whole-file number. If not, say plainly that the reading is unmeasured.
- What to Test: import a few files you own. Check BPM and key against djay. A file that's copy-protected says so.
- Not in the slice: bookmarks, re-reading, the model, the full set of states.

## 5. Risks, and questions for Nick

### Risks the team handles

| Risk | What we do |
|---|---|
| Whole-file key may not beat previews by much before the model lands | Measure first (step 2 and 4a). Don't claim until step 11 |
| A whole-file reading replaces a bare tag that was actually better (a tag rekordbox wrote, say) | That's the spec's ladder. Step 4a's numbers tell us if tier 2 is earned. If not, hold whole-file key below tags until the model ships |
| Energy from a whole file differs from the preview's, which Nick tuned by ear | Energy reads the loudest 30 seconds with the preview's code. Compare the two on songs that have both before the cut |
| The FMAKv2 label licence doesn't allow training | Then train on synthetic loops plus tracks labelled by two tools on this Mac. Slower, and the model may wait a sprint |
| The octave set is too small to train on | Keep the off-beat rule. It's at 98.6% folded already; strict is what suffers |
| coremltools and Python 3.14 | Pin an older Python inside the tool's environment |
| A runaway compile or a full disk (2026-11-18) | `Tools/time-limit.sh`, the compiler guard, the 6 GB dataset cap, worktrees cleaned after merges |
| The held-out sets get over-used | Run them once per cut. The gate uses tuning scores |

### Questions only Nick can answer

1. **Do you own music as files without copy protection** (bought on Beatport, Bandcamp or the iTunes Store, or ripped)? Roughly how many, and where do they live? Without some, you can't try this feature yourself, and your genres can't be measured on whole tracks.
2. **May we score the analyzer on those files, on this Mac only?** Nothing is copied, committed or sent anywhere. Only numbers land in `build/`.
3. **Would you install rekordbox (free) on this Mac?** It gives a second opinion for labelling. Installing apps is yours. It's optional.
4. **Is 6 GB of temporary dataset audio on this Mac all right?** It's deleted once the numbers are extracted.

One thing to know rather than decide: this half does nothing for an Apple Music-only library. Those songs keep djay's values where you have them, and preview estimates elsewhere. The route to better values there is still the community base in 1.1.
