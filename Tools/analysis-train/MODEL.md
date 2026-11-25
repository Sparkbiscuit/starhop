# Model card: the key reranker and the octave model

Trained by `Tools/analysis-train` (docs/plans/analyzer.md, 3.5 and steps 6 and 7). The weights are ours. The key reranker ships in analyzer version 5; the octave model doesn't ship (step 8 decides it on held-out).

How to run it is in `setup.sh`'s header. Everything it writes goes to `build/analysis-train/` (ignored). The models are rebuilt from the committed feature lines with a fixed seed; `export.sh --install` copies the compiled key reranker into `Packages/StarhopAnalysis/Sources/StarhopAnalysis/Models/` and its 100 reference examples into the package's test fixtures, and only those are committed.

## The key reranker

**Status: ships in analyzer version 5 (2026-11-25). Beats the template order on both tuning splits, and on both held-out splits in the one check.**

| | |
|---|---|
| Date | 2026-11-25 |
| Inputs | 61: pooled chroma (12), bass chroma (12), the 24 template scores, chroma spread (12), tuning strength. The whole-file pipeline's `KeyFeatures`, made by the app's own Swift code and read from the feature lines, never rebuilt in Python |
| Network | 61, 128 ReLU, 64 ReLU, 24 softmax. 17,752 weights (the plan's ceiling is 100,000). The inputs' scaling is folded into the first layer, so the app feeds the raw `KeyFeatures` |
| Training | scikit-learn's MLPClassifier, Adam, batch 64, learning rate 0.001, L2 1.0, 50 epochs, seed 2026. Two runs give the same model (a test holds it) |
| Data | fma-keys `train`: 294 songs with a confirmed key (FMAK v1 and v2 agree), CC BY, CC0 and public-domain tracks only, no artist shared with tuning or held-out. Each song in all twelve keys with its label: 3,528 examples. Attribution: `Tools/analysis-eval/data/fma-keys/attribution.json` (step 4a) |
| Never | GiantSteps (evaluation only), Apple previews, anyone's own files, CC BY-SA tracks |
| Output | `KeyReranker.mlmodel` (Core ML NeuralNetwork), input `keyFeatures` (61), output `keyProbabilities` (24: C to B major, then C to B minor). Metadata `analyzerVersion` is the version that ships it: Analyzer.version plus one |
| Size | 104 KB compiled |
| Export check | Core ML (CPU only, as the app loads it) within 1.8e-7 of Python on 100 examples |

**How the app uses it.** `KeyReranker` (StarhopAnalysis) loads the compiled model once, on the CPU. `Windows.pool` hands it each whole file's `KeyFeatures` and takes its order within the template's top five (`Key.wholeFile`); the top three are the stored candidates, and the winner's share of those five keys' probability maps onto the template's confidence band, 0.45 to 0.75 (still a ranking signal, not a probability; the UI shows none). A model that won't load, or a prediction that fails, leaves the template order, never a blank key. Previews aren't reranked: their clip has no windows to pool. On the tuning splits the reranked confidence has a median of 0.58 (the template's was 0.63), and 96% of keys stay at 0.5 or more, where the mix check counts a key in full (`MixCheck.fullKeyConfidence`). The few below it are the shakier ones: right 33 to 42% of the time, against 64 to 66% above. The scores below are that order; Swift's matches Python's exactly on both tuning splits.

On the tuning splits (fma-keys' and GiantSteps' whole-file lines; GiantSteps is scored here, never trained on):

| Split | Songs | Template exact | Reranked exact | MIREX | Top two | Top three | Truth in the template's top five |
|---|---|---|---|---|---|---|---|
| fma-keys tuning | 81 | 44 (54.3%) | **51 (63.0%)** | 0.659 to **0.747** | 57 to 63 | 70 to 74 | 78 |
| GiantSteps tuning | 377 | 207 (54.9%) | **265 (70.3%)** | 0.634 to **0.767** | 291 to 324 | 319 to 341 | 351 |
| fma-keys train (fit) | 294 | 177 | 206 | 0.700 to 0.771 | 232 to 248 | 255 to 265 | 275 |

It gets 70% of its own training songs, so it isn't memorising them (at L2 0.001 it got all of them). The last column is the ceiling for reranking within five.

**Held-out, the one check (2026-11-25, Swift, through the harness).** Run once, after the tuning numbers above were reproduced in Swift and before anything was recorded:

| Held-out split | Songs | Template exact | Reranked exact | MIREX | Top two | Top three | Clash |
|---|---|---|---|---|---|---|---|
| fma-keys held-out | 71 | 38 (53.5%) | **44 (62.0%)** | 0.631 to **0.707** | 54 to 56 | 59 to 63 | 21 to 13 |
| GiantSteps held-out | 68 | 37 (54.4%) | **47 (69.1%)** | 0.647 to **0.729** | 49 to 53 | 54 to 55 | 23 to 17 |

Every headline number goes up on both held-out splits. One count goes the other way: GiantSteps held-out has 12 keys unrelated to the truth against 8 before (fma-keys held-out goes 11 to 8, GiantSteps tuning 59 to 42); its parallel-key answers fall from 15 to 5, which is most of the gain. Pooled over tuning and held-out, GiantSteps' whole-file key is 312 of 445 exact (70.1%), the plan's 70% target, and fma-keys' is 95 of 152 (62.5%).

