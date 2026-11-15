import { normalize } from './util.ts';

export interface ParsedRef {
  id: string;
  raw: string;
  query: string;
  titleHint?: string;
  artistHint?: string;
  note: number;
  line: number;
}
export interface ParsedLink {
  id: string;
  from: string;
  to: string;
  kind: 'transition' | 'mashup';
  rating: number;
  fires: number;
  notes: string[];
  tentative: boolean;
}
export interface ParsedNotes {
  refs: ParsedRef[];
  links: ParsedLink[];
  skipped: { note: number; line: number; text: string; reason: string }[];
}

const ARROWS = /\s*(?:->|=>|→|»|>)\s*/;
const MASHUP = /\s+(?:x|vs\.?|versus|×)\s+|\s*\/\s*|\s+\+\s+/i;
const FIRE = /🔥/gu;
const EMOJI = /[\p{Extended_Pictographic}\u{FE0F}\u{200D}]/gu;
const KEY_HINT = /\bin\s+([a-g](?:\s?(?:flat|sharp|b|#|♭|♯))?(?:\s?(?:m|min|minor|maj|major))?)\s*$/i;
const BULLET = /^\s*(?:[-*•–—]|\d+[.)])\s+/;

/**
 * Turns DJ notes like "Brand new Chanel slayyyter > Wasted tiesto in Gflat🔥🔥🔥" into song references and links.
 * ">" chains songs into transitions (a line starting with ">" continues the previous line), "x", "vs" and "/" pair songs
 * as a mashup, 🔥 rates the transition it follows, "in Gflat" becomes a key note, "(...)" becomes a note and
 * "(> song?)" a tentative transition. A first line with no arrows in a longer note is treated as the note's title.
 */
export function parseNotes(input: string | string[]): ParsedNotes {
  const notes = Array.isArray(input) ? input : splitNotes(input);
  const refs: ParsedRef[] = [];
  const links: ParsedLink[] = [];
  const skipped: ParsedNotes['skipped'] = [];
  let rid = 0, lid = 0;

  notes.forEach((text, ni) => {
    const lines = text.split(/\r?\n/).map(l => l.replace(BULLET, '').trim());
    const nonEmpty = lines.map((l, i) => ({ l, i })).filter(x => x.l.length);
    let prevExit: string | null = null;
    // A note's first line with no separators, in a note with more lines, is its title.
    const titleLine = nonEmpty.length > 1 && !hasSeparators(nonEmpty[0].l) ? nonEmpty[0].i : -1;
    // Notes repeat the title as the first body line; drop exact repeats.
    const seenLines = new Set<string>();

    lines.forEach((line, li) => {
      if (!line) { prevExit = null; return; }
      if (li === titleLine) { skipped.push({ note: ni, line: li, text: line, reason: 'title' }); return; }
      const lineKey = normalize(line);
      if (seenLines.has(lineKey) && li <= 1) return;
      seenLines.add(lineKey);

      const parens: string[] = [];
      const protectedLine = line.replace(/\(([^)]*)\)?/g, (_, inner: string) => { parens.push(inner ?? ''); return ' ⟦' + (parens.length - 1) + '⟧ '; });
      const segs = protectedLine.split(ARROWS);
      const continues = /^\s*(?:->|=>|→|»|>)/.test(line);
      let prev: string | null = continues ? prevExit : null;
      segs.forEach((segRaw, si) => {
        let seg = segRaw.trim();
        if (!seg) return;
        const fires = (seg.match(FIRE) || []).length;
        const notesHere: string[] = [];
        let tentative = false;
        // parentheticals
        const tentativeTargets: string[] = [];
        seg = seg.replace(/⟦(\d+)⟧/g, (_, i: string) => {
          const t = parens[+i].trim();
          if (/^(?:->|=>|→|»|>)/.test(t)) tentativeTargets.push(t.replace(/^(?:->|=>|→|»|>)\s*/, '').replace(/\?+$/, '').trim());
          else if (t) notesHere.push(t.replace(/^\s*\?+|\s+$/g, ''));
          return ' ';
        });
        seg = seg.replace(FIRE, ' ').replace(EMOJI, ' ').replace(/\s+/g, ' ').trim();
        const km = KEY_HINT.exec(seg);
        if (km) {
          notesHere.push('In ' + prettyKeyText(km[1]));
          seg = seg.slice(0, km.index).trim();
        }
        if (/\?\s*$/.test(seg)) { tentative = true; seg = seg.replace(/\?+\s*$/, '').trim(); }
        if (/^\//.test(seg)) { seg = seg.replace(/^\/\s*/, ''); }
        if (/^mix\s+/i.test(seg)) { notesHere.push('Mix'); seg = seg.replace(/^mix\s+/i, ''); }
        if (!seg) return;

        let parts = seg.split(MASHUP).map(s => s.trim()).filter(Boolean);
        // "AC/DC" is a name, not a mashup: only split when both sides are real phrases
        const bareSlash = /\S\/\S/.test(seg) && !/\s(?:x|vs\.?|versus|×)\s|\s\+\s/i.test(seg);
        if (bareSlash && parts.length > 1 && parts.some(p => p.length < 4 && !/\s/.test(p))) parts = [seg];
        const partIds = parts.map(p => {
          const ref = makeRef(p, ni, li, 'r' + rid++);
          refs.push(ref);
          return ref.id;
        });
        for (let i = 1; i < partIds.length; i++) {
          links.push({ id: 'l' + lid++, from: partIds[i - 1], to: partIds[i], kind: 'mashup', rating: 0, fires: 0, notes: i === partIds.length - 1 ? [...notesHere] : [], tentative });
        }
        const entry = partIds[0];
        const exit = partIds[partIds.length - 1];
        if (prev && entry) {
          links.push({ id: 'l' + lid++, from: prev, to: entry, kind: 'transition', rating: Math.min(5, fires), fires, notes: partIds.length > 1 ? [] : notesHere, tentative });
        } else if (fires && partIds.length > 1) {
          const m = links[links.length - 1];
          if (m) { m.rating = Math.min(5, fires); m.fires = fires; }
        }
        for (const t of tentativeTargets) {
          if (!t) continue;
          const ref = makeRef(t, ni, li, 'r' + rid++);
          refs.push(ref);
          links.push({ id: 'l' + lid++, from: exit, to: ref.id, kind: 'transition', rating: 0, fires: 0, notes: [], tentative: true });
        }
        prev = exit;
        if (si === segs.length - 1 || segs.slice(si + 1).every(s => !s.trim())) prevExit = exit;
      });
      if (!continues && segs.length === 1 && !segs[0].trim()) prevExit = null;
    });
  });

  // Merge repeats: same text, or a short form that is a word-prefix of a longer form in the same note ("ritual" ~ "ritual tiesto").
  const canonical = new Map<string, string>();
  const byNorm = new Map<string, ParsedRef>();
  for (const r of refs) {
    const n = normalize(r.query);
    const hit = byNorm.get(n);
    if (hit) canonical.set(r.id, hit.id);
    else byNorm.set(n, r);
  }
  for (const r of refs) {
    if (canonical.has(r.id)) continue;
    const n = normalize(r.titleHint ?? r.query);
    for (const o of refs) {
      if (o === r || canonical.has(o.id) || o.note !== r.note) continue;
      const on = normalize(o.query);
      if (on.length > n.length && on.startsWith(n + ' ')) { canonical.set(r.id, o.id); break; }
    }
  }
  const resolve = (id: string) => { let c = id; while (canonical.has(c)) c = canonical.get(c)!; return c; };
  const outRefs = refs.filter(r => !canonical.has(r.id));
  const seenLinks = new Set<string>();
  const outLinks: ParsedLink[] = [];
  for (const l of links) {
    const from = resolve(l.from), to = resolve(l.to);
    if (from === to) continue;
    const k = l.kind + ':' + from + '>' + to;
    if (seenLinks.has(k)) continue;
    seenLinks.add(k);
    outLinks.push({ ...l, from, to });
  }
  return { refs: outRefs, links: outLinks, skipped };
}

/** "Gflat" -> "G♭", "f#m" -> "F♯m", keeping the spelling the DJ chose. */
function prettyKeyText(s: string): string {
  const m = /^([a-g])\s*(flat|sharp|b|#|♭|♯)?\s*(m|min|minor|maj|major)?$/i.exec(s.trim());
  if (!m) return s.trim();
  const acc = !m[2] ? '' : /^(flat|b|♭)$/i.test(m[2]) ? '♭' : '♯';
  const q = !m[3] ? '' : /^(m|min|minor)$/i.test(m[3]) ? 'm' : '';
  return m[1].toUpperCase() + acc + q;
}

function hasSeparators(l: string) { return ARROWS.test(l) || MASHUP.test(l) || /🔥/u.test(l); }

function makeRef(text: string, note: number, line: number, id: string): ParsedRef {
  const raw = text.trim();
  let titleHint: string | undefined, artistHint: string | undefined;
  const dash = /^(.+?)\s+[-–—]\s*(.+)$|^(.+?)\s*[-–—]\s+(.+)$/.exec(raw);
  if (dash) { titleHint = (dash[1] ?? dash[3]).trim(); artistHint = (dash[2] ?? dash[4]).trim(); }
  const query = raw.replace(/\s*[-–—]\s*/g, ' ').replace(/\s+/g, ' ').trim();
  return { id, raw, query, titleHint, artistHint, note, line };
}

/** Splits a paste of several notes on lines of ===== or --- or two+ blank lines. */
export function splitNotes(text: string): string[] {
  return text.split(/\n\s*(?:={3,}|-{3,})[^\n]*\n|\n\s*\n\s*\n+/).map(s => s.trim()).filter(Boolean);
}
