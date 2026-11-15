import { getFFT, hann } from '../fft.ts';
import type { MusicalKey, Mode, PitchClass } from '../types.ts';
import { P } from './params.ts';

/** Key profiles (index 0 = tonic). Values from the literature; see RESULTS.md for which one won. */
export const KEY_PROFILES: Record<string, { major: number[]; minor: number[] }> = {
  krumhansl: {
    major: [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88],
    minor: [6.33, 2.68, 3.52, 5.38, 2.6, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17],
  },
  temperley: {
    major: [5.0, 2.0, 3.5, 2.0, 4.5, 4.0, 2.0, 4.5, 2.0, 3.5, 1.5, 4.0],
    minor: [5.0, 2.0, 3.5, 4.5, 2.0, 4.0, 2.0, 4.5, 3.5, 2.0, 1.5, 4.0],
  },
  shaath: {
    major: [6.6, 2.0, 3.5, 2.3, 4.6, 4.0, 2.5, 5.2, 2.4, 3.7, 2.3, 3.4],
    minor: [6.5, 2.7, 3.5, 5.4, 2.6, 3.5, 2.5, 5.2, 4.0, 2.7, 4.3, 3.2],
  },
  edma: {
    major: [0.16519551, 0.04749026, 0.08293076, 0.06687112, 0.09994645, 0.09274123, 0.05294487, 0.13159476, 0.05218986, 0.07443653, 0.06940723, 0.0642515],
    minor: [0.17235348, 0.05336489, 0.0761009, 0.10043649, 0.05621498, 0.08527853, 0.0497915, 0.13451001, 0.07458916, 0.05003023, 0.09187879, 0.05545106],
  },
  bgate: {
    major: [1.0, 0.0, 0.42, 0.0, 0.53, 0.37, 0.0, 0.77, 0.0, 0.38, 0.21, 0.3],
    minor: [1.0, 0.0, 0.36, 0.39, 0.0, 0.38, 0.0, 0.74, 0.27, 0.0, 0.42, 0.23],
  },
  braw: {
    major: [1.0, 0.1573, 0.42, 0.157, 0.5296, 0.3669, 0.1632, 0.7711, 0.1676, 0.3827, 0.2113, 0.2965],
    minor: [1.0, 0.233, 0.3615, 0.3905, 0.2925, 0.3777, 0.1961, 0.7425, 0.2701, 0.2161, 0.4228, 0.2272],
  },
};

export interface ChromaResult {
  /** 12 bins, C = 0, normalized so the largest bin is 1 (all zeros for silence). */
  chroma: number[];
  /** Same, restricted to fundamentals below P.keyBassMaxHz (the bass line). */
  bassChroma: number[];
  /** Unnormalized chroma per block of P.keySegmentFrames frames (empty when that is 0). */
  segments: number[][];
  /** Estimated deviation of the recording's tuning from A = 440 Hz, in cents (-50..50). */
  tuningCents: number;
  /** How concentrated peak tunings are around the estimate (0..1). */
  tuningStrength: number;
}

