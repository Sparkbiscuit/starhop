import { parseNotes } from '../../web/src/lib/notes-parser.ts';
for (const n of [500, 2000]) {
  const note = Array.from({ length: n }, (_, i) => `Song number ${i} artist${i % 7} > Other tune ${i} - dj${i}`).join('\n');
  const t = performance.now(); const p = parseNotes([note]);
  console.log(`web parse ${n} lines: ${p.refs.length} refs, ${p.links.length} links in ${(performance.now() - t).toFixed(0)} ms`);
}
