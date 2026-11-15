export const uid = (prefix = ''): string =>
  prefix + Math.random().toString(36).slice(2, 8) + Date.now().toString(36).slice(-5);

export const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v));
export const lerp = (a: number, b: number, t: number) => a + (b - a) * t;

export function fmtTime(sec: number | undefined | null): string {
  if (sec == null || !isFinite(sec)) return '–:––';
  const s = Math.max(0, Math.round(sec));
  const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
  return h ? `${h}:${String(m).padStart(2, '0')}:${String(r).padStart(2, '0')}` : `${m}:${String(r).padStart(2, '0')}`;
}

export function fmtDuration(ms: number): string {
  const min = Math.round(ms / 60000);
  if (min < 60) return `${min} min`;
  return `${Math.floor(min / 60)} h ${String(min % 60).padStart(2, '0')} min`;
}

/** Parses "m:ss", "mm:ss", "h:mm:ss" or plain seconds. */
export function parseTime(s: string): number | null {
  const t = s.trim();
  if (!t) return null;
  if (/^\d+(\.\d+)?$/.test(t)) return parseFloat(t);
  const parts = t.split(':').map(Number);
  if (parts.some(isNaN)) return null;
  return parts.reduce((acc, p) => acc * 60 + p, 0);
}

export function debounce<A extends unknown[]>(fn: (...a: A) => void, ms: number) {
  let t: ReturnType<typeof setTimeout> | undefined;
  const d = (...a: A) => { if (t) clearTimeout(t); t = setTimeout(() => fn(...a), ms); };
  d.flush = () => { if (t) { clearTimeout(t); t = undefined; } };
  return d;
}

const DIACRITICS = /[\u0300-\u036f]/g;
/** Lowercase, strip accents and punctuation, collapse whitespace. "Tiësto" -> "tiesto", "BRAND NEW CHANEL$" -> "brand new chanel" */
export function normalize(s: string): string {
  return s
    .normalize('NFKD').replace(DIACRITICS, '')
    .replace(/ł/gi, 'l').replace(/ø/gi, 'o').replace(/ß/g, 'ss')
    .toLowerCase()
    .replace(/&/g, ' and ')
    .replace(/[\u2018\u2019']/g, '')
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();
}

export const tokens = (s: string): string[] => normalize(s).split(' ').filter(Boolean);

/** Levenshtein distance with an early exit above max. */
export function editDistance(a: string, b: string, max = 3): number {
  if (Math.abs(a.length - b.length) > max) return max + 1;
  const prev = new Array(b.length + 1).fill(0).map((_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    let cur = [i];
    let rowMin = i;
    for (let j = 1; j <= b.length; j++) {
      const v = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
      cur.push(v);
      if (v < rowMin) rowMin = v;
    }
    if (rowMin > max) return max + 1;
    for (let j = 0; j <= b.length; j++) prev[j] = cur[j];
  }
  return prev[b.length];
}

/** Loose token equality: exact, prefix of 4+ chars, or a small typo on longer words ("kuduuro" ~ "kuduro"). */
export function tokenMatch(a: string, b: string): boolean {
  if (a === b) return true;
  if (a.length >= 4 && b.length >= 4 && (a.startsWith(b) || b.startsWith(a))) return true;
  if (a.length >= 5 && b.length >= 5) return editDistance(a, b, 2) <= (Math.max(a.length, b.length) >= 8 ? 2 : 1);
  return false;
}

export function pluralize(n: number, one: string, many = one + 's') { return `${n} ${n === 1 ? one : many}`; }

export function artworkUrl(template: string | undefined, size: number): string | undefined {
  if (!template) return undefined;
  const px = Math.round(size * (typeof devicePixelRatio === 'number' ? Math.min(devicePixelRatio, 2) : 2));
  return template.replace('{w}', String(px)).replace('{h}', String(px)).replace('{f}', 'jpg');
}

export function download(filename: string, data: string | Blob, type = 'text/plain') {
  const blob = typeof data === 'string' ? new Blob([data], { type: type + ';charset=utf-8' }) : data;
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1500);
}

export function sameArray<T>(a: readonly T[], b: readonly T[]) {
  if (a === b) return true;
  if (a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
  return true;
}

export function shallowEqual(a: unknown, b: unknown): boolean {
  if (Object.is(a, b)) return true;
  if (Array.isArray(a) && Array.isArray(b)) return sameArray(a, b);
  if (typeof a !== 'object' || typeof b !== 'object' || !a || !b) return false;
  const ka = Object.keys(a), kb = Object.keys(b);
  if (ka.length !== kb.length) return false;
  for (const k of ka) if (!Object.is((a as any)[k], (b as any)[k])) return false;
  return true;
}