/** Tuning-aware harmonic pitch-class profile summed over the clip. `x` is mono at `fs` (about 11 kHz). */
export function computeChroma(x: Float32Array, fs: number): ChromaResult {
  const win = P.keyWin, hop = P.keyHop;
  const zero: ChromaResult = { chroma: new Array<number>(12).fill(0), bassChroma: new Array<number>(12).fill(0), segments: [], tuningCents: 0, tuningStrength: 0 };
  if (x.length < win) return zero;
  const nF = Math.floor((x.length - win) / hop) + 1;
  const fft = getFFT(win);
  const w = hann(win);
  const re = new Float64Array(win), im = new Float64Array(win);
  const half = win >> 1;
  const mag = new Float64Array(half + 1);
  const kLo = Math.max(2, Math.ceil((P.keyMinHz * win) / fs));
  const kHi = Math.min(half - 2, Math.floor((Math.min(P.keyMaxHz, fs * 0.45) * win) / fs));
  if (kHi <= kLo) return zero;

  // Magnitude spectrogram over the analysed band.
  const nB = kHi - kLo + 3; // one guard bin on each side
  const spec = new Float32Array(nF * nB);
  for (let i = 0; i < nF; i++) {
    const off = i * hop;
    for (let j = 0; j < win; j++) { re[j] = x[off + j] * w[j]; im[j] = 0; }
    fft.transform(re, im);
    const row = i * nB;
    for (let k = kLo - 1, c = 0; k <= kHi + 1; k++, c++) spec[row + c] = Math.sqrt(re[k] * re[k] + im[k] * im[k]);
  }

  // Harmonic emphasis: median over time per bin removes drum hits and other short broadband events.
  const L = Math.max(0, P.keyMedianFrames | 0);
  let harm = spec;
  if (L > 0 && nF > 2 * L) {
    harm = new Float32Array(nF * nB);
    const buf = new Float32Array(2 * L + 1);
    for (let c = 0; c < nB; c++) {
      for (let i = 0; i < nF; i++) {
        const lo = Math.max(0, i - L), hi = Math.min(nF - 1, i + L);
        let m = 0;
        for (let t = lo; t <= hi; t++) {
          // insertion sort into buf
          const v = spec[t * nB + c];
          let p = m++;
          while (p > 0 && buf[p - 1] > v) { buf[p] = buf[p - 1]; p--; }
          buf[p] = v;
        }
        harm[i * nB + c] = buf[m >> 1];
      }
    }
  }

  // Collect spectral peaks: pitch (fractional MIDI), weight, frame.
  let cap = 1 << 15;
  let pk = new Float32Array(cap), wt = new Float32Array(cap), fr = new Int32Array(cap);
  let np = 0;
  const binToMidi = (k: number) => 69 + 12 * Math.log2((k * fs) / win / 440);
  const pow = P.keyMagPower;
  const roll = P.keyHiRolloffHz;
  const bgHalf = Math.max(0, P.keyBackgroundBins | 0);
  const hCheck = [3, 5, 6, 7]; // partial numbers that land on a different pitch class than their fundamental
  const hOff = hCheck.map((h) => 12 * Math.log2(h));
  for (let i = 0; i < nF; i++) {
    const frameStart = np;
    const row = i * nB;
    let mx = 0;
    for (let c = 0; c < nB; c++) { const m = harm[row + c]; mag[c] = m; if (m > mx) mx = m; }
    if (mx <= 1e-7) continue;
    const thr = mx * P.keyPeakRel;
    for (let c = 1; c < nB - 1; c++) {
      const m = mag[c];
      if (m < thr || m <= mag[c - 1] || m < mag[c + 1]) continue;
      const a = mag[c - 1], cc = mag[c + 1];
      const den = a - 2 * m + cc;
      const d = den < 0 ? (0.5 * (a - cc)) / den : 0;
      let pm = m - 0.25 * (a - cc) * d;
      if (bgHalf > 0) {
        // subtract the local spectral floor so only what stands out of the noise counts
        const lo = Math.max(0, c - bgHalf), hi = Math.min(nB - 1, c + bgHalf);
        let sum = 0;
        for (let t = lo; t <= hi; t++) sum += mag[t];
        pm -= P.keyBackgroundScale * (sum / (hi - lo + 1));
        if (pm <= 0) continue;
      }
      if (np === cap) {
        cap *= 2;
        const p2 = new Float32Array(cap), w2 = new Float32Array(cap), f2 = new Int32Array(cap);
        p2.set(pk); w2.set(wt); f2.set(fr);
        pk = p2; wt = w2; fr = f2;
      }
      const k = kLo - 1 + c;
      let weight = pow === 1 ? pm : pow === 2 ? pm * pm : Math.pow(pm, pow);
      if (roll > 0) {
        const f = ((k + d) * fs) / win;
        if (f > roll) weight *= roll / f;
      }
      pk[np] = binToMidi(k + d);
      wt[np] = weight;
      fr[np] = i;
      np++;
    }
    // Overtone suppression: a peak that sits where the 3rd/5th/6th/7th partial of a lower, comparably
    // strong peak would be is mostly timbre, not a note. Turn it down so it does not vote for its own class.
    const att = P.keyOvertoneAtten;
    if (att < 1) {
      for (let a = np - 1; a > frameStart; a--) {
        let hit = false;
        for (let h = 0; h < hOff.length && !hit; h++) {
          const target = pk[a] - hOff[h];
          for (let b = frameStart; b < a; b++) {
            const dd = pk[b] - target;
            if (dd > 0.35) break; // peaks are in ascending pitch order
            if (dd > -0.35 && wt[b] >= P.keyOvertoneRel * wt[a]) { hit = true; break; }
          }
        }
        if (hit) wt[a] *= att;
      }
    }
  }
  if (np === 0) return zero;

  // Tuning: circular mean of each peak's deviation from the nearest equal-tempered semitone.
  let cs = 0, sn = 0, tot = 0;
  for (let i = 0; i < np; i++) {
    const dev = pk[i] - Math.round(pk[i]);
    const ang = 2 * Math.PI * dev;
    cs += wt[i] * Math.cos(ang);
    sn += wt[i] * Math.sin(ang);
    tot += wt[i];
  }
  const tuning = P.keyUseTuning ? Math.atan2(sn, cs) / (2 * Math.PI) : 0; // semitones, -0.5..0.5
  const tuningStrength = tot > 0 ? Math.sqrt(cs * cs + sn * sn) / tot : 0;

  // Accumulate chroma with sub-harmonic contributions (a peak at f supports fundamentals f, f/2, f/3, ...).
  const H = Math.max(1, P.keyHarmonics | 0);
  const hShift = new Float64Array(H), hW = new Float64Array(H);
  for (let h = 0; h < H; h++) { hShift[h] = 12 * Math.log2(h + 1); hW[h] = Math.pow(P.keyHarmonicDecay, h); }
  const total = new Float64Array(12);
  const bass = new Float64Array(12);
  const bassTop = 69 + 12 * Math.log2(P.keyBassMaxHz / 440);
  const frame = new Float64Array(12);
  const frameNorm = P.keyFrameNorm;
  let curFrame = -1;
  const segLen = Math.max(0, P.keySegmentFrames | 0);
  const segments: number[][] = [];
  const flush = () => {
    if (curFrame < 0) return;
    let s = 0;
    for (let c = 0; c < 12; c++) s += frame[c];
    if (s > 0) {
      // frameNorm 0: plain sum (loud frames dominate); 1: every frame counts equally; between: compressed
      const g = frameNorm === 0 ? 1 : Math.pow(s, -frameNorm);
      for (let c = 0; c < 12; c++) total[c] += frame[c] * g;
      if (segLen > 0) {
        const si = Math.floor(curFrame / segLen);
        while (segments.length <= si) segments.push(new Array<number>(12).fill(0));
        for (let c = 0; c < 12; c++) segments[si][c] += frame[c] * g;
      }
    }
    frame.fill(0);
  };
  const minMidi = 69 + 12 * Math.log2(P.keyMinHz / 440) - 0.5;
  for (let i = 0; i < np; i++) {
    if (fr[i] !== curFrame) { flush(); curFrame = fr[i]; }
    for (let h = 0; h < H; h++) {
      const p = pk[i] - hShift[h] - tuning;
      if (p < minMidi) break;
      const r = Math.round(p);
      const d = p - r;
      const cw = Math.cos(Math.PI * d);
      frame[((r % 12) + 12) % 12] += wt[i] * hW[h] * cw * cw;
      if (h === 0 && p < bassTop) bass[((r % 12) + 12) % 12] += wt[i] * cw * cw;
    }
  }
  flush();

  let mx = 0;
  for (let c = 0; c < 12; c++) if (total[c] > mx) mx = total[c];
  const chroma = new Array<number>(12).fill(0);
  if (mx > 0) for (let c = 0; c < 12; c++) chroma[c] = total[c] / mx;
  let bmx = 0;
  for (let c = 0; c < 12; c++) if (bass[c] > bmx) bmx = bass[c];
  const bassChroma = new Array<number>(12).fill(0);
  if (bmx > 0) for (let c = 0; c < 12; c++) bassChroma[c] = bass[c] / bmx;
  return { chroma, bassChroma, segments, tuningCents: tuning * 100, tuningStrength };
}

