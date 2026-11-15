// Parameter sweeps for the key detector on the tuning split only.
// usage: node tools/analyzer-eval/sweep.ts '[{"keyHarmonics":1},{"keyHarmonics":4}]'
import { loadTracks, loadClip, keyRelation, MIREX } from './eval.ts';
import { P } from '../../src/lib/audio/dsp/params.ts';
import { decimate, mixToMono } from '../../src/lib/audio/dsp/resample.ts';
import { computeChroma, estimateKey, KEY_PROFILES } from '../../src/lib/audio/dsp/key.ts';
import { parseKey } from '../../src/lib/audio/analyze.ts';

const configs: Record<string, unknown>[] = JSON.parse(process.argv[2] ?? '[{}]');
const verbose = process.argv.includes('--verbose');
const tracks = loadTracks().filter((t) => t.split === 'tuning');
const clips = tracks.map((t) => {
  const c = loadClip(t.itunes.trackId)!;
  return decimate(mixToMono(c.channels), 4);
});
const base = { ...P };
for (const cfg of configs) {
  Object.assign(P, base, cfg);
  const chromas = clips.map((x) => computeChroma(x, 11025));
  const out: string[] = [];
  const profiles = cfg.keyProfile ? [String(cfg.keyProfile)] : Object.keys(KEY_PROFILES);
  for (const prof of profiles) {
    let ex = 0, mx = 0, n = 0, exA = 0, mxA = 0;
    const rel: Record<string, number> = {};
    tracks.forEach((t, i) => {
      const k = estimateKey(chromas[i].chroma, prof, chromas[i].bassChroma, chromas[i].segments);
      const r = keyRelation(k.key, parseKey(t.key)!);
      exA += r === 'exact' ? 1 : 0; mxA += MIREX[r];
      if (!t.keyDisputed) { n++; ex += r === 'exact' ? 1 : 0; mx += MIREX[r]; rel[r] = (rel[r] ?? 0) + 1; }
      if (verbose) console.log(prof, t.title, t.key, t.keyDisputed ? '*' : '', r, 'tune', chromas[i].tuningCents.toFixed(0), chromas[i].tuningStrength.toFixed(2), chromas[i].chroma.map((v) => v.toFixed(2)).join(' '));
    });
    out.push(prof.padEnd(10) + ' exact ' + ex + '/' + n + ' mirex ' + (mx / n).toFixed(3) + ' | all ' + exA + '/' + tracks.length + ' ' + (mxA / tracks.length).toFixed(3) + ' ' + JSON.stringify(rel));
  }
  console.log(JSON.stringify(cfg) + '\n  ' + out.join('\n  '));
}
