/** Average the channels into one mono Float32Array. */
export function mixToMono(channels: Float32Array[]): Float32Array {
  if (channels.length === 0) return new Float32Array(0);
  if (channels.length === 1) return channels[0];
  let n = Infinity;
  for (const c of channels) n = Math.min(n, c.length);
  const out = new Float32Array(n);
  const g = 1 / channels.length;
  if (channels.length === 2) {
    const a = channels[0], b = channels[1];
    for (let i = 0; i < n; i++) out[i] = (a[i] + b[i]) * 0.5;
  } else {
    for (const c of channels) for (let i = 0; i < n; i++) out[i] += c[i] * g;
  }
  return out;
}

function firBlock(x: Float32Array, taps: Float64Array, out: Float32Array, j0: number, j1: number, factor: number, halfLen: number): void {
  const len = taps.length;
  for (let j = j0; j <= j1; j++) {
    const base = j * factor - halfLen;
    let acc = 0;
    for (let t = 0; t < len; t++) acc += x[base + t] * taps[t];
    out[j] = acc;
  }
}

/**
 * Integer-factor decimation with a Hamming-windowed sinc low-pass (cutoff ~0.435 of the new rate).
 * Output sample j is centred on input sample j * factor.
 */
export function decimate(x: Float32Array, factor: number): Float32Array {
  if (factor <= 1) return x;
  const halfLen = 8 * factor;
  const len = 2 * halfLen + 1;
  const fc = 0.435 / factor; // cycles per input sample
  const taps = new Float64Array(len);
  let sum = 0;
  for (let i = 0; i < len; i++) {
    const m = i - halfLen;
    const s = m === 0 ? 2 * fc : Math.sin(2 * Math.PI * fc * m) / (Math.PI * m);
    const w = 0.54 - 0.46 * Math.cos((2 * Math.PI * i) / (len - 1));
    taps[i] = s * w;
    sum += taps[i];
  }
  for (let i = 0; i < len; i++) taps[i] /= sum;
  const n = x.length;
  const outLen = Math.floor((n - 1) / factor) + 1;
  const out = new Float32Array(Math.max(0, outLen));
  // Edges (window runs off the signal) use a clamped loop; the interior uses a branch-free one.
  const edge = (j: number): number => {
    const c = j * factor;
    let lo = c - halfLen, hi = c + halfLen, t = 0;
    if (lo < 0) { t = -lo; lo = 0; }
    if (hi >= n) hi = n - 1;
    let acc = 0;
    for (let i = lo; i <= hi; i++, t++) acc += x[i] * taps[t];
    return acc;
  };
  const first = Math.min(outLen, Math.ceil(halfLen / factor));
  const last = Math.floor((n - 1 - halfLen) / factor); // last j whose window fits
  for (let j = 0; j < first; j++) out[j] = edge(j);
  // Done in blocks through a small function: V8 then tiers the kernel up at a call boundary
  // instead of depending on on-stack replacement of one very long loop (which occasionally
  // left a whole clip running in the interpreter, ~20x slower).
  for (let j = first; j <= last; j += 2048) firBlock(x, taps, out, j, Math.min(last, j + 2047), factor, halfLen);
  for (let j = Math.max(first, last + 1); j < outLen; j++) out[j] = edge(j);
  return out;
}
