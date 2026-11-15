import { getFFT, hann, nextPow2, rfftMag } from '../fft.ts';
import { P } from './params.ts';

export interface OnsetEnvelope {
  /** Full-band onset strength (local mean removed, half-wave rectified, unit RMS). */
  env: Float64Array;
  /** Low-band (kick) onset strength, same treatment. */
  low: Float64Array;
  /** Frames per second. */
  fps: number;
  /** Time in seconds of frame 0. */
  t0: number;
  /** Mean raw spectral flux per frame (before normalization); loudness-dependent "busyness". */
  fluxMean: number;
  /** Detected onsets per second. */
  onsetRate: number;
}

function removeLocalMean(x: Float64Array, half: number): void {
  const n = x.length;
  const pre = new Float64Array(n + 1);
  for (let i = 0; i < n; i++) pre[i + 1] = pre[i] + x[i];
  for (let i = 0; i < n; i++) {
    const a = Math.max(0, i - half), b = Math.min(n, i + half + 1);
    const m = (pre[b] - pre[a]) / (b - a);
    // subtract using the prefix sums of the *original* signal
    const v = pre[i + 1] - pre[i] - m;
    x[i] = v > 0 ? v : 0;
  }
}

function normalizeRms(x: Float64Array): number {
  let s = 0;
  for (let i = 0; i < x.length; i++) s += x[i] * x[i];
  const r = Math.sqrt(s / Math.max(1, x.length));
  if (r > 1e-9) for (let i = 0; i < x.length; i++) x[i] /= r;
  else x.fill(0);
  return r;
}

/** Log-compressed multi-band spectral flux. `x` is mono at sample rate `fs` (about 11 kHz). */
export function onsetEnvelope(x: Float32Array, fs: number): OnsetEnvelope {
  const win = P.onsetWin, hop = P.onsetHop;
  const fps = fs / hop;
  const t0 = win / 2 / fs - P.onsetDelay;
  const nF = x.length >= win ? Math.floor((x.length - win) / hop) + 1 : 0;
  const env = new Float64Array(nF), low = new Float64Array(nF);
  const empty: OnsetEnvelope = { env, low, fps, t0, fluxMean: 0, onsetRate: 0 };
  if (nF < 8) return empty;

  const half = win >> 1;
  const fft = getFFT(win);
  const w = hann(win);
  const re = new Float64Array(win), im = new Float64Array(win), mag = new Float64Array(half + 1);

  // bin -> band map (mel-spaced)
  const nb = P.onsetBands;
  const mel = (f: number) => 2595 * Math.log10(1 + f / 700);
  const mLo = mel(fs / win / 2), mHi = mel(fs / 2);
  const bandOf = new Int32Array(half + 1);
  const isLow = new Uint8Array(half + 1);
  for (let k = 1; k <= half; k++) {
    const f = (k * fs) / win;
    bandOf[k] = Math.min(nb - 1, Math.max(0, Math.floor(((mel(f) - mLo) / (mHi - mLo)) * nb)));
    isLow[k] = f <= P.onsetLowHz ? 1 : 0;
  }
  const lag = P.onsetLag;
  const hist = new Float64Array((nb + 1) * (lag + 1)); // ring of previous band logs (+1 slot for the low band)
  const cur = new Float64Array(nb + 1);
  const gamma = P.onsetGamma, scale = 2 / win;
  let fluxSum = 0;
  for (let i = 0; i < nF; i++) {
    const off = i * hop;
    for (let j = 0; j < win; j++) re[j] = x[off + j] * w[j];
    rfftMag(fft, re, im, mag);
    cur.fill(0);
    for (let k = 1; k <= half; k++) {
      const m = mag[k] * scale;
      cur[bandOf[k]] += m;
      if (isLow[k]) cur[nb] += m;
    }
    const slot = (i % (lag + 1)) * (nb + 1);
    const prevSlot = ((i + 1) % (lag + 1)) * (nb + 1); // the frame `lag` steps back
    let f = 0;
    for (let b = 0; b <= nb; b++) {
      const v = Math.log1p(gamma * cur[b]);
      hist[slot + b] = v;
      if (i >= lag) {
        const d = v - hist[prevSlot + b];
        if (d > 0) { if (b < nb) f += d; else low[i] = d; }
      }
    }
    env[i] = f;
    fluxSum += f;
  }
  const fluxMean = fluxSum / nF / nb;
  const halfWin = Math.max(2, Math.round(0.4 * fps));
  removeLocalMean(env, halfWin);
  removeLocalMean(low, halfWin);
  normalizeRms(env);
  normalizeRms(low);

  // onset count: local maxima above a floor, at least 50 ms apart
  let count = 0, last = -1e9;
  const minGap = Math.round(0.05 * fps);
  for (let i = 1; i < nF - 1; i++) {
    if (env[i] > 1 && env[i] >= env[i - 1] && env[i] > env[i + 1] && i - last >= minGap) { count++; last = i; }
  }
  return { env, low, fps, t0, fluxMean, onsetRate: count / (nF / fps) };
}

