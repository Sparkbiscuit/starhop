// Segue audio analyzer: tempo, beat phase, key, energy, loudness and a 3-band waveform from a short clip.
// Pure math on Float32Arrays: no DOM, no dependencies. Runs in a Worker and in Node.

import type { Analysis, AnalysisInput, AnalyzeOptions, PitchClass } from './types.ts';
import { decimate, mixToMono } from './dsp/resample.ts';
import { computeWaveform, integratedLufs } from './dsp/loudness.ts';
import { estimateTempo, onsetEnvelope } from './dsp/tempo.ts';
import { computeChroma, estimateKey } from './dsp/key.ts';
import { P } from './dsp/params.ts';

export { keyName, camelot, parseKey } from './dsp/key.ts';

/** Bump when the algorithm changes so cached results can be refreshed. */
export const ANALYZER_VERSION = 1;

/** Below these, treat the value as a guess in the UI (see tools/analyzer-eval/RESULTS.md). */
export const LOW_BPM_CONFIDENCE = 0.5;
export const LOW_KEY_CONFIDENCE = 0.55;

/** Raw measurements behind the energy rating, exposed for diagnostics and the evaluation harness. */
export interface AnalysisFeatures {
  lufs: number;
  onsetRate: number;
  fluxMean: number;
  pulseClarity: number;
  doubleRatio: number;
  lowShare: number;
  midShare: number;
  highShare: number;
  crestDb: number;
  tuningStrength: number;
  energyRaw: number;
}

export function analyze(input: AnalysisInput, opts: AnalyzeOptions = {}): Analysis {
  return analyzeDetailed(input, opts).analysis;
}

export function analyzeDetailed(input: AnalysisInput, opts: AnalyzeOptions = {}): { analysis: Analysis; features: AnalysisFeatures } {
  const fs = input.sampleRate;
  const channels = (input.channels ?? []).filter((c) => c && c.length > 0).slice(0, 2);
  const bpmMin = opts.bpmMin ?? 78;
  const bpmMax = opts.bpmMax ?? 156;
  const buckets = opts.waveformBuckets ?? 720;

  const mono = mixToMono(channels);
  const duration = fs > 0 ? mono.length / fs : 0;

  const wf = computeWaveform(channels, mono, fs, buckets);
  const lufs = integratedLufs(channels, fs);

  const factor = Math.max(1, Math.round(fs / P.targetRate));
  const x = decimate(mono, factor);
  const fs2 = fs / factor;

  const onset = onsetEnvelope(x, fs2);
  const tempo = estimateTempo(onset, bpmMin, bpmMax);
  const chroma = computeChroma(x, fs2);
  const key = estimateKey(chroma.chroma, undefined, chroma.bassChroma, chroma.segments);

  const features: AnalysisFeatures = {
    lufs,
    onsetRate: onset.onsetRate,
    fluxMean: onset.fluxMean,
    pulseClarity: tempo.pulseClarity,
    doubleRatio: tempo.doubleRatio,
    lowShare: wf.lowShare,
    midShare: wf.midShare,
    highShare: wf.highShare,
    crestDb: wf.crestDb,
    tuningStrength: chroma.tuningStrength,
    energyRaw: 0,
  };
  features.energyRaw = energyRaw(features, tempo.bpm);
  const energy = Math.max(1, Math.min(10, Math.round(features.energyRaw)));

  const silent = lufs <= -69;
  const analysis: Analysis = {
    version: ANALYZER_VERSION,
    duration,
    bpm: tempo.bpm,
    bpmConfidence: silent ? 0 : round3(tempo.confidence),
    bpmCandidates: tempo.candidates,
    beatOffset: round4(tempo.beatOffset),
    downbeatOffset: tempo.downbeatOffset === null ? null : round4(tempo.downbeatOffset),
    key: key.key,
    keyConfidence: silent ? 0 : round3(key.confidence),
    keyCandidates: key.candidates,
    tuningCents: Math.round(chroma.tuningCents * 10) / 10,
    chroma: chroma.chroma.map(round3),
    energy: silent ? 1 : energy,
    loudness: Math.round(lufs * 10) / 10,
    waveform: wf.waveform,
  };
  if (silent) analysis.key = { tonic: 0 as PitchClass, mode: 'major' };
  return { analysis, features };
}

/**
 * Continuous energy estimate before rounding/clamping to 1..10. A hand-set heuristic, checked for
 * ordering on the evaluation previews (ballads 2-3, mid-tempo pop 5-6, club tracks 7-8, dubstep /
 * hard rock choruses 9). It rates the 30 s excerpt it is given, so a breakdown or intro scores low.
 */
function energyRaw(f: AnalysisFeatures, bpm: number): number {
  if (f.lufs <= -69) return 1;
  const clamp = (v: number, lo: number, hi: number) => (v < lo ? lo : v > hi ? hi : v);
  // Onsets per second, discounted when the onsets are soft (piano arpeggios count far less than drums).
  const activity = f.onsetRate * clamp((f.fluxMean - 0.07) / 0.07, 0, 1);
  let e = 5.6;
  e += 0.25 * clamp(f.lufs + 9, -8, 4); // loudness, kept modest: older masters are quieter without being calmer
  e += 0.5 * clamp(activity - 5, -4, 5);
  e += 5 * clamp(f.highShare - 0.08, -0.08, 0.25); // share of energy above 2 kHz (hats, noise, distortion)
  e += 2.5 * (clamp(f.pulseClarity, 0, 1) - 0.3); // a rigid, machine-like pulse reads as more driving
  if (bpm > 0) e += 0.02 * clamp(bpm - 120, -30, 30);
  return e;
}

function round3(v: number): number { return Math.round(v * 1000) / 1000; }
function round4(v: number): number { return Math.round(v * 10000) / 10000; }
