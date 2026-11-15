// Minimal in-place radix-2 complex FFT with cached twiddle tables. No dependencies.

export interface FFT {
  readonly size: number;
  /** In-place forward transform (e^{-i...}). re and im must have length `size`. */
  transform(re: Float64Array, im: Float64Array): void;
}

const cache = new Map<number, FFT>();

export function nextPow2(n: number): number {
  let p = 1;
  while (p < n) p <<= 1;
  return p;
}

export function getFFT(n: number): FFT {
  const hit = cache.get(n);
  if (hit) return hit;
  if (n < 2 || (n & (n - 1)) !== 0) throw new Error('FFT size must be a power of two, got ' + n);
  const half = n >> 1;
  const cos = new Float64Array(half);
  const sin = new Float64Array(half);
  for (let i = 0; i < half; i++) {
    cos[i] = Math.cos((2 * Math.PI * i) / n);
    sin[i] = Math.sin((2 * Math.PI * i) / n);
  }
  let bits = 0;
  while (1 << bits < n) bits++;
  const rev = new Uint32Array(n);
  for (let i = 0; i < n; i++) {
    let r = 0;
    for (let b = 0; b < bits; b++) if (i & (1 << b)) r |= 1 << (bits - 1 - b);
    rev[i] = r;
  }
  const fft: FFT = {
    size: n,
    transform(re, im) {
      for (let i = 0; i < n; i++) {
        const j = rev[i];
        if (j > i) {
          const tr = re[i]; re[i] = re[j]; re[j] = tr;
          const ti = im[i]; im[i] = im[j]; im[j] = ti;
        }
      }
      for (let size = 2; size <= n; size <<= 1) {
        const h = size >> 1;
        const step = n / size;
        for (let i = 0; i < n; i += size) {
          for (let j = 0, k = 0; j < h; j++, k += step) {
            const wr = cos[k];
            const wi = -sin[k];
            const a = i + j;
            const b = a + h;
            const xr = re[b] * wr - im[b] * wi;
            const xi = re[b] * wi + im[b] * wr;
            re[b] = re[a] - xr;
            im[b] = im[a] - xi;
            re[a] += xr;
            im[a] += xi;
          }
        }
      }
    },
  };
  cache.set(n, fft);
  return fft;
}

/** Hann window of length n (periodic). */
export function hann(n: number): Float64Array {
  const w = new Float64Array(n);
  for (let i = 0; i < n; i++) w[i] = 0.5 - 0.5 * Math.cos((2 * Math.PI * i) / n);
  return w;
}

/**
 * Magnitude spectrum of a real frame: writes |X[k]| for k = 0..size/2 into `out`.
 * `re` must already hold the windowed frame; `im` is scratch (zeroed here).
 */
export function rfftMag(fft: FFT, re: Float64Array, im: Float64Array, out: Float64Array): void {
  im.fill(0);
  fft.transform(re, im);
  const half = fft.size >> 1;
  for (let k = 0; k <= half; k++) out[k] = Math.sqrt(re[k] * re[k] + im[k] * im[k]);
}
