import { parseNotes } from '../../web/src/lib/notes-parser.ts';
for (const input of [['/ / (> b)'], ['A ⟦0⟧ > B'], ['A (x) ⟦5⟧ > B']]) {
  try { console.log(JSON.stringify(input), JSON.stringify(parseNotes(input))); }
  catch (e) { console.log(JSON.stringify(input), 'THROWS', e.message); }
}
