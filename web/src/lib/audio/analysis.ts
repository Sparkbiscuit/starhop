import { app, updateTrack } from '../state.ts';
import { createStore } from '../store.ts';
import type { Track, TrackId } from '../model.ts';
import type { Analysis, Waveform } from './types.ts';
import { loadBuffer } from './buffers.ts';
import { wfGet, wfSet } from '../db.ts';
import { ANALYZER_VERSION } from './analyze.ts';
import { useEffect } from 'react';

export const analysisStore = createStore<{ queue: TrackId[]; running: TrackId[]; done: number }>({ queue: [], running: [], done: 0 });

let worker: Worker | null = null;
const pending = new Map<string, { resolve: (a: Analysis) => void; reject: (e: Error) => void }>();
function getWorker() {
  if (!worker) {
    worker = new Worker(new URL('./analyzer.worker.ts', import.meta.url), { type: 'module' });
    worker.onmessage = (e: MessageEvent<{ id: string; ok: boolean; analysis?: Analysis; error?: string }>) => {
      const p = pending.get(e.data.id);
      if (!p) return;
      pending.delete(e.data.id);
      if (e.data.ok) p.resolve(e.data.analysis!);
      else p.reject(new Error(e.data.error));
    };
  }
  return worker;
}

function runWorker(id: string, buf: AudioBuffer): Promise<Analysis> {
  const channels: Float32Array[] = [];
  for (let c = 0; c < Math.min(2, buf.numberOfChannels); c++) channels.push(buf.getChannelData(c).slice());
  const s = app.get().settings;
  return new Promise((resolve, reject) => {
    pending.set(id, { resolve, reject });
    getWorker().postMessage({ id, channels, sampleRate: buf.sampleRate, opts: { bpmMin: s.bpmMin, bpmMax: s.bpmMax } }, channels.map(c => c.buffer));
  });
}

/* ---- waveforms: packed as 5 rows of bytes (peak, rms, low, mid, high) ---- */
const wfMem = new Map<TrackId, Waveform>();
export const waveformStore = createStore<number>(0);
const bump = () => waveformStore.set(n => n + 1);

function pack(w: Waveform): Uint8Array {
  const n = w.peak.length;
  const out = new Uint8Array(n * 5);
  const rows = [w.peak, w.rms, w.low, w.mid, w.high];
  rows.forEach((r, ri) => { for (let i = 0; i < n; i++) out[ri * n + i] = Math.round(Math.max(0, Math.min(1, r[i] || 0)) * 255); });
  return out;
}
function unpack(b: Uint8Array): Waveform {
  const n = b.length / 5;
  const row = (ri: number) => Array.from(b.subarray(ri * n, ri * n + n), v => v / 255);
  return { peak: row(0), rms: row(1), low: row(2), mid: row(3), high: row(4) };
}

const wfLoading = new Set<TrackId>();
export function getWaveform(id: TrackId): Waveform | undefined {
  const w = wfMem.get(id);
  if (w) return w;
  if (!wfLoading.has(id)) {
    wfLoading.add(id);
    wfGet(id).then(b => { if (b) { wfMem.set(id, unpack(b)); bump(); } }).catch(() => {}).finally(() => wfLoading.delete(id));
  }
  return undefined;
}
export function useWaveform(id: TrackId | undefined): Waveform | undefined {
  waveformStore.use(n => n);
  return id ? getWaveform(id) : undefined;
}

/* ---- queue ---- */
const MAX_PARALLEL = 2;
const failed = new Set<TrackId>();

function needs(t: Track) {
  return !!t.previewUrl && !failed.has(t.id) && !t.analysisError && (!t.analysis || t.analysis.version !== ANALYZER_VERSION);
}

export function enqueue(ids: TrackId[], front = false) {
  analysisStore.set(s => {
    const q = s.queue.filter(x => !ids.includes(x));
    const add = ids.filter(id => !s.running.includes(id));
    return { ...s, queue: front ? [...add, ...q] : [...q, ...add] };
  });
  pumpQueue();
}

export function reanalyze(id: TrackId) {
  failed.delete(id);
  updateTrack(id, { analysis: undefined, analysisError: undefined });
  enqueue([id], true);
}

async function process(id: TrackId) {
  const t = app.get().tracks[id];
  if (!t || !t.previewUrl) return;
  try {
    const buf = await loadBuffer(t);
    const a = await runWorker(id, buf);
    const { waveform, ...summary } = a;
    wfMem.set(id, waveform);
    bump();
    wfSet(id, pack(waveform)).catch(() => {});
    if (app.get().tracks[id]) updateTrack(id, { analysis: summary, analysisError: undefined });
  } catch (e: any) {
    failed.add(id);
    if (app.get().tracks[id]) updateTrack(id, { analysisError: e?.message || String(e) });
  }
}

let pumping = false;
function pumpQueue() {
  if (pumping) return;
  pumping = true;
  queueMicrotask(() => {
    pumping = false;
    const s = analysisStore.get();
    if (s.running.length >= MAX_PARALLEL || !s.queue.length) return;
    const [next, ...rest] = s.queue;
    analysisStore.set({ ...s, queue: rest, running: [...s.running, next] });
    process(next).finally(() => {
      analysisStore.set(x => ({ ...x, running: x.running.filter(r => r !== next), done: x.done + 1 }));
      pumpQueue();
    });
    pumpQueue();
  });
}

/** Keeps every song with a preview analyzed. */
export function useAutoAnalyze() {
  useEffect(() => {
    const check = () => {
      const st = app.get();
      if (!st.settings.autoAnalyze) return;
      const q = analysisStore.get();
      const busy = new Set([...q.queue, ...q.running]);
      const todo = Object.values(st.tracks).filter(t => needs(t) && !busy.has(t.id)).map(t => t.id);
      if (todo.length) enqueue(todo);
    };
    check();
    return app.subscribe(() => setTimeout(check, 50));
  }, []);
}
