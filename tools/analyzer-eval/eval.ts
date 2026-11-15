// Evaluation harness: node tools/analyzer-eval/eval.ts [--split tuning|heldout|all] [--features] [--json]
// Reads ground-truth.json and the decoded previews in cache/ (see fetch.ts), runs analyze() and prints a table + metrics.
import { readFileSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { analyzeDetailed, keyName, parseKey } from '../../src/lib/audio/analyze.ts';
import type { MusicalKey } from '../../src/lib/audio/types.ts';

const here = dirname(fileURLToPath(import.meta.url));

export interface Track {
  artist: string; title: string; split: 'tuning' | 'heldout';
  bpm: number; key: string; keyDisputed: boolean; bpmDisputed: boolean;
  itunes: { trackId: number; artist: string; name: string; album: string; previewUrl: string };
}

export function loadTracks(): Track[] {
  return JSON.parse(readFileSync(join(here, 'ground-truth.json'), 'utf8')).tracks;
}

export function loadClip(trackId: number): { channels: Float32Array[]; sampleRate: number } | null {
  const p = join(here, 'cache', trackId + '.f32');
  if (!existsSync(p)) return null;
  const buf = readFileSync(p);
  const inter = new Float32Array(buf.buffer, buf.byteOffset, Math.floor(buf.byteLength / 4));
  const n = inter.length >> 1;
  const l = new Float32Array(n), r = new Float32Array(n);
  for (let i = 0; i < n; i++) { l[i] = inter[2 * i]; r[i] = inter[2 * i + 1]; }
  return { channels: [l, r], sampleRate: 44100 };
}

export type Relation = 'exact' | 'fifth' | 'relative' | 'parallel' | 'wrong';

/** MIREX key relation of `est` with respect to `truth`. */
export function keyRelation(est: MusicalKey, truth: MusicalKey): Relation {
  if (est.tonic === truth.tonic && est.mode === truth.mode) return 'exact';
  const d = (est.tonic - truth.tonic + 12) % 12;
  if (est.mode === truth.mode && (d === 7 || d === 5)) return 'fifth';
  if (est.mode !== truth.mode) {
    if (truth.mode === 'major' && d === 9) return 'relative';
    if (truth.mode === 'minor' && d === 3) return 'relative';
    if (d === 0) return 'parallel';
  }
  return 'wrong';
}
export const MIREX: Record<Relation, number> = { exact: 1, fifth: 0.5, relative: 0.3, parallel: 0.2, wrong: 0 };

/** 'ok' within 2% of the published tempo; 'octave' when double or half the estimate is within 2%. */
export function bpmVerdict(est: number, truth: number): 'ok' | 'octave' | 'wrong' {
  const within = (a: number, b: number) => Math.abs(a - b) / b <= 0.02;
  if (within(est, truth)) return 'ok';
  for (const m of [2, 0.5]) if (within(est * m, truth)) return 'octave';
  return 'wrong';
}

export interface Row {
  track: Track; bpm: number; bpmConf: number; bpmVerdict: 'ok' | 'octave' | 'wrong'; bpmErrPct: number;
  key: string; keyConf: number; relation: Relation; inTop3: boolean; energy: number; lufs: number; ms: number;
  features: Record<string, number>;
}

export function runEval(split: 'tuning' | 'heldout' | 'all'): Row[] {
  const rows: Row[] = [];
  for (const t of loadTracks()) {
    if (split !== 'all' && t.split !== split) continue;
    const clip = loadClip(t.itunes.trackId);
    if (!clip) { console.error('missing clip (run fetch.ts): ' + t.title); continue; }
    const t0 = performance.now();
    const { analysis: a, features } = analyzeDetailed(clip);
    const ms = performance.now() - t0;
    const truthKey = parseKey(t.key)!;
    const v = bpmVerdict(a.bpm, t.bpm);
    // error against the nearest octave of the truth, so octave errors show their residual
    let ref = t.bpm;
    if (v === 'octave') ref = Math.abs(a.bpm * 2 - t.bpm) < Math.abs(a.bpm / 2 - t.bpm) ? t.bpm / 2 : t.bpm * 2;
    rows.push({
      track: t, bpm: a.bpm, bpmConf: a.bpmConfidence, bpmVerdict: v, bpmErrPct: (100 * (a.bpm - ref)) / ref,
      key: keyName(a.key), keyConf: a.keyConfidence, relation: keyRelation(a.key, truthKey),
      inTop3: a.keyCandidates.some((c) => keyRelation(c.key, truthKey) === 'exact'),
      energy: a.energy, lufs: a.loudness, ms, features: features as unknown as Record<string, number>,
    });
  }
  return rows;
}

export function metrics(rows: Row[]) {
  const n = rows.length;
  const pct = (k: number, d: number) => (d ? (100 * k) / d : 0);
  const bpmOk = rows.filter((r) => r.bpmVerdict === 'ok').length;
  const bpmOct = rows.filter((r) => r.bpmVerdict !== 'wrong').length;
  const keyRows = rows.filter((r) => !r.track.keyDisputed);
  const exact = keyRows.filter((r) => r.relation === 'exact').length;
  const mirex = keyRows.reduce((s, r) => s + MIREX[r.relation], 0);
  const exactAll = rows.filter((r) => r.relation === 'exact').length;
  const mirexAll = rows.reduce((s, r) => s + MIREX[r.relation], 0);
  const top3 = keyRows.filter((r) => r.inTop3).length;
  const times = rows.map((r) => r.ms);
  return {
    n, bpmOk, bpmWithin2: pct(bpmOk, n), bpmOct, bpmOctave: pct(bpmOct, n),
    keyN: keyRows.length, exact, keyExact: pct(exact, keyRows.length), mirex: keyRows.length ? mirex / keyRows.length : 0,
    top3, keyTop3: pct(top3, keyRows.length),
    exactAll, keyExactAll: pct(exactAll, n), mirexAll: n ? mirexAll / n : 0,
    meanMs: times.reduce((a, b) => a + b, 0) / Math.max(1, n), maxMs: Math.max(0, ...times),
  };
}

function pad(s: string, w: number): string { return s.length >= w ? s.slice(0, w) : s + ' '.repeat(w - s.length); }

export function printReport(name: string, rows: Row[], showFeatures = false): void {
  console.log('\n== ' + name + ' (' + rows.length + ' songs) ==');
  console.log([pad('song', 44), pad('truth', 17), pad('detected', 17), pad('key rel', 9), pad('bpm', 8), pad('err%', 6), pad('cB', 5), pad('cK', 5), pad('E', 3), pad('LUFS', 6), 'ms'].join(' '));
  for (const r of rows) {
    const t = r.track;
    console.log([
      pad(t.artist + ' - ' + t.title, 44),
      pad(t.key.replace(' major', ' maj').replace(' minor', ' min') + (t.keyDisputed ? '*' : '') + ' ' + t.bpm, 17),
      pad(r.key.replace(' major', ' maj').replace(' minor', ' min') + ' ' + r.bpm, 17),
      pad(r.relation, 9), pad(r.bpmVerdict, 8), pad(r.bpmErrPct.toFixed(1), 6),
      pad(r.bpmConf.toFixed(2), 5), pad(r.keyConf.toFixed(2), 5), pad(String(r.energy), 3), pad(r.lufs.toFixed(1), 6), r.ms.toFixed(0),
    ].join(' ') + (showFeatures ? '  ' + Object.entries(r.features).map(([k, v]) => k + '=' + v.toFixed(2)).join(' ') : ''));
  }
  const m = metrics(rows);
  console.log('-- ' + name + ' metrics');
  console.log('BPM within 2%:            ' + m.bpmOk + '/' + m.n + ' = ' + m.bpmWithin2.toFixed(1) + '%');
  console.log('BPM allowing x2 / /2:     ' + m.bpmOct + '/' + m.n + ' = ' + m.bpmOctave.toFixed(1) + '%');
  console.log('Key exact (undisputed):   ' + m.exact + '/' + m.keyN + ' = ' + m.keyExact.toFixed(1) + '%');
  console.log('Key MIREX (undisputed):   ' + m.mirex.toFixed(3));
  console.log('Truth among top 3 keys:   ' + m.top3 + '/' + m.keyN + ' = ' + m.keyTop3.toFixed(1) + '%');
  const relCount: Record<string, number> = {};
  for (const r of rows) if (!r.track.keyDisputed) relCount[r.relation] = (relCount[r.relation] ?? 0) + 1;
  console.log('Key relations:            ' + Object.entries(relCount).map(([k, v]) => k + ' ' + v).join(', '));
  console.log('Key exact (all, incl. *): ' + m.exactAll + '/' + m.n + ' = ' + m.keyExactAll.toFixed(1) + '%   MIREX ' + m.mirexAll.toFixed(3));
  console.log('Analysis time:            mean ' + m.meanMs.toFixed(0) + ' ms, max ' + m.maxMs.toFixed(0) + ' ms');
}

const isMain = process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1];
if (isMain) {
  const args = process.argv.slice(2);
  const si = args.indexOf('--split');
  const split = (si >= 0 ? args[si + 1] : 'all') as 'tuning' | 'heldout' | 'all';
  const feats = args.includes('--features');
  // warm-up so JIT compilation does not count against the first song
  const first = loadTracks()[0];
  const warm = first && loadClip(first.itunes.trackId);
  if (warm) analyzeDetailed(warm);
  console.log('* = key disputed between web sources (excluded from the headline key metrics)');
  if (split === 'all' || split === 'tuning') printReport('TUNING SET', runEval('tuning'), feats);
  if (split === 'all' || split === 'heldout') printReport('HELD-OUT SET', runEval('heldout'), feats);
}