/** Unbiased autocorrelation of (x - mean), normalized so lag 0 = 1. */
function autocorr(x: Float64Array, maxLag: number): Float64Array {
  const n = x.length;
  const size = nextPow2(2 * n);
  const re = new Float64Array(size), im = new Float64Array(size);
  let mean = 0;
  for (let i = 0; i < n; i++) mean += x[i];
  mean /= n;
  for (let i = 0; i < n; i++) re[i] = x[i] - mean;
  const fft = getFFT(size);
  fft.transform(re, im);
  for (let i = 0; i < size; i++) { re[i] = re[i] * re[i] + im[i] * im[i]; im[i] = 0; }
  fft.transform(re, im);
  const out = new Float64Array(maxLag + 1);
  const r0 = re[0] / n;
  if (!(r0 > 0)) return out;
  for (let l = 0; l <= maxLag; l++) out[l] = re[l] / (n - l) / r0;
  return out;
}

function interp(a: Float64Array, pos: number): number {
  if (pos <= 0) return a[0];
  const i = Math.floor(pos);
  if (i >= a.length - 1) return a[a.length - 1];
  const f = pos - i;
  return a[i] * (1 - f) + a[i + 1] * f;
}

function smooth3(x: Float64Array, passes: number): Float64Array {
  let a = x;
  for (let p = 0; p < passes; p++) {
    const b = new Float64Array(a.length);
    for (let i = 0; i < a.length; i++) {
      const l = i > 0 ? a[i - 1] : a[i], r = i < a.length - 1 ? a[i + 1] : a[i];
      b[i] = 0.25 * l + 0.5 * a[i] + 0.25 * r;
    }
    a = b;
  }
  return a;
}

export interface TempoResult {
  bpm: number;
  confidence: number;
  candidates: { bpm: number; score: number }[];
  beatOffset: number;
  downbeatOffset: number | null;
  /** Mean autocorrelation at multiples of the beat period (0..1): how periodic the clip is. */
  pulseClarity: number;
  /** comb(period / 2) / comb(period): how strongly the double-time level is present. */
  doubleRatio: number;
  /** Mean onset strength half a beat after the grid relative to on the grid (full band / low band). */
  offbeatRatio: number;
  lowOffbeatRatio: number;
}

const NO_TEMPO: TempoResult = { bpm: 0, confidence: 0, candidates: [], beatOffset: 0, downbeatOffset: null, pulseClarity: 0, doubleRatio: 0, offbeatRatio: 0, lowOffbeatRatio: 0 };

