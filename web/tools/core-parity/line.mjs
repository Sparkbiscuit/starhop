import { parseNotes } from '../../web/src/lib/notes-parser.ts';
for (const n of [2000, 4000]) for (const [label, unit] of [['words', 'club mix '], ['dashes', 'a - b '], ['mashup', 'a x b '], ['arrows', 'a > b '], ['parens', '(a) '], ['ws', 'a  \t ']]) {
  const line = unit.repeat(Math.floor(n / unit.length)); const t = performance.now(); const p = parseNotes([line]);
  console.log(`web line ${label} ${line.length} chars: ${p.refs.length} refs in ${(performance.now() - t).toFixed(1)} ms`);
}
