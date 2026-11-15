import type { MusicalKey, PitchClass, Mode } from './audio/types.ts';

export interface Camelot { n: number; l: 'A' | 'B' }
export type KeyNotation = 'camelot' | 'open' | 'musical';

// tonic pitch class -> Camelot number
const MAJOR_N = [8, 3, 10, 5, 12, 7, 2, 9, 4, 11, 6, 1];
const MINOR_N = [5, 12, 7, 2, 9, 4, 11, 6, 1, 8, 3, 10];
const MAJOR_NAMES = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'];
const MINOR_NAMES = ['Cm', 'C♯m', 'Dm', 'E♭m', 'Em', 'Fm', 'F♯m', 'Gm', 'G♯m', 'Am', 'B♭m', 'Bm'];
const MAJOR_LONG = ['C major', 'D♭ major', 'D major', 'E♭ major', 'E major', 'F major', 'F♯ major', 'G major', 'A♭ major', 'A major', 'B♭ major', 'B major'];
const MINOR_LONG = ['C minor', 'C♯ minor', 'D minor', 'E♭ minor', 'E minor', 'F minor', 'F♯ minor', 'G minor', 'G♯ minor', 'A minor', 'B♭ minor', 'B minor'];

export function toCamelot(k: MusicalKey): Camelot {
  return k.mode === 'major' ? { n: MAJOR_N[k.tonic], l: 'B' } : { n: MINOR_N[k.tonic], l: 'A' };
}

export function fromCamelot(c: Camelot): MusicalKey {
  const table = c.l === 'B' ? MAJOR_N : MINOR_N;
  return { tonic: table.indexOf(c.n) as PitchClass, mode: c.l === 'B' ? 'major' : 'minor' };
}

export const camelotString = (c: Camelot) => `${c.n}${c.l}`;
export const openKeyString = (c: Camelot) => `${((c.n - 8 + 12) % 12) + 1}${c.l === 'B' ? 'd' : 'm'}`;
export const musicalName = (k: MusicalKey) => (k.mode === 'major' ? MAJOR_NAMES : MINOR_NAMES)[k.tonic];
export const musicalLong = (k: MusicalKey) => (k.mode === 'major' ? MAJOR_LONG : MINOR_LONG)[k.tonic];

export function formatKey(k: MusicalKey | undefined | null, notation: KeyNotation = 'camelot'): string {
  if (!k) return '—';
  const c = toCamelot(k);
  if (notation === 'open') return openKeyString(c);
  if (notation === 'musical') return musicalName(k);
  return camelotString(c);
}

export const sameKey = (a?: MusicalKey | null, b?: MusicalKey | null) => !!a && !!b && a.tonic === b.tonic && a.mode === b.mode;

/** Hue walks the wheel so harmonic neighbours look alike (1 teal ... 6 red ... 10 blue). */
export function camelotHue(n: number): number { return (175 - (n - 1) * 30 + 360) % 360; }
export function keyColor(k: MusicalKey | Camelot | undefined | null, alpha = 1): string {
  if (!k) return alpha === 1 ? 'var(--text-3)' : `oklch(60% 0 0 / ${alpha})`;
  const c = 'n' in k ? k : toCamelot(k);
  const h = camelotHue(c.n);
  return c.l === 'A' ? `oklch(74% 0.15 ${h} / ${alpha})` : `oklch(85% 0.115 ${h} / ${alpha})`;
}

export type RelationKind = 'same' | 'up1' | 'down1' | 'relative' | 'boost2' | 'drop2' | 'lift7' | 'drop7' | 'diagonal' | 'clash' | 'unknown';
export interface KeyRelation { kind: RelationKind; label: string; detail: string; score: number; }

export function keyRelation(a?: MusicalKey | null, b?: MusicalKey | null): KeyRelation {
  if (!a || !b) return { kind: 'unknown', label: '?', detail: 'Key not analyzed', score: 0.5 };
  const ca = toCamelot(a), cb = toCamelot(b);
  const d = (cb.n - ca.n + 12) % 12;
  if (ca.l === cb.l) {
    switch (d) {
      case 0: return { kind: 'same', label: 'Same key', detail: 'Same key', score: 1 };
      case 1: return { kind: 'up1', label: '+1', detail: 'One step clockwise', score: 0.92 };
      case 11: return { kind: 'down1', label: '−1', detail: 'One step anticlockwise', score: 0.92 };
      case 2: return { kind: 'boost2', label: '+2', detail: 'Energy boost, up a whole step', score: 0.62 };
      case 10: return { kind: 'drop2', label: '−2', detail: 'Down a whole step', score: 0.55 };
      case 7: return { kind: 'lift7', label: '+7', detail: 'Up a semitone', score: 0.55 };
      case 5: return { kind: 'drop7', label: '−7', detail: 'Down a semitone', score: 0.45 };
      default: return { kind: 'clash', label: 'Clash', detail: `${d > 6 ? d - 12 : d} on the wheel`, score: 0.12 };
    }
  }
  if (d === 0) return { kind: 'relative', label: 'Relative', detail: ca.l === 'A' ? 'Relative major' : 'Relative minor', score: 0.88 };
  if ((ca.l === 'A' && d === 1) || (ca.l === 'B' && d === 11)) return { kind: 'diagonal', label: 'Diagonal', detail: 'Diagonal move', score: 0.62 };
  return { kind: 'clash', label: 'Clash', detail: 'Distant key', score: 0.1 };
}

