import { analyze } from './analyze.ts';
import type { AnalyzeOptions } from './types.ts';

self.onmessage = (e: MessageEvent<{ id: string; channels: Float32Array[]; sampleRate: number; opts?: AnalyzeOptions }>) => {
  const { id, channels, sampleRate, opts } = e.data;
  try {
    const analysis = analyze({ channels, sampleRate }, opts);
    (self as unknown as Worker).postMessage({ id, ok: true, analysis });
  } catch (err) {
    (self as unknown as Worker).postMessage({ id, ok: false, error: err instanceof Error ? err.message : String(err) });
  }
};
