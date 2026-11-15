import type { Candidate } from './model.ts';
import { createStore } from './store.ts';

/* MusicKit JS v3. Needs a developer token; signing in with an Apple ID adds the user's library and full-length playback. */

declare global { interface Window { MusicKit?: any } }

export type AMStatus = 'no-token' | 'loading' | 'ready' | 'authorized' | 'error';
export const amStore = createStore<{ status: AMStatus; error?: string; storefront: string; playing: boolean; nowPlayingId?: string; time: number; duration: number }>({
  status: 'no-token', storefront: 'us', playing: false, time: 0, duration: 0,
});

let mk: any = null;
let loading: Promise<any> | null = null;
let currentToken: string | null = null;

function loadScript(): Promise<void> {
  if (window.MusicKit) return Promise.resolve();
  return new Promise((resolve, reject) => {
    const s = document.createElement('script');
    s.src = 'https://js-cdn.music.apple.com/musickit/v3/musickit.js';
    s.async = true;
    s.dataset.webComponents = '';
    const done = () => resolve();
    document.addEventListener('musickitloaded', done, { once: true });
    s.onload = () => { if (window.MusicKit) setTimeout(done, 0); };
    s.onerror = () => reject(new Error('Could not load MusicKit'));
    document.head.appendChild(s);
  });
}

export async function configureMusicKit(token: string | undefined | null): Promise<any> {
  if (!token) { amStore.set(s => ({ ...s, status: 'no-token', error: undefined })); return null; }
  if (mk && currentToken === token) return mk;
  if (loading && currentToken === token) return loading;
  currentToken = token;
  amStore.set(s => ({ ...s, status: 'loading', error: undefined }));
  loading = (async () => {
    try {
      await loadScript();
      const inst = await window.MusicKit.configure({ developerToken: token, app: { name: 'Segue', build: '1.0.0' }, bitrate: 256 });
      mk = inst;
      bindEvents(inst);
      amStore.set(s => ({ ...s, status: inst.isAuthorized ? 'authorized' : 'ready', storefront: inst.storefrontId || inst.storefrontCountryCode || 'us' }));
      // validate the token with a cheap catalog call
      try { await inst.api.music('/v1/catalog/us/songs/1479872574'); }
      catch (e: any) {
        const code = e?.errorCode ?? e?.status ?? e?.response?.status;
        const rejected = code === 401 || code === 403 || /unauthor|forbidden|token/i.test(String(e?.message ?? e?.name ?? ''));
        amStore.set(s => ({ ...s, status: 'error', error: rejected ? 'Apple Music rejected the developer token. Make a new one in Settings.' : 'Couldn’t reach Apple Music. Check the connection and reload.' }));
      }
      return inst;
    } catch (e: any) {
      mk = null;
      currentToken = null;
      amStore.set(s => ({ ...s, status: 'error', error: e?.message || String(e) }));
      return null;
    } finally {
      loading = null;
    }
  })();
  return loading;
}

function bindEvents(inst: any) {
  const upd = () => amStore.set(s => ({
    ...s,
    playing: !!inst.isPlaying,
    nowPlayingId: inst.nowPlayingItem?.id ?? inst.nowPlayingItem?.attributes?.playParams?.catalogId,
    time: inst.currentPlaybackTime || 0,
    duration: inst.currentPlaybackDuration || 0,
  }));
  inst.addEventListener('playbackStateDidChange', upd);
  inst.addEventListener('nowPlayingItemDidChange', upd);
  inst.addEventListener('playbackTimeDidChange', upd);
  inst.addEventListener('authorizationStatusDidChange', () => {
    amStore.set(s => ({ ...s, status: inst.isAuthorized ? 'authorized' : 'ready', storefront: inst.storefrontId || s.storefront }));
  });
}

export const musicKit = () => mk;
export const isAuthorized = () => !!mk?.isAuthorized;

export async function authorize() {
  if (!mk) throw new Error('Apple Music is not set up');
  await mk.authorize();
  amStore.set(s => ({ ...s, status: mk.isAuthorized ? 'authorized' : 'ready', storefront: mk.storefrontId || s.storefront }));
}
export async function unauthorize() { if (mk) { await mk.unauthorize(); amStore.set(s => ({ ...s, status: 'ready' })); } }

const sf = () => amStore.get().storefront || 'us';

async function api(path: string, params?: Record<string, any>, init?: { method: string; body?: any }) {
  if (!mk) throw new Error('Apple Music is not set up');
  const r = await mk.api.music(path, params, init ? { fetchOptions: { method: init.method, body: init.body ? JSON.stringify(init.body) : undefined } } : undefined);
  return r?.data ?? r;
}

export function fromCatalogSong(d: any): Candidate {
  const a = d.attributes ?? {};
  return {
    appleId: String(d.id), title: a.name, artist: a.artistName, album: a.albumName, artwork: a.artwork?.url,
    durationMs: a.durationInMillis, previewUrl: a.previews?.[0]?.url, url: a.url, isrc: a.isrc,
    genre: a.genreNames?.find((g: string) => g !== 'Music'), releaseDate: a.releaseDate, explicit: a.contentRating === 'explicit',
  };
}

export async function catalogSearch(term: string, types = 'songs', limit = 25): Promise<{ songs: Candidate[]; playlists: PlaylistRef[]; albums: PlaylistRef[] }> {
  const d = await api(`/v1/catalog/${sf()}/search`, { term, types, limit: Math.min(limit, 25) });
  const r = d.results ?? {};
  return {
    songs: (r.songs?.data ?? []).map(fromCatalogSong),
    playlists: (r.playlists?.data ?? []).map((p: any) => playlistRef(p, 'catalog')),
    albums: (r.albums?.data ?? []).map((p: any) => ({ ...playlistRef(p, 'catalog'), kind: 'album' as const })),
  };
}