**Choosing L2 and epochs.** The plan's network has about 18,000 weights and fma-keys gives about 300 training songs, so it overfits without a strong penalty: at L2 0.001 and 200 epochs it fit the training songs perfectly and gained 1 key on fma-keys tuning and 34 on giantsteps tuning. A small grid on tuning (L2 0.001 to 10, 30 to 200 epochs, two seeds) found a flat region at L2 1 to 3 and 30 to 100 epochs; 1.0 and 50 sits in its middle. At L2 10 it underfits badly. Across the flat region (L2 0.3 to 3, 30 to 100 epochs) fma-keys tuning ranges 45 to 52 of 81 and GiantSteps 252 to 274 of 377, every setting above the template, so the win isn't one lucky setting. Tuning was looked at to choose these, so the held-out splits are the honest check, run once at step 7.

## The octave model

**Status: doesn't beat the off-beat rule on tuning. The rule stays; step 8 decides on held-out, as the plan says.**

| | |
|---|---|
| Date | 2026-11-25 |
| Inputs | 9, as the feature line has them: doubleRatio, offbeatRatio, lowOffbeatRatio, kickConcentration, pulseClarity, onsetRate, fluxMean, brightness, and the tempo read |
| Model | Logistic regression (scikit-learn, C 1.0), scaling folded in. Output `otherOctave`: the probability that the other octave of the tempo read is right |
| Data | 480 synthetic drum loops made by `synth_octave.py` (seed 2026) in eight styles, 88 of them needing the other octave. Nothing else is allowed: GiantSteps and previews-71 are evaluation only, and fma-keys has no tempo labels |
| Output | `TempoOctave.mlmodel`, input `tempoMeasures` (9), output `otherOctave` (1), 32 KB compiled, Core ML within 4.0e-7 of Python |

**What it decides.** Only readings whose octave is open: 78 to 95 (doubling lands at 156 to 190) and 156 to 190 (the fast rule's range). Elsewhere the tempo range settles the octave. The feature line's measures are taken at the tempo the analyzer reported, so for a reading the fast rule doubled they describe the doubled grid. The model therefore corrects the rule's choice ("flip this octave or not") rather than replacing the rule's loop as the plan describes; wiring it in that way (step 8) needs the measures at the folded tempo, which the analyzer doesn't export yet.

On the tuning splits, open readings only ("right" is strict: within 2% of the published tempo):

| Split | Tempos | Open readings | The rule right | The model right | The model flips |
|---|---|---|---|---|---|
| previews-71 tuning | 59 | 10 | **6** | 5 | 8 |
| GiantSteps 30 s tuning | 539 | 192 | 70 | **118** | 145 |
| Synthetic loops (fit) | 480 | 169 | 81 | 150 | 69 |

It wins on GiantSteps and loses on previews-71, and a model has to win on both to beat the rule.

**Why it doesn't win.** It learned to double most slow readings. That suits GiantSteps, where four in five slow readings are drum and bass folded to half, and costs previews-71, where slow readings are hip-hop at 87 to 96 that should stay. The nine measures barely separate the two kinds (on GiantSteps' tuning split their medians are within about a tenth of each other, and the spreads overlap), so what the model learns is mostly the mix of styles in its training data, which is a genre prior in disguise. For Nick's mix of house, pop and German party rap, that prior would be wrong as often as right. A useful octave model needs real labelled tempos from those genres it's allowed to train on, and the measures at the folded tempo.

## A tempo candidate reranker: not built

Step 4a found the published tempo among the analyzer's three candidates 97.4% of the time, which suggests a reranker over tempo candidates trained like the key one. At preview length it comes down to the octave model. On GiantSteps' 30-second tuning split, 111 of the 148 wrong readings are an octave off, and for every one the truth is the second candidate; for the other 37 it's the second or third in 11 (`tempo_report.py` prints where the truth sits). Whole files look the same. So beyond the octave, a candidate reranker could only choose among 3:2 rivals, which reaches 11 songs in 539, and no allowed training data shows that choice: the synthetic loops' only errors are octaves (77 read at half, 11 at double), fma-keys has no tempos, and GiantSteps and the previews are evaluation only. If an allowed source of real tempos appears (testers' files with consent, plan 1.1), it goes to the octave model first.

## Python 3.14 and coremltools

coremltools 9.0 has no native build for Python 3.14, the Mac's Python. It installs as pure Python: it can't write an ML Program or an `.mlpackage` (both need its BlobWriter) and can't run a model from Python. The plan's fallback was to pin an older Python inside the environment, a download. It wasn't needed: a model of a few dense layers is a plain NeuralNetwork spec, written as protobuf, and Xcode's `coremlcompiler` compiles it to the same kind of `.mlmodelc` the app loads. The export check runs the compiled model through Core ML itself, from Swift (`check_model.swift`), which is closer to the app than coremltools' own predict would be. If a later model needs an ML Program, that's when to pin Python 3.13.