/** Keys that mix cleanly out of k, best first. */
export function compatibleKeys(k: MusicalKey): { key: MusicalKey; rel: KeyRelation }[] {
  const c = toCamelot(k);
  const out: Camelot[] = [
    c, { n: ((c.n) % 12) + 1, l: c.l }, { n: ((c.n + 10) % 12) + 1, l: c.l }, { n: c.n, l: c.l === 'A' ? 'B' : 'A' },
    { n: ((c.n + 1) % 12) + 1, l: c.l }, c.l === 'A' ? { n: (c.n % 12) + 1, l: 'B' } : { n: ((c.n + 10) % 12) + 1, l: 'A' },
    { n: ((c.n + 6) % 12) + 1, l: c.l },
  ];
  return out.map(x => { const key = fromCamelot(x); return { key, rel: keyRelation(k, key) }; });
}

/** Transpose by semitones (a tempo change without key lock moves the key). */
export function transpose(k: MusicalKey, semis: number): MusicalKey {
  return { tonic: ((((k.tonic + Math.round(semis)) % 12) + 12) % 12) as PitchClass, mode: k.mode };
}

export interface TempoRelation { ratio: number; pct: number; multiplier: 1 | 2 | 0.5; label: string; score: number }
/** How far b's tempo is from a's, allowing double/half time. */
export function tempoRelation(a?: number | null, b?: number | null): TempoRelation | null {
  if (!a || !b) return null;
  let best: TempoRelation | null = null;
  for (const m of [1, 2, 0.5] as const) {
    const ratio = (b * m) / a;
    const pct = (ratio - 1) * 100;
    if (!best || Math.abs(pct) < Math.abs(best.pct)) {
      const sign = pct > 0.05 ? '+' : pct < -0.05 ? '−' : '±';
      const label = `${sign}${Math.abs(pct).toFixed(Math.abs(pct) < 10 ? 1 : 0)}%${m === 2 ? ' ×2' : m === 0.5 ? ' ½' : ''}`;
      best = { ratio, pct, multiplier: m, label, score: Math.max(0, 1 - Math.abs(pct) / 8) * (m === 1 ? 1 : 0.8) };
    }
  }
  return best;
}

/** Tempo first (within about 8%, allowing double/half time), then key. */
export function compatScore(ka?: MusicalKey | null, kb?: MusicalKey | null, ba?: number | null, bb?: number | null): number {
  const k = ka && kb ? keyRelation(ka, kb).score : 0.25;
  const tr = tempoRelation(ba, bb);
  if (!tr) return 0.45 * k;
  if (Math.abs(tr.pct) > 8) return 0.25 * k * Math.max(0.2, 1 - (Math.abs(tr.pct) - 8) / 20);
  return 0.62 * k + 0.38 * tr.score;
}

const LETTERS: Record<string, number> = { c: 0, d: 2, e: 4, f: 5, g: 7, a: 9, b: 11 };
/** Accepts "8A", "08B", "1m", "1d", "Am", "A minor", "F#m", "Gb", "G flat", "Ebmaj", "B♭m". */
export function parseKey(input: string): MusicalKey | null {
  const s = input.trim().toLowerCase().replace(/♯/g, '#').replace(/♭/g, 'b');
  let m = /^0?(1[0-2]|[1-9])\s*([ab])$/.exec(s);
  if (m) return fromCamelot({ n: +m[1], l: m[2].toUpperCase() as 'A' | 'B' });
  m = /^(1[0-2]|[1-9])\s*([dm])$/.exec(s);
  if (m) { const ok = +m[1]; return fromCamelot({ n: ((ok + 6) % 12) + 1, l: m[2] === 'd' ? 'B' : 'A' }); }
  m = /^([a-g])\s*(#|b|sharp|flat|is|es)?\s*(m|min|minor|maj|major|dur|moll)?$/.exec(s.replace(/\s+/g, ' '));
  if (m) {
    let pc = LETTERS[m[1]];
    if (m[2] === '#' || m[2] === 'sharp' || m[2] === 'is') pc += 1;
    if (m[2] === 'b' || m[2] === 'flat' || m[2] === 'es') pc -= 1;
    const minor = m[3] === 'm' || m[3] === 'min' || m[3] === 'minor' || m[3] === 'moll';
    return { tonic: (((pc % 12) + 12) % 12) as PitchClass, mode: (minor ? 'minor' : 'major') as Mode };
  }
  return null;
}

export const ALL_CAMELOT: Camelot[] = Array.from({ length: 24 }, (_, i) => ({ n: (i % 12) + 1, l: i < 12 ? 'A' : 'B' }));
