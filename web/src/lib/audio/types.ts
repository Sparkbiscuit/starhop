// Contract between the analyzer (analyze.ts) and the rest of the app. Keep it stable.

/** Pitch class: 0 = C, 1 = C#/Db, ... 11 = B */
export type PitchClass = 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11;
export type Mode = 'major' | 'minor';
export interface MusicalKey { tonic: PitchClass; mode: Mode }

export interface AnalysisInput {
  /** One or two channels of PCM, -1..1 */
  channels: Float32Array[];
  sampleRate: number;
}

export interface AnalyzeOptions {
  /** Fold the tempo into [bpmMin, bpmMax). Defaults 78 and 156 (house/pop DJ convention: 160+ only when clearly D&B/dubstep-fast). */
  bpmMin?: number;
  bpmMax?: number;
  /** Number of waveform buckets. Default 720. */
  waveformBuckets?: number;
}

export interface Waveform {
  /** Absolute peak per bucket, 0..1 (normalized to the loudest bucket) */
  peak: number[];
  /** RMS per bucket, 0..1 (same normalization) */
  rms: number[];
  /** Band energy per bucket, each 0..1 normalized to its own max: lows < 200 Hz, mids 200 Hz - 2 kHz, highs > 2 kHz */
  low: number[];
  mid: number[];
  high: number[];
}

export interface Analysis {
  /** Bump when the algorithm changes so cached results can be refreshed. */
  version: number;
  duration: number;
  bpm: number;
  bpmConfidence: number; // 0..1
  /** Top tempo hypotheses including octave alternatives, best first */
  bpmCandidates: { bpm: number; score: number }[];
  /** Seconds from the start of the audio to the first beat of the detected grid */
  beatOffset: number;
  /** Seconds to the first estimated downbeat (bar start), or null if not confident */
  downbeatOffset: number | null;
  key: MusicalKey;
  keyConfidence: number; // 0..1
  keyCandidates: { key: MusicalKey; score: number }[];
  tuningCents: number;
  /** Normalized mean chroma, index 0 = C */
  chroma: number[];
  /** 1..10, Mixed-In-Key-like perceived energy */
  energy: number;
  /** Approximate integrated loudness in LUFS */
  loudness: number;
  waveform: Waveform;
}
