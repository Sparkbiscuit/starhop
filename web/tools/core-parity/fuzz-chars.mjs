// Character-level fuzz for the notes parser, splitNotes and parseKey. Usage: node fuzz-chars.mjs <out.json> <seed> <count>
import { writeFileSync } from 'node:fs';
import * as C from '../../web/src/lib/camelot.ts';
import { parseNotes, splitNotes } from '../../web/src/lib/notes-parser.ts';
import { normalize } from '../../web/src/lib/util.ts';
const out = process.argv[2];
let seed = Number(process.argv[3] ?? 1) >>> 0;
const count = Number(process.argv[4] ?? 2000);
const rnd = () => { seed = (seed + 0x6D2B79F5) >>> 0; let t = seed; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const int = (n) => Math.floor(rnd() * n);
const pick = (xs) => xs[int(xs.length)];
const CH = [' ', ' ', ' ', 'a', 'b', 'G', 'g', 'i', 'n', 'n', 'I', 'N', 'x', 'X', 'v', 's', 'e', 'r', 'u', '.', '/', '+', '-', '-', '–', '—', '>', '>', '=', '→', '»', '(', ')', '?', '?', '🔥', '\n', '\n', '\r', 'm', 'M', '_', '1', '2', '#', '♭', '♯', 'f', 'l', 't', 'h', 'p', 'j', 'o', 'd', '*', '•', '\t', ' ', ' ', '×', 'é', '&', "'", '⟦', '⟧', '0', 'ł', '𝄞', '❤', '️', '‍', '='];
const refText = (r) => `${r.id}|${r.raw}|${r.query}|${r.titleHint ?? '∅'}|${r.artistHint ?? '∅'}|${r.note}|${r.line}`;
const linkText = (l) => `${l.id}|${l.from}|${l.to}|${l.kind}|${l.rating}|${l.fires}|${l.tentative}|${l.notes.join('·')}`;
const skipText = (s) => `${s.note}|${s.line}|${s.text}|${s.reason}`;
const runParse = (input) => { try { const p = parseNotes(input); return { refs: p.refs.map(refText), links: p.links.map(linkText), skipped: p.skipped.map(skipText) }; } catch (e) { return { error: String(e) }; } };
const str = (n) => Array.from({ length: n }, () => pick(CH)).join('');
const notesCases = [];
for (let i = 0; i < count; i++) {
  if (rnd() < 0.3) { const text = str(1 + int(60)); notesCases.push({ text, expected: runParse(text), split: splitNotes(text) }); }
  else { const notes = Array.from({ length: 1 + int(3) }, () => str(1 + int(40))); notesCases.push({ notes, expected: runParse(notes) }); }
}
const KC = ['0', '1', '2', '8', '9', 'a', 'b', 'A', 'B', 'd', 'm', 'c', 'e', 'f', 'g', 'h', 'i', 's', 'l', 'n', 'o', 'r', 'j', 'u', 't', 'p', '#', '♭', '♯', ' ', ' ', '\t', ' ', '﻿', 'İ', 'K', 'M', 'S', 'I', 'E'];
const keyCases = Array.from({ length: count * 3 }, () => { const s = Array.from({ length: 1 + int(8) }, () => pick(KC)).join(''); return [s, (k => k ? `${k.tonic}:${k.mode}` : 'nil')(C.parseKey(s))]; });
const normCases = Array.from({ length: count }, () => { const s = str(1 + int(20)); return [s, normalize(s)]; });
writeFileSync(out, JSON.stringify({ notesCases, keyCases, normCases, graphCases: [] }));
console.log(`notes ${notesCases.length} (errors ${notesCases.filter((c) => c.expected.error).length}), keys ${keyCases.length}`);
