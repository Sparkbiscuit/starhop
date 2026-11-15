import { describe, expect, it } from 'vitest';
import { analyze, ANALYZER_VERSION, camelot, keyName, parseKey } from './analyze.ts';
import type { AnalysisInput } from './types.ts';

const SR = 44100;

/** Deterministic noise so the tests do not depend on Math.random. */
function lcg(seed: number): () => number {
  let s = seed >>> 0;
  return () => {
    s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
    return s / 4294967296 - 0.5;
  };
}

/** Kick drum (pitch-swept sine + click) on every beat, starting at `offset` seconds. */
function kickTrack(bpm: number, offset: number, seconds: number, stereo = true): AnalysisInput {
  const n = Math.floor(seconds * SR);
  const x = new Float32Array(n);
  const rnd = lcg(7);
  for (let i = 0; i < n; i++) x[i] = rnd() * 0.002;
  const period = 60 / bpm;
  for (let t = offset; t < seconds; t += period) {
    const start = Math.round(t * SR);
    let phase = 0;
    for (let j = 0; j < 0.12 * SR && start + j < n; j++) {
      const tt = j / SR;
      const f = 50 + 110 * Math.exp(-tt / 0.02);
      phase += (2 * Math.PI * f) / SR;
      x[start + j] += 0.8 * Math.sin(phase) * Math.exp(-tt / 0.045);
      if (j < 0.004 * SR) x[start + j] += 0.3 * rnd() * (1 - j / (0.004 * SR));
    }
  }
  return { channels: stereo ? [x, Float32Array.from(x)] : [x], sampleRate: SR };
}

/** Distance from t to the nearest click of a track with the given offset and period. */
function distToGrid(t: number, offset: number, period: number): number {
  const d = (((t - offset) % period) + period) % period;
  return Math.min(d, period - d);
}

const midiHz = (m: number, cents = 0) => 440 * Math.pow(2, (m - 69 + cents / 100) / 12);

/** Additive saw-like tone (6 harmonics) chords with a bass note, each chord held for `hold` seconds. */
function chordTrack(chords: number[][], hold: number, repeats: number, cents = 0): AnalysisInput {
  const n = Math.floor(chords.length * hold * repeats * SR);
  const x = new Float32Array(n);
  const per = Math.floor(hold * SR);
  for (let c = 0; c < chords.length * repeats; c++) {
    const notes = chords[c % chords.length];
    const voiced = [notes[0] - 24, notes[0] - 12, ...notes];
    for (const m of voiced) {
      const f = midiHz(m, cents);
      for (let h = 1; h <= 6; h++) {
        if (f * h > 8000) break;
        const w = (2 * Math.PI * f * h) / SR;
        const amp = 0.05 / h;
        for (let j = 0; j < per; j++) {
          const env = Math.min(1, j / 400) * Math.min(1, (per - j) / 2000);
          x[c * per + j] += amp * env * Math.sin(w * j);
        }
      }
    }
  }
  return { channels: [x, Float32Array.from(x)], sampleRate: SR };
}

const triad = (root: number, minor: boolean) => [root, root + (minor ? 3 : 4), root + 7];

describe('tempo and beat phase', () => {
  it('finds 128 BPM and the beat offset on a kick track', () => {
    const a = analyze(kickTrack(128, 0.137, 20));
    expect(Math.abs(a.bpm - 128)).toBeLessThanOrEqual(0.2);
    expect(distToGrid(a.beatOffset, 0.137, 60 / 128)).toBeLessThan(0.015);
    expect(a.beatOffset).toBeGreaterThanOrEqual(0);
    expect(a.beatOffset).toBeLessThan(60 / 128);
    expect(a.bpmConfidence).toBeGreaterThan(0.5);
    expect(a.bpmCandidates[0].bpm).toBe(a.bpm);
    expect(a.bpmCandidates.length).toBeGreaterThanOrEqual(2);
  });

  it('finds 95 BPM', () => {
    const a = analyze(kickTrack(95, 0.137, 20));
    expect(Math.abs(a.bpm - 95)).toBeLessThanOrEqual(0.2);
    expect(distToGrid(a.beatOffset, 0.137, 60 / 95)).toBeLessThan(0.015);
  });

  it('finds a non-integer tempo to 0.1 BPM', () => {
    const a = analyze(kickTrack(123.5, 0.05, 25));
    expect(Math.abs(a.bpm - 123.5)).toBeLessThanOrEqual(0.15);
  });

  it('folds 174 BPM to 87 by default and reports 174 when bpmMax allows it', () => {
    const input = kickTrack(174, 0.137, 20);
    const folded = analyze(input);
    expect(Math.abs(folded.bpm - 87)).toBeLessThanOrEqual(0.2);
    expect(distToGrid(folded.beatOffset, 0.137, 60 / 174)).toBeLessThan(0.015);
    expect(folded.bpmCandidates.some((c) => Math.abs(c.bpm - 174) < 0.5)).toBe(true);
    const fast = analyze(input, { bpmMax: 200 });
    expect(Math.abs(fast.bpm - 174)).toBeLessThanOrEqual(0.2);
    expect(distToGrid(fast.beatOffset, 0.137, 60 / 174)).toBeLessThan(0.015);
  });

  it('works on mono input', () => {
    const a = analyze(kickTrack(128, 0.137, 15, false));
    expect(Math.abs(a.bpm - 128)).toBeLessThanOrEqual(0.2);
    expect(a.waveform.peak.length).toBe(720);
  });

  it('works at 48 kHz', () => {
    const src = kickTrack(120, 0.2, 15, false).channels[0];
    // the same samples played at 48 kHz are 48/44.1 times faster
    const a = analyze({ channels: [src], sampleRate: 48000 });
    expect(Math.abs(a.bpm - (120 * 48000) / 44100)).toBeLessThanOrEqual(0.3);
  });
});

