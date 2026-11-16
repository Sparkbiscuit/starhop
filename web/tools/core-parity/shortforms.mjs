import { parseNotes } from '../../web/src/lib/notes-parser.ts';
const p = parseNotes(['ritual > Wasted\nritual tiesto > x y z\nritual tiesto remix', 'ritual > b', 'Wasted - tiesto > c']);
const q = (id) => p.refs.find((r) => r.id === id)?.query;
console.log(JSON.stringify(p.refs.map((r) => [r.id, r.query, r.titleHint ?? null])));
console.log(JSON.stringify(p.links.map((l) => `${q(l.from)} ${l.kind === 'mashup' ? 'x' : '>'} ${q(l.to)}`)));
