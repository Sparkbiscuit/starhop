// Parameter sweeps for the tempo estimator on the tuning split only.
// usage: node tools/analyzer-eval/sweep-tempo.ts '[{"combSeconds":4},{"combSeconds":8}]' [--verbose]
import { loadTracks, loadClip, bpmVerdict } from './eval.ts';
import { P } from '../../src/lib/audio/dsp/params.ts';
import { decimate, mixToMono } from '../../src/lib/audio/dsp/resample.ts';
import { onsetEnvelope, estimateTempo } from '../../src/lib/audio/dsp/tempo.ts';

const configs: Record<string, unknown>[] = JSON.parse(process.argv[2] ?? '[{}]');
const verbose = process.argv.includes('--verbose');
const tracks = loadTracks().filter((t) => t.split === 'tuning');
const clips = tracks.map((t) => decimate(mixToMono(loadClip(t.itunes.trackId)!.channels), 4));
const base = { ...P };
for (const cfg of configs) {
  Object.assign(P, base, cfg);
  let ok = 0, oct = 0;
  const bad: string[] = [];
  tracks.forEach((t, i) => {
    const r = estimateTempo(onsetEnvelope(clips[i], 11025), 78, 156);
    const v = bpmVerdict(r.bpm, t.bpm);
    if (v === 'ok') ok++;
    if (v !== 'wrong') oct++;
    if (v !== 'ok') bad.push(t.title.slice(0, 18) + ' ' + t.bpm + '->' + r.bpm + (v === 'octave' ? '(oct)' : '') );
    if (verbose) console.log(t.title.padEnd(40), String(t.bpm).padEnd(5), String(r.bpm).padEnd(6), v.padEnd(7), 'conf', r.confidence.toFixed(2), 'pulse', r.pulseClarity.toFixed(2), 'dbl', r.doubleRatio.toFixed(2), 'off', r.offbeatRatio.toFixed(2), 'lowoff', r.lowOffbeatRatio.toFixed(2), JSON.stringify(r.candidates));
  });
  console.log(JSON.stringify(cfg) + '  strict ' + ok + '/' + tracks.length + '  octave-ok ' + oct + '/' + tracks.length + '\n   ' + bad.join('; '));
}