export interface PlaylistRef { id: string; name: string; curator?: string; artwork?: string; count?: number; source: 'library' | 'catalog'; kind: 'playlist' | 'album'; description?: string }
function playlistRef(p: any, source: 'library' | 'catalog'): PlaylistRef {
  const a = p.attributes ?? {};
  return { id: p.id, name: a.name, curator: a.curatorName ?? a.artistName, artwork: a.artwork?.url, count: a.trackCount, source, kind: 'playlist', description: a.description?.standard ?? a.description?.short };
}

export async function libraryPlaylists(): Promise<PlaylistRef[]> {
  const out: PlaylistRef[] = [];
  let next: string | null = '/v1/me/library/playlists';
  let params: any = { limit: 100 };
  while (next && out.length < 1000) {
    const d: any = await api(next, params);
    out.push(...(d.data ?? []).map((p: any) => playlistRef(p, 'library')));
    next = d.next ?? null;
    params = undefined;
  }
  return out;
}

/** Songs in a library or catalog playlist (or album), as catalog songs where possible. */
export async function playlistSongs(ref: Pick<PlaylistRef, 'id' | 'source' | 'kind'>): Promise<Candidate[]> {
  const raw: any[] = [];
  let next: string | null = ref.source === 'library'
    ? `/v1/me/library/playlists/${ref.id}/tracks`
    : `/v1/catalog/${sf()}/${ref.kind === 'album' ? 'albums' : 'playlists'}/${ref.id}/tracks`;
  let params: any = { limit: 100 };
  while (next && raw.length < 2000) {
    const d: any = await api(next, params);
    raw.push(...(d.data ?? []));
    next = d.next ?? null;
    params = undefined;
  }
  if (ref.source === 'catalog') return raw.filter(d => d.type === 'songs').map(fromCatalogSong);
  // library songs: swap in catalog versions (previews, ISRC, links)
  const catIds = raw.map(d => d.attributes?.playParams?.catalogId).filter(Boolean);
  const catalog = new Map<string, Candidate>();
  for (let i = 0; i < catIds.length; i += 250) {
    const d: any = await api(`/v1/catalog/${sf()}/songs`, { ids: catIds.slice(i, i + 250).join(',') });
    for (const s of d.data ?? []) catalog.set(String(s.id), fromCatalogSong(s));
  }
  return raw.map(d => {
    const cid = d.attributes?.playParams?.catalogId;
    if (cid && catalog.has(String(cid))) return catalog.get(String(cid))!;
    const c = fromCatalogSong(d);
    return { ...c, appleId: cid ? String(cid) : 'lib-' + d.id };
  });
}

export async function catalogPlaylistName(id: string): Promise<string | null> {
  try { const d: any = await api(`/v1/catalog/${sf()}/playlists/${id}`); return d.data?.[0]?.attributes?.name ?? null; } catch { return null; }
}

export async function catalogSongs(ids: string[]): Promise<Candidate[]> {
  const out: Candidate[] = [];
  for (let i = 0; i < ids.length; i += 250) {
    const d: any = await api(`/v1/catalog/${sf()}/songs`, { ids: ids.slice(i, i + 250).join(',') });
    out.push(...(d.data ?? []).map(fromCatalogSong));
  }
  return out;
}

export async function createLibraryPlaylist(name: string, description: string, appleIds: string[]): Promise<string | null> {
  const d: any = await api('/v1/me/library/playlists', undefined, {
    method: 'POST',
    body: { attributes: { name, description }, relationships: { tracks: { data: appleIds.map(id => ({ id, type: 'songs' })) } } },
  });
  return d?.data?.[0]?.id ?? null;
}

/* ---- full-length playback ---- */
export async function amPlay(appleId: string, startAt = 0) {
  if (!mk) throw new Error('Apple Music is not set up');
  await mk.setQueue({ song: appleId, startPlaying: false });
  await mk.play();
  if (startAt > 0) await mk.seekToTime(startAt);
}
export async function amPause() { if (mk?.isPlaying) await mk.pause(); }
export async function amResume() { if (mk) await mk.play(); }
export async function amSeek(t: number) { if (mk) await mk.seekToTime(t); }
export async function amStop() { if (mk) { try { await mk.stop(); } catch { /* idle */ } } }
export function amSetVolume(v: number) { if (mk) mk.volume = v; }

/** Parses music.apple.com links: playlists, albums and songs. */
export function parseAppleMusicUrl(u: string): { kind: 'playlist' | 'album' | 'song'; id: string; songId?: string; storefront?: string } | null {
  try {
    const url = new URL(u.trim());
    if (!/music\.apple\.com$|itunes\.apple\.com$/.test(url.hostname)) return null;
    const parts = url.pathname.split('/').filter(Boolean);
    const sfx = parts[0]?.length === 2 ? parts[0] : undefined;
    const i = parts.findIndex(p => p === 'playlist' || p === 'album' || p === 'song');
    if (i < 0) return null;
    const id = parts[parts.length - 1];
    const songId = url.searchParams.get('i') ?? undefined;
    const kind = parts[i] as 'playlist' | 'album' | 'song';
    if (kind === 'album' && songId) return { kind: 'song', id: songId, storefront: sfx };
    return { kind, id, songId, storefront: sfx };
  } catch { return null; }
}
