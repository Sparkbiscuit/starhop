import type { Candidate } from './model.ts';

/**
 * The public iTunes Search API: no sign-in, CORS-enabled, about 20 requests a minute per IP.
 * Used when Apple Music isn't connected, and for 30-second previews.
 */
const CAP = 12, REFILL_MS = 3100;
let tokens = CAP, last = Date.now(), cooldownUntil = 0;
const waiters: (() => void)[] = [];
let pumping = false;
const cache = new Map<string, Promise<any>>();

function refill() {
  const now = Date.now();
  const add = Math.floor((now - last) / REFILL_MS);
  if (add > 0) { tokens = Math.min(CAP, tokens + add); last += add * REFILL_MS; }
}
async function pump() {
  if (pumping) return;
  pumping = true;
  while (waiters.length) {
    refill();
    const wait = Math.max(cooldownUntil - Date.now(), tokens > 0 ? 0 : REFILL_MS - (Date.now() - last));
    if (wait > 0) { await new Promise(r => setTimeout(r, wait)); continue; }
    tokens--;
    waiters.shift()!();
  }
  pumping = false;
}
const take = () => new Promise<void>(r => { waiters.push(r); pump(); });

export function itunesQueueLength() { return waiters.length; }

async function get(url: string, attempt = 0): Promise<any> {
  if (cache.has(url)) return cache.get(url);
  const p = (async () => {
    const stored = sessionGet(url);
    if (stored) return stored;
    await take();
    const r = await fetch(url);
    if (r.status === 403 || r.status === 429) {
      cooldownUntil = Date.now() + 20000 * (attempt + 1);
      cache.delete(url);
      if (attempt < 3) return get(url, attempt + 1);
      throw new Error('Apple search is busy. Try again in a minute.');
    }
    if (!r.ok) throw new Error('Search failed (' + r.status + ')');
    const text = await r.text();
    let j: any;
    try { j = JSON.parse(text); } catch { cooldownUntil = Date.now() + 30000; cache.delete(url); if (attempt < 3) return get(url, attempt + 1); throw new Error('Apple search is busy. Try again in a minute.'); }
    sessionPut(url, j);
    return j;
  })();
  cache.set(url, p);
  p.catch(() => cache.delete(url));
  return p;
}

function sessionGet(k: string) { try { const v = localStorage.getItem('itc:' + k); if (!v) return null; const o = JSON.parse(v); if (Date.now() - o.t > 7 * 864e5) return null; return o.j; } catch { return null; } }
function sessionPut(k: string, j: any) {
  try { localStorage.setItem('itc:' + k, JSON.stringify({ t: Date.now(), j })); }
  catch { try { Object.keys(localStorage).filter(x => x.startsWith('itc:')).slice(0, 80).forEach(x => localStorage.removeItem(x)); } catch { /* full */ } }
}

export function fromItunes(t: any): Candidate {
  return {
    appleId: String(t.trackId),
    title: t.trackName,
    artist: t.artistName,
    album: t.collectionName,
    artwork: typeof t.artworkUrl100 === 'string' ? t.artworkUrl100.replace(/\/\d+x\d+(bb)?\.(jpg|png|webp)$/, '/{w}x{h}bb.jpg') : undefined,
    durationMs: t.trackTimeMillis,
    previewUrl: t.previewUrl,
    url: t.trackViewUrl?.replace(/[?&]uo=\d+/, ''),
    genre: t.primaryGenreName,
    releaseDate: t.releaseDate,
    explicit: t.trackExplicitness === 'explicit',
  };
}

export async function itunesSearch(term: string, limit = 25, country = 'us'): Promise<Candidate[]> {
  const t = term.trim();
  if (!t) return [];
  const url = 'https://itunes.apple.com/search?' + new URLSearchParams({ term: t, entity: 'song', limit: String(limit), country });
  const j = await get(url);
  return (j.results ?? []).filter((r: any) => r.wrapperType === 'track' && r.kind === 'song').map(fromItunes);
}

export async function itunesLookup(ids: string[], country = 'us'): Promise<Candidate[]> {
  const out: Candidate[] = [];
  for (let i = 0; i < ids.length; i += 150) {
    const url = 'https://itunes.apple.com/lookup?' + new URLSearchParams({ id: ids.slice(i, i + 150).join(','), country, entity: 'song' });
    const j = await get(url);
    out.push(...(j.results ?? []).filter((r: any) => r.wrapperType === 'track').map(fromItunes));
  }
  return out;
}

/** Songs by an artist whose name matches the phrase, newest first. The search index lags new releases; artist lookups don't. */
export async function itunesArtistSongs(phrase: string, country = 'us'): Promise<Candidate[]> {
  const a = await get('https://itunes.apple.com/search?' + new URLSearchParams({ term: phrase, entity: 'musicArtist', limit: '3', country }));
  const norm = (s: string) => s.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '');
  const hit = (a.results ?? []).find((r: any) => norm(r.artistName) === norm(phrase) || (norm(phrase).length >= 5 && norm(r.artistName).startsWith(norm(phrase))));
  if (!hit) return [];
  const j = await get('https://itunes.apple.com/lookup?' + new URLSearchParams({ id: String(hit.artistId), entity: 'song', limit: '200', sort: 'recent', country }));
  return (j.results ?? []).filter((r: any) => r.wrapperType === 'track').map(fromItunes);
}

export async function itunesAlbumSongs(albumId: string, country = 'us'): Promise<Candidate[]> {
  const url = 'https://itunes.apple.com/lookup?' + new URLSearchParams({ id: albumId, entity: 'song', country, limit: '200' });
  const j = await get(url);
  return (j.results ?? []).filter((r: any) => r.wrapperType === 'track').map(fromItunes);
}
