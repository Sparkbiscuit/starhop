<!-- Research report, 2026-11-15. BPM/key quality program (Fable advisor). Kept verbatim; dated facts may change. -->

# Starhop BPM/key program: advisor report

## Bottom line
"Incredibly good" is reachable for BPM, but for key it has a ceiling that no analyzer clears. DJ software itself is only about 60-85% exact on key, so the program has to be multi-source agreement plus a better analyzer plus one-tap correction. I'd define the promise as: every song has a value, a visible source and an honest confidence, and clashing-wrong keys stay under 10%.

Evidence for the ceiling:
- **Commercial tools, exact key:** Mixed In Key 85-89% (vendor-cited and small tests), Traktor about 75%, rekordbox 69-72%, Serato 60-64%, djay 61.6% (an old Digital DJ Tips test).
- **Best published full-track models:** about 73-76 MIREX and 67-76% exact on GiantSteps and FMAKv2.
- **Nick's own djay library:** of 17 songs I title-matched to `ground-truth.json`, 15 BPMs agree within 2%, two disagree (131.99 against 121, 81.13 against 124), and one track is stored at 80 where the song is about 160 (from memory). Title-only matching could have paired different versions.

## 1. Source ladder and consensus

Each source gets a prior reliability, replaced by measured numbers once the harness exists.

| Tier | Source | Notes |
|---|---|---|
| 0 | Manual entry, tap tempo, user's pick | Locks the value |
| 1 | Mixed In Key tags | TKEY/TBPM plus the "8A - 126" comment pattern; trustworthy only when that pattern is detected |
| 1 | rekordbox XML | `AverageBpm`, `Tonality` |
| 1 | Traktor NML | `TEMPO BPM`, `MUSICAL_KEY VALUE` 0-23 |
| 1 | djay library (Mac) | Section 6 |
| 1 | Serato | BPM in GEOB "Serato Autotags", key in TKEY; "Serato Analysis" is only a version stamp |
| 1 | Engine DJ | `m.db` SQLite |
| 2 | Shared knowledge base | Only with two or more independent contributors |
| 2 | Our full-track analysis of local files | |
| 3 | Bare ID3 TBPM/TKEY, MP4 `tmpo`, Vorbis `INITIALKEY` | Provenance unknown; `tmpo` is integer-only |
| 3 | Apple's `beatsPerMinute` (iTunesLibrary, MPMediaItem) | User-typed, no key field; the Apple Music API has neither |
| 4 | GetSongBPM | Unknown provenance |
| 4 | Preview analysis | Last resort |

The Serato, Traktor, Engine and iTunesLibrary field details are from memory, not checked today.

**GetSongBPM terms.** The page is behind a Cloudflare challenge for both curl and WebFetch, so this comes from search snippets of it:
- Free, but a backlink is mandatory "for private use, educational or commercial purposes", on a website or store listing.
- Accounts are suspended without notice if the link goes missing.
- 3,000 requests per hour, key required.
- Nothing addresses paid apps specifically, so email them before shipping. It is usable as a weak vote, never as a sole "good" value.

**Combining.**
- **Key:** each source spreads its probability over 24 keys with a confusion model, where its error mass goes roughly 40% relative, 25% fifth, 10% parallel, 25% other. Multiply across independent families (all Spotify mirrors count as one, all preview-derived values as one) and normalize. Confidence is the posterior of the winner.
- **Relative-key disagreements:** when two sources split relative major/minor, show the higher-tier one and mark "or 8B". The mix check treats the pair as near-equivalent because the Camelot number is the same.
- **BPM:** fold every candidate into one octave, cluster within 1.5%, and pick the heaviest cluster. Take the precise value from the best DJ source.
- **Octave:** decide it separately. The user's own DJ software wins because it matches the decks; otherwise use the analyzer's off-beat rule. Always keep ×2 and ½ one tap away.
- **Display rule:** if the user's own DJ software has a value, show that, with a small marker when consensus disagrees. Mix check uses the full posterior.

## 2. Shared knowledge base
Worth building, in 1.1 rather than v1. It is the only route to DJ-grade values for a streaming-only iPhone user, and agreement between several DJ apps beats any single one.

