// Differential fuzz: random inputs through the web's TypeScript; the Swift side replays them.
// Usage: node fuzz-gen.mjs <out.json> [seed] [count]
import { writeFileSync } from 'node:fs';
import * as C from '../../web/src/lib/camelot.ts';
import * as G from '../../web/src/lib/graph.ts';
import { parseNotes, splitNotes } from '../../web/src/lib/notes-parser.ts';
import { normalize } from '../../web/src/lib/util.ts';

const out = process.argv[2];
let seed = Number(process.argv[3] ?? 1) >>> 0;
const count = Number(process.argv[4] ?? 2000);
const rnd = () => { seed = (seed + 0x6D2B79F5) >>> 0; let t = seed; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const int = (n) => Math.floor(rnd() * n);
const pick = (xs) => xs[int(xs.length)];

const WS = [' ', ' ', ' ', '  ', '\t', ' ', ' ', '﻿', '\u0085', '　', '\r', '​', '᠎', ''];
const TOK = ['A', 'b', 'Song', 'tiesto', 'AC/DC', 'x', 'X', 'vs', 'vs.', 'VS', 'versus', 'Versus', '×', '+', '/', '//', '->', '=>', '→', '»', '>', '-', '–', '—', '- ', ' -', '🔥', '🔥🔥', '❤️', '👨‍👩‍👧', '©', '(', ')', '(> c?)', '(>d)', '(note)', '(? why )', '(a (b) c)', '()', '?', '??', '? ', 'in', 'In', 'IN', 'Gflat', 'in G flat', 'in f#m', 'in Ebmin', 'in A', 'in a minor', 'in Bb maj', 'in c♯m', 'in g ♭', 'in  d', 'inG', 'mix', 'Mix', 'MIX', '/mix', 'mix ', '1.', '2)', '10.', '*', '•', 'ritual', 'ritual tiesto', 'Ritual', 'Ikkimel', 'Tiësto', 'Tiësto', 'ł', 'Ł', 'ß', 'ẞ', '&', "'", '’', '‘', '𝄞', 'a𝄞', '①', 'ﬁ', 'İ', 'K', 'Ø', 'm', 'min', 'minor', 'maj', 'b', '#', '♭', '♯', 'a', 'c', 'g', 'h', 'xx', 'vsx', '+x', 'x+', 'hey-you', 'Hey - You', 'Hey -You', 'Hey- You', 'Hey —You', '3am', 'O\'Neil', 'é', 'ñ', 'Ω', 'Σ', 'ΣΑΣ', 'ǅ', '½', '²', '™', '℃', '⑩', 'Ⅻ', 'ｍｉｘ', 'ᴬ', '́', '⃝'];
const LINE_SEP = ['\n', '\n', '\n', '\r\n', '\n\n', '\n\n\n', '\n \n\n', '\n\t\n', '\r\n\r\n\r\n'];
const NOTE_SEP = ['\n===\n', '\n=== x\n', '\n----\n', '\n   ---  y\n', '\n\n\n', '\n  \n \n', '\n\n\n\n', '\n==\n', '\n---', '\n\r\n\r\n', '\n=-=\n'];

function line() {
  const n = 1 + int(8);
  let s = rnd() < 0.15 ? pick(['- ', '* ', '• ', '1. ', '2) ', '  - ', '– ', '—', '12.', '-', '> ', '-> ', ' > ']) : '';
  for (let i = 0; i < n; i++) s += (i ? pick(WS) : '') + pick(TOK);
  return s;
}
function note() {
  const n = 1 + int(6);
  let s = '';
  for (let i = 0; i < n; i++) s += (i ? pick(LINE_SEP) : '') + line();
  return (rnd() < 0.2 ? pick(WS) : '') + s + (rnd() < 0.2 ? pick(WS) : '');
}

const refText = (r) => `${r.id}|${r.raw}|${r.query}|${r.titleHint ?? '∅'}|${r.artistHint ?? '∅'}|${r.note}|${r.line}`;
const linkText = (l) => `${l.id}|${l.from}|${l.to}|${l.kind}|${l.rating}|${l.fires}|${l.tentative}|${l.notes.join('·')}`;
const skipText = (s) => `${s.note}|${s.line}|${s.text}|${s.reason}`;
function runParse(input) {
  try {
    const p = parseNotes(input);
    return { refs: p.refs.map(refText), links: p.links.map(linkText), skipped: p.skipped.map(skipText) };
  } catch (e) { return { error: String(e) }; }
}

const notesCases = [];
for (let i = 0; i < count; i++) {
  if (rnd() < 0.3) {
    const k = 1 + int(3);
    let text = '';
    for (let j = 0; j < k; j++) text += (j ? pick(NOTE_SEP) : '') + note();
    notesCases.push({ text, expected: runParse(text), split: splitNotes(text) });
  } else {
    const notes = Array.from({ length: 1 + int(3) }, note);
    notesCases.push({ notes, expected: runParse(notes) });
  }
}

// parseKey
const KP = ['0', '1', '2', '8', '9', '12', '13', '01', 'a', 'b', 'A', 'B', 'd', 'D', 'm', 'M', 'c', 'e', 'f', 'g', 'h', '#', 'sharp', 'flat', 'is', 'es', 'IS', 'Es', '♭', '♯', 'min', 'minor', 'maj', 'major', 'dur', 'moll', 'Moll', 'mi', 'ma', 'mo', ' ', '  ', '\t', ' ', ' ', '﻿', '\u0085', '​', 'İ', 'K', 'Ａ', 'ı', 'ſ', '-', 'x'];
const keyText = (k) => (k ? `${k.tonic}:${k.mode}` : 'nil');
const keyCases = [];
for (let i = 0; i < count * 3; i++) {
  let s = '';
  const n = 1 + int(5);
  for (let j = 0; j < n; j++) s += pick(KP);
  keyCases.push([s, keyText(C.parseKey(s))]);
}

// normalize
const NP = ['a', 'B', 'z', '0', '9', ' ', '-', '&', "'", '’', '‘', 'é', 'É', 'ł', 'Ł', 'ø', 'Ø', 'ß', 'ẞ', 'İ', 'ı', 'K', 'Å', 'ﬁ', 'ﬀ', '①', '½', '²', 'ǅ', 'Σ', 'ς', 'Ω', 'ŀ', 'Ŀ', 'ĳ', 'Ĳ', 'ǈ', 'ʼn', 'ſ', 'ẛ', 'ｆｕｌｌ', '＆', '＇', '﹠', '҃', '᪰', '⃐', 'ͅ', 'ͅ', 'ᾳ', 'ﬆ', '㎒', '㍱', '℡', '™', '…', '‥', 'Ⅻ', 'ⅻ', '⒜', '🄰', '𝐀', '𝟎', '­', '‍', '🔥', 'ä', 'Ǆ', 'ǆ', 'ſt', 'ꝺ', 'Ꞵ', 'ǰ', 'ΐ', 'Ⓐ', 'ⓐ', 'İ', 'ﬃ', 'ϐ', 'ϑ', 'ϕ', 'ϰ', 'ϱ', 'ϵ', '·', '\t', '\n', '　', '﻿'];
const normCases = [];
for (let i = 0; i < count * 2; i++) {
  let s = '';
  const n = 1 + int(8);
  for (let j = 0; j < n; j++) s += pick(NP);
  normCases.push([s, normalize(s)]);
}

// graph
const graphCases = [];
for (let i = 0; i < Math.floor(count / 4); i++) {
  const nNodes = 2 + int(7);
  const nodes = Array.from({ length: nNodes }, (_, j) => 's' + j);
  const seen = new Set();
  const links = [];
  const nLinks = 1 + int(16);
  for (let j = 0; j < nLinks; j++) {
    const from = pick(nodes), to = pick(nodes);
    const kind = rnd() < 0.2 ? 'mashup' : 'transition';
    const key = kind === 'mashup' ? [from, to].sort().join('|') + '|m' : from + '|' + to + '|t';
    if (seen.has(key)) continue;
    seen.add(key);
    links.push({ id: 'L' + links.length, from, to, kind, rating: int(6), status: pick(['idea', 'tested', 'played']), highlighted: rnd() < 0.2, createdAt: int(4), updatedAt: 0 });
  }
  const g = G.buildGraph(links);
  const edgeText = (e) => `${e.link.id}${e.reversed ? 'r' : ''}`;
  const edges = [...g.nodes].map((n) => [n, (g.out.get(n) ?? []).map(edgeText).join(' '), (g.inn.get(n) ?? []).map(edgeText).join(' ')]);
  const treeText = (t) => `${t.key}:${t.trackId}${t.hidden ? `[+${t.hidden}:${t.hiddenIds.join(',')}]` : ''}${t.children.length ? '(' + t.children.map(treeText).join(',') + ')' : ''}`;
  const trees = [];
  for (let k = 0; k < 4; k++) {
    const root = pick(nodes), dir = pick(['out', 'in']), depth = int(5);
    const limits = Array.from({ length: int(4) }, () => int(4));
    const plain = G.buildTree(g, root, dir, depth, limits);
    const keys = [];
    const walk = (t) => { keys.push(t.key); t.children.forEach(walk); };
    walk(plain);
    const expanded = keys.filter(() => rnd() < 0.3);
    trees.push({ root, dir, depth, limits, expanded, expected: treeText(G.buildTree(g, root, dir, depth, limits, new Set(expanded))) });
  }
  const pathText = (p) => `${p.nodes.join('>')}=${p.edges.map(edgeText).join(',')}=${p.cost}`;
  const paths = [];
  for (const a of nodes) for (const b of nodes) paths.push([a, b, G.bestPaths(g, a, b, 1 + int(6)).map(pathText).join(' ')]);
  // fix k per pair: record it
  const pathsK = [];
  for (const a of nodes) for (const b of nodes) { const k = int(7); pathsK.push([a, b, k, G.bestPaths(g, a, b, k).map(pathText).join(' ')]); }
  const hops = nodes.map((t) => [t, [...G.hopsTo(g, t)].map(([k, v]) => `${k}:${v}`).sort().join(' ')]);
  const chains = nodes.map((s) => { const avoid = nodes.filter(() => rnd() < 0.15); return [s, avoid, pathText(G.longestChain(g, s, 60000, new Set(avoid)))]; });
  const comps = G.components(g).map((c) => c.join(' '));
  graphCases.push({ links, edges, trees, paths: pathsK, hops, chains, comps });
}

writeFileSync(out, JSON.stringify({ notesCases, keyCases, normCases, graphCases }));
console.log(`notes ${notesCases.length} (errors ${notesCases.filter((c) => c.expected.error).length}), keys ${keyCases.length}, normalize ${normCases.length}, graphs ${graphCases.length}`);