export interface KeyResult {
  key: MusicalKey;
  confidence: number;
  candidates: { key: MusicalKey; score: number }[];
}

function pearson(a: number[], b: number[], rot: number): number {
  let ma = 0, mb = 0;
  for (let i = 0; i < 12; i++) { ma += a[i]; mb += b[i]; }
  ma /= 12; mb /= 12;
  let num = 0, da = 0, db = 0;
  for (let i = 0; i < 12; i++) {
    const x = a[(i + rot) % 12] - ma, y = b[i] - mb;
    num += x * y; da += x * x; db += y * y;
  }
  return da > 0 && db > 0 ? num / Math.sqrt(da * db) : 0;
}

/** Correlate a chroma vector against the 24 rotations of the configured key profile. */
export function estimateKey(chromaIn: number[], profileName: string = P.keyProfile, bassChroma?: number[], segments?: number[][]): KeyResult {
  const prof = KEY_PROFILES[profileName] ?? KEY_PROFILES.edma;
  let chroma = chromaIn;
  if (P.keyPcpThreshold > 0) chroma = chroma.map((v) => (v < P.keyPcpThreshold ? 0 : v));
  // compress so one dominant pitch class (a held lead note, a drone) cannot outvote the rest of the scale
  if (P.keyChromaPower !== 1) chroma = chroma.map((v) => Math.pow(Math.max(0, v), P.keyChromaPower));
  const all: { key: MusicalKey; score: number }[] = [];
  for (let t = 0; t < 12; t++) {
    for (const mode of ['major', 'minor'] as Mode[]) {
      let score = pearson(chroma, prof[mode], t);
      if (segments && segments.length > 1 && P.keySegmentWeight > 0) {
        // average of per-block correlations: every part of the clip gets a say, not just the loudest
        let acc = 0, wsum = 0;
        for (const seg of segments) {
          let e = 0;
          for (let c = 0; c < 12; c++) e += seg[c];
          if (e <= 0) continue;
          const sc = P.keyChromaPower !== 1 ? seg.map((v) => Math.pow(v, P.keyChromaPower)) : seg;
          const w = Math.sqrt(e);
          acc += w * pearson(sc, prof[mode], t); wsum += w;
        }
        if (wsum > 0) score = (1 - P.keySegmentWeight) * score + P.keySegmentWeight * (acc / wsum);
      }
      // the bass line sits on the tonic more than on any other degree
      if (bassChroma && P.keyBassWeight > 0) score += P.keyBassWeight * (bassChroma[t] - 0.5);
      all.push({ key: { tonic: t as PitchClass, mode }, score });
    }
  }
  all.sort((a, b) => b.score - a.score);
  const top = all.slice(0, 3).map((c) => ({ key: c.key, score: Math.round(c.score * 1000) / 1000 }));
  const s1 = all[0].score, s2 = all[1].score;
  let confidence = 0;
  if (s1 > 0) {
    // Margin over the runner-up plus absolute fit, mapped onto the range the evaluation supports:
    // on real previews the top key was right about half the time at the low end and about
    // two times in three at the high end, so the number is kept inside roughly 0.45..0.75.
    const raw = Math.max(0, Math.min(1, 0.7 * Math.min(1, (s1 - s2) / 0.2) + 0.3 * Math.min(1, s1 / 0.8)));
    confidence = (0.45 + 0.3 * raw) * Math.min(1, s1 / 0.5);
  }
  return { key: all[0].key, confidence, candidates: top };
}

