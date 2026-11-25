# Dataset licences

Read on 2026-11-18, before any audio was fetched (docs/plans/analyzer.md, step 4a). Only the small label files were fetched first, to check what they say. A licence is read from the dataset's own page (and Zenodo's API), never from a mirror's summary of it; a mirror that agrees is noted as a cross-check. If a set's licence changes, this file is wrong: reread it.

Our uses:

| Set | Use | Audio |
|---|---|---|
| giantsteps | Evaluation only. Never trained on (docs/spec/bpm-key.md) | Never redistributed. Lives in `build/datasets/`, deleted once its features are cached |
| fma-keys | Training a small model whose weights ship in the app (CC BY, CC0 and public-domain tracks only), and evaluation (those plus CC BY-SA tracks) | Per-track Creative Commons licences. Only tracks whose licence allows commercial use are fetched (below) |

## GiantSteps

Two datasets by the same authors, each with two annotation sets. Only the ones with a stated licence are used.

### Key labels

| Label set | Where | Licence | Verdict |
|---|---|---|---|
| GiantSteps Key (Knees et al., ISMIR 2015, 604 clips) | https://github.com/GiantSteps/giantsteps-key-dataset | **None stated.** No LICENSE file, GitHub's licence field is empty, the README says only "For more information please contact creators" (Knees, Faraldo, Vogl) | **Not used.** No stated licence means all rights reserved |
| **GiantSteps+ EDM Key Dataset** (Faraldo and Camhi, a revision of the set above, 600 two-minute clips) | https://zenodo.org/records/4153506 (DOI 10.5281/zenodo.4153506, version 2, annotations.zip 408.6 kB). The same author's earlier record, https://zenodo.org/records/1101082 (DOI 10.5281/zenodo.1101082), holds 1,486 clips | **Creative Commons Attribution-ShareAlike 4.0 International** (https://creativecommons.org/licenses/by-sa/4.0/legalcode). Cross-check: mirdata's `giantsteps_key` loader states the same | **Used for evaluation.** CC BY-SA allows any use, including commercial, with credit |

What CC BY-SA asks of us:

- **Credit.** Cite the DOI above and Faraldo (2017), *Tonality Estimation in Electronic Dance Music: A Computational and Musically Informed Examination*, PhD thesis, Universitat Pompeu Fabra. The labels file says so in its `about`.
- **ShareAlike.** `data/giantsteps/labels.json` is an adaptation of the labels (converted to our format), so it is CC BY-SA 4.0 too, whatever the rest of the repo is licensed as. Nothing derived from it ships in the app: the set is never trained on, and a score is a count, not the labels.
- Zenodo's page says the dataset "focuses on problematic Beatport excerpts, so it is biased". It is a robustness test, not a sample of dance music. The GiantSteps Key set was gathered from Beatport users' key corrections, so the same holds there. Read the key number as such.

### Tempo labels