export function estimateTempo(o: OnsetEnvelope, bpmMinIn: number, bpmMaxIn: number): TempoResult {
  const { env, low, fps } = o;
  const n = env.length;
  let bpmMin = bpmMinIn, bpmMax = bpmMaxIn;
  if (!(bpmMin > 20)) bpmMin = 20;
  if (!(bpmMax > bpmMin * 1.05)) bpmMax = bpmMin * 2;
  let energy = 0;
  for (let i = 0; i < n; i++) energy += env[i];
  if (n < fps * 2.5 || energy <= 0) return { ...NO_TEMPO };

  const maxLag = Math.min(n - 1, Math.floor(0.7 * n));
  const acfRaw = autocorr(env, maxLag);
  const acf = autocorr(smooth3(env, 2), maxLag);
  const combMax = Math.min(maxLag, Math.round(P.combSeconds * fps));

  /** Mean ACF at integer multiples of the period (frames). */
  const comb = (period: number): number => {
    const K = Math.floor(combMax / period);
    if (K < 1) return 0;
    let s = 0;
    for (let k = 1; k <= K; k++) s += interp(acf, k * period);
    // Binary multiples (beat, two beats, bar, two bars) get extra weight: a true beat repeats at
    // bar lengths, a 3:2 or 4:3 impostor only lines up every third or fourth beat.
    let s2 = 0, c2 = 0;
    for (let k = 1; k <= K; k *= 2) { s2 += interp(acf, k * period); c2++; }
    const wb = P.combBinaryWeight;
    return (1 - wb) * (s / K) + wb * (s2 / c2);
  };
  const periodOf = (bpm: number) => (60 * fps) / bpm;
  const prior = (bpm: number) => {
    const d = Math.log2(bpm / P.priorCenter) / P.priorSigma;
    return Math.exp(-0.5 * d * d);
  };

  // 1. Octave-invariant pulse search over the allowed range.
  const step = P.tempoStep;
  const nG = Math.max(2, Math.floor((bpmMax - bpmMin) / step));
  const S = new Float64Array(nG);
  for (let g = 0; g < nG; g++) {
    const T = periodOf(bpmMin + g * step);
    // The two-beat comb lets a tempo whose beat level is weak (syncopated kicks, sub-range tempi) still
    // score, discounted so a period whose double merely lands on every third beat cannot tie.
    S[g] = Math.max(comb(T), P.twoBeatWeight * comb(2 * T));
  }
  interface Peak { bpm: number; s: number }
  const peaks: Peak[] = [];
  for (let g = 0; g < nG; g++) {
    const l = g > 0 ? S[g - 1] : -Infinity, r = g < nG - 1 ? S[g + 1] : -Infinity;
    if (S[g] >= l && S[g] > r && S[g] > 0) peaks.push({ bpm: bpmMin + g * step, s: S[g] });
  }
  if (peaks.length === 0) return { ...NO_TEMPO };
  // rank with a mild prior only when the range is narrow enough for it to mean something
  peaks.sort((a, b) => b.s * prior(b.bpm) - a.s * prior(a.bpm));
  let best = peaks[0];

  // 2. Start from the slowest octave of the winner that is inside the range.
  let bpm = best.bpm;
  while (bpm / 2 >= bpmMin) bpm /= 2;

  // 3. Refine the period: maximise a long comb on the unsmoothed ACF around the coarse estimate
  //    (lags out to ~20 s resolve tempo far more finely than one frame at one beat).
  let T = periodOf(bpm);
  {
    const fine = (period: number): number => {
      const K = Math.floor((maxLag - 1) / period);
      if (K < 1) return 0;
      let sum = 0;
      for (let k = 1; k <= K; k++) sum += interp(acfRaw, k * period);
      return sum / K;
    };
    const span = bpm * 0.012, fstep = 0.01;
    let bb = bpm, bs = fine(T);
    for (let b = bpm - span; b <= bpm + span; b += fstep) {
      const sc = fine(periodOf(b));
      if (sc > bs) { bs = sc; bb = b; }
    }
    bpm = bb;
    T = periodOf(bpm);
  }

  // 4. Beat phase: slide the grid over the (kick-weighted) envelope.
  const lw = P.phaseLowWeight;
  const mix = new Float64Array(n);
  for (let i = 0; i < n; i++) mix[i] = env[i] + lw * low[i];
  const mixS = smooth3(mix, 1);
  const gridScore = (period: number, phase: number): number => {
    let s = 0, c = 0;
    for (let p = phase; p < n - 1; p += period) { s += interp(mixS, p); c++; }
    return c > 0 ? s / c : 0;
  };
  const bestPhase = (period: number): { phase: number; score: number; mean: number } => {
    let bp = 0, bs = -Infinity, sum = 0, cnt = 0;
    for (let ph = 0; ph < period; ph += 0.25) {
      const s = gridScore(period, ph);
      sum += s; cnt++;
      if (s > bs) { bs = s; bp = ph; }
    }
    // parabolic touch-up
    const a = gridScore(period, bp - 0.25 < 0 ? bp - 0.25 + period : bp - 0.25), c = gridScore(period, (bp + 0.25) % period);
    const den = a - 2 * bs + c;
    if (den < 0) bp += (0.25 * 0.5 * (a - c)) / den;
    return { phase: ((bp % period) + period) % period, score: bs, mean: sum / cnt };
  };
  // On-beat versus off-beat (half-period) strength, full band and low band.
  const envS = smooth3(env, 1), lowS0 = smooth3(low, 1);
  const meanAt = (a: Float64Array, period: number, phase: number): number => {
    let sum = 0, c = 0;
    for (let p = phase; p < n - 1; p += period) {
      let m = 0;
      for (let d = -1; d <= 1; d++) m = Math.max(m, interp(a, p + d));
      sum += m; c++;
    }
    return c ? sum / c : 0;
  };
  const offbeat = (period: number, phase: number): { full: number; low: number } => {
    const half = (phase + period / 2) % period;
    const onF = meanAt(envS, period, phase), onL = meanAt(lowS0, period, phase);
    return { full: onF > 0 ? meanAt(envS, period, half) / onF : 0, low: onL > 0 ? meanAt(lowS0, period, half) / onL : 0 };
  };

  let ph = bestPhase(T);
  let ob = offbeat(T, ph.phase);
  // Octave resolution. The grid found so far is the slow reading. Move to double time when the
  // off-beats are as strong as the beats (the pulse itself is twice as fast). Inside the allowed
  // range "as strong" is enough; above bpmMax the off-beat has to be clearly stronger in some band,
  // which is what a backbeat at the fast level looks like (drum & bass, 160-175 BPM pop).
  for (let guard = 0; guard < 4; guard++) {
    const dbl = bpm * 2;
    const inRange = dbl < bpmMax;
    if (!inRange && (dbl > P.fastMaxBpm || bpmMax > P.fastMaxBpm)) break;
    const need = inRange ? P.inRangeOffbeatRatio : P.fastOffbeatRatio;
    const cT = comb(T), cH = comb(T / 2);
    if (Math.max(ob.full, ob.low) < need || cH < P.fastCombRatio * cT) break;
    bpm = dbl; T /= 2;
    ph = bestPhase(T);
    ob = offbeat(T, ph.phase);
    if (!inRange) break;
  }
  const offbeatRatio = ob.full, lowOffbeatRatio = ob.low;

  // Snap to an integer BPM when close and the grid fits (almost) as well.
  const rounded = Math.round(bpm);
  if (Math.abs(bpm - rounded) <= P.snapTolerance && bpm !== rounded) {
    const Tr = periodOf(rounded);
    const phr = bestPhase(Tr);
    if (phr.score >= 0.97 * ph.score) { bpm = rounded; T = Tr; ph = phr; }
  }
  bpm = Math.round(bpm * 10) / 10;
  if (Math.abs(bpm - Math.round(bpm)) < 0.05) bpm = Math.round(bpm);

  const periodSec = T / fps;
  let beatOffset = o.t0 + ph.phase / fps;
  beatOffset = ((beatOffset % periodSec) + periodSec) % periodSec;

  // 5. Downbeat: which of the four beat slots carries the strongest low-band accents.
  let downbeatOffset: number | null = null;
  {
    const lowS = smooth3(low, 1);
    const acc = [0, 0, 0, 0], cnt = [0, 0, 0, 0];
    let k = 0;
    for (let p = ph.phase; p < n - 1; p += T, k++) {
      let m = 0;
      for (let d = -2; d <= 2; d++) m = Math.max(m, interp(lowS, p + d));
      acc[k & 3] += m; cnt[k & 3]++;
    }
    if (k >= 16) {
      const v = acc.map((a, i) => (cnt[i] ? a / cnt[i] : 0));
      let bi = 0;
      for (let i = 1; i < 4; i++) if (v[i] > v[bi]) bi = i;
      const others = (v[0] + v[1] + v[2] + v[3] - v[bi]) / 3;
      const second = Math.max(...v.filter((_, i) => i !== bi));
      if (v[bi] > 0 && (v[bi] - second) / v[bi] > 0.25 && (v[bi] - others) / v[bi] > 0.35) {
        // first beat of the grid sits at ph.phase; beatOffset may be the same beat or an earlier wrap
        const firstBeatTime = o.t0 + ph.phase / fps;
        const shift = Math.round((firstBeatTime - beatOffset) / periodSec); // beats between beatOffset and grid beat 0
        const idx = (((bi + shift) % 4) + 4) % 4;
        downbeatOffset = beatOffset + idx * periodSec;
      }
    }
  }

  // 6. Confidence and candidates.
  const beatLevel = Math.max(0, comb(T));
  const pulse = Math.max(beatLevel, comb(2 * T));
  const doubleRatio = beatLevel > 0 ? Math.max(0, comb(T / 2)) / beatLevel : 0;
  const isOctave = (a: number, b: number) => {
    const r = Math.log2(a / b);
    return Math.abs(r - Math.round(r)) < 0.06;
  };
  let rival: Peak | null = null;
  for (const p of peaks) {
    if (isOctave(p.bpm, bpm)) continue;
    if (!rival || p.s > rival.s) rival = p;
  }
  const bestS = Math.max(best.s, 1e-9);
  const margin = rival ? Math.max(0, 1 - rival.s / bestS) : 1;
  const contrast = ph.score > 0 ? Math.max(0, 1 - ph.mean / ph.score) : 0;
  const confidence = Math.max(0, Math.min(1, confidenceFrom(pulse, margin, contrast)));

  const candidates: { bpm: number; score: number }[] = [{ bpm, score: round3(best.s) }];
  const alt = bpm * 2 <= 220 ? bpm * 2 : bpm / 2;
  const altAlt = bpm / 2 >= 55 && alt !== bpm / 2 ? bpm / 2 : 0;
  const altScore = Math.max(0, comb(periodOf(alt)));
  candidates.push({ bpm: Math.round(alt * 10) / 10, score: round3(Math.min(altScore, best.s * 0.99)) });
  if (rival) candidates.push({ bpm: Math.round(rival.bpm * 10) / 10, score: round3(Math.min(rival.s, best.s * 0.99)) });
  else if (altAlt) candidates.push({ bpm: Math.round(altAlt * 10) / 10, score: round3(Math.min(Math.max(0, comb(periodOf(altAlt))), best.s * 0.99)) });
  const head = candidates[0];
  const rest = candidates.slice(1).sort((a, b) => b.score - a.score);

  return { bpm, confidence, candidates: [head, ...rest], beatOffset, downbeatOffset, pulseClarity: pulse, doubleRatio, offbeatRatio, lowOffbeatRatio };
}

function round3(v: number): number { return Math.round(v * 1000) / 1000; }

/** Maps pulse clarity, margin over the best non-octave rival and grid contrast to 0..1. */
function confidenceFrom(pulse: number, margin: number, contrast: number): number {
  const a = Math.min(1, pulse / 0.35);
  const b = Math.min(1, margin / 0.4);
  const c = Math.min(1, contrast / 0.6);
  return Math.min(0.95, 0.45 * a + 0.35 * b + 0.2 * c);
}
