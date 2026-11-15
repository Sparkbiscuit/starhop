import type { Waveform } from '../types.ts';

export interface Biquad { b0: number; b1: number; b2: number; a1: number; a2: number }

/** Run a biquad (transposed direct form II) over x into out (may alias x). */
export function biquad(x: Float32Array, out: Float32Array, c: Biquad): void {
  const { b0, b1, b2, a1, a2 } = c;
  let z1 = 0, z2 = 0;
  for (let i = 0, n = x.length; i < n; i++) {
    const v = x[i];
    const y = b0 * v + z1;
    z1 = b1 * v - a1 * y + z2;
    z2 = b2 * v - a2 * y;
    out[i] = y;
  }
}

export function lowpass(fc: number, fs: number, q = Math.SQRT1_2): Biquad {
  const w = (2 * Math.PI * Math.min(fc, fs * 0.45)) / fs;
  const cs = Math.cos(w), al = Math.sin(w) / (2 * q);
  const a0 = 1 + al;
  return { b0: (1 - cs) / 2 / a0, b1: (1 - cs) / a0, b2: (1 - cs) / 2 / a0, a1: (-2 * cs) / a0, a2: (1 - al) / a0 };
}

export function highpass(fc: number, fs: number, q = Math.SQRT1_2): Biquad {
  const w = (2 * Math.PI * Math.min(fc, fs * 0.45)) / fs;
  const cs = Math.cos(w), al = Math.sin(w) / (2 * q);
  const a0 = 1 + al;
  return { b0: (1 + cs) / 2 / a0, b1: -(1 + cs) / a0, b2: (1 + cs) / 2 / a0, a1: (-2 * cs) / a0, a2: (1 - al) / a0 };
}

/** ITU-R BS.1770 K-weighting stages for an arbitrary sample rate. */
export function kWeighting(fs: number): [Biquad, Biquad] {
  // Stage 1: high shelf
  const f0 = 1681.974450955533, G = 3.999843853973347, Q = 0.7071752369554196;
  let K = Math.tan((Math.PI * f0) / fs);
  const Vh = Math.pow(10, G / 20), Vb = Math.pow(Vh, 0.4996667741545416);
  let a0 = 1 + K / Q + K * K;
  const shelf: Biquad = {
    b0: (Vh + (Vb * K) / Q + K * K) / a0,
    b1: (2 * (K * K - Vh)) / a0,
    b2: (Vh - (Vb * K) / Q + K * K) / a0,
    a1: (2 * (K * K - 1)) / a0,
    a2: (1 - K / Q + K * K) / a0,
  };
  // Stage 2: high-pass (RLB)
  const f1 = 38.13547087602444, Q1 = 0.5003270373238773;
  K = Math.tan((Math.PI * f1) / fs);
  a0 = 1 + K / Q1 + K * K;
  const hp: Biquad = { b0: 1, b1: -2, b2: 1, a1: (2 * (K * K - 1)) / a0, a2: (1 - K / Q1 + K * K) / a0 };
  return [shelf, hp];
}

/** Approximate integrated loudness (BS.1770 gating, 400 ms blocks, 75% overlap). Floor is -70 LUFS. */
export function integratedLufs(channels: Float32Array[], fs: number): number {
  const n = channels.length ? Math.min(...channels.map((c) => c.length)) : 0;
  if (n === 0 || !(fs > 0)) return -70;
  const [shelf, hp] = kWeighting(fs);
  const seg = Math.max(1, Math.round(0.1 * fs));
  const nSeg = Math.floor(n / seg);
  const tmp = new Float32Array(n);
  if (nSeg < 4) {
    let ms = 0;
    for (const c of channels) {
      biquad(c.subarray(0, n), tmp, shelf);
      biquad(tmp, tmp, hp);
      let s = 0;
      for (let i = 0; i < n; i++) s += tmp[i] * tmp[i];
      ms += s / n;
    }
    return ms > 1e-7 ? Math.max(-70, -0.691 + 10 * Math.log10(ms)) : -70;
  }
  const segPow = new Float64Array(nSeg);
  for (const c of channels) {
    biquad(c.subarray(0, n), tmp, shelf);
    biquad(tmp, tmp, hp);
    for (let s = 0; s < nSeg; s++) {
      let acc = 0;
      const base = s * seg;
      for (let i = 0; i < seg; i++) { const v = tmp[base + i]; acc += v * v; }
      segPow[s] += acc / seg;
    }
  }
  const nBlk = nSeg - 3;
  const blk = new Float64Array(nBlk);
  for (let b = 0; b < nBlk; b++) blk[b] = (segPow[b] + segPow[b + 1] + segPow[b + 2] + segPow[b + 3]) / 4;
  const absThr = Math.pow(10, (-70 + 0.691) / 10);
  let sum = 0, cnt = 0;
  for (let b = 0; b < nBlk; b++) if (blk[b] > absThr) { sum += blk[b]; cnt++; }
  if (cnt === 0) return -70;
  const relThr = (sum / cnt) * 0.1; // -10 LU
  sum = 0; cnt = 0;
  for (let b = 0; b < nBlk; b++) if (blk[b] > absThr && blk[b] > relThr) { sum += blk[b]; cnt++; }
  if (cnt === 0) return -70;
  return Math.max(-70, -0.691 + 10 * Math.log10(sum / cnt));
}