| Label set | Where | Licence | Verdict |
|---|---|---|---|
| GiantSteps Tempo (Knees et al., ISMIR 2015, 664 clips) | https://github.com/GiantSteps/giantsteps-tempo-dataset (`annotations/`) | **None stated**, as above | **Not used** |
| **New crowdsourced annotations for the GiantSteps Tempo dataset** (Schreiber and Müller, ISMIR 2018, the repo's `annotations_v2/`) | https://zenodo.org/records/3553625 (DOI 10.5281/zenodo.3553625, version 1.0.0, 8.2 MB) | **Creative Commons Attribution 4.0 International** on the Zenodo record (https://creativecommons.org/licenses/by/4.0/legalcode), and by Zenodo's API (`cc-by-4.0`). But the archive's own `gs_new.json` says **"CC BY-SA 4.0"** in its `meta.license`. The two disagree | **Used for evaluation**, treated as the stricter CC BY-SA 4.0 |

Both readings allow commercial use with credit, and we never train on these labels, so the disagreement changes nothing we do, only what `data/giantsteps/labels.json` is labelled as (CC BY-SA 4.0, as for the key labels). The Zenodo record's `license` field is what Zenodo and the dataset's authors published; the archive's file is the authors' own statement inside the data. Credit: Hendrik Schreiber and Meinard Müller, "A Crowdsourced Experiment for Tempo Estimation of Electronic Dance Music", ISMIR 2018 (DOI 10.5281/zenodo.1492437). The tempo clips are the 664 in Knees et al.'s repo; the new annotations are for the same clips, so the audio ids match.

### The audio

The audio is Beatport's own two-minute preview clips. **Neither Zenodo's CC BY-SA label nor anything else here gives us rights to it**: the licence a dataset author puts on a record can't relicense a third party's recording. We hold it as evaluation material only:

- fetched into `build/datasets/` (ignored), never into the repo, never redistributed;
- analyzed on this Mac, then deleted once its features are cached;
- no feature of it is ever used for training (docs/spec/bpm-key.md: "Evaluate on it; don't train on it"). The cached feature lines in `data/giantsteps/` are 61 summary numbers per clip plus a tempo and a key, and can't be turned back into audio. They exist so `swift test` can gate scoring without the audio.

Where the audio comes from, all official:

- **Every clip with a published md5:** the datasets' authors' own archive, `https://www.cp.jku.at/datasets/giantsteps/backup/<id>.LOFI.mp3` (Institute of Computational Perception, JKU Linz; the repos' `audio_dl.sh` tries it first), checked against the md5 in their repo's `md5/` folder. Beatport's own `http://geo-samples.beatport.com/lofi/<id>.LOFI.mp3`, which the same script falls back to, is the second choice. We read their script and never run it.
- **The GiantSteps+ clips neither repo lists** (their md5s are unknown): the Zenodo record's `audio.zip`, one member at a time by HTTP range request, never the 856 MB archive whole.

No licence, terms or permission from Beatport covers this use; the audio's rights stay with Beatport and the labels. The use is private evaluation on one Mac, which is how the research community has used the set since 2015. If Nick or counsel wants it stricter, score only the clips the Zenodo record's own `audio.zip` holds (the 600 GiantSteps+ clips) and drop the tempo-only ones.

## FMA keys

### The labels

| What | Where | Licence |
|---|---|---|
| **FMAKv2**, key and mode for 5,489 FMA tracks (Kong et al., ISMIR 2024, a revision of FMAK) | https://zenodo.org/records/12759100 (DOI 10.5281/zenodo.12759100, `fmakv2.csv`, 300.3 kB) | **Creative Commons Attribution 4.0 International**. The record: "The FMAK metadata is made freely available for public use under a Creative Commons Attribution 4.0 International License" |
| FMAK (v1), the original expert labels (Wong and Hernandez, ISMIR-LBD 2023) | https://zenodo.org/records/10719860 (DOI 10.5281/zenodo.10719860, `fma_keys_metadata.csv`), code and `keys.csv` at https://github.com/stellaywong/fma_keys | **CC BY 4.0** for the metadata (MIT for the code) |

Training on these labels, and shipping weights trained on them, is allowed: CC BY asks for credit and nothing else. Credit, as the FMAKv2 record asks:

- Yuexuan Kong, Vincent Lostanlen, Gabriel Meseguer-Brocal, Stella Wong, Mathieu Lagrange and Romain Hennequin, "STONE: Self-supervised Tonality Estimator", ISMIR 2024 (arXiv 2407.07408);
- Stella Wong and Gandalf Hernandez, "FMAK: A Dataset of Key and Mode Annotations for the Free Music Archive", ISMIR late-breaking demo, 2023.

The FMAKv2 record says about 200 of its annotations differ from v1 and that the FMAK authors did not verify the changes and are not liable for mislabellings. So a track's key counts as **confirmed** only where v1 and v2 agree (two independent label passes, the same rule as the spec's "two votes"); a disputed track keeps its v2 key as a label but stays out of the headline key metrics and out of training.

### The audio

The labels' licence says nothing about the audio. The FMA dataset (Defferrard, Benzi, Vandergheynst and Bresson, ISMIR 2017, https://github.com/mdeff/fma) and FMAK both say: "We do not hold the copyright on the audio and distribute it under the license chosen by the artist." Both also say "The dataset is meant for research purposes." That is a statement of intent, not a licence term, and the licence that binds is each track's own Creative Commons licence (`track.license` in FMA's `tracks.csv`, metadata under CC BY 4.0).

**The rule for what we fetch, train on and evaluate on** (fixed by the lead on 2026-11-18). A track is fetched only if its own licence allows commercial use and doesn't forbid derivative works, and what it may be used for depends on the licence:

| Licence | Fetched? | Train the shipped model on it? | Evaluate on it? | Why |
|---|---|---|---|---|
| CC BY, CC0, Public Domain Mark | Yes | **Yes** | Yes | Commercial use allowed, credit is all CC BY asks |
| CC BY-SA | Yes | **No** | Yes | ShareAlike could arguably reach weights shipped in a paid app, and the risk isn't worth a few hundred tracks |
| any NonCommercial (NC) | **No** | No | No | Weights that ship in a paid app are a commercial use of what they were trained on |
| any NoDerivatives (ND) | **No** | No | No | Not clearly allowed; a conservative reading of "adaptation" |
| other or unrecorded ("Music Sharing", "Free Music Philosophy", "PennSound", the sound-recording common-law note, blank) | **No** | No | No | No Creative Commons grant to read |

How the split enforces it (`Tools/analysis-eval/fetch/datasets.py`, `labels fma-keys`): a CC BY-SA track is never in the `train` split, and any artist with a CC BY-SA track is kept out of `train` altogether, so evaluation tracks and training tracks never share an artist. Each label carries its `licence`, and a test checks that no `train` track is CC BY-SA, NC, ND or unknown.

**Credit for the training tracks.** CC BY asks that a work's artist, title and licence be given. `data/fma-keys/attribution.json` lists every track in the `train` split: artist, title, licence, a link to the licence, and the track's FMA page. Step 6's model card and the app's acknowledgements read it. It is regenerated by the same script and checked against the labels by a test.

The audio is fetched from FMAK's own Zenodo record (the full-length tracks, in 39.3 GB of zips; we read single files out of the zips over HTTP range requests, never the whole archive), into `build/datasets/`, and deleted once its features are cached. It is never committed. What is committed is the feature lines: 61 summary numbers per track, not audio.
