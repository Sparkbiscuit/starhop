// Numeric fuzz for tempoRelation, compatScore, transpose, camelotHue. Usage: node fuzz-num.mjs <out.json> <seed> <count>
import { writeFileSync } from 'node:fs';
import * as C from '../../web/src/lib/camelot.ts';
const out = process.argv[2];
let seed = Number(process.argv[3] ?? 1) >>> 0;
const count = Number(process.argv[4] ?? 2000);
const rnd = () => { seed = (seed + 0x6D2B79F5) >>> 0; let t = seed; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const int = (n) => Math.floor(rnd() * n);
const pick = (xs) => xs[int(xs.length)];
const num = () => pick([() => 0, () => -0, () => NaN, () => Infinity, () => -Infinity, () => 60 + rnd() * 140, () => Math.round(60 + rnd() * 140), () => -rnd() * 200, () => rnd() * 1e-300, () => 1e308 * rnd(), () => 120, () => 240, () => 60, () => 120 * (1 + (int(41) - 20) / 1000)])();
const s = (x) => (Object.is(x, -0) ? '-0' : String(x));
const keys = C.ALL_CAMELOT.map(C.fromCamelot);
const tempo = [], compat = [], transpose = [], hue = [];
for (let i = 0; i < count; i++) {
  const a = rnd() < 0.05 ? null : num(), b = rnd() < 0.05 ? null : num();
  const r = C.tempoRelation(a, b);
  tempo.push([a === null ? 'null' : s(a), b === null ? 'null' : s(b), r ? [s(r.ratio), s(r.pct), s(r.multiplier), s(r.score), r.label].join('|') : 'nil']);
  const ka = rnd() < 0.2 ? null : pick(keys), kb = rnd() < 0.2 ? null : pick(keys);
  compat.push([ka ? `${ka.tonic}:${ka.mode}` : 'null', kb ? `${kb.tonic}:${kb.mode}` : 'null', a === null ? 'null' : s(a), b === null ? 'null' : s(b), s(C.compatScore(ka, kb, a, b))]);
  const k = pick(keys);
  const semis = pick([() => (rnd() - 0.5) * 30, () => Math.round((rnd() - 0.5) * 60) / 2, () => (rnd() - 0.5) * 1e18, () => (rnd() - 0.5) * 1e300, () => int(25) - 12])();
  const t = C.transpose(k, semis);
  transpose.push([`${k.tonic}:${k.mode}`, s(semis), `${t.tonic}:${t.mode}`]);
  const n = pick([() => int(40) - 20, () => int(2 ** 31) - 2 ** 30, () => (int(2 ** 30) * 2 ** 22) * (rnd() < 0.5 ? -1 : 1)])();
  hue.push([String(n), s(C.camelotHue(n))]);
}
writeFileSync(out, JSON.stringify({ tempo, compat, transpose, hue }));
console.log(`tempo ${tempo.length}`);