**Record shape.** One `Observation` per user and ISRC:
- Record name is a hash of the user record ID plus ISRC, so one account gets one vote.
- Fields: isrc, bpm, octave flag, key 0-23, sourceClass (djay, rekordbox, MIK, fullTrack, manualCorrection), analyzerVersion, durationBucket.
- No titles, artwork or Apple IDs.
- Creator-only write, world read. Clients query by ISRC and aggregate locally, so v1 needs no server.
- Later, a scheduled job with a server-to-server key writes read-only `Consensus` records.

**Consensus rules.**
- Publish as "Community" only with two or more accounts agreeing, or one account plus a compatible local estimate (inside the preview's top three and within 2% on tempo).
- Manual corrections count as a vote only when a second user or source matches.
- Preview-derived values are never uploaded.

**Poisoning.** One vote per iCloud account, outliers dropped against the cluster, and a version field so bad analyzer builds can be purged. The incentive to attack is low.

**Privacy.** This is pseudonymous, not anonymous. CloudKit stamps a creator ID, so the records form a per-user library fingerprint. Make it opt-in with plain disclosure.

**Costs.** Records are about 200 bytes, so a million observations is about 200 MB. CloudKit's public allowance is commonly cited as a 100 MB database, 2 GB transfer and 40 requests a second at baseline, scaling with active users. Apple's current pricing page was not found, so treat those as indicative. Batch lookups on import and cache locally.

**Cold start.** It starts empty; seed it from Nick's and the testers' libraries. It pays off at hundreds of contributing DJs.

**Terms.**
- ISRCs and BPM/key facts aren't MusicKit Content.
- The agreement says user metadata may be used only for a clearly disclosed service, so disclose it.
- I could not find a clause on derived data.
- Republishing djay-derived values is more aggressive than a local import. I have not read Algoriddim's EULA; read it before 1.1.

## 3. The analyzer

**Achievable accuracy.**

| Task | Method | Result |
|---|---|---|
| Key, full or 2-minute | Korzeniowski and Widmer 2018 CNN | About 74.6 weighted on GiantSteps (from a search snippet) |
| Key | MusicalKeyCNN | 73.5 weighted, 66.7% exact |
| Key | Cratefox CNN, GiantSteps+ re-annotation | 75.7% Camelot-exact, against 69.5% for Essentia's edmm profile |
| Key | S-KEY, FMAKv2 | 72.1-73.2 MIREX |
| Key | "key lime" (arXiv 2611.02408), FMAKv2 | 73.55 MIREX, 67.1% exact, from a 21.5k-parameter reranker over a chroma-template analyzer that alone scores 61.1 and 52.3 |
| Tempo | GiantSteps, best published | About 90% Accuracy1, about 97.6-97.9% Accuracy2 |

- The key lime result is our exact situation: our truth is already in the top three 85-90% of the time.
- Our preview tempo (92% and 98%) is already at the published level. What remains is the octave convention.
- I found no study that quantifies the 30-second penalty for key. Measure it ourselves by cutting 30-second clips from the same local files. My expectation is 5-10 points.

**What can legally ship.**

| Item | License | Ship? |
|---|---|---|
| Essentia | AGPL code, CC BY-NC-SA models (proprietary on request) | No |
| madmom | BSD code, CC BY-NC-SA models | No |
| libKeyFinder, aubio | GPL (from memory) | No |
| Beat This! | Code and weights MIT, 8 MB small and 78 MB full; authors warn some training data is restricted | Yes, but unnecessary for tempo; consider later for beat grids |
| MusicalKeyCNN | MIT repo, weight license unstated, trained on GiantSteps Beatport previews | Use as a baseline, not a shipped asset |
| GiantSteps audio | Not redistributable | Evaluate on it; avoid training on it |

**Recommendation: both, in order.**
1. **v1:** port the DSP to Swift with Accelerate and run it on full tracks. Analyze several windows and pool them, and skip intros and breakdowns.
2. **v1:** train a tiny reranker of our own (MLP or small transformer, under 100k parameters, Core ML) over pooled chroma, bass chroma and the template scores. Add a logistic octave classifier for tempo.
3. **1.1:** train a small CNN (0.5-1M parameters, log-frequency spectrogram, about 2-4 MB) if the reranker plateaus below 72%.

**Training data.** Our weights are ours. Use:
- Testers' own local files, labelled where two or more DJ tools agree. Only features leave the device, with consent.
- CC-licensed FMA audio with FMAKv2 labels (label license not checked).
- Pitch-shift augmentation, which gives twelve times the data with exact labels.

**Performance.** The web version takes 170 ms per 30 seconds in JavaScript. A full track with vDSP should take about a second on a phone.

## 4. Targets and harness

**Ground truth.** Keep RESULTS.md's rule of one vote per independent family, confirmed at two or more votes and twice the runner-up. Add rekordbox, Mixed In Key, djay and Traktor as families. Grow from 46 confirmed keys (about ±14 points) to at least 300 full tracks and 300 previews (about ±5), genre-stratified, with a held-out set frozen and run rarely.

**Metrics.**
- BPM within 2% and within 4%, both strict and octave-folded.
- Key exact, MIREX weighted, top-2, top-3.
- Clash rate: not exact, relative or fifth.
- Confidence calibration.

**v1 targets.**

| | Full track | Preview |
|---|---|---|
| BPM folded, within 2% | 98% | 98% |
| BPM strict | 93% | 93% |
| Key exact | 70% | 62% |
| Key MIREX | 0.77 | |
| Key top-2 | 88% | |
| Key top-3 | | 90% |
| Clash | 12% or less | |

Previews are always labelled as estimates. Later target for full tracks: 75% exact and 0.80 MIREX.

**"DJ-grade" bar.** A source earns the label at 70% exact, 0.78 MIREX and 98% folded BPM on the full-track set, which is rekordbox level. "Verified" means two independent families agree.

**CI gate.** Store cached features in the repo, not audio. Fail on a drop of more than 2 points in key exact or more than 1 point in BPM against the committed baseline. A parameter change must win on tuning without losing on held-out.

## 5. UX
- **One value, one glyph.** Solid means verified or DJ software, outlined means a single source, dotted means estimate. No percentages; RESULTS.md shows the confidence number isn't a probability.
- **Tap for detail.** A popover shows the source line ("djay, Nov 12", "Community, 4 DJs", "Estimated from preview") and the top three key candidates as Camelot chips, where one tap picks and locks.
- **Tempo controls.** ½ and ×2 buttons plus tap tempo.
- **Disagreement.** A small marker appears only when sources conflict.
- **Feeding the knowledge base.** Corrections become tier 0 locally. They upload as a `manualCorrection` observation if the user opted in, and count only when corroborated.

## 6. djay importer
Feasible on Mac; I'd make it the v1 headline.

**BPM and key need no blob decoding.** `secondaryIndex_mediaItemAnalyzedDataIndex` is plain SQL. Its rowid joins `database2`, and the 32-hex `key` is the title ID, shared across `mediaItemAnalyzedData`, `mediaItemTitleIDs` and `globalMediaItemLocations` (276 of 276 overlap). In Nick's copy:
- 276 analyzed items, none missing BPM or key, `manualBPM` unused.
- ISRC is present on 158 of 277 titles.
- Locations carry `apple-music:catalog:track:<id>`, so the remaining ISRCs resolve through MusicKit.

**TSAF notes, from hex inspection.**

| Bytes | Meaning |
|---|---|
| `TSAF` `03 00 03 00` | Magic and version |
| u32 at 0x10 | A count, probably interned strings |
| `0x2B` + class-name string | Object start; pairs follow as value then key name; `0x00` ends the object |
| `0x08` | NUL-terminated UTF-8 string |
| `0x05 nn` | Back-reference to an earlier string |
| `0x13` | float32, aligned to 4 bytes |
| `0x30` | float64, aligned to 8; dates are seconds since 2001 |
| `0x0F` | One-byte integer |
| `0x2D` / `0x2E` | Booleans 1 and 0 (per openDJ PR #594) |
| `0x0B` / `0x0C` | Arrays with a u32 count; I didn't pin down the alignment |

Use the MIT prior art rather than re-deriving: ArloL/tsaf-parser (has a TSAF.md spec) and dip-proto/djay-pro-autohotcue (byte-for-byte round trip). Older libraries may also hold `bplist00` keyed archives, per openDJ. Skip unknown records; never fail the import.

**Key index.** Provisional mapping: even index is a major key, chromatic from C (0 = C, 2 = Db); odd is the relative minor of the preceding major (1 = Am, 13 = Ebm, 19 = F#m). On the 17 matched songs, 11 fit exactly and the misses are relative, fifth or semitone errors typical of analyzers. That is not proof.

Calibration: render 24 synthetic tracks, one cadence loop per key at known BPMs, analyze them in djay, and read the indexes back. Then cross-check against rekordbox on real tracks.

**History to transitions.** There are 472 items in 15 sessions, all Apple Music, each with `startTime`, `deckNumber` and a title ID. The median gap is 81 seconds, 81% alternate decks, and one session has 212 items, so there is a lot of browsing and skipping in there. Suggest a pair when:
- consecutive items are on different decks,
- the first track played at least 60 seconds or 30% of its duration, and
- the gap is under its duration.

Rank by recurrence across sessions. Present these as suggestions to confirm, never auto-saved.

**Sandbox.** Use an open panel pre-pointed at `~/Music/djay`, read-only, with a security-scoped bookmark. Copy the `.db`, `-wal` and `-shm` files to temp and open the copy. The library is Mac only; iOS djay libraries are unreachable unless CloudKit sync brings them to the Mac. Sessions do carry a `deviceName` field.

**Legal.** A user-granted, read-only read of their own data on their own machine is ordinary interoperability and is sandbox-compliant. Read Algoriddim's EULA anyway, and don't use their trademark beyond "imports from djay".

**Fragility.** High, since the format is undocumented. Mitigate with:
- a fingerprint of the schema and the `yap2` `versionTag` rows,
- a remotely updatable key-mapping and kill switch,
- a fixtures test, and
- graceful degradation to the other sources.

## 7. Phased plan

| Phase | Work | Agent-days |
|---|---|---|
| v1 | Consensus engine and source model | 3 |
| v1 | Tag readers (ID3, MP4, Vorbis, Serato, Mixed In Key) and Traktor NML | 3 |
| v1 | djay importer, including calibration | 4 |
| v1 | Swift full-track analyzer | 4 |
| v1 | Harness and 300+300 ground-truth set | 4 |
| v1 | Key reranker and octave classifier | 4 |
| v1 | Confidence UX, candidates, tap tempo | 3 |
| 1.1 | CloudKit knowledge base | 6 |
| 1.1 | CNN key model | 6 |
| 1.1 | History to transition suggestions | 2 |
| 1.1 | Engine DJ | 1 |
| Later | Server-side consensus compaction, Beat This! beat grids, GetSongBPM if terms confirm | |

v1 totals about 25 agent-days; 1.1 about 15.

**Biggest risks.**
1. Key accuracy plateaus near 70-75% for everyone; the UX has to carry the rest.
2. Streaming-only iPhone users at launch have only preview estimates until the knowledge base fills. That is the gap in the "non-negotiable" requirement.
3. A djay format change.
4. Ground truth is too small to trust any gain.
5. The preview-analysis gray area.
6. The knowledge base's privacy and terms posture.

## Files
- Read: `/Users/nichris/Desktop/Starhop/docs/app-plan.md`, `/Users/nichris/Desktop/Starhop/docs/research/licensing.md`, `/Users/nichris/Desktop/Starhop/web/tools/analyzer-eval/RESULTS.md`, `/Users/nichris/Desktop/Starhop/web/tools/analyzer-eval/ground-truth.json`
- Scratch probes (the only files created): `/private/tmp/claude-501/-Users-nichris-Desktop/13fb5e27-2488-4a64-8745-ad980ab35b7f/scratchpad/tsaf_probe.py` and `/private/tmp/claude-501/-Users-nichris-Desktop/13fb5e27-2488-4a64-8745-ad980ab35b7f/scratchpad/calib.py`
- The djay database was read only from the existing copy.