export interface WaveformResult {
  waveform: Waveform;
  /** Share of total band power (whole clip): lows / mids / highs. Sums to ~1. */
  lowShare: number;
  midShare: number;
  highShare: number;
  /** Crest factor in dB (peak over RMS, whole clip). */
  crestDb: number;
}

/** Peak / RMS / 3-band energy per bucket. Bands use 4th-order (cascaded biquad) crossovers at 200 Hz and 2 kHz. */
export function computeWaveform(channels: Float32Array[], mono: Float32Array, fs: number, buckets: number): WaveformResult {
  const n = mono.length;
  const nb = Math.max(1, Math.floor(buckets));
  const peak = new Array<number>(nb).fill(0);
  const rms = new Array<number>(nb).fill(0);
  const low = new Array<number>(nb).fill(0);
  const mid = new Array<number>(nb).fill(0);
  const high = new Array<number>(nb).fill(0);
  const res: WaveformResult = { waveform: { peak, rms, low, mid, high }, lowShare: 0, midShare: 0, highShare: 0, crestDb: 0 };
  if (n === 0 || !(fs > 0)) return res;

  const lo = new Float32Array(n), mi = new Float32Array(n), hi = new Float32Array(n);
  const lp200 = lowpass(200, fs), hp200 = highpass(200, fs), lp2k = lowpass(2000, fs), hp2k = highpass(2000, fs);
  biquad(mono, lo, lp200); biquad(lo, lo, lp200);
  biquad(mono, mi, hp200); biquad(mi, mi, hp200); biquad(mi, mi, lp2k); biquad(mi, mi, lp2k);
  biquad(mono, hi, hp2k); biquad(hi, hi, hp2k);

  let maxPeak = 0, maxLow = 0, maxMid = 0, maxHigh = 0;
  let totLow = 0, totMid = 0, totHigh = 0, totSq = 0;
  for (let b = 0; b < nb; b++) {
    const s = Math.floor((b * n) / nb);
    const e = Math.max(s + 1, Math.floor(((b + 1) * n) / nb));
    if (s >= n) break;
    const end = Math.min(e, n);
    let pk = 0, sq = 0, l = 0, m = 0, h = 0;
    for (const c of channels) {
      for (let i = s; i < end; i++) { const v = c[i] < 0 ? -c[i] : c[i]; if (v > pk) pk = v; }
    }
    for (let i = s; i < end; i++) {
      const v = mono[i]; sq += v * v;
      const a = lo[i]; l += a * a;
      const c = mi[i]; m += c * c;
      const d = hi[i]; h += d * d;
    }
    const cnt = end - s;
    totLow += l; totMid += m; totHigh += h; totSq += sq;
    peak[b] = pk; rms[b] = Math.sqrt(sq / cnt);
    low[b] = Math.sqrt(l / cnt); mid[b] = Math.sqrt(m / cnt); high[b] = Math.sqrt(h / cnt);
    if (pk > maxPeak) maxPeak = pk;
    if (low[b] > maxLow) maxLow = low[b];
    if (mid[b] > maxMid) maxMid = mid[b];
    if (high[b] > maxHigh) maxHigh = high[b];
  }
  const clamp01 = (v: number) => (v > 1 ? 1 : v > 0 ? v : 0);
  for (let b = 0; b < nb; b++) {
    if (maxPeak > 0) { peak[b] = clamp01(peak[b] / maxPeak); rms[b] = clamp01(rms[b] / maxPeak); }
    if (maxLow > 0) low[b] = clamp01(low[b] / maxLow);
    if (maxMid > 0) mid[b] = clamp01(mid[b] / maxMid);
    if (maxHigh > 0) high[b] = clamp01(high[b] / maxHigh);
  }
  const tot = totLow + totMid + totHigh;
  if (tot > 0) { res.lowShare = totLow / tot; res.midShare = totMid / tot; res.highShare = totHigh / tot; }
  const r = Math.sqrt(totSq / n);
  res.crestDb = r > 0 && maxPeak > 0 ? 20 * Math.log10(maxPeak / r) : 0;
  return res;
}
