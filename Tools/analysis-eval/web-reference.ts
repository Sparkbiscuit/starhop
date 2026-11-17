// The web analyzer's numbers on the evaluation previews, for the Swift parity check
// (Packages/StarhopAnalysis/Tests/StarhopAnalysisTests/ParityTests.swift).
//
// usage: node Tools/analysis-eval/web-reference.ts [eval dir] [output.json]
//   eval dir defaults to web/tools/analyzer-eval of the main checkout, whose gitignored cache/ holds the
//   decoded previews (cache/<trackId>.f32, interleaved stereo float at 44.1 kHz, from its fetch.ts);
//   output defaults to build/analysis-eval/web-reference.json (gitignored). Numbers only, no audio.
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { analyzeDetailed, ANALYZER_VERSION } from '../../web/src/lib/audio/analyze.ts';

const repo = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const evalDir = resolve(process.argv[2] ?? '/Users/nichris/Desktop/Starhop/web/tools/analyzer-eval');
const output = resolve(process.argv[3] ?? join(repo, 'build', 'analysis-eval', 'web-reference.json'));

const tracks: { title: string; artist: string; itunes: { trackId: number } }[] =
  JSON.parse(readFileSync(join(evalDir, 'ground-truth.json'), 'utf8')).tracks;

const rows = [];
for (const t of tracks) {
  const file = join(evalDir, 'cache', t.itunes.trackId + '.f32');
  if (!existsSync(file)) continue;
  const buf = readFileSync(file);
  const inter = new Float32Array(buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength - (buf.byteLength % 8)));
  const n = inter.length >> 1;
  const l = new Float32Array(n), r = new Float32Array(n);
  for (let i = 0; i < n; i++) { l[i] = inter[2 * i]; r[i] = inter[2 * i + 1]; }
  const { analysis: a, features } = analyzeDetailed({ channels: [l, r], sampleRate: 44100 });
  rows.push({
    trackId: t.itunes.trackId,
    bpm: a.bpm, bpmConfidence: a.bpmConfidence, bpmCandidates: a.bpmCandidates,
    key: a.key, keyConfidence: a.keyConfidence, keyCandidates: a.keyCandidates,
    energy: a.energy, loudness: a.loudness, tuningCents: a.tuningCents, beatOffset: a.beatOffset,
    features,
  });
}
mkdirSync(dirname(output), { recursive: true });
writeFileSync(output, JSON.stringify({ analyzerVersion: ANALYZER_VERSION, rows }, null, 1));
console.log('wrote ' + rows.length + ' of ' + tracks.length + ' songs to ' + output);