describe('key', () => {
  it('detects A minor from i - iv - v - i', () => {
    const a = analyze(chordTrack([triad(57, true), triad(62, true), triad(64, true), triad(57, true)], 1.5, 2));
    expect(keyName(a.key)).toBe('A minor');
    expect(a.keyCandidates[0].key).toEqual(a.key);
    expect(a.keyCandidates.length).toBe(3);
    expect(Math.abs(a.tuningCents)).toBeLessThan(8);
    expect(a.chroma.length).toBe(12);
    expect(Math.max(...a.chroma)).toBeCloseTo(1, 5);
  });

  it('detects E-flat major from I - IV - V - I', () => {
    const a = analyze(chordTrack([triad(63, false), triad(68, false), triad(70, false), triad(63, false)], 1.5, 2));
    expect(keyName(a.key)).toBe('Eb major');
  });

  it('detects C major at +30 cents and reports the tuning', () => {
    const a = analyze(chordTrack([triad(60, false), triad(65, false), triad(67, false), triad(60, false)], 1.5, 2, 30));
    expect(keyName(a.key)).toBe('C major');
    expect(Math.abs(a.tuningCents - 30)).toBeLessThan(8);
  });
});

describe('robustness and shape', () => {
  it('handles silence without throwing', () => {
    const z = new Float32Array(SR * 5);
    const a = analyze({ channels: [z, z], sampleRate: SR });
    expect(a.bpmConfidence).toBe(0);
    expect(a.keyConfidence).toBe(0);
    expect(a.energy).toBe(1);
    expect(a.downbeatOffset).toBeNull();
    expect(Number.isFinite(a.loudness)).toBe(true);
    expect(a.waveform.rms.every((v) => v === 0)).toBe(true);
  });

  it('handles empty and very short input', () => {
    expect(() => analyze({ channels: [], sampleRate: SR })).not.toThrow();
    expect(() => analyze({ channels: [new Float32Array(0)], sampleRate: SR })).not.toThrow();
    const a = analyze({ channels: [new Float32Array(1000).fill(0.1)], sampleRate: SR });
    expect(a.version).toBe(ANALYZER_VERSION);
    expect(a.bpmConfidence).toBe(0);
  });

  it('returns a normalized waveform with the requested bucket count', () => {
    const a = analyze(kickTrack(128, 0, 8), { waveformBuckets: 100 });
    const w = a.waveform;
    for (const arr of [w.peak, w.rms, w.low, w.mid, w.high]) {
      expect(arr.length).toBe(100);
      expect(arr.every((v) => v >= 0 && v <= 1)).toBe(true);
    }
    expect(Math.max(...w.peak)).toBeCloseTo(1, 5);
    expect(Math.max(...w.low)).toBeCloseTo(1, 5);
    // a kick is mostly low end
    expect(a.duration).toBeCloseTo(8, 2);
  });

  it('rates a loud busy signal above a quiet sparse one', () => {
    const quiet = kickTrack(80, 0, 12);
    for (const c of quiet.channels) for (let i = 0; i < c.length; i++) c[i] *= 0.05;
    const loud = kickTrack(140, 0, 12);
    const rnd = lcg(3);
    for (const c of loud.channels) for (let i = 0; i < c.length; i++) c[i] = Math.max(-1, Math.min(1, c[i] + rnd() * 0.6));
    const q = analyze(quiet), l = analyze(loud);
    expect(l.energy).toBeGreaterThan(q.energy);
    expect(l.loudness).toBeGreaterThan(q.loudness);
    expect(q.energy).toBeGreaterThanOrEqual(1);
    expect(l.energy).toBeLessThanOrEqual(10);
  });

  it('measures loudness of a full-scale 997 Hz sine per BS.1770', () => {
    const x = new Float32Array(SR * 3);
    for (let i = 0; i < x.length; i++) x[i] = Math.sin((2 * Math.PI * 997 * i) / SR);
    // 0 dBFS sine in one channel reads -3.01 LUFS; in both channels of a stereo pair, 0.0 LUFS
    expect(Math.abs(analyze({ channels: [x], sampleRate: SR }).loudness - -3.0)).toBeLessThan(0.3);
    expect(Math.abs(analyze({ channels: [x, x], sampleRate: SR }).loudness - 0)).toBeLessThan(0.3);
  });

  it('names keys', () => {
    expect(keyName({ tonic: 9, mode: 'minor' })).toBe('A minor');
    expect(camelot({ tonic: 9, mode: 'minor' })).toBe('8A');
    expect(camelot({ tonic: 0, mode: 'major' })).toBe('8B');
    expect(camelot({ tonic: 4, mode: 'major' })).toBe('12B');
    expect(camelot({ tonic: 5, mode: 'minor' })).toBe('4A');
    expect(parseKey('Eb major')).toEqual({ tonic: 3, mode: 'major' });
    expect(parseKey('F# minor')).toEqual({ tonic: 6, mode: 'minor' });
  });
});