const SHARP = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
const FLAT = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
// Conventional spellings per key (major: Db Eb F# Ab Bb; minor: C# Eb F# G# Bb).
const MAJOR_NAMES = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];
const MINOR_NAMES = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'G#', 'A', 'Bb', 'B'];

/** "A minor", "Eb major". */
export function keyName(key: MusicalKey): string {
  return (key.mode === 'major' ? MAJOR_NAMES : MINOR_NAMES)[key.tonic] + ' ' + key.mode;
}

/** Camelot wheel code, e.g. A minor -> "8A", C major -> "8B". */
export function camelot(key: MusicalKey): string {
  // number = position on the circle of fifths; 8B = C major, 8A = A minor
  const majorTonic = key.mode === 'major' ? key.tonic : (key.tonic + 3) % 12;
  const fifths = (majorTonic * 7) % 12; // steps of a fifth up from C
  const num = ((fifths + 7) % 12) + 1;
  return num + (key.mode === 'major' ? 'B' : 'A');
}

/** Parse "F# minor", "Bbm", "Eb major", "A" (major assumed). Returns null if unparseable. */
export function parseKey(s: string): MusicalKey | null {
  const m = /^\s*([A-Ga-g])\s*([#b♯♭]?)\s*(.*)$/.exec(s);
  if (!m) return null;
  const name = m[1].toUpperCase() + (m[2] === '♯' ? '#' : m[2] === '♭' ? 'b' : m[2]);
  let tonic = SHARP.indexOf(name);
  if (tonic < 0) tonic = FLAT.indexOf(name);
  if (tonic < 0) {
    const extra: Record<string, number> = { 'Cb': 11, 'E#': 5, 'Fb': 4, 'B#': 0 };
    if (!(name in extra)) return null;
    tonic = extra[name];
  }
  const rest = m[3].trim().toLowerCase();
  const mode: Mode = rest.startsWith('min') || rest === 'm' ? 'minor' : 'major';
  return { tonic: tonic as PitchClass, mode };
}
